/// <summary>
///   콘텐츠 패널 컨트롤. 제목 + HTML 설명 + 콘텐츠 영역(+ 선택적 접기)을 갖는
///   헤더/본문 2영역 컨테이너.
/// </summary>
/// <remarks>
/// 본문은 독립 컨테이너(TContainerSection)로 자식 컨트롤 호스팅 가능.
/// 헤더: Title, Description(HTML), IconName 을 자동 표시(렌더링은 이후 태스크).
/// TCustomContainer 기반: CornerRadius/ShowBorder/BorderColor 표준화, ChangeScale DPI 지원.
/// 이 유닛은 스켈레톤(타입·섹션 구조·프로퍼티)만 제공한다 — 렌더·접기 상호작용은 이후 태스크.
/// </remarks>
unit Vcl.ContentPanel;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.PropertyTypes,
  Vcl.AnimTypes,
  Vcl.Animate,
  Vcl.Container,
  Vcl.Glyphs,       { TExpandGlyphKind — 접기 버튼 글리프 종류 }
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>
  ///   헤더 오른쪽에 놓이는 아이콘 버튼 한 개. 닫기 버튼과 사용자 버튼이 같은 줄에 선다.
  /// </summary>
  /// <remarks>
  ///   주의: 자식 컨트롤이 아니라 <b>그려서</b> 만든다. 헤더 위에 자식 창을 얹으면 그 자식이
  ///   패널이 그린 제목 바를 덮어 버린다 — 카드가 세 섹션에 외형을 통째로 가려 화면에서
  ///   사라졌던 것과 같은 함정이다. 접기 버튼도 같은 이유로 그려서 히트 판정한다.
  /// </remarks>
  TContentHeaderButton = record
    IconName: string;
    Hint: string;
    OnClick: TNotifyEvent;
  end;

  /// <summary>콘텐츠 패널 제목 바의 모서리 모양.</summary>
  TContentHeaderShape = (
    chsSquare,     // 각진 모서리(기본)
    chsRoundTop    // 상단 좌우 모서리를 둥글게(radius 는 Border.CornerRadius 사용)
  );

  /// <summary>접기 버튼이 제목 줄의 어느 쪽에 서는가.</summary>
  /// <remarks>
  ///   주의: <b>기본은 <c>ctpRight</c> — 지금까지의 자리다.</b> 이미 이 패널을 쓰는 화면이 여럿이라
  ///   기본값을 옮기면 그 전부의 제목 줄이 조용히 달라진다.
  ///   <para>주의: <c>ctpLeft</c> 는 <b>파일 트리 구역</b>을 위한 것이다 — VS Code·탐색기의 접이식
  ///   구역은 화살표가 제목 <b>앞</b>에 서고, 그것이 「이 줄이 아래 내용을 거느린다」를
  ///   읽히게 한다. 오른쪽 끝은 <b>명령 단추</b> 자리라 두 뜻이 섞인다.</para>
  /// </remarks>
  TContentTogglePos = (
    ctpRight,      // 제목 줄 오른쪽 끝(기본) — 헤더 단추들보다 더 오른쪽
    ctpLeft        // 제목 줄 왼쪽, 아이콘·제목보다 앞
  );

  /// <summary>무엇을 접을 것인가.</summary>
  /// <remarks>
  ///   주의: <b>기본값 <c>ccmDescription</c> 은 <u>설명만</u> 접는다</b> — 본문은 그대로 보인다.
  ///   제목을 눌렀는데 아래 내용이 사라지지 않는다면 이 모드를 의심할 것.
  ///   <para><c>ccmBody</c> 는 본문·푸터를 감추고 패널 <b>높이 자체를</b> 제목 줄로 줄인다
  ///   (아코디언·섹션 스택용). 펌치면 접기 직전 높이로 되돌린다.</para>
  /// </remarks>
  TContentCollapseMode = (
    ccmDescription,   // 설명만 접는다(기본) — 본문은 유지
    ccmBody           // 본문+푸터를 접고 패널 높이를 제목 줄로 줄인다
  );

  /// <summary>
  ///   콘텐츠 패널 헤더의 제목 텍스트·스타일을 묶는 그룹 프로퍼티(TProperty 파생).
  ///   Object Inspector 에서 Title.Text/Color/BgColor/Bold/Height/Shape 로 그룹핑된다.
  /// </summary>
  TContentTitle = class(TProperty)
  strict private
    FBgColor: TColor;
    FBold: Boolean;
    FColor: TColor;
    FHeight: Integer;
    FShape: TContentHeaderShape;
    FText: string;
    FTransparent: Boolean;
    procedure SetBgColor(const AValue: TColor);
    procedure SetBold(const AValue: Boolean);
    procedure SetColor(const AValue: TColor);
    procedure SetHeight(const AValue: Integer);
    procedure SetShape(const AValue: TContentHeaderShape);
    procedure SetText(const AValue: string);
    procedure SetTransparent(const AValue: Boolean);
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>제목 바 배경색. clNone 이면 Theme('content.title.bg') 폴백(테마별 제목 바 색).</summary>
    property BgColor: TColor read FBgColor write SetBgColor default clNone;
    /// <summary>제목 굵게 표시 여부. 기본 True.</summary>
    property Bold: Boolean read FBold write SetBold default True;
    /// <summary>제목 글자색. clNone 이면 Theme('content.title.fg') 폴백.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>제목 바 높이(96DPI 논리값). 0 이면 폰트·패딩 기준 자동 산출. 기본 0.</summary>
    property Height: Integer read FHeight write SetHeight default 0;
    /// <summary>제목 바 모서리 모양. chsRoundTop 이면 상단 좌우를 Border.CornerRadius 로 둥글게 한다.
    ///   기본 chsSquare.</summary>
    property Shape: TContentHeaderShape read FShape write SetShape default chsSquare;
    /// <summary>제목 텍스트. 기본 빈 문자열.</summary>
    property Text: string read FText write SetText;
    /// <summary>제목 바를 <b>칠하지 않는다</b> — 패널 배경이 그대로 보인다. 기본 False.</summary>
    /// <remarks>
    ///   주의: <b>글자색 폴백도 함께 바뀐다.</b> <c>content.title.fg</c> 는 <b>띠 위에 얹는</b> 색이라
    ///   (밝은 테마에서도 흰색) 띠를 걷으면 배경에 묻혀 <b>제목이 사라진다</b>. 그래서 이때는
    ///   본문 글자색(<c>text</c>)으로 떨어진다. <c>Color</c> 를 직접 준 경우에는 그것이 이긴다.
    ///   <para>주의: <b>사이드바의 구역 머리</b>를 위한 것이다 — 좁은 판에 색 띠가 두 겹으로 서면
    ///   내용보다 테두리가 먼저 눈에 든다(VS Code·탐색기의 접이식 구역도 띠가 없다).</para>
    /// </remarks>
    property Transparent: Boolean read FTransparent write SetTransparent default False;
  end;

  /// <summary>
  ///   콘텐츠 패널의 하단 푸터 스트립 스타일/텍스트를 묶는 그룹 프로퍼티(TProperty 파생).
  ///   Text 를 지정하면 텍스트를 그리고, 비어 있으면 FooterContent 로 지정한 자식 컨트롤이
  ///   푸터 영역을 채운다. Visible=True + Height>0 일 때만 표시된다.
  /// </summary>
  TContentFooter = class(TProperty)
  strict private
    FAlign: TAlignment;
    FBgColor: TColor;
    FColor: TColor;
    FHeight: Integer;
    FText: string;
    FVisible: Boolean;

    procedure SetAlign(const AValue: TAlignment);
    procedure SetBgColor(const AValue: TColor);
    procedure SetColor(const AValue: TColor);
    procedure SetHeight(const AValue: Integer);
    procedure SetText(const AValue: string);
    procedure SetVisible(const AValue: Boolean);
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>푸터 텍스트 수평 정렬. 기본 taLeftJustify.</summary>
    property Align: TAlignment read FAlign write SetAlign default taLeftJustify;
    /// <summary>푸터 배경색. clNone 이면 Theme('bg.secondary') 폴백.</summary>
    property BgColor: TColor read FBgColor write SetBgColor default clNone;
    /// <summary>푸터 글자색. clNone 이면 Theme('content.desc.fg') 폴백.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>푸터 높이(96DPI 논리값). 기본 28.</summary>
    property Height: Integer read FHeight write SetHeight default 28;
    /// <summary>푸터 텍스트. 비어 있으면 FooterContent(자식 컨트롤)가 푸터를 채운다.</summary>
    property Text: string read FText write SetText;
    /// <summary>푸터 표시 여부. 기본 False.</summary>
    property Visible: Boolean read FVisible write SetVisible default False;
  end;

  /// <summary>
  ///   접기/펼치기 버튼(원형 chevron) 외형 설정.
  /// </summary>
  TContentToggle = class(TProperty)
  strict private
    FColor: TColor;
    FKind: TExpandGlyphKind;
    FPosition: TContentTogglePos;
    FSize: Integer;

    procedure SetColor(const AValue: TColor);
    procedure SetKind(const AValue: TExpandGlyphKind);
    procedure SetPosition(const AValue: TContentTogglePos);
    procedure SetSize(const AValue: Integer);
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>버튼 색. <c>clNone</c>(기본)이면 제목 바 글자색을 따른다.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>
    ///   글리프 종류. 기본 <c>egkDefault</c> — 전역 <c>TGlyphs.DefaultExpandGlyph</c> 를 따른다.
    /// </summary>
    property Kind: TExpandGlyphKind read FKind write SetKind default egkDefault;
    /// <summary>버튼이 제목 줄의 어느 쪽에 서는가. 기본 <c>ctpRight</c>.</summary>
    property Position: TContentTogglePos read FPosition write SetPosition default ctpRight;
    /// <summary>버튼 히트/렌더 사각 크기(96DPI 논리 px, 기본 24). 최소 8.</summary>
    property Size: Integer read FSize write SetSize default 24;
  end;

  /// <summary>제목 아래에 붙는 설명 문단의 글꼴·색·표시 여부 묶음.</summary>
  TContentDesc = class(TProperty)
  strict private
    FBgColor: TColor;
    FColor: TColor;
    FFontSize: Integer;
    FHeight: Integer;
    FText: string;
    procedure SetBgColor(const AValue: TColor);
    procedure SetColor(const AValue: TColor);
    procedure SetFontSize(const AValue: Integer);
    procedure SetHeight(const AValue: Integer);
    procedure SetText(const AValue: string);
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>설명 영역 배경색. clNone 이면 배경 없음(패널 배경 공유).</summary>
    property BgColor: TColor read FBgColor write SetBgColor default clNone;
    /// <summary>설명 글자색(HTML 기본색). clNone 이면 Theme('content.desc.fg') 폴백.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>설명 폰트 크기(pt). 0 이면 기본 9pt. 기본 0.</summary>
    property FontSize: Integer read FFontSize write SetFontSize default 0;
    /// <summary>설명 영역 높이(96DPI 논리값). 0 이면 텍스트 내용에 맞춰 자동. 지정 시 그 높이의
    ///   영역에 텍스트를 상단 정렬로 그린다. 기본 0.</summary>
    property Height: Integer read FHeight write SetHeight default 0;
    /// <summary>설명 텍스트(HTML). 기본 빈 문자열.</summary>
    property Text: string read FText write SetText;
  end;

  /// <summary>
  ///   콘텐츠 패널 컨트롤. 제목 + HTML 설명 + 콘텐츠 영역(+ 선택적 접기) 2영역 컨테이너.
  ///   TCustomContainer 기반으로 테두리/radius/DPI를 표준화합니다.
  /// </summary>
  /// <remarks>
  ///   주의: <see cref="TAccordion"/> 와의 구분(구조 검토 R2-1) — 이쪽은 <b>헤더 하나 + 본문 하나</b>
  ///   짜리 단일 구역이다. 같은 모양을 여러 개 쌓고 서로 접었다 펴야 하면 아코디언을 쓴다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TContentPanel = class(TCustomContainer)
  private
    FAnimateCollapse: Boolean;
    FAnimProgress: Single;
    FAnimTarget: Single;
    FCalcFooterHeight: Integer;
    FCalcHeaderHeight: Integer;
    FCalcTitleStripHeight: Integer;
    FCollapseMode: TContentCollapseMode;
    FCollapsed: Boolean;
    FCollapsible: Boolean;
    FExpandedHeight: Integer;
    { 키보드 커서가 선 자리(슬롯). -1 이면 아직 옮기지 않았다 — 그때의 기본 자리는 FocusSlot 이 정한다. }
    FFocusSlot: Integer;
    FContent: TContainerSection;
    FContentControl: TWinControl;
    FDescription: TContentDesc;
    FToggle: TContentToggle;
    FFooter: TContentFooter;
    FFooterControl: TWinControl;
    FHeaderButtons: TArray<TContentHeaderButton>;
    FHeaderControl: TWinControl;
    FHeaderHeight: Integer;
    FHotHeaderButton: Integer;
    /// <summary>이 패널에서 <b>키보드를 써 본 적이 있는가</b> — 포커스 테두리를 그릴지 가른다.</summary>
    /// <remarks>주의: 마우스로 누르면 내리고, 탭·화살표가 오면 올린다
    ///   (<see cref="ShowFocusCues"/> 의 설명 참조).</remarks>
    FKeyboardUsed: Boolean;
    FIconName: string;
    FShowCloseButton: Boolean;
    FShowDivider: Boolean;
    FTitle: TContentTitle;

    FOnCollapsedChange: TNotifyEvent;
    FOnClose: TNotifyEvent;

    /// <summary>헤더 버튼 개수(닫기 버튼 포함).</summary>
    function  HeaderButtonTotal: Integer;
    /// <summary>AIndex 번째 헤더 버튼. 닫기 버튼을 켜면 0 번이 닫기다.</summary>
    function  HeaderButtonAt(AIndex: Integer): TContentHeaderButton;
    /// <summary>AIndex 번째 헤더 버튼의 사각형(접기 버튼 왼쪽부터 오른쪽→왼쪽 순).</summary>
    function  HeaderButtonRect(AIndex: Integer): TRect;
    /// <summary>(AX, AY) 위의 헤더 버튼 인덱스. 없으면 -1.</summary>
    function  HeaderButtonIndexAt(AX, AY: Integer): Integer;
    /// <summary>키보드 커서가 설 수 있는 자리 수(헤더 버튼 + 접기 버튼).</summary>
    function  FocusSlotCount: Integer;
    /// <summary>슬롯이 가리키는 헤더 버튼 인덱스. 접기 버튼 자리면 -1.</summary>
    function  FocusSlotButton(ASlot: Integer): Integer;
    /// <summary>지금 커서가 선 슬롯(옮기지 않았으면 기본 자리). 설 자리가 없으면 -1.</summary>
    function  FocusSlot: Integer;
    /// <summary>커서가 선 자리를 실행한다(접기 토글 또는 그 헤더 버튼).</summary>
    procedure ActivateFocusSlot;
    /// <summary>조작할 것이 있을 때만 탭 스톱이 되게 맞춘다.</summary>
    function  IsColorStored: Boolean;
    procedure UpdateTabStop;
    /// <summary>헤더 버튼을 그린다(호버 배경 + 아이콘).</summary>
    procedure PaintHeaderButtons(AD2D: TD2DCanvas);
    /// <summary>제목이 버튼 아래로 파고들지 않도록 버튼들이 차지한 왼쪽 끝을 돌려준다.</summary>
    function  HeaderButtonsLeft: Integer;
    procedure SetShowCloseButton(AValue: Boolean);
    /// <summary>헤더 닫기 단추를 눌렀을 때.</summary>
    /// <remarks>
    ///   주의: <b>핸들러가 없으면 스스로 숨는다.</b> 단추의 <c>OnClick</c> 에
    ///   <c>OnClose</c> 를 <b>그대로 물려</b> 두면 이벤트를 걸지 않았을 때 눌러도 아무 일이
    ///   일어나지 않는다 — <b>닫히지 않는 닫기 단추</b>는 없는 것만 못하다.
    ///   <para>이벤트를 걸면 그쪽이 전부 책임진다 — 해제하든, 값을 저장하고 닫든.</para>
    /// </remarks>
    procedure DoCloseClick(ASender: TObject);

    /// <summary>
    ///   헤더 높이를 산출합니다. HeaderHeight&gt;0 이면 그 값(현재 PPI 스케일), 아니면
    ///   TopPad+제목 라인 높이+(설명 있고 ACollapsed 가 False 면 Gap+설명 높이)+BottomPad.
    /// </summary>
    /// <param name="ACollapsed">True 면 접힘(제목만) 높이, False 면 펼침(제목+설명) 높이를 산출합니다.</param>
    function  CalcHeaderHeight(ACollapsed: Boolean): Integer;
    /// <summary>푸터 스트립 높이(물리 px)를 산출합니다. Footer.Visible 이고 Height&gt;0 이면
    ///   그 값(현재 PPI 스케일), 아니면 0.</summary>
    function  CalcFooterHeight: Integer;
    function  CanAnimateCollapse: Boolean;
    /// <summary>푸터 스트립 사각형(현재 PPI, 보더 인셋 반영). 페인트·자식 배치가 공유한다.</summary>
    function  FooterRect: TRect;
    /// <summary>하단 푸터(배경/구분선/텍스트)를 D2D로 그립니다. 자식(FooterControl)이 있으면
    ///   텍스트는 생략하고 배경/구분선만 그린다.</summary>
    procedure PaintFooter(AD2D: TD2DCanvas);
    /// <summary>푸터 자식 컨트롤(FFooterControl)을 푸터 스트립 위치로 배치/표시한다.</summary>
    procedure PositionFooterControl;
    procedure SetFooter(AValue: TContentFooter);
    procedure SetFooterContent(AValue: TWinControl);
    /// <summary>본문까지 접힌 상태인가(Collapsed 그리고 CollapseMode=ccmBody).</summary>
    function  BodyCollapsed: Boolean;
    /// <summary>본문을 접었을 때의 컨트롤 전체 높이(비클라이언트 여백 포함).</summary>
    function  CollapsedTotalHeight: Integer;
    /// <summary>ccmBody 에서 높이를 접음↔펌침으로 밀어 넣는다.</summary>
    procedure ApplyBodyCollapse;
    /// <summary>제목 줄 자식(HeaderContent)의 사각형. 단추·토글 왼쪽에 제 크기로 놓인다.</summary>
    function  HeaderContentRect: TRect;
    /// <summary>제목 줄 자식 컨트롤을 HeaderContentRect 자리로 배치한다.</summary>
    procedure PositionHeaderControl;
    /// <summary>제목 띠에 칠하는 색(Title.BgColor > ::header 스타일 > 테마 토큰).</summary>
    function  TitleBarBgColor: TColor;
    /// <summary>제목 줄의 <b>글자·아이콘</b> 색(Title.Color > ::header 스타일 > 테마 토큰).</summary>
    /// <remarks>주의: <b>제목과 헤더 단추가 같은 값을 읽어야 한다</b> — 두 곳에 같은 해석을
    ///   따로 적으면 한쪽만 고쳐질 때 <c>⋯</c> 단추가 흰색으로 남아 <b>밝은 배경에서 보이지
    ///   않는다</b>.</remarks>
    function  TitleFgColor: TColor;
    /// <summary>푸터 띠에 칠하는 색(Footer.BgColor > ::footer 스타일 > 테마 토큰).</summary>
    function  FooterBarBgColor: TColor;
    procedure SetCollapseMode(AValue: TContentCollapseMode);
    procedure SetHeaderContent(AValue: TWinControl);
    /// <summary>
    ///   접기 버튼(chevron)을 그리고 클릭을 받는가.
    /// </summary>
    /// <remarks>
    ///   주의: <b>페인트·히트테스트·UIA 가 반드시 이 하나를 읽는다.</b> 같은 식을
    ///   네 군데 복사해 두면 모드가 늘어날 때 그중 하나를 빼먹게 된다 —
    ///   그러면 버튼은 보이는데 눌러도 안 접히는 식으로 조용히 엇나간다.
    /// </remarks>
    function  ShowCollapseToggle: Boolean;
    /// <summary>접기 버튼이 <b>제목 왼쪽</b>에 서 있는가(그려질 때만 참).</summary>
    /// <remarks>
    ///   주의: <b>오른쪽 자리를 계산하는 곳이 셋</b>이다(헤더 단추 · 제목 줄 자식 · 제목 폭).
    ///   왼쪽으로 옮기면 그 셋이 <b>모두</b> 토글 자리를 비우지 <u>않아야</u> 하는데, 그중
    ///   하나만 빠뜨리면 오른쪽에 <b>아무것도 없는 빈 자리</b>가 남거나 단추가 겹친다 —
    ///   그래서 판정을 이 하나로 모은다.
    /// </remarks>
    function  ToggleOnLeft: Boolean;
    /// <summary>키보드 커서(점선 테두리)를 그릴 때인가.</summary>
    /// <remarks>
    ///   주의: <b>윈도우의 규칙을 따른다 — 「키보드를 쓰기 전에는 포커스 테두리를 감춘다」.</b>
    ///   마우스로 헤더 단추를 누르면 포커스가 이 패널로 오는데, 그때 점선 테두리를 그리면
    ///   <b>고장 난 자국</b>으로 읽힌다. 탭·화살표로 들어온
    ///   뒤에는 그린다: 그때는 그것이 <b>어디를 누르게 되는지</b>를 말하는 유일한 표시다.
    ///   <para>주의: <c>TabStop</c> 으로는 가릴 수 없다 —
    ///   <see cref="UpdateTabStop"/> 이 단추 개수를 보고 <b>스스로 되돌린다</b>.</para>
    /// </remarks>
    function  ShowFocusCues: Boolean;
    /// <summary>
    ///   접기 버튼(chevron) 히트 사각형. 페인트와 클릭 판정이 이 좌표를 공유합니다.
    /// </summary>
    function  HeaderToggleRect: TRect;
    /// <summary>
    ///   헤더 영역(아이콘/제목/설명/접기버튼/구분선)을 D2D로 그립니다.
    /// </summary>
    procedure PaintHeader(AD2D: TD2DCanvas);
    /// <summary>Title/Description 서브객체 변경 콜백. 변경 종류(LastChange)가 pcRepaint 면
    ///   재도색만, 그 외(pcRelayout)면 헤더 레이아웃을 재계산한다.</summary>
    procedure HeaderChanged(Sender: TObject);
    procedure SetAnimateCollapse(AValue: Boolean);
    procedure SetCollapsed(AValue: Boolean);
    procedure SetCollapsible(AValue: Boolean);
    procedure SetContentControl(AValue: TWinControl);
    procedure SetDescription(AValue: TContentDesc);
    procedure SetToggle(AValue: TContentToggle);
    procedure SetHeaderHeight(AValue: Integer);
    procedure SetIconName(const AValue: string);
    procedure SetShowDivider(AValue: Boolean);
    procedure SetTitle(AValue: TContentTitle);
    /// <summary>
    ///   접힘↔펼침 헤더 높이 트윈 애니메이션을 시작합니다(CanAnimateCollapse=True 일 때만 호출).
    /// </summary>
    procedure StartCollapseAnim;
    /// <summary>
    ///   CalcHeaderHeight 결과를 FCalcHeaderHeight 에 반영하고 자식(FContent) 레이아웃을
    ///   다시 계산한 뒤 다시 그립니다.
    /// </summary>
    procedure UpdateHeaderLayout;
  protected
    procedure AdjustClientRect(var Rect: TRect); override;
    { 주의: 조상(TCustomContainer)에서 <b>public</b> 이라 여기서 protected 로 좁히면 H2269 가 난다.
      가시성을 좁혀도 <b>실제로 좁혀지지 않는다</b> — 조상 타입으로 참조하면 그대로 보인다.
      스트리밍이 이 메서드를 쓰므로 좁힐 이유도 없다. }
  public
    /// <summary>
    ///   본문 섹션에 놓인 자식을 <b>내 자식인 것처럼</b> 스트리밍 대상에 넘긴다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>이것이 없으면 디자이너에서 놓은 컨트롤이 저장할 때 조용히 사라진다.</b>
    ///   본문 섹션(<see cref="Content"/>)은 패널이 소유하므로 Owner 가 폼이 아니고,
    ///   그러면 <c>.dfm</c> 에 기록되지 않는다 — 기록되지 않는 부모의 자식도 함께 빠진다.
    ///   빌드도 게이트도 잡지 못하고 폼을 다시 열어야 드러난다.
    ///   <para><see cref="GetChildParent"/> 와 <b>짝</b>이다 — 쓸 때 꺼내고 읽을 때 같은 자리로
    ///   되돌려야 왜복이 성립한다. 한쪽만 고치면 자식이 헤더 위로 올라온다.</para>
    /// </remarks>
    procedure GetChildren(Proc: TGetChildProc; Root: TComponent); override;
  protected
    /// <summary>
    ///   그 자리(제목 띠 / 설명 / 본문 / 푸터 띠)에 실제로 칠한 색을 돌려준다.
    /// </summary>
    /// <remarks>
    ///   주의: 페인트와 <b>같은 함수</b>(<c>TitleBarBgColor</c>·<c>FooterBarBgColor</c>)를 읽는다 —
    ///   색 결정을 두 벌 적어 두면 테마나 스타일 우선순위를 한쪽만 고치는 날이 온다.
    /// </remarks>
    function  PaintedBgColorAt(const ARect: TRect): TColor; override;
    /// <summary>
    ///   <c>.dfm</c> 에서 읽은 자식이 담길 컨테이너 — 본문 섹션이다.
    /// </summary>
    function  GetChildParent: TComponent; override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    /// <summary>
    ///   Collapsed 상태가 바뀔 때 호출되는 가상 디스패처. OnCollapsedChange 를 발생시킵니다.
    /// </summary>
    procedure DoCollapsedChange; virtual;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>Enter/Space 로 접기 토글, ←→ 로 헤더 버튼 사이 커서 이동.</summary>
    /// <remarks>
    ///   주의: 마우스와 <b>같은 경로</b>를 탄다 — 접기는 <c>Collapsed</c> 세터, 버튼은 그 버튼의
    ///   <c>OnClick</c> 이다. 키보드 전용 분기를 새로 만들면 한쪽만 고치는 날이 온다.
    /// </remarks>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    /// <summary>화살표 키를 폼에 뺏기지 않고 직접 받는다(<c>DLGC_WANTALLKEYS</c> 는 Tab 까지 삼킨다).</summary>
    function  WantKeyDlgCode: Word; override;
    /// <summary><c>.dfm</c> 로드가 끝난 뒤 탭 스톱을 한 번에 정한다.</summary>
    /// <remarks>
    ///   주의: <b>세터에서 정하면 스트리밍 순서에 값이 좌우된다.</b> <c>TabStop</c> 은 조상
    ///   (<c>TCustomControl</c>)에, <c>Collapsible</c>·<c>Description</c>·<c>ShowCloseButton</c>
    ///   은 여기에 선언돼 있어 <c>.dfm</c> 에는 대개 <c>TabStop</c> 이 <b>먼저</b> 쓰인다 —
    ///   뒤이어 도는 세터가 <c>UpdateHeaderLayout</c> 을 거쳐 디자이너에서 지정한 값을 조용히
    ///   덮는다. 로드 중에는 계산을 미루고 여기서 한 번만 하면 프로퍼티가 어떤 순서로
    ///   들어오든 결과가 같다.
    /// </remarks>
    procedure Loaded; override;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>
    ///   호스팅 중인 콘텐츠 컨트롤(FContentControl)이 외부에서 해제되면 참조를 끊어
    ///   dangling pointer 를 방어합니다(opRemove 시 FContentControl := nil).
    /// </summary>
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
    procedure ThemeChanged; override;

    // IAccessibleControl — TCustomContainer 기본 구현(urGroup, Hint/Name) 중 Name/Value 만
    // 실제 캡션 소스(Title/Description)로 확장한다. Patterns/Expanded/ExpandSelf 는
    // 접기 상태를 스크린리더에 노출하기 위해 확장한다.
    function  UIAExpanded: Boolean; override;
    procedure UIAExpandSelf(const AExpand: Boolean); override;
    function  UIAName: string; override;
    function  UIAPatterns: TUIAPatterns; override;
    function  UIARole: TUIARole; override;
    function  UIAValue: string; override;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>타이머·애니메이터를 정리합니다. 진행 중인 접기/펼치기 애니메이션이 있어도 안전합니다.</summary>
    destructor Destroy; override;

    /// <summary>
    ///   프레임/폼 등 임의의 컨트롤을 본문 섹션(Content, alClient)에 호스팅합니다. 이전에
    ///   호스팅 중이던 컨트롤이 있으면 부모에서만 떼어내며(해제하지 않음 — 수명은 호출측 소유),
    ///   AControl 은 Parent 를 Content 섹션으로 먼저 지정한 뒤 alClient 로 채우고 최상단으로 올립니다.
    ///   같은 컨트롤을 다시 지정하면 아무 동작도 하지 않으며, nil 을 지정하면 현재 호스팅을 해제합니다.
    /// </summary>
    /// <param name="AControl">호스팅할 컨트롤. nil 이면 현재 콘텐츠를 비웁니다.</param>
    procedure SetContent(AControl: TWinControl);
    /// <summary>
    ///   헤더 오른쪽에 아이콘 버튼을 추가합니다. 닫기 버튼·접기 버튼 왼쪽에 차례로 놓입니다.
    /// </summary>
    /// <param name="AIconName">SVG 아이콘 이름(예: 'settings'). 빈 문자열이면 추가하지 않습니다.</param>
    /// <param name="AOnClick">클릭 핸들러. nil 이면 눌러도 아무 일도 하지 않습니다.</param>
    /// <param name="AHint">마우스를 올렸을 때 표시할 힌트. 빈 문자열이면 힌트를 띄우지 않습니다.</param>
    /// <returns>추가된 버튼의 인덱스(사용자 버튼 기준 0부터).</returns>
    function  AddHeaderButton(const AIconName: string; AOnClick: TNotifyEvent;
      const AHint: string = ''): Integer;
    /// <summary>사용자 버튼을 모두 제거합니다(닫기 버튼은 ShowCloseButton 이 관리).</summary>
    procedure ClearHeaderButtons;
    /// <summary>이미 만든 헤더 버튼의 <b>아이콘과 힌트</b>를 바꿉니다.</summary>
    /// <param name="AIndex"><see cref="AddHeaderButton"/> 이 돌려준 인덱스.</param>
    /// <param name="AIconName">새 아이콘 이름.</param>
    /// <param name="AHint">새 힌트. 빈 문자열이면 힌트를 지웁니다.</param>
    /// <remarks>
    ///   주의: <b>상태를 나타내는 버튼에는 이것이 필요하다</b>(접기/펼치기·잠금/해제 …).
    ///   <see cref="AddHeaderButton"/> 은 <b>인덱스만</b> 돌려주므로, 이 메서드가 없으면
    ///   버튼을 전부 지우고 다시 만드는 수밖에 없다 — 그러면 다른 버튼의 인덱스가 함께
    ///   바뀌어, 그것을 들고 있던 쪽이 <b>엉뚱한 버튼</b>을 가리키게 된다.
    ///   주의: 없는 인덱스는 <b>조용히 넘어간다</b> — 버튼 구성은 화면 사정에 따라 달라지고,
    ///   그때마다 부르는 쪽이 개수를 다시 세게 하면 그 계산이 또 어긋난다.
    /// </remarks>
    procedure SetHeaderButton(AIndex: Integer; const AIconName: string;
      const AHint: string = '');

    /// <summary>
    ///   본문 섹션. 자식 컨트롤을 추가할 수 있습니다.
    /// </summary>
    property Content: TContainerSection read FContent;

    /// <summary>
    ///   본문 섹션에 호스팅 중인 컨트롤(프레임/폼 등). 대입 시 SetContent 를 호출해 이전
    ///   컨트롤을 unparent 하고 새 컨트롤을 alClient 로 채웁니다. 호스팅 대상의 수명은
    ///   호출측이 관리하며(이 패널은 해제하지 않음), 외부에서 해제되면 자동으로 nil 이 됩니다.
    /// </summary>
    property ContentControl: TWinControl read FContentControl write SetContentControl;

    /// <summary>
    ///   푸터 스트립에 호스팅 중인 컨트롤(버튼바 등). 대입하면 Self 로 재부모화해 푸터 영역에
    ///   배치한다. Footer.Text 가 비어 있을 때만 이 자식이 보인다(텍스트가 있으면 텍스트 우선).
    ///   수명은 호출측이 관리하며, 외부 해제 시 자동 nil.
    /// </summary>
    property FooterContent: TWinControl read FFooterControl write SetFooterContent;

    /// <summary>
    ///   제목 줄 <b>오른쪽에 얹는 자식 컨트롤</b>(단추·패널 등). <c>FooterContent</c> 와 대칭.
    /// </summary>
    /// <remarks>
    ///   <c>AddHeaderButton</c> 은 <b>아이콘만</b> 다룬다 — 「새 접수」 같은 <b>글자 단추</b>를
    ///   제목 줄에 두려면 이쪽을 쓴다. 배치는 자식의 <b>자기 크기를 유지</b>한 채
    ///   헤더 버튼·접기 버튼 왼쪽에 세로 가운데로 놓는다(푸터처럼 채우지 않는다 —
    ///   제목 줄은 좋으니까).
    ///   <para>수명은 호출측이 가진다 — 패널은 Parent 만 잡고 해제하지 않는다.</para>
    /// </remarks>
    property HeaderContent: TWinControl read FHeaderControl write SetHeaderContent;

  published
    /// <summary>
    ///   접기/펼치기를 헤더 높이 트윈 애니메이션으로 전환할지 여부 (기본 True).
    ///   False 이거나, 로딩(DFM 스트리밍) 중이거나, 컨트롤 핸들이 아직 없으면 즉시 전환됩니다.
    /// </summary>
    property AnimateCollapse: Boolean read FAnimateCollapse write SetAnimateCollapse default True;
    /// <summary>
    ///   접힌 상태 (헤더의 설명이 숨겨지고 헤더 높이가 축소됨). 기본값 False.
    /// </summary>
    property Collapsed: Boolean read FCollapsed write SetCollapsed default False;
    /// <summary>
    ///   접기/펼치기 가능 여부 (헤더의 접기 버튼 클릭 시 토글). 기본값 True.
    /// </summary>
    property Collapsible: Boolean read FCollapsible write SetCollapsible default True;
    /// <summary>
    ///   헤더 설명 그룹 프로퍼티(Text/Color/BgColor/FontSize). 텍스트·스타일을 묶는다.
    ///   Text 가 있어야 헤더 접기 버튼이 표시된다.
    /// </summary>
    property Description: TContentDesc read FDescription write SetDescription;
    /// <summary>
    ///   접기/펼치기 버튼 외형(색·글리프 종류·크기).
    /// </summary>
    property Toggle: TContentToggle read FToggle write SetToggle;
    /// <summary>
    ///   <c>Collapsed</c> 가 <b>무엇을</b> 접는가. 기본 <c>ccmDescription</c>(설명만).
    /// </summary>
    /// <remarks>
    ///   주의: 기본값은 본문을 건들지 않는다. 제목 줄로 <b>아래 내용을</b> 감추려면
    ///   <c>ccmBody</c> 로 두고, 부모가 <b>높이로 배치</b>하는 자리(예: alTop 스택)에 놓는다 —
    ///   alClient 로 꽉 차 있으면 높이를 줄여도 부모가 다시 늘린다.
    /// </remarks>
    property CollapseMode: TContentCollapseMode read FCollapseMode write SetCollapseMode default ccmDescription;
    /// <summary>
    ///   하단 푸터 그룹 프로퍼티(Visible/Height/Text/Color/BgColor/Align). Visible=True + Height&gt;0
    ///   일 때 하단에 스트립을 예약한다. Text 를 지정하면 텍스트를, 비어 있으면 FooterContent
    ///   자식 컨트롤을 표시한다.
    /// </summary>
    property Footer: TContentFooter read FFooter write SetFooter;
    /// <summary>
    ///   헤더 전체 높이(96DPI 기준 논리값). 0이면 제목/설명 내용에 따라 자동 계산됩니다.
    ///   제목 바만의 높이는 Title.Height 로 지정합니다. 기본값 0(자동).
    /// </summary>
    property HeaderHeight: Integer read FHeaderHeight write SetHeaderHeight default 0;
    /// <summary>
    ///   헤더 SVG 아이콘. 기본값 빈 문자열(아이콘 없음).
    /// </summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>
    ///   헤더 오른쪽 끝에 닫기(✕) 버튼을 표시할지 여부. 기본 False.
    /// </summary>
    /// <remarks>
    ///   닫을 수 없는 패널에 ✕ 가 있으면 누를 수 있을 것처럼 보인다 — 실제로 닫는 동작을
    ///   <see cref="OnClose"/> 로 붙일 때만 켠다.
    /// </remarks>
    property ShowCloseButton: Boolean read FShowCloseButton write SetShowCloseButton default False;
    /// <summary>제목과 내용 사이에 가로 구분선을 그릴지(기본 True).</summary>
    property ShowDivider: Boolean read FShowDivider write SetShowDivider default True;
    /// <summary>
    ///   헤더 제목 그룹 프로퍼티(Text/Color/BgColor/Bold/Height). 텍스트·스타일을 묶는다.
    /// </summary>
    property Title: TContentTitle read FTitle write SetTitle;

    /// <summary>
    ///   Collapsed 상태가 바뀔 때 발생합니다.
    /// </summary>
    property OnCollapsedChange: TNotifyEvent read FOnCollapsedChange write FOnCollapsedChange;
    /// <summary>닫기(✕) 버튼을 눌렀을 때. 패널을 실제로 숨기는 것은 이 핸들러의 몫이다.</summary>
    property OnClose: TNotifyEvent read FOnClose write FOnClose;

    property Align;
    /// <summary>배경색. 테마(<c>content.bg</c>)가 정하는 색 그대로면 <c>.dfm</c> 에 쓰지 않는다.</summary>
    property Color stored IsColorStored;
    property Font;
    property Height;
    /// <summary>
    ///   조작할 단추 수에서 정해지는 값이라(<see cref="UpdateTabStop"/>) <c>.dfm</c> 에 쓰지 않는다.
    /// </summary>
    property TabStop stored False;
    property Visible;
    property Width;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.WinForms,       { Application.CancelHint — 힌트 재표시 }
  Vcl.Controls,          { PANEL_HEADER_HEIGHT — 패널 제목 헤더 공용 표준 }
  Vcl.HtmlText,      { HtmlTextParse — UIA 로 내보낼 평문 추출(렌더가 아니다) }
  System.Lang,
  Vcl.RichText,      { 조각 렌더 계약 — 설명 글을 재고 그린다 }
  Vcl.Style,
  Vcl.Svg;
{$ENDREGION}

{ 96DPI 기준 논리 상수 }
const
  CTopPad      = 12;  // 헤더 상단 패딩
  CBottomPad   = 12;  // 헤더 하단 패딩
  CGap         = 6;   // 제목-설명 사이 간격
  CPadH        = 12;  // 헤더 좌우 패딩
  CIconSize    = 20;  // 헤더 아이콘 크기
  CIconGap     = 6;   // 아이콘-제목 사이 간격
  CToggleSize  = 24;  // 접기 버튼 히트 사각형 크기(DrawExpandToggle ARect)
  CHdrBtnSize  = 20;  // 헤더 아이콘 버튼 히트 사각형 크기
  CHdrBtnIcon  = 12;  // 헤더 아이콘 버튼의 글리프 크기
  CHdrBtnGap   = 4;   // 헤더 버튼 사이 간격
  CDescFontSize = 9;  // 설명 HTML 폰트 크기(pt)

type
  /// <summary>
  ///   콘텐츠 본문 섹션. FallbackBg 오버라이드로 부모 콘텐츠 패널의 배경(content.bg)을 따라
  ///   plain TContainerSection 의 기본 폴백(Theme('bg'))과 달라 생기는 헤더/본문 경계의
  ///   색 seam 을 방지한다.
  /// </summary>
  TContentBodySection = class(TContainerSection)
  protected
    function  FallbackBg: TColor; override;
  end;

{$REGION 'TContentBodySection'}

function TContentBodySection.FallbackBg: TColor;
begin
  { 콘텐츠 패널의 배경을 따른다 — 앱이 패널에 정한 Color, 없으면 content.bg. 테마 변경 시 Paint 마다 다시
    조회되므로 ThemeChanged 재적용 없이 자동으로 반영된다. }
  if not ((Parent is TContentPanel) and TContentPanel(Parent).ChosenColor(Result)) then
  begin
    Result := Theme('content.bg');
  end;
end;

{$ENDREGION}

{$REGION 'TContentTitle'}

constructor TContentTitle.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);
  FBgColor := clNone;
  FBold := True;
  FColor := clNone;
  FHeight := 0;
  FShape := chsSquare;
  FText := '';
  FTransparent := False;
end;

procedure TContentTitle.Assign(ASource: TPersistent);
begin
  if ASource is TContentTitle then
  begin
    var LSrc := TContentTitle(ASource);
    FBgColor := LSrc.FBgColor;
    FBold := LSrc.FBold;
    FColor := LSrc.FColor;
    FHeight := LSrc.FHeight;
    FShape := LSrc.FShape;
    FText := LSrc.FText;
    FTransparent := LSrc.FTransparent;
    Change(pcRelayout);
  end
  else
  begin
    inherited Assign(ASource);
  end;
end;

procedure TContentTitle.SetShape(const AValue: TContentHeaderShape);
begin
  if FShape <> AValue then
  begin
    FShape := AValue;
    Change(pcRepaint);
  end;
end;

procedure TContentTitle.SetBgColor(const AValue: TColor);
begin
  if FBgColor <> AValue then
  begin
    FBgColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TContentTitle.SetBold(const AValue: Boolean);
begin
  if FBold <> AValue then
  begin
    FBold := AValue;
    Change(pcRelayout);
  end;
end;

procedure TContentTitle.SetColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TContentTitle.SetHeight(const AValue: Integer);
begin
  var LVal := AValue;
  if LVal < 0 then
  begin
    LVal := 0;
  end;

  if FHeight <> LVal then
  begin
    FHeight := LVal;
    Change(pcRelayout);
  end;
end;

procedure TContentTitle.SetText(const AValue: string);
begin
  if FText <> AValue then
  begin
    FText := AValue;
    Change(pcRelayout);
  end;
end;

procedure TContentTitle.SetTransparent(const AValue: Boolean);
begin
  if FTransparent <> AValue then
  begin
    FTransparent := AValue;
    Change(pcRepaint);
  end;
end;

{$ENDREGION}

{$REGION 'TContentDesc'}

constructor TContentDesc.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);
  FBgColor := clNone;
  FColor := clNone;
  FFontSize := 0;
  FHeight := 0;
  FText := '';
end;

procedure TContentDesc.Assign(ASource: TPersistent);
begin
  if ASource is TContentDesc then
  begin
    var LSrc := TContentDesc(ASource);
    FBgColor := LSrc.FBgColor;
    FColor := LSrc.FColor;
    FFontSize := LSrc.FFontSize;
    FHeight := LSrc.FHeight;
    FText := LSrc.FText;
    Change(pcRelayout);
  end
  else
  begin
    inherited Assign(ASource);
  end;
end;

procedure TContentDesc.SetBgColor(const AValue: TColor);
begin
  if FBgColor <> AValue then
  begin
    FBgColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TContentDesc.SetColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TContentDesc.SetFontSize(const AValue: Integer);
begin
  var LVal := AValue;
  if LVal < 0 then
  begin
    LVal := 0;
  end;

  if FFontSize <> LVal then
  begin
    FFontSize := LVal;
    Change(pcRelayout);
  end;
end;

procedure TContentDesc.SetHeight(const AValue: Integer);
begin
  var LVal := AValue;
  if LVal < 0 then
  begin
    LVal := 0;
  end;

  if FHeight <> LVal then
  begin
    FHeight := LVal;
    Change(pcRelayout);
  end;
end;

procedure TContentDesc.SetText(const AValue: string);
begin
  if FText <> AValue then
  begin
    FText := AValue;
    Change(pcRelayout);
  end;
end;

{$ENDREGION}

{$REGION 'TContentFooter'}

constructor TContentFooter.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);
  FAlign := taLeftJustify;
  FBgColor := clNone;
  FColor := clNone;
  FHeight := 28;
  FText := '';
  FVisible := False;
end;

procedure TContentFooter.Assign(ASource: TPersistent);
begin
  if ASource is TContentFooter then
  begin
    var LSrc := TContentFooter(ASource);
    FAlign := LSrc.FAlign;
    FBgColor := LSrc.FBgColor;
    FColor := LSrc.FColor;
    FHeight := LSrc.FHeight;
    FText := LSrc.FText;
    FVisible := LSrc.FVisible;
    Change(pcRelayout);
  end
  else
  begin
    inherited Assign(ASource);
  end;
end;

procedure TContentFooter.SetAlign(const AValue: TAlignment);
begin
  if FAlign <> AValue then
  begin
    FAlign := AValue;
    Change(pcRepaint);
  end;
end;

procedure TContentFooter.SetBgColor(const AValue: TColor);
begin
  if FBgColor <> AValue then
  begin
    FBgColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TContentFooter.SetColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TContentFooter.SetHeight(const AValue: Integer);
begin
  var LVal := AValue;
  if LVal < 0 then
  begin
    LVal := 0;
  end;

  if FHeight <> LVal then
  begin
    FHeight := LVal;
    Change(pcRelayout);
  end;
end;

procedure TContentFooter.SetText(const AValue: string);
begin
  if FText <> AValue then
  begin
    FText := AValue;
    Change(pcRepaint);
  end;
end;

procedure TContentFooter.SetVisible(const AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Change(pcRelayout);
  end;
end;

{$ENDREGION}

{$REGION 'TContentPanel'}

constructor TContentPanel.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csOpaque];

  GiveColor(Theme('content.bg'));

  FAnimateCollapse := True;
  FAnimProgress := 1;   { 초기 상태는 펼침(FCollapsed=False) }
  FCollapsed := False;
  FCollapseMode := ccmDescription;
  FCollapsible := True;
  FFocusSlot := -1;
  FHeaderHeight := 0;
  FHotHeaderButton := -1;
  FIconName := '';
  FShowCloseButton := False;
  FShowDivider := True;

  { 제목/설명/푸터 그룹 프로퍼티 — 소유자를 넘겨 OI 그룹핑, 변경 콜백으로 헤더/레이아웃 갱신. }
  FTitle := TContentTitle.Create(Self);
  FTitle.OnChanged := HeaderChanged;
  FDescription := TContentDesc.Create(Self);
  FDescription.OnChanged := HeaderChanged;
  FFooter := TContentFooter.Create(Self);
  FFooter.OnChanged := HeaderChanged;
  FToggle := TContentToggle.Create(Self);
  FToggle.OnChanged := HeaderChanged;   { Size 가 바뀌면 히트 사각도 달라져 레이아웃 재계산 }

  { 본문 섹션만 windowed 자식으로 생성한다. 헤더는 windowed 자식을 두지 않고
    TContentPanel.Paint→PaintHeader 가 직접 그린다(Vcl.Accordion.Paint 와 동일한 패턴) —
    TCustomControl.CreateParams(Vcl.Controls.pas)가 모든 SC 컨트롤에 WS_CLIPCHILDREN 을 부여하므로,
    헤더 스트립에 windowed 자식이 있으면 부모가 그 영역에 그리는 내용이 클리핑되어 보이지 않는다.
    AdjustClientRect 로 헤더 높이만큼 상단을 예약해 FContent(alClient)가 그 아래를 채우게 한다. }
  FContent := TContentBodySection.Create(Self);
  FContent.Parent := Self;
  FContent.Align := alClient;

  { 제목/설명 실측 기반 자동 헤더 높이 산출 — AdjustClientRect 예약 영역에 반영 }
  UpdateHeaderLayout;

  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 0×0 이면 폼에서 보이지 않는다. }
  Width := 320;
  Height := 200;
end;

destructor TContentPanel.Destroy;
begin
  { 진행 중인 애니메이션을 끊는다(엔진이 대상 파괴도 감시하지만 명시적으로). }
  TAnimate.Stop(Self);
  FreeAndNil(FTitle);
  FreeAndNil(FDescription);
  FreeAndNil(FToggle);
  FreeAndNil(FFooter);

  inherited;
end;

procedure TContentPanel.HeaderChanged(Sender: TObject);
begin
  { 색·표시 변경(pcRepaint)은 재도색만, 텍스트·높이·폰트 변경(pcRelayout)은 헤더 재계산. }
  if (Sender is TProperty) and (TProperty(Sender).LastChange = pcRepaint) then
  begin
    Invalidate;
  end
  else
  begin
    UpdateHeaderLayout;
  end;
end;

procedure TContentPanel.AdjustClientRect(var Rect: TRect);
begin
  inherited AdjustClientRect(Rect);   // 베이스(TBorderedControl.AdjustClientRect, Vcl.Controls:1435)의 보더 인셋

  Inc(Rect.Top, FCalcHeaderHeight);    // 헤더 스트립 예약 → 아래 영역만 자식(FContent)에 배분

  if FCalcFooterHeight > 0 then
  begin
    Dec(Rect.Bottom, FCalcFooterHeight);   // 푸터 스트립 예약 → 헤더/푸터 사이만 자식에 배분
  end;
end;

function TContentPanel.CalcHeaderHeight(ACollapsed: Boolean): Integer;
begin
  if FHeaderHeight > 0 then
  begin
    Result := MulDiv(FHeaderHeight, CurrentPPI, 96);
    Exit;
  end;

  var LTopPad := MulDiv(CTopPad, CurrentPPI, 96);
  var LBottomPad := MulDiv(CBottomPad, CurrentPPI, 96);
  var LGap := MulDiv(CGap, CurrentPPI, 96);

  { 렌더(PaintHeader)와 동일한 D2D(DirectWrite) 엔진으로 측정 — 핸들/BeginDraw 없이도
    가능한 독립 측정 캔버스.

    주의: <b>캔버스를 새로 만들지 않는다 — 하나에 70ms 다</b>.
      이 함수는 <c>UpdateHeaderLayout</c> 이 <b>한 번에 두 번</b> 부르고, 그것을 제목·
      Collapsible·Bold 같은 <b>세터마다</b> 부른다 — 매번 만들면 패널 하나를 꾸미는 데
      <b>600ms</b> 가 든다. <c>SetFont</c> 0.0ms · <c>TextHeight</c> 0.1ms 라 값은 전부
      <b>만들기</b>에 있다.
    주의: <c>PPI</c> 는 <c>MeasureBegin</c> 이 먹인다 — 재는 배율과 그리는 배율을 맞춘다
      (갈리면 상자가 글자보다 작게 잡혀 글자가 잘린다). }
  var LMeasure := MeasureBegin(CurrentPPI);
  try
    LMeasure.SetFont(Font.Name, Font.Size, FTitle.Bold);
    var LTitleLineH := LMeasure.TextHeight('Ag');

    { 제목 바 높이: Title.Height>0 이면 그 값(스케일), 아니면 패널 제목 헤더 공용 표준.

      주의: 공용 표준을 <b>하한</b>으로만 쓴다. 다른 헤더(NavView·Card·SplitPanel …)와 밑선을 맞추려면
      기본값이 같아야 하지만, 폰트를 키우면 글자가 잘리므로 실측 높이가 더 크면 그쪽을 따른다. }
    var LTitleBandH := System.Math.Max(LTopPad + LTitleLineH + LBottomPad,
      MulDiv(PANEL_HEADER_HEIGHT, CurrentPPI, 96));
    if FTitle.Height > 0 then
    begin
      LTitleBandH := MulDiv(FTitle.Height, CurrentPPI, 96);
    end;

    Result := LTitleBandH;

    { ACollapsed 면 설명 높이 0(제목만 → 헤더 축소). Description.Text='' 도 0.
      애니메이션 경계값(접힘/펼침) 계산을 위해 현재 FCollapsed 대신 인자로 받는다. }
    if (FDescription.Text <> '') and (not ACollapsed) then
    begin
      { 설명 영역 높이: Description.Height>0 이면 그 값(스케일), 아니면 내용 실측 높이. }
      var LDescH: Integer;
      if FDescription.Height > 0 then
      begin
        LDescH := MulDiv(FDescription.Height, CurrentPPI, 96);
      end
      else
      begin
        var LDescPt := FDescription.FontSize;
        if LDescPt <= 0 then
        begin
          LDescPt := CDescFontSize;
        end;

        var LDescSize := RichTextSize(FDescription.Text, 0,
          RichTextStyle(Theme('content.desc.fg'), SLang('system.font'), LDescPt,
            SLang('system.font.mono')), CurrentPPI);
        LDescH := LDescSize.cy;
      end;

      { 제목 바(LTitleBandH) 아래로 Gap + 설명영역 + 하단 패딩 — 설명이 바에 겹쳐 잘리지 않게 한다. }
      Result := Result + LGap + LDescH + LBottomPad;
    end;
  finally
    MeasureEnd;
  end;
end;

function TContentPanel.CalcFooterHeight: Integer;
begin
  { 본문을 접으면 푸터도 함께 사라진다 — 제목 줄만 남는 것이 ccmBody 의 정의다. }
  if BodyCollapsed then
  begin
    Result := 0;
    Exit;
  end;

  if FFooter.Visible and (FFooter.Height > 0) then
  begin
    Result := MulDiv(FFooter.Height, CurrentPPI, 96);
  end
  else
  begin
    Result := 0;
  end;
end;

function TContentPanel.FooterRect: TRect;
begin
  { 보더 두께만큼 인셋한 하단 스트립. AdjustClientRect 가 예약한 영역과 동일 위치. }
  var LBT := BorderThickness;
  Result := Rect(LBT, ClientHeight - LBT - FCalcFooterHeight, ClientWidth - LBT, ClientHeight - LBT);
end;

function TContentPanel.CanAnimateCollapse: Boolean;
begin
  { AnimateCollapse=False, 로딩 중(DFM 스트리밍), 핸들 미할당(아직 화면에 붙지 않은 동적 컨트롤)
    이면 애니메이션 없이 즉시 전환한다. }
  Result := FAnimateCollapse and HandleAllocated and not (csLoading in ComponentState);
end;

procedure TContentPanel.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  { FCalcHeaderHeight 는 CalcHeaderHeight 가 반환하는 물리 px 캐시 — 새 PPI 로 재측정해야
    한다(HeaderHeight 는 96DPI 논리값 보관이라 그 자체는 재계산 불필요). inherited 로 base
    DPI 스케일(테두리/폰트 등)이 먼저 반영된 뒤 UpdateHeaderLayout 으로 재측정한다. }
  inherited;

  UpdateHeaderLayout;
end;

procedure TContentPanel.DoCollapsedChange;
begin
  if Assigned(FOnCollapsedChange) then
  begin
    FOnCollapsedChange(Self);
  end;
end;

function TContentPanel.AddHeaderButton(const AIconName: string; AOnClick: TNotifyEvent;
  const AHint: string): Integer;
begin
  Result := -1;
  if AIconName = '' then
  begin
    Exit;
  end;

  var LBtn: TContentHeaderButton;
  LBtn.IconName := AIconName;
  LBtn.Hint := AHint;
  LBtn.OnClick := AOnClick;

  FHeaderButtons := FHeaderButtons + [LBtn];
  Result := High(FHeaderButtons);
  UpdateTabStop;
  Invalidate;
end;

procedure TContentPanel.SetHeaderButton(AIndex: Integer; const AIconName: string;
  const AHint: string);
begin
  if (AIndex < 0) or (AIndex > High(FHeaderButtons)) then
  begin
    Exit;
  end;

  if (FHeaderButtons[AIndex].IconName = AIconName)
    and (FHeaderButtons[AIndex].Hint = AHint) then
  begin
    Exit;
  end;

  FHeaderButtons[AIndex].IconName := AIconName;
  FHeaderButtons[AIndex].Hint := AHint;
  Invalidate;
end;

procedure TContentPanel.ClearHeaderButtons;
begin
  if Length(FHeaderButtons) = 0 then
  begin
    Exit;
  end;

  FHeaderButtons := nil;
  FHotHeaderButton := -1;
  UpdateTabStop;
  Invalidate;
end;

function TContentPanel.HeaderButtonTotal: Integer;
begin
  Result := Length(FHeaderButtons);
  if FShowCloseButton then
  begin
    Inc(Result);
  end;
end;

function TContentPanel.HeaderButtonAt(AIndex: Integer): TContentHeaderButton;
begin
  { 닫기 버튼은 목록에 담지 않고 0 번 자리를 빌려 쓴다 — 켜고 끄는 것이 프로퍼티 하나라
    목록에 넣었다 뺐다 하면 사용자 버튼 인덱스가 따라 흔들린다. }
  if FShowCloseButton then
  begin
    if AIndex = 0 then
    begin
      Result.IconName := 'close';
      Result.Hint := '';
      Result.OnClick := DoCloseClick;
      Exit;
    end;

    Dec(AIndex);
  end;

  Result := FHeaderButtons[AIndex];
end;

function TContentPanel.HeaderButtonRect(AIndex: Integer): TRect;
begin
  var LPadH := MulDiv(CPadH, CurrentPPI, 96);
  var LSize := MulDiv(CHdrBtnSize, CurrentPPI, 96);
  var LGap := MulDiv(CHdrBtnGap, CurrentPPI, 96);

  { 오른쪽 끝에서 시작해 접기 버튼 자리를 먼저 비운다 — 왼쪽에 선 토글은 비울 것이 없다. }
  var LRight := ClientWidth - LPadH;
  if ShowCollapseToggle and not ToggleOnLeft then
  begin
    Dec(LRight, MulDiv(FToggle.Size, CurrentPPI, 96) + LGap);
  end;

  Dec(LRight, AIndex * (LSize + LGap));

  var LTop := (FCalcTitleStripHeight - LSize) div 2;
  if LTop < 0 then
  begin
    LTop := 0;
  end;

  Result := Rect(LRight - LSize, LTop, LRight, LTop + LSize);
end;

function TContentPanel.HeaderButtonsLeft: Integer;
begin
  var LCount := HeaderButtonTotal;
  if LCount = 0 then
  begin
    Result := ClientWidth;
    Exit;
  end;

  Result := HeaderButtonRect(LCount - 1).Left;
end;

function TContentPanel.HeaderButtonIndexAt(AX, AY: Integer): Integer;
begin
  for var I := 0 to HeaderButtonTotal - 1 do
  begin
    if PtInRect(HeaderButtonRect(I), Point(AX, AY)) then
    begin
      Result := I;
      Exit;
    end;
  end;

  Result := -1;
end;

function TContentPanel.FocusSlotCount: Integer;
begin
  { 시각 순서(왼→오)는 「헤더 버튼 역순 → 접기 버튼」이다 — 버튼이 오른쪽 끝에서 0번부터
    왼쪽으로 붙기 때문이다(HeaderButtonRect). 화살표가 화면과 같은 방향으로 움직이게 하려면
    이 순서를 슬롯으로 삼아야 한다. }
  Result := HeaderButtonTotal;
  if ShowCollapseToggle then
  begin
    Inc(Result);
  end;
end;

function TContentPanel.FocusSlotButton(ASlot: Integer): Integer;
begin
  var LTotal := HeaderButtonTotal;
  if ASlot >= LTotal then
  begin
    Result := -1;   { 맨 오른쪽 슬롯 = 접기 버튼 }
    Exit;
  end;

  Result := LTotal - 1 - ASlot;
end;

function TContentPanel.FocusSlot: Integer;
begin
  Result := FFocusSlot;
  if Result >= 0 then
  begin
    Exit;
  end;

  { 아직 화살표를 누르지 않았으면 접기 버튼이 기본 자리다 — Enter 의 기본 동작이 접기이므로
    표시도 거기 있어야 한다. 접을 것이 없으면 기본 자리를 두지 않는다(-1). }
  if ShowCollapseToggle then
  begin
    Result := FocusSlotCount - 1;
  end;
end;

procedure TContentPanel.ActivateFocusSlot;
begin
  var LSlot := FocusSlot;
  if (LSlot < 0) or (LSlot >= FocusSlotCount) then
  begin
    Exit;
  end;

  var LBtn := FocusSlotButton(LSlot);
  if LBtn < 0 then
  begin
    Collapsed := not FCollapsed;

    Exit;
  end;

  var LInfo := HeaderButtonAt(LBtn);
  if Assigned(LInfo.OnClick) then
  begin
    LInfo.OnClick(Self);
  end;
end;

procedure TContentPanel.UpdateTabStop;
begin
  var LCount := FocusSlotCount;

  { 버튼이 줄어 커서가 범위 밖이 되면 기본 자리로 되돌린다. }
  if FFocusSlot >= LCount then
  begin
    FFocusSlot := -1;
  end;

  { 로드 중에는 미룬다 — Loaded 가 마지막에 한 번 정한다(그쪽 주석 참조). }
  if csLoading in ComponentState then
  begin
    Exit;
  end;

  { 주의: 조작할 것이 하나도 없으면(접기 불가 + 헤더 버튼 없음) 탭 스톱이 되지 않는다 —
    아무 일도 못 하는 자리에 Tab 이 한 번 서는 것은 도움이 아니라 방해다. }
  TabStop := LCount > 0;
end;

procedure TContentPanel.Loaded;
begin
  inherited;

  UpdateTabStop;
end;

function TContentPanel.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TContentPanel.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  var LCount := FocusSlotCount;
  if not Enabled or (LCount = 0) then
  begin
    Exit;
  end;

  { 주의: 키를 썼으니 이제부터 커서를 보여 준다 — 그러지 않으면 탭으로 들어와도 <b>어디에 서
    있는지</b> 알 길이 없다(ShowFocusCues 참조). }
  if not FKeyboardUsed then
  begin
    FKeyboardUsed := True;
    Invalidate;
  end;

  case AKey of
    VK_LEFT, VK_RIGHT:
      begin
        var LDelta := 1;
        if AKey = VK_LEFT then
        begin
          LDelta := -1;
        end;

        var LSlot := FocusSlot;
        if LSlot < 0 then
        begin
          LSlot := LCount - 1;   { 기본 자리가 없으면 오른쪽 끝에서 출발한다 }
        end
        else
        begin
          LSlot := (LSlot + LDelta + LCount) mod LCount;
        end;

        FFocusSlot := LSlot;
        Invalidate;
        AKey := 0;
      end;

    VK_RETURN, VK_SPACE:
      begin
        ActivateFocusSlot;
        AKey := 0;
      end;
  end;
end;

procedure TContentPanel.PaintHeaderButtons(AD2D: TD2DCanvas);
begin
  var LCount := HeaderButtonTotal;
  if LCount = 0 then
  begin
    Exit;
  end;

  var LIconSize := MulDiv(CHdrBtnIcon, CurrentPPI, 96);

  { 키보드 커서가 선 헤더 버튼(접기 버튼 자리면 -1). 포커스가 없으면 그리지 않는다. }
  var LFocusBtn := -1;
  if ShowFocusCues then
  begin
    var LSlot := FocusSlot;
    if LSlot >= 0 then
    begin
      LFocusBtn := FocusSlotButton(LSlot);
    end;
  end;

  var LFg := TitleFgColor;

  for var I := 0 to LCount - 1 do
  begin
    var LRect := HeaderButtonRect(I);

    { 주의: <b>호버 바탕은 <u>글자색을 옅게 깔아</u> 만든다</b>. <c>Theme('control.hover')</c> 는
      밝은 테마에서 제목 줄의 바탕(<c>panel.bg</c>)과 <b>같은 #F3F3F3</b> 이라 칠해도 아무
      변화가 없다.
      주의: 글자색에서 뽑으면 <b>어느 테마에서든</b> 바탕과 갈린다 — 글자가 보이는 색이면
      그 색을 옅게 깐 것도 보인다. }
    if I = FHotHeaderButton then
    begin
      AD2D.FillRoundRect(LRect, MulDiv(4, CurrentPPI, 96), LFg, 0.12);
    end;

    var LBtn := HeaderButtonAt(I);
    SvgIcons.Draw(LBtn.IconName, AD2D,
      LRect.Left + (LRect.Width - LIconSize) div 2,
      LRect.Top + (LRect.Height - LIconSize) div 2,
      LIconSize, LFg);

    { 키보드 커서 — 마우스 호버(위 둥근 배경)와 뜻이 다르다. 호버는 "가리키는 중",
      커서는 "Enter 를 누르면 이것이 실행된다". }
    if I = LFocusBtn then
    begin
      AD2D.DrawFocusRect(LRect, LFg, 0.55);
    end;
  end;
end;

procedure TContentPanel.DoCloseClick(ASender: TObject);
begin
  if Assigned(FOnClose) then
  begin
    FOnClose(Self);
    Exit;
  end;

  { 핸들러가 없으면 스스로 숨는다 — 「닫기」라고 그려 놓고 안 닫히는 것보다 낫다. }
  Visible := False;
end;

procedure TContentPanel.SetShowCloseButton(AValue: Boolean);
begin
  if FShowCloseButton = AValue then
  begin
    Exit;
  end;

  FShowCloseButton := AValue;
  FHotHeaderButton := -1;
  UpdateTabStop;
  Invalidate;
end;

procedure TContentPanel.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LHot := HeaderButtonIndexAt(AX, AY);
  if LHot = FHotHeaderButton then
  begin
    Exit;
  end;

  FHotHeaderButton := LHot;

  { 힌트는 올라간 버튼의 것으로 갈아 끼운다 — 없으면 비워 뜨지 않게 한다 }
  var LNewHint := '';
  if LHot >= 0 then
  begin
    LNewHint := HeaderButtonAt(LHot).Hint;
  end;

  { 주의: 버튼 밖으로 나가면 <b>비운다</b> — 주석은 그렇게 적혀 있었지만 코드가 그러지 않아
    직전 버튼의 힌트가 남았다. }
  if Hint <> LNewHint then
  begin
    Hint := LNewHint;
    ShowHint := LNewHint <> '';

    { 주의: 떠 있던(또는 뜨기를 기다리던) 힌트를 접는다. Hint 만 갈아 끼우면 VCL 은 같은
      컨트롤 위라 보아 새 문구로 다시 띄우지 않는다 — 옆 버튼으로 옮겨도 힌트가 안 뜨거나
      한참 뒤에 뜨던 원인이다(Vcl.Scheduler 에서 고친 것과 같은 결함). }
    Application.CancelHint;
  end;

  Invalidate;
end;

procedure TContentPanel.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHotHeaderButton >= 0 then
  begin
    FHotHeaderButton := -1;
    Invalidate;
  end;
end;

function TContentPanel.HeaderToggleRect: TRect;
begin
  var LPadH := MulDiv(CPadH, CurrentPPI, 96);
  var LToggleSize := MulDiv(FToggle.Size, CurrentPPI, 96);
  var LToggleTop := (FCalcTitleStripHeight - LToggleSize) div 2;

  if FToggle.Position = ctpLeft then
  begin
    Result := Rect(LPadH, LToggleTop, LPadH + LToggleSize, LToggleTop + LToggleSize);

    Exit;
  end;

  Result := Rect(
    ClientWidth - LPadH - LToggleSize,
    LToggleTop,
    ClientWidth - LPadH,
    LToggleTop + LToggleSize);
end;

procedure TContentPanel.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  { 주의: 마우스로 짚었다 — 포커스가 와도 점선 테두리는 그리지 않는다(ShowFocusCues 참조). }
  if FKeyboardUsed then
  begin
    FKeyboardUsed := False;
    Invalidate;
  end;

  { 접기 버튼 히트 사각형 안을 클릭했을 때만 토글 — 헤더의 다른 영역 클릭은 무시한다.
    버튼은 PaintHeader 의 LShowToggle(FCollapsible and (FDescription <> '')) 조건에서만 그려지므로
    히트 판정도 동일 게이트를 적용해, 버튼이 없는 제목 전용 패널에서 조용히 토글되는 것을 막는다. }
  if AButton <> mbLeft then
  begin
    Exit;
  end;

  { 헤더 버튼이 먼저다 — 접기 버튼과 자리가 겹치지 않지만, 순서를 정해 두어야 나중에
    간격이 바뀌어도 두 판정이 동시에 성립하는 일이 없다. }
  var LBtn := HeaderButtonIndexAt(AX, AY);
  if LBtn >= 0 then
  begin
    { 마우스로 만진 자리가 곧 키보드 커서가 된다 — 이어서 화살표를 눌렀을 때 엉뚱한 데서
      출발하지 않게(Vcl.ButtonGroup 과 같은 규칙). }
    FFocusSlot := HeaderButtonTotal - 1 - LBtn;

    var LInfo := HeaderButtonAt(LBtn);
    if Assigned(LInfo.OnClick) then
    begin
      LInfo.OnClick(Self);
    end;

    Exit;
  end;

  if not ShowCollapseToggle then
  begin
    Exit;
  end;

  { 주의: <b>화살표가 제목 앞에 서면 제목 줄 <u>전체</u>가 토글이다.</b> 그 배치는 「구역 머리」의
    모양이고(파일 트리·VS Code 의 접이식 구역), 그 관례에서 사람은 <b>이름을 누른다</b> —
    9px 짜리 화살표를 정확히 겨누게 하면 줄이 죽은 것으로 읽힌다. 오른쪽에 선 토글은
    그대로 둔다: 그 자리는 명령 단추들과 한 줄이라 제목까지 누름 판정에 넣으면
    「제목을 눌렀는데 접혔다」가 된다. }
  if ToggleOnLeft and (AY < FCalcTitleStripHeight) then
  begin
    FFocusSlot := FocusSlotCount - 1;
    Collapsed := not FCollapsed;

    Exit;
  end;

  if PtInRect(HeaderToggleRect, Point(AX, AY)) then
  begin
    FFocusSlot := FocusSlotCount - 1;
    Collapsed := not FCollapsed;
  end;
end;

procedure TContentPanel.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;

  { 호스팅 중인 콘텐츠/푸터 컨트롤이 외부에서 해제되면 dangling 참조를 끊는다(수명은 호출측 소유). }
  if Operation = opRemove then
  begin
    if AComponent = FContentControl then
    begin
      FContentControl := nil;
    end;

    if AComponent = FFooterControl then
    begin
      FFooterControl := nil;
    end;

    if AComponent = FHeaderControl then
    begin
      FHeaderControl := nil;
    end;
  end;
end;

procedure TContentPanel.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { TCustomContainer.Paint(배경/테두리) 와 헤더/푸터 렌더를 같은 BeginDraw/EndDraw 구간에
    이어 그려야 하므로 inherited 대신 동일 로직을 직접 수행한다. }

  DrawContainerFrame(D2D);
  PaintHeader(D2D);
  PaintFooter(D2D);
end;

procedure TContentPanel.PaintHeader(AD2D: TD2DCanvas);
begin
  var LPadH := MulDiv(CPadH, CurrentPPI, 96);
  var LBottomPad := MulDiv(CBottomPad, CurrentPPI, 96);
  var LGap := MulDiv(CGap, CurrentPPI, 96);
  var LIconSize := MulDiv(CIconSize, CurrentPPI, 96);
  var LIconGap := MulDiv(CIconGap, CurrentPPI, 96);

  { 색 해석 — FTitle.Color/BgColor(프로퍼티, B 축) 우선. clNone 이면 ::header 오버레이
    (스타일시트 미지정 시 기존 content.title.fg/bg 폴백 그대로 = 회귀 0).
    주의: 해석은 TitleFgColor·TitleBarBgColor 안에 있다 — 헤더 단추가 같은 값을 읽어야 한다. }
  var LTitleFg := TitleFgColor;
  var LTitleBg := TitleBarBgColor;

  { 제목 폰트로 라인 높이 산출 — 아이콘/제목 세로 배치 기준 }
  AD2D.SetFont(Font.Name, Font.Size, FTitle.Bold);
  var LTitleLineH := AD2D.TextHeight('Ag');

  { 제목 바 세로 위치 — 제목 밴드(FCalcTitleStripHeight) 내 중앙 정렬. Title.Height 미설정 시
    (밴드=TopPad+제목줄+BottomPad) 중앙정렬 결과가 기존 TopPad 배치와 동일하다. }
  var LTitleBandH := FCalcTitleStripHeight;
  var LTitleY := (LTitleBandH - LTitleLineH) div 2;
  if LTitleY < 0 then
  begin
    LTitleY := 0;
  end;

  { 테두리/모서리를 침범하지 않도록 두께만큼 인셋해 배경을 채운다. }
  var LBT := BorderThickness;

  { 제목 바 배경(clNone→테마 토큰). 접힘 시 헤더 전체가 제목 밴드라 바가 헤더를 채운다.
    Shape=chsRoundTop 이면 상단 좌우를 Border.CornerRadius 로 둥글게 — 라운드 사각으로 채운 뒤
    아래쪽 radius 구간을 같은 색 사각으로 덮어 하단 모서리만 각지게 만든다. }
  var LBarRect := Rect(LBT, LBT, ClientWidth - LBT, LTitleBandH);
  var LTitleRadius := 0;
  if FTitle.Shape = chsRoundTop then
  begin
    LTitleRadius := MulDiv(Border.CornerRadius, CurrentPPI, 96);
  end;

  { 주의: <c>Transparent</c> 면 띠를 칠하지 않는다 — 컨테이너 배경이 그대로 보인다. }
  if not FTitle.Transparent then
  begin
    if LTitleRadius > 0 then
    begin
      AD2D.FillRoundRect(LBarRect, LTitleRadius, LTitleBg);
      if LBarRect.Bottom - LTitleRadius > LBarRect.Top then
      begin
        AD2D.FillRect(Rect(LBarRect.Left, LBarRect.Bottom - LTitleRadius, LBarRect.Right, LBarRect.Bottom), LTitleBg);
      end;
    end
    else
    begin
      AD2D.FillRect(LBarRect, LTitleBg);
    end;
  end;

  { 설명 영역 배경(옵션, clNone 이면 미채움) — 제목 바 아래~헤더 하단, 설명이 펼쳐질 때만. }
  if (FDescription.BgColor <> clNone) and (FDescription.Text <> '') and (FAnimProgress > 0) then
  begin
    AD2D.FillRect(Rect(LBT, LTitleBandH, ClientWidth - LBT, FCalcHeaderHeight - LBT), FDescription.BgColor);
  end;

  { 아이콘 — 좌측, 제목 라인 세로 중앙 정렬 }
  var LContentLeft := LPadH;

  { 주의: 접기 화살표가 왼쪽에 서면 <b>아이콘보다 앞</b>이다 — 화살표·아이콘·제목 차례로 읽힌다. }
  if ToggleOnLeft then
  begin
    LContentLeft := HeaderToggleRect.Right + MulDiv(CHdrBtnGap, CurrentPPI, 96);
  end;

  if FIconName <> '' then
  begin
    var LIconY := LTitleY + (LTitleLineH - LIconSize) div 2;
    SvgIcons.Draw(FIconName, AD2D, LContentLeft, LIconY, LIconSize, LTitleFg);
    Inc(LContentLeft, LIconSize + LIconGap);
  end;

  { 접기 버튼 — Collapsible 이고 설명이 있을 때만 표시(제목 폭 계산에 반영).
    왼쪽에 선 토글은 위에서 이미 LContentLeft 를 밀었으므로 오른쪽에서 뺄 것이 없다. }
  var LShowToggle := ShowCollapseToggle;
  var LContentRight := ClientWidth - LPadH;
  if LShowToggle and not ToggleOnLeft then
  begin
    LContentRight := HeaderToggleRect.Left - LPadH;
  end;

  { 헤더 버튼이 있으면 제목은 그 왼쪽에서 끊는다 — 아니면 말줄임이 버튼 밑으로 파고든다 }
  if HeaderButtonTotal > 0 then
  begin
    LContentRight := HeaderButtonsLeft - LPadH;
  end;

  { 제목 줄 자식(HeaderContent)도 같다 — 배치와 같은 사각형을 읽어 제목을 그 왼쪽에서 끊는다. }
  if Assigned(FHeaderControl) and FHeaderControl.Visible then
  begin
    LContentRight := HeaderContentRect.Left - LPadH;
  end;

  { 제목 — 아이콘 우측~접기버튼 좌측 폭에서 1줄 말줄임 }
  if FTitle.Text <> '' then
  begin
    var LTitleRect := Rect(LContentLeft, LTitleY, LContentRight, LTitleY + LTitleLineH);
    AD2D.DrawTextRect(LTitleRect, FTitle.Text, taLeftJustify, LTitleFg, 1.0, 0, True);
  end;

  AD2D.SetFont(Font.Name, Font.Size);

  { 접기 버튼 인디케이터 — 원형 chevron 공유 헬퍼(DrawExpandToggle). 제목 바 위라 제목색으로 그린다. }
  if LShowToggle then
  begin
    { 색은 Toggle.Color 우선(clNone 이면 제목 글자색), 글리프 종류는 Toggle.Kind.
      주의: DrawExpandToggle 은 egkDefault 를 전역 기본으로 해석하므로 그대로 넘기면 된다. }
    var LToggleCol := FToggle.Color;
    if LToggleCol = clNone then
    begin
      LToggleCol := LTitleFg;
    end;

    TGlyphs.DrawExpand(AD2D, HeaderToggleRect, not FCollapsed, False,
      CurrentPPI, FToggle.Kind, LToggleCol);

    { 키보드 커서가 접기 버튼에 서 있을 때(FocusSlotButton 이 -1) 그린다. }
    if ShowFocusCues and (FocusSlot >= 0) and (FocusSlotButton(FocusSlot) < 0) then
    begin
      AD2D.DrawFocusRect(HeaderToggleRect, LToggleCol, 0.55);
    end;
  end;

  { 헤더 버튼(닫기 + 사용자) — 접기 버튼 왼쪽에 이어 붙는다 }
  PaintHeaderButtons(AD2D);

  { 설명(HTML) — FAnimProgress>0(펼침 방향으로 진행 중이거나 완전 펼침)일 때만 그린다.
    트윈 도중에는 FCalcHeaderHeight 가 이미 보간된 값이므로 자연스럽게 부분 노출된다. }
  if (FDescription.Text <> '') and (FAnimProgress > 0) then
  begin
    var LDescFg := FDescription.Color;
    if LDescFg = clNone then
    begin
      ResolveStyleColor(ResolvedPartStyle('description', ssNormal).Fg, Theme('content.desc.fg'), LDescFg);
    end;

    var LDescPt := FDescription.FontSize;
    if LDescPt <= 0 then
    begin
      LDescPt := CDescFontSize;
    end;

    { 설명 영역은 제목 바(LTitleBandH) 아래로 Gap 만큼 띄운 위치에서 시작(바에 겹쳐 잘리지 않게).
      DrawHtmlSpans 는 단일 행이면 rect 안에서 세로 중앙정렬하므로, Description.Height 로 넓게
      예약된 영역에 그대로 넘기면 가운데로 뜬다 → 실측 높이만큼의 rect(상단 descTop 고정)를 넘겨
      상단 정렬시킨다. 하단은 예약 영역(헤더-BottomPad)으로 클램프한다. }
    var LDescTop := LTitleBandH + LGap;
    var LReservedBottom := FCalcHeaderHeight - LBottomPad;

    { 접힘 트윈 후반에는 FCalcHeaderHeight 가 제목 바 높이까지 줄어들어
      LReservedBottom 이 LDescTop 보다 작아진다. 그대로 두면 rect 가 뒤집혀
      설명 텍스트가 제목 아래에 겹쳐 보인다. 남는 높이가
      없으면 아예 그리지 않는다. }
    if LReservedBottom > LDescTop then
    begin
      var LDescStyle := RichTextStyle(LDescFg, SLang('system.font'), LDescPt,
        SLang('system.font.mono'));
      var LDescSize := RichTextSize(FDescription.Text, 0, LDescStyle, CurrentPPI);
      var LDescBottom := LDescTop + LDescSize.cy;
      if LDescBottom > LReservedBottom then
      begin
        LDescBottom := LReservedBottom;
      end;

      var LDescRect := Rect(LPadH, LDescTop, ClientWidth - LPadH, LDescBottom);

      var LRich := RichTextRenderer;
      if LRich <> nil then
      begin
        LRich.Draw(AD2D, FDescription.Text, LDescRect, LDescStyle);
      end;
    end;
  end;

  { 구분선 — 헤더 하단 }
  if FShowDivider then
  begin
    var LDividerColor: TColor;
    ResolveStyleColor(ResolvedPartStyle('separator', ssNormal).BorderColor, Theme('content.divider'), LDividerColor);
    AD2D.DrawHLine(0, ClientWidth, FCalcHeaderHeight - 1, LDividerColor);
  end;
end;

procedure TContentPanel.PaintFooter(AD2D: TD2DCanvas);
begin
  if FCalcFooterHeight <= 0 then
  begin
    Exit;
  end;

  var LRect := FooterRect;

  { 배경(clNone→::footer 오버레이, 기존 bg.secondary 폴백) + 상단 구분선.
    자식 컨트롤이 있으면 그 위를 자식이 덮는다. }
  var LFooterStyle := ResolvedPartStyle('footer', ssNormal);

  var LBg := FooterBarBgColor;

  { 하단 좌우 모서리를 컨테이너 Border.CornerRadius 로 둥글게 채운다.
    사각으로만 채우면 라운드 테두리 바깥의 모서리 삼각형까지 푸터색이 덮어
    좌하·우하 모서리의 둥근 테두리가 지워져 "모서리가 비어" 보인다.
    헤더의 chsRoundTop 처리와 대칭 — 라운드 사각으로 채운 뒤 위쪽 radius 구간을
    같은 색 사각으로 덮어 상단 모서리만 각지게 만든다. }
  var LRadius := MulDiv(Border.CornerRadius, CurrentPPI, 96);
  if (LRadius > 0) and Border.Visible then
  begin
    AD2D.FillRoundRect(LRect, LRadius, LBg);
    if LRect.Top + LRadius < LRect.Bottom then
    begin
      AD2D.FillRect(Rect(LRect.Left, LRect.Top, LRect.Right, LRect.Top + LRadius), LBg);
    end;
  end
  else
  begin
    AD2D.FillRect(LRect, LBg);
  end;

  var LFooterDivider: TColor;
  ResolveStyleColor(ResolvedPartStyle('separator', ssNormal).BorderColor, Theme('content.divider'), LFooterDivider);
  AD2D.DrawHLine(0, ClientWidth, LRect.Top, LFooterDivider);

  { 텍스트 — 자식(FooterControl)이 없고 Text 가 있을 때만. 좌우 패딩 인셋, 세로 중앙, Align 수평정렬. }
  if (FFooter.Text <> '') and not Assigned(FFooterControl) then
  begin
    var LPadH := MulDiv(CPadH, CurrentPPI, 96);
    var LFg := FFooter.Color;
    if LFg = clNone then
    begin
      ResolveStyleColor(LFooterStyle.Fg, Theme('content.desc.fg'), LFg);
    end;

    AD2D.SetFont(Font.Name, Font.Size);
    var LTextRect := Rect(LRect.Left + LPadH, LRect.Top, LRect.Right - LPadH, LRect.Bottom);
    AD2D.DrawTextRect(LTextRect, FFooter.Text, FFooter.Align, LFg, 1.0, 0, True);
  end;
end;

procedure TContentPanel.GetChildren(Proc: TGetChildProc; Root: TComponent);
begin
  { 패널에 직접 붙은 자식(HeaderContent/FooterContent 등)은 베이스가 넘긴다. }
  inherited GetChildren(Proc, Root);

  if not Assigned(FContent) then
  begin
    Exit;
  end;

  for var I := 0 to FContent.ControlCount - 1 do
  begin
    if FContent.Controls[I].Owner = Root then
    begin
      Proc(FContent.Controls[I]);
    end;
  end;
end;

function TContentPanel.TitleBarBgColor: TColor;
begin
  Result := FTitle.BgColor;
  if Result = clNone then
  begin
    ResolveStyleColor(ResolvedPartStyle('header', ssNormal).Bg, Theme('content.title.bg'), Result);
  end;
end;

function TContentPanel.TitleFgColor: TColor;
begin
  Result := FTitle.Color;
  if Result <> clNone then
  begin
    Exit;
  end;

  { 주의: <b>띠를 걷었으면 <c>::header</c> 오버레이도 <c>content.title.bg</c> 도 쓰지 않는다.</b>
    둘 다 <b>띠 위에 얹는</b> 전제로 고른 색이라 밝은 테마에서도 거의 흰색이다 — 배경 위에
    그러면 제목이 <b>보이지 않는다</b>(회색 위 회색).
    주의: <c>Theme('text')</c> 로 곧장 간다: 이때 제목은 본문과 같은 바탕 위의 글자다. }
  if FTitle.Transparent then
  begin
    Result := Theme('text');

    Exit;
  end;

  ResolveStyleColor(ResolvedPartStyle('header', ssNormal).Fg, Theme('content.title.fg'), Result);
end;

function TContentPanel.FooterBarBgColor: TColor;
begin
  Result := FFooter.BgColor;
  if Result = clNone then
  begin
    ResolveStyleColor(ResolvedPartStyle('footer', ssNormal).Bg, Theme('bg.secondary'), Result);
  end;
end;

function TContentPanel.PaintedBgColorAt(const ARect: TRect): TColor;
begin
  { 세로 가운데로 판정한다 — 제목 띠에 세로 가운데 정렬로 앉는 자식이 대부분이라
    위/아래 끝으로 재면 경계에서 답이 흔들린다. }
  var LY := (ARect.Top + ARect.Bottom) div 2;

  { 푸터 띠 — 아래에서부터 예약된 높이만큼. }
  if (FCalcFooterHeight > 0) and (LY >= ClientHeight - BorderThickness - FCalcFooterHeight) then
  begin
    Result := FooterBarBgColor;
    Exit;
  end;

  { 제목 띠 — 접혀 있으면 헤더 전체가 제목 띠다(FCalcTitleStripHeight 가 그것을 안다). }
  if LY < FCalcTitleStripHeight then
  begin
    Result := TitleBarBgColor;
    Exit;
  end;

  { 설명 영역 — 제목 띠 아래, 헤더 끝까지. 지정색이 없으면 아래 본문과 같은 색이다. }
  if (LY < FCalcHeaderHeight) and (FDescription.BgColor <> clNone) then
  begin
    Result := FDescription.BgColor;
    Exit;
  end;

  Result := PaintedBgColor;
end;

function TContentPanel.GetChildParent: TComponent;
begin
  if Assigned(FContent) then
  begin
    Result := FContent;
  end
  else
  begin
    Result := inherited GetChildParent;
  end;
end;

function TContentPanel.BodyCollapsed: Boolean;
begin
  Result := FCollapsed and (FCollapseMode = ccmBody);
end;

function TContentPanel.CollapsedTotalHeight: Integer;
begin
  { 제목 줄 + 비클라이언트 여백(테두리 등) — ClientHeight 가 0 이 되는 높이를 피한다. }
  Result := CalcHeaderHeight(True) + (Height - ClientHeight);
end;

procedure TContentPanel.ApplyBodyCollapse;
begin
  if csLoading in ComponentState then
  begin
    Exit;
  end;

  if FCollapsed then
  begin
    { 펼침 높이는 접기 <b>직전</b> 값이다 — 두 번 접어도 처음 값을 잃지 않도록 한 번만 적는다. }
    if FExpandedHeight <= 0 then
    begin
      FExpandedHeight := Height;
    end;

    var LTarget := CollapsedTotalHeight;
    if CanAnimateCollapse then
    begin
      var LFrom := Height;
      TAnimate.Run(Self, 160, ekOutCubic,
        procedure(AEased: Single)
        begin
          Height := LFrom + Round(AEased * (LTarget - LFrom));
        end,
        procedure
        begin
          Height := LTarget;
        end);
    end
    else
    begin
      Height := LTarget;
    end;
  end
  else
  begin
    if FExpandedHeight <= 0 then
    begin
      Exit;
    end;

    var LTarget := FExpandedHeight;
    FExpandedHeight := 0;

    if CanAnimateCollapse then
    begin
      var LFrom := Height;
      TAnimate.Run(Self, 160, ekOutCubic,
        procedure(AEased: Single)
        begin
          Height := LFrom + Round(AEased * (LTarget - LFrom));
        end,
        procedure
        begin
          Height := LTarget;
        end);
    end
    else
    begin
      Height := LTarget;
    end;
  end;
end;

function TContentPanel.ShowCollapseToggle: Boolean;
begin
  if not FCollapsible then
  begin
    Exit(False);
  end;

  { 본문을 접는 모드는 설명이 없어도 접을 것이 있다 — 그래서 설명 유무를 묻지 않는다. }
  Result := (FCollapseMode = ccmBody) or (FDescription.Text <> '');
end;

function TContentPanel.ToggleOnLeft: Boolean;
begin
  Result := ShowCollapseToggle and (FToggle.Position = ctpLeft);
end;

function TContentPanel.ShowFocusCues: Boolean;
begin
  Result := Focused and FKeyboardUsed;
end;

function TContentPanel.HeaderContentRect: TRect;
begin
  Result := Rect(0, 0, 0, 0);
  if not Assigned(FHeaderControl) then
  begin
    Exit;
  end;

  var LPadH := MulDiv(CPadH, CurrentPPI, 96);
  var LGap := MulDiv(CHdrBtnGap, CurrentPPI, 96);

  { 오른쪽 끝에서 접기 버튼 → 헤더 버튼 순으로 자리를 비운 다음이 이 자식의 오른쪽 끝이다.
    HeaderButtonRect 가 이미 토글 자리를 비우고 계산하므로 버튼이 있으면 그것만 보면 된다. }
  var LRight := ClientWidth - LPadH;
  if ShowCollapseToggle and not ToggleOnLeft then
  begin
    LRight := HeaderToggleRect.Left - LGap;
  end;

  if HeaderButtonTotal > 0 then
  begin
    LRight := HeaderButtonsLeft - LGap;
  end;

  var LTop := (FCalcTitleStripHeight - FHeaderControl.Height) div 2;
  if LTop < 0 then
  begin
    LTop := 0;
  end;

  Result := Rect(LRight - FHeaderControl.Width, LTop, LRight, LTop + FHeaderControl.Height);
end;

procedure TContentPanel.PositionHeaderControl;
begin
  if not Assigned(FHeaderControl) then
  begin
    Exit;
  end;

  { 제목 줄은 접혀도 남는다 — 자식도 계속 보인다(푸터와 다른 점). }
  var LRect := HeaderContentRect;
  FHeaderControl.SetBounds(LRect.Left, LRect.Top, LRect.Width, LRect.Height);
  FHeaderControl.Visible := True;
end;

procedure TContentPanel.PositionFooterControl;
begin
  if not Assigned(FFooterControl) then
  begin
    Exit;
  end;

  { 푸터가 표시되고 텍스트가 비어 있을 때만 자식을 푸터 스트립에 배치한다(텍스트 우선). }
  if (FCalcFooterHeight > 0) and (FFooter.Text = '') then
  begin
    var LRect := FooterRect;
    FFooterControl.SetBounds(LRect.Left, LRect.Top, LRect.Width, LRect.Height);
    FFooterControl.Visible := True;
  end
  else
  begin
    FFooterControl.Visible := False;
  end;
end;

procedure TContentPanel.Resize;
begin
  inherited;

  { 폭이 바뀌면 설명(HTML) 줄바꿈이 달라져 헤더 높이도 달라질 수 있다 — 재측정 후 다시 그린다. }
  UpdateHeaderLayout;
end;

procedure TContentPanel.SetAnimateCollapse(AValue: Boolean);
begin
  FAnimateCollapse := AValue;
end;

procedure TContentPanel.SetCollapsed(AValue: Boolean);
begin
  if FCollapsed <> AValue then
  begin
    FCollapsed := AValue;

    { ccmBody 는 컨트롤 높이 자체를 바꾼다 — 헤더 트윈과 별개로 먼저 적용한다. }
    if FCollapseMode = ccmBody then
    begin
      ApplyBodyCollapse;
    end;

    if CanAnimateCollapse then
    begin
      StartCollapseAnim;
    end
    else
    begin
      UpdateHeaderLayout;
    end;

    DoCollapsedChange;
  end;
end;

procedure TContentPanel.SetCollapsible(AValue: Boolean);
begin
  if FCollapsible <> AValue then
  begin
    FCollapsible := AValue;
    UpdateHeaderLayout;
  end;
end;

procedure TContentPanel.SetContent(AControl: TWinControl);
begin
  { 같은 컨트롤 재설정은 무동작 — 불필요한 unparent/realign 방지. }
  if AControl = FContentControl then
  begin
    Exit;
  end;

  { 이전 콘텐츠는 부모에서만 떼어낸다(해제하지 않음 — 수명은 호출측 소유). }
  if Assigned(FContentControl) then
  begin
    FContentControl.RemoveFreeNotification(Self);
    FContentControl.Parent := nil;
    FContentControl.Visible := False;
  end;

  FContentControl := AControl;

  if Assigned(AControl) then
  begin
    { Parent 를 먼저 지정해 윈도우 핸들을 확보한 뒤 정렬/표시 속성을 적용한다. }
    AControl.Parent := FContent;
    AControl.Align := alClient;
    AControl.Visible := True;
    AControl.BringToFront;

    { 외부 해제 시 opRemove 통지를 받아 FContentControl 을 nil 로 되돌리기 위한 등록. }
    AControl.FreeNotification(Self);
  end;

  Realign;
  Invalidate;
end;

procedure TContentPanel.SetContentControl(AValue: TWinControl);
begin
  SetContent(AValue);
end;

procedure TContentPanel.SetDescription(AValue: TContentDesc);
begin
  { 서브객체는 Assign 으로 값 복사 — OnChanged(HeaderChanged) 경유로 레이아웃 갱신된다. }
  FDescription.Assign(AValue);
end;

procedure TContentPanel.SetToggle(AValue: TContentToggle);
begin
  FToggle.Assign(AValue);
end;

{$REGION 'TContentToggle'}
constructor TContentToggle.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);
  FColor := clNone;
  FKind := egkDefault;
  FPosition := ctpRight;
  FSize := 24;   { 기존 CToggleSize 와 같은 값 — 회귀 0 }
end;

procedure TContentToggle.Assign(ASource: TPersistent);
begin
  if ASource is TContentToggle then
  begin
    var LSrc := TContentToggle(ASource);
    FColor := LSrc.FColor;
    FKind := LSrc.FKind;
    FPosition := LSrc.FPosition;
    FSize := LSrc.FSize;
    Changed;
    Exit;
  end;

  inherited Assign(ASource);
end;

procedure TContentToggle.SetColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed;
  end;
end;

procedure TContentToggle.SetKind(const AValue: TExpandGlyphKind);
begin
  if FKind <> AValue then
  begin
    FKind := AValue;
    Changed;
  end;
end;

procedure TContentToggle.SetPosition(const AValue: TContentTogglePos);
begin
  if FPosition <> AValue then
  begin
    FPosition := AValue;
    Changed;
  end;
end;

procedure TContentToggle.SetSize(const AValue: Integer);
begin
  var LNew := AValue;
  if LNew < 8 then
  begin
    LNew := 8;
  end;

  if FSize <> LNew then
  begin
    FSize := LNew;
    Changed;
  end;
end;
{$ENDREGION}

procedure TContentPanel.SetFooter(AValue: TContentFooter);
begin
  { 서브객체는 Assign 으로 값 복사 — OnChanged(HeaderChanged) 경유로 레이아웃 갱신된다. }
  FFooter.Assign(AValue);
end;

procedure TContentPanel.SetFooterContent(AValue: TWinControl);
begin
  { 같은 컨트롤 재설정은 무동작. }
  if AValue = FFooterControl then
  begin
    Exit;
  end;

  { 이전 푸터 자식은 부모에서만 떼어낸다(해제하지 않음 — 수명은 호출측 소유). }
  if Assigned(FFooterControl) then
  begin
    FFooterControl.RemoveFreeNotification(Self);
    FFooterControl.Parent := nil;
    FFooterControl.Visible := False;
  end;

  FFooterControl := AValue;

  if Assigned(AValue) then
  begin
    { Parent 를 먼저 지정해 윈도우 핸들을 확보한 뒤 위치/표시를 적용한다(푸터 스트립은 alClient
      가 아니라 수동 배치이므로 Align 은 alNone 유지). }
    AValue.Parent := Self;
    AValue.FreeNotification(Self);
  end;

  PositionFooterControl;
  Invalidate;
end;

procedure TContentPanel.SetCollapseMode(AValue: TContentCollapseMode);
begin
  if FCollapseMode <> AValue then
  begin
    FCollapseMode := AValue;

    { 모드를 바꾸면 이미 접혀 있던 상태의 뜻도 바뀐다 — 그 자리에서 새 뜻으로 맞춘다. }
    if FCollapsed then
    begin
      if AValue = ccmBody then
      begin
        ApplyBodyCollapse;
      end
      else
      if FExpandedHeight > 0 then
      begin
        Height := FExpandedHeight;
        FExpandedHeight := 0;
      end;
    end;

    UpdateHeaderLayout;
  end;
end;

procedure TContentPanel.SetHeaderContent(AValue: TWinControl);
begin
  { 같은 컨트롤 재설정은 무동작. }
  if AValue = FHeaderControl then
  begin
    Exit;
  end;

  { 이전 자식은 부모에서만 떼어낸다(해제하지 않음 — 수명은 호출측 소유). }
  if Assigned(FHeaderControl) then
  begin
    FHeaderControl.RemoveFreeNotification(Self);
    FHeaderControl.Parent := nil;
    FHeaderControl.Visible := False;
  end;

  FHeaderControl := AValue;

  if Assigned(AValue) then
  begin
    { Parent 를 먼저 지정해 윈도우 핸들을 확보한 뒤 위치를 적용한다. }
    AValue.Parent := Self;
    AValue.FreeNotification(Self);
  end;

  PositionHeaderControl;
  Invalidate;
end;

procedure TContentPanel.SetHeaderHeight(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FHeaderHeight <> AValue then
  begin
    FHeaderHeight := AValue;
    UpdateHeaderLayout;
  end;
end;

procedure TContentPanel.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    UpdateHeaderLayout;
  end;
end;

procedure TContentPanel.SetShowDivider(AValue: Boolean);
begin
  if FShowDivider <> AValue then
  begin
    FShowDivider := AValue;
    UpdateHeaderLayout;
  end;
end;

procedure TContentPanel.SetTitle(AValue: TContentTitle);
begin
  { 서브객체는 Assign 으로 값 복사 — OnChanged(HeaderChanged) 경유로 레이아웃 갱신된다. }
  FTitle.Assign(AValue);
end;

function TContentPanel.IsColorStored: Boolean;
begin
  Result := PlainColor <> Theme('content.bg');
end;

procedure TContentPanel.ThemeChanged;
begin
  GiveColor(Theme('content.bg'));

  inherited;
end;

function TContentPanel.UIAExpanded: Boolean;
begin
  { 펼침 = 접히지 않은 상태 }
  Result := not FCollapsed;
end;

procedure TContentPanel.UIAExpandSelf(const AExpand: Boolean);
begin
  { 헤더 접기버튼 클릭(MouseDown)과 동일한 게이트 — 설명이 없으면 접기 버튼 자체가 그려지지 않고
    클릭도 무시되므로 UIA 경유 토글도 동일하게 무동작 처리한다. Collapsed 세터 경유(레이아웃 갱신
    + OnCollapsedChange 발생). }
  if not ShowCollapseToggle then
  begin
    Exit;
  end;

  Collapsed := not AExpand;
end;

function TContentPanel.UIAName: string;
begin
  Result := FTitle.Text;
  if Result = '' then
  begin
    Result := Hint;
  end;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TContentPanel.UIAPatterns: TUIAPatterns;
begin
  { 접기 버튼이 실제로 표시·동작할 때만(PaintHeader/MouseDown 의 LShowToggle 게이트와 동일)
    ExpandCollapse 를 광고한다 — 설명이 없으면 접어도 시각적 변화가 없어 버튼 자체가 숨는다. }
  if ShowCollapseToggle then
  begin
    Exit([upExpandCollapse]);
  end;

  Result := [];
end;

function TContentPanel.UIARole: TUIARole;
begin
  Result := urGroup;
end;

function TContentPanel.UIAValue: string;
begin
  { 설명(HTML)에서 태그를 제거한 평문을 UIA Value 로 노출한다 — HtmlTextParse 가 이미
    스팬 단위로 태그를 걷어낸 Text 를 돌려주므로 그대로 이어붙이면 된다. }
  if FDescription.Text = '' then
  begin
    Result := '';
    Exit;
  end;

  var LSpans := HtmlTextParse(FDescription.Text, clNone);
  var LBuilder := TStringBuilder.Create;
  try
    for var LSpan in LSpans do
    begin
      if LSpan.HRule then
      begin
        Continue;
      end;

      if (LBuilder.Length > 0) and LSpan.NewLine then
      begin
        LBuilder.Append(' ');
      end;

      LBuilder.Append(LSpan.Text);
    end;

    Result := LBuilder.ToString.Trim;
  finally
    LBuilder.Free;
  end;
end;

procedure TContentPanel.UpdateHeaderLayout;
begin
  { 애니메이션 여부와 무관하게 진행률을 최종 상태와 동기화 — 이후 애니메이션이 시작될 때
    시작 진행률(LStartProgress)이 항상 실제 시각 상태와 일치하도록 보장한다. }
  if FCollapsed then
    FAnimProgress := 0
  else
    FAnimProgress := 1;

  FCalcHeaderHeight := CalcHeaderHeight(FCollapsed);
  FCalcTitleStripHeight := CalcHeaderHeight(True);   // 제목 줄 높이(접힘 기준) — 토글 버튼 정렬용
  FCalcFooterHeight := CalcFooterHeight;             // 푸터 스트립 예약 높이
  UpdateTabStop;   // Collapsible·CollapseMode·Description.Text 가 바뀌면 조작 가능 여부도 바뀐다
  Realign;      // AdjustClientRect 를 다시 적용해 FContent 위치 갱신
  PositionFooterControl;   // 푸터 자식(있으면)을 새 스트립 위치로 재배치
  PositionHeaderControl;   // 제목 줄 자식(있으면)도 같은 시점에 재배치
  Invalidate;
end;

procedure TContentPanel.StartCollapseAnim;
var
  LStartProgress: Single;
  LCollapsedH: Integer;
  LExpandedH: Integer;
begin
  LStartProgress := FAnimProgress;
  LCollapsedH := CalcHeaderHeight(True);
  LExpandedH := CalcHeaderHeight(False);

  if FCollapsed then
    FAnimTarget := 0
  else
    FAnimTarget := 1;

  { 전역 엔진이 굴린다 — 컨트롤마다 타이머를 두지 않는다. }
  TAnimate.Run(Self, 160, ekOutCubic,
    procedure(AEased: Single)
    begin
      FAnimProgress := LStartProgress + AEased * (FAnimTarget - LStartProgress);
      FCalcHeaderHeight := LCollapsedH + Round(FAnimProgress * (LExpandedH - LCollapsedH));
      Realign;
      Invalidate;
    end,
    procedure
    begin
      { 최종 상태 확정 — 정확한 헤더 높이/레이아웃. }
      UpdateHeaderLayout;
    end);
end;

{$ENDREGION}

end.
