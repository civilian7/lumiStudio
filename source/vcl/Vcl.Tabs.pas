/// <summary>
///   TTabSet — 탭 선택 컨트롤. TTabSet과 유사하며 툴바/상태표시줄에 삽입 가능합니다.
/// </summary>
unit Vcl.Tabs;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Math,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Items,
  Vcl.Svg,
  Vcl.TabStyleRenderer,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

const
  { published 프로퍼티의 default 절이 참조하므로 interface 에 둔다. }
  CDefaultTabPadding = 10;
  /// <summary>탭 하나의 최대 폭(96DPI 논리값). <c>0</c> 이면 제한 없음.</summary>
  /// <remarks>
  ///   주의: <b>제한이 없으면 이름 하나가 줄 전체를 먹는다.</b> 탭 폭이 글자 폭을
  ///   그대로 따라가면 긴 이름 하나가 다른 탭을 밀어낸다.
  ///   주의: <b>160 은 한글 여덟 자 남짓</b>이다. 탭은 <b>구별</b>하는 물건이지 읽는 물건이
  ///   아니므로, 넘치는 글자는 <c>…</c> 로 줄이고 전체는 힌트가 진다.
  /// </remarks>
  CDefaultMaxTabWidth = 160;

type
  TTabSetChangeEvent = procedure(Sender: TObject; ANewIndex: Integer; var AAllow: Boolean) of object;

  /// <summary>탭 띠를 어느 쪽 가장자리에 붙일지.</summary>
  TTabSetAlign = (
    tsaLeft,
    tsaRight
  );

  /// <summary>
  ///   탭 선택 컨트롤. 툴바/상태표시줄 등에 삽입 가능한 경량 탭셋.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TTabSet = class(TBorderedControl, IAccessibleControl)
  private
    FActiveTabColor: TColor;
    FBaseLine: Boolean;
    FHotBtn: Integer; { -1=없음, 0=좌, 1=우 }
    FHotIndex: Integer;
    FInactiveTabColor: TColor;
    FItems: TItems;
    FPosition: TTabBarPosition;
    FScrollOffset: Integer;
    FShowFocusRect: Boolean;
    FShowLeftBtn: Boolean;
    FShowRightBtn: Boolean;
    FMaxTabWidth: Integer;
    FTabAlign: TTabSetAlign;
    FTabIndex: Integer;
    /// <summary>OnChange 를 쏘는 동안 바뀔 번호 — 그 밖에서는 -2(어떤 번호와도 같지 않은 값).</summary>
    FChangingTo: Integer;
    FTabStyle: TTabStyle;
    FTabIndent: Integer;
    FTabPadding: Integer;
    FTabWidths: TArray<Integer>;
    FTotalWidth: Integer;

    FOnChange: TTabSetChangeEvent;
    FOnTabClick: TNotifyEvent;

    procedure CalcTabWidths;
    /// <summary>탭이 놓일 가로 폭(디바이스 px) — 창이 아직 없으면 <c>Width</c> 로 잰다.</summary>
    /// <remarks>주의: <c>ClientWidth</c> 는 창을 만든다 — 부모 없이 지어지는 화면(생성자 안)에서 탭을 넣으면
    ///   <c>EInvalidOperation: Control has no parent window</c> 로 죽는다.
    ///   자리 계산은 그리기 전에도 불리므로 <c>BeginD2DPaint</c> 의 방어를 거치지 않는다.</remarks>
    function AvailWidth: Integer;
    function GetBtnSize: Integer;
    function GetContentLeft: Integer;
    function GetContentRight: Integer;
    function GetTotalWidth: Integer;
    function HitTest(AX, AY: Integer): Integer;
    procedure ItemsChanged(Sender: TObject; AItem: TCollectionItem);
    procedure ScrollLeft;
    procedure ScrollRight;
    procedure SetActiveTabColor(AValue: TColor);
    procedure SetBaseLine(AValue: Boolean);
    procedure SetInactiveTabColor(AValue: TColor);
    procedure SetItems(AValue: TItems);
    procedure SetMaxTabWidth(AValue: Integer);
    procedure SetPosition(AValue: TTabBarPosition);
    procedure SetTabAlign(AValue: TTabSetAlign);
    procedure SetTabIndex(AValue: Integer);
    procedure SetTabIndent(AValue: Integer);
    procedure SetTabPadding(AValue: Integer);
    procedure SetShowFocusRect(AValue: Boolean);
    procedure SetTabStyle(AValue: TTabStyle);
    procedure ClampScroll;
    procedure EnsureTabVisible(AIndex: Integer);
    /// <summary>가리킨 탭의 글자가 <b>줄어들었으면</b> 전체를 힌트로 세운다.</summary>
    /// <remarks>
    ///   주의: <c>…</c> 로 줄이는 것은 자리를 아끼는 일이지 <b>이름을 지우는</b> 일이 아니다.
    ///   줄어들지 않은 탭에는 힌트를 두지 않는다 — 보이는 글자를 되풀이하는 말풍선은
    ///   가리기만 한다.
    /// </remarks>
    procedure UpdateHotHint;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    function  IsItemsStored: Boolean;
  protected
    procedure MetricsChanged; override;
    /// <summary>디자인 중 그 점의 탭.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    /// <summary>디자인 중 탭을 누르면 그것으로 넘긴다.</summary>
    procedure DesignItemClick(AItem: TPersistent); override;
    /// <summary>좌우 화살표·Home·End 로 탭을 옮긴다.</summary>
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    /// <summary>방향키를 대화상자에 넘기지 않고 직접 받는다.</summary>
    function  WantKeyDlgCode: Word; override;
    /// <summary>포커스 표시를 다시 그리려고 가로챈다.</summary>
    procedure DoEnter; override;
    /// <summary>포커스 표시를 지우려고 가로챈다.</summary>
    procedure DoExit; override;

    // IAccessibleControl — UIA 탭 목록(Selection FragmentRoot + 탭 항목 프래그먼트).
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIASelectionKey: NativeInt; override;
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
    /// <summary>지정 탭의 클라이언트 좌표 사각형(현재 스크롤 오프셋 기준). 범위 밖이면 빈 사각형.</summary>
    function  TabClientRect(AIndex: Integer): TRect;

    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure Resize; override;
  public
    /// <summary>False — 값을 넣는 칸이 아니라 Enter 로 칸을 옮길 때 지나친다.</summary>
    function TakesEntry: Boolean; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>지금 글꼴로 잰 <b>탭 전체의 폭</b>(px, 현재 배율). 스크롤 단추와
    ///   <see cref="TabIndent"/> 는 포함하지 않는다.</summary>
    /// <returns>탭이 없으면 0.</returns>
    /// <remarks>
    ///   주의: <b>이 컨트롤을 캡션에 딱 맞게 앉히려는 자리</b>를 위한 것이다. 탭 띠를 판의 한쪽에
    ///   붙일 때 폭을 상수로 박으면 글꼴·배율·번역이 바뀌는 순간 빈 자리가 남거나 스크롤
    ///   단추가 튀어나온다 — 그 상수를 이 값으로 대신한다
    ///   (<c>Width := TabSet.TotalWidth</c>).
    ///   주의: D2D 로 글자를 재므로 <b>핸들이 만들어진 뒤</b>(Parent 지정 후) 물어야 제 값이 나온다.
    /// </remarks>
    property TotalWidth: Integer read GetTotalWidth;

  published
    /// <summary>활성 탭의 배경색. 기본 <c>clNone</c> — 탭 스타일·스타일시트가 정한 색.</summary>
    /// <remarks>
    ///   주의: <c>TPageControl.ActiveTabColor</c> 와 같은 뜻이다. 탭 띠가 본문(편집기)에 맞닿아 있으면 본문 배경색을
    ///   주어 활성 탭이 본문으로 <b>이어진</b> 것처럼 보이게 한다 — 페이지 컨트롤은 그것이 기본인데 이 컨트롤은
    ///   페이지를 갖지 않아 무엇이 본문인지 모르므로, 앱이 알려 준다. 테마가 바뀌면 앱이 다시 넣는다.
    /// </remarks>
    property ActiveTabColor: TColor read FActiveTabColor write SetActiveTabColor default clNone;
    /// <summary>비활성 탭의 배경색. 기본 <c>clNone</c> — 탭 스타일·스타일시트가 정한 색.</summary>
    /// <remarks>주의: 마우스가 올라간 동안은 hover 색이 이긴다(<c>TPageControl.InactiveTabColor</c> 와 같다).
    ///   띠 배경과 같은 색을 주면 비활성 탭은 글자만 흐리게 남고 활성 탭만 도드라진다.</remarks>
    property InactiveTabColor: TColor read FInactiveTabColor write SetInactiveTabColor default clNone;
    /// <summary>탭에 <b>인접한 가로선</b>(baseline)을 그릴지. 기본 <c>True</c>.</summary>
    /// <remarks>
    ///   콘텐츠와 맞닿는 변(<c>tbpBottom</c> 이면 위쪽, <c>tbpTop</c> 이면 아래쪽)에 가로선을
    ///   긋되 <b>활성 탭 구간은 끊어</b> 활성 탭이 콘텐츠로 이어지게 한다.
    ///   <para>주의: <b>이 선이 없으면 활성 탭이 허공에 뜬다.</b> 렌더러는 이미 활성 탭을
    ///   「콘텐츠와 맞닿는 변을 연 채」 삼면만 그리므로(<c>Vcl.TabStyleRenderer</c>), 그 열린 변이
    ///   이어질 선은 여기서 긋는다 — <c>TPageControl.TabOptions.BaseLine</c> 의 짝이다.</para>
    ///   <para><c>tsLine</c> 은 이 선이 스타일의 본질이라 이 옵션과 무관하게 항상 그린다.
    ///   배경으로 활성을 나타내는 <c>tsFlat</c>·<c>tsUnderline</c> 에는 그리지 않는다.</para>
    /// </remarks>
    property BaseLine: Boolean read FBaseLine write SetBaseLine default True;
    /// <summary>탭 항목. 디자이너 컬렉션 편집기로 편집합니다.</summary>
    property Items: TItems read FItems write SetItems stored IsItemsStored;
    /// <summary>선택된 탭 인덱스. 없으면 -1.</summary>
    property TabIndex: Integer read FTabIndex write SetTabIndex default -1;
    /// <summary>포커스가 이 컨트롤에 있을 때 선택 탭에 점선 테두리를 그릴지. 기본 <c>False</c>.</summary>
    /// <remarks>
    ///   주의: <b>끄더라도 키보드로 탭을 옮길 수 있다</b> — 이 프로퍼티는 <b>그리기만</b> 정한다.
    ///   좌우 화살표·Home·End 동작과 UIA 노출은 그대로다.
    /// </remarks>
    property ShowFocusRect: Boolean read FShowFocusRect
      write SetShowFocusRect default False;
    /// <summary>
    ///   탭 모양. <c>Vcl.PageControl</c> 과 <b>같은 스타일 집합</b>을 쓴다(리뷰 225).
    ///   기본은 <c>tsCompact</c> — 이 컨트롤은 페이지를 갖지 않는 탭 띠라 공간 절약형이
    ///   용도에 맞는다(리뷰 233).
    /// </summary>
    property TabStyle: TTabStyle read FTabStyle write SetTabStyle default tsCompact;
    /// <summary>
    ///   탭 띠가 콘텐츠의 <b>위</b>에 있는지 <b>아래</b>에 있는지. 모양의 상하 반전을 결정합니다.
    /// </summary>
    /// <remarks>
    ///   이 컨트롤은 페이지를 갖지 않으므로 스스로 위치를 옮기지는 않는다 — 앱이 상태표시줄
    ///   위처럼 아래쪽에 붙일 때 <c>tbpBottom</c> 을 지정하면 어깨 곡선·사다리꼴·액센트 바가
    ///   전부 뒤집혀 콘텐츠 쪽을 향한다.
    /// </remarks>
    property Position: TTabBarPosition read FPosition write SetPosition default tbpTop;
    /// <summary>탭 띠를 왼쪽 가장자리에 붙일지 오른쪽에 붙일지. 기본 <c>tsaLeft</c>.</summary>
    /// <remarks>
    ///   주의: <c>Position</c> 이 위/아래라면 이것은 좌/우다. 둘은 <b>독립</b>이라 «아래·오른쪽»
    ///   처럼 섞어 쓸 수 있다.
    ///   주의: <b>가운데는 두지 않았다.</b> 탭 띠가 컨테이너 한 변을 차지하는 물건이라, 가운데에
    ///   띄워 두면 어느 쪽 내용에 딸린 것인지가 흐려진다.
    ///   주의: <c>TabIndent</c> 의 뜻이 함께 뒤집힌다 — <c>tsaRight</c> 에서는 <b>오른쪽</b>
    ///   가장자리로부터의 여백이다.
    ///   주의: 탭이 자리보다 넓어지면 <b>왼쪽부터</b> 그린다(잘려 나가는 것보다 낫다) —
    ///   그때는 스크롤 단추가 뜨므로 정렬이 뜻을 잃는다.
    /// </remarks>
    property TabAlign: TTabSetAlign read FTabAlign write SetTabAlign default tsaLeft;
    /// <summary>탭 줄의 <b>바깥쪽 가장자리</b>에 비워 두는 자리(px). 기본 0.</summary>
    /// <remarks>
    ///   주의: 어느 가장자리인지는 <see cref="TabAlign"/> 이 정한다 — <c>tsaLeft</c> 면 첫 탭
    ///   <b>앞</b>, <c>tsaRight</c> 면 마지막 탭 <b>뒤</b>다.
    ///   주의: <c>TabPadding</c> 과 다르다 — 그것은 <b>글자 좌우</b> 여백이라 탭마다 붙지만,
    ///   이것은 줄 <b>끝</b>에 한 번만 들어간다. 탭이 창 모서리에 딱 붙으면 탭이
    ///   아니라 창 테두리의 일부로 읽힌다.
    ///   주의: <b>그리기·맞히기·자리 계산이 모두 <c>GetContentLeft</c> 를 지난다</b> — 여기
    ///   하나만 더하면 셋이 함께 따라온다(한 곳만 고쳐 어긋나는 일이 없다).
    /// </remarks>
    property TabIndent: Integer read FTabIndent write SetTabIndent default 0;
    /// <summary>탭 항목 좌우 패딩 (기본 10).</summary>
    property TabPadding: Integer read FTabPadding write SetTabPadding default CDefaultTabPadding;
    /// <summary>탭 하나의 최대 폭(96DPI 논리값). <c>0</c> 이면 제한 없음.</summary>
    /// <remarks>
    ///   주의: <b>넘치는 글자는 <c>…</c> 로 줄어든다</b> — 접히지 않는다. 탭은 <b>구별</b>하는
    ///   물건이지 읽는 물건이 아니라, 한 항목이 줄을 통째로 먹으면 나머지를 고를 수 없다.
    ///   주의: <c>0</c> 으로 두면 옛 동작(글자 폭 그대로)이 되지만, 그때도 접히지는 않는다 —
    ///   줄바꿈은 이 컨트롤의 그림이 아니다.
    /// </remarks>
    property MaxTabWidth: Integer read FMaxTabWidth write SetMaxTabWidth
      default CDefaultMaxTabWidth;

    /// <summary>
    ///   테두리(색·두께·모양·모서리 반경). 베이스 <c>TBorderedControl</c> 의 것을 재공개한다.
    /// </summary>
    /// <remarks>
    ///   주의: 조상이 이미 갖고 있었는데 <b>이 컨트롤이 재공개하지 않아 디자이너에서 보이지 않았다</b>
    ///   — 코드로 <c>Border.Color := ...</c> 는 되지만 오브젝트 인스펙터에는 없었다(리뷰 241).
    /// </remarks>
    property Border;
    /// <summary>테두리를 그릴 변(집합). 비우면 사방 모두.</summary>
    property BorderEdges;
    property Align;
    property Anchors;
    property Font;
    property ShowHint;
    property Visible;

    /// <summary>선택 탭이 바뀔 때 발생합니다. 새 인덱스가 인자로 넘어옵니다.</summary>
    property OnChange: TTabSetChangeEvent read FOnChange write FOnChange;
    /// <summary>탭을 눌렀을 때 발생합니다. <b>이미 선택된 탭을 다시 눌러도</b> 옵니다.</summary>
    property OnTabClick: TNotifyEvent read FOnTabClick write FOnTabClick;
  end;

implementation

uses
  Vcl.WinForms,   { Application.CancelHint — 탭 사이를 옮길 때 힌트를 새로 띄운다 }
  Vcl.Style;

const
  CNavBtnWidth = 18;

{$REGION 'TTabSet'}
function TTabSet.IsItemsStored: Boolean;
begin
  Result := Items.Count > 0;
end;

function TTabSet.TakesEntry: Boolean;
begin
  Result := False;
end;

constructor TTabSet.Create(AOwner: TComponent);
begin
  inherited;
  FItems := TItems.Create(Self, TItem);
  FItems.OnChange := ItemsChanged;
  FActiveTabColor := clNone;
  FInactiveTabColor := clNone;
  FBaseLine := True;
  FTabIndex := -1;
  FChangingTo := -2;
  FTabStyle := tsCompact;   { 공간 절약형 — 리뷰 233 }
  FHotIndex := -1;
  FHotBtn := -1;
  FTabPadding := CDefaultTabPadding;
  FMaxTabWidth := CDefaultMaxTabWidth;
  Height := 22;
  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 폭이 0 이면 폼에서 보이지 않는다. }
  Width := 300;

  { 주의: 탭은 키보드로 갈 수 있어야 한다 — 켜지 않으면 마우스로만 바꿀 수 있고,
    스크린리더 사용자에게는 이 컨트롤이 없는 것과 같다. }
  TabStop := True;
end;

destructor TTabSet.Destroy;
begin
  FItems.Free;
  inherited;
end;

procedure TTabSet.ItemsChanged(Sender: TObject; AItem: TCollectionItem);
begin
  CalcTabWidths;
  Invalidate;
end;

procedure TTabSet.CalcTabWidths;
begin
  { 생성자 inherited 단계의 폰트 설정이 CM_FONTCHANGED → CalcTabWidths 를 유발하는데,
    FItems 는 inherited 이후에 생성되므로 이 시점엔 nil. (DPI 폰트 스케일 경로도 동일 방어) }
  if FItems = nil then
  begin
    Exit;
  end;

  SetLength(FTabWidths, FItems.Count);
  FTotalWidth := 0;

  { 주의: <b>상한을 여기서 건다.</b> 그리는 쪽이 아니라 <b>재는 쪽</b>이어야 한다 — 폭이
    글자를 따라 늘어난 뒤에 글자만 줄이면 탭은 여전히 줄 전체를 먹는다.
    주의: <c>MeasureTextWidth</c> 는 <b>디바이스 픽셀</b>을 돌려주므로 상한도 올려서 견준다. }
  var LMax := 0;
  if FMaxTabWidth > 0 then
  begin
    LMax := Sc(FMaxTabWidth);
  end;

  for var I := 0 to FItems.Count - 1 do
  begin
    { 주의: TabPadding 은 96DPI 논리값이다 — 글자 폭(px)과 더하려면 올려야 한다. }
    var LW := MeasureTextWidth(FItems[I].Caption) + Sc(FTabPadding) * 2;

    if (LMax > 0) and (LW > LMax) then
    begin
      LW := LMax;
    end;

    FTabWidths[I] := LW;
    FTotalWidth := FTotalWidth + LW;
  end;

  var LAvail := AvailWidth;
  FShowLeftBtn := FScrollOffset > 0;
  FShowRightBtn := FTotalWidth - FScrollOffset > LAvail;

  { 버튼 공간 고려 후 재평가 }
  if FShowLeftBtn or FShowRightBtn then
  begin
    var LBtnSpace := 0;
    if FShowLeftBtn then
    begin
      Inc(LBtnSpace, GetBtnSize);
    end;

    if FShowRightBtn then
    begin
      Inc(LBtnSpace, GetBtnSize);
    end;

    LAvail := AvailWidth - LBtnSpace;
    FShowLeftBtn := FScrollOffset > 0;
    FShowRightBtn := FTotalWidth - FScrollOffset > LAvail;
  end;
end;

function TTabSet.AvailWidth: Integer;
begin
  if HandleAllocated then
  begin
    Result := ClientWidth;
  end
  else
  begin
    Result := Width;
  end;
end;

function TTabSet.GetBtnSize: Integer;
begin
  { 주의: 그리기·클릭 판정·스크롤 한계가 전부 이 값을 쓴다 — 여기서 한 번 올리면 함께 맞는다. }
  Result := Sc(CNavBtnWidth);
end;

function TTabSet.GetContentLeft: Integer;
begin
  if FTabAlign = tsaRight then
  begin
    { 주의: 오른쪽 정렬은 <b>총 폭</b>을 알아야 시작 자리를 잡는다 — 아직 재지 않았으면 여기서
      잰다(<c>GetTotalWidth</c> 가 같은 이유로 그렇게 한다). 안 그러면 첫 배치에서 0 으로
      잡혀 탭이 오른쪽 끝에 붙었다가 다음 그리기에 제자리로 튄다. }
    CalcTabWidths;
  end;

  if FShowLeftBtn then
    Result := GetBtnSize
  else
    Result := 0;

  { 주의: 정렬도 여백도 여기 한 곳에서 정해진다 — 그리기·맞히기·자리 계산이 모두 이 함수를
    지나므로, 셋이 어긋날 길이 없다. }
  if FTabAlign = tsaRight then
  begin
    { 오른쪽 가장자리(스크롤 단추가 있으면 그 앞)에서 탭 폭과 여백만큼 물러난 자리.
      주의: 탭이 자리보다 넓으면 음수가 되므로 왼쪽 끝으로 되돌린다 — 그래야 첫 탭이
      잘려 나가지 않고, 넘치는 쪽은 스크롤 단추가 맡는다. }
    var LRight := GetContentRight - FTabIndent - FTotalWidth;
    if LRight > Result then
    begin
      Result := LRight;
    end;
  end
  else
  begin
    Inc(Result, FTabIndent);
  end;
end;

function TTabSet.GetContentRight: Integer;
begin
  if FShowRightBtn then
    Result := AvailWidth - GetBtnSize
  else
    Result := AvailWidth;
end;

function TTabSet.GetTotalWidth: Integer;
begin
  { 폭은 그릴 때 다시 재지만, 묻는 쪽은 <b>그리기 전에</b> 자리를 잡아야 한다 —
    여기서 한 번 재 두지 않으면 첫 배치에서 0 이 나온다. }
  CalcTabWidths;
  Result := FTotalWidth;
end;

function TTabSet.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;

  var LIdx := HitTest(AX, AY);
  if (LIdx >= 0) and (LIdx < FItems.Count) then
  begin
    Result := FItems[LIdx];
  end;
end;

procedure TTabSet.DesignItemClick(AItem: TPersistent);
begin
  var LIdx := TCollectionItem(AItem).Index;
  if LIdx <> FTabIndex then
  begin
    TabIndex := LIdx;
    DesignModified(Self);
  end;
end;

function TTabSet.HitTest(AX, AY: Integer): Integer;
begin
  Result := -1;
  var LLeft := GetContentLeft;
  var LRight := GetContentRight;
  var LX := LLeft - FScrollOffset;

  for var I := 0 to FItems.Count - 1 do
  begin
    var LTabRight := LX + FTabWidths[I];
    if (AX >= Max(LX, LLeft)) and (AX < Min(LTabRight, LRight)) then
      Exit(I);
    LX := LTabRight;
  end;
end;

procedure TTabSet.ScrollLeft;
begin
  if FScrollOffset > 0 then
  begin
    Dec(FScrollOffset, 40);
    ClampScroll;
    CalcTabWidths;
    Invalidate;
  end;
end;

procedure TTabSet.ScrollRight;
begin
  Inc(FScrollOffset, 40);
  ClampScroll;
  CalcTabWidths;
  Invalidate;
end;

procedure TTabSet.ClampScroll;
begin
  var LMaxScroll := FTotalWidth - AvailWidth;
  if FShowLeftBtn then
  begin
    Inc(LMaxScroll, GetBtnSize);
  end;

  if FShowRightBtn then
  begin
    Inc(LMaxScroll, GetBtnSize);
  end;

  if LMaxScroll < 0 then
  begin
    LMaxScroll := 0;
  end;

  if FScrollOffset > LMaxScroll then
  begin
    FScrollOffset := LMaxScroll;
  end;

  if FScrollOffset < 0 then
  begin
    FScrollOffset := 0;
  end;

end;

procedure TTabSet.EnsureTabVisible(AIndex: Integer);
begin
  { 주의: 키로 옮기면 화면 밖 탭이 골라질 수 있다 — 끌어다 보여 주지 않으면
    사용자는 아무 일도 안 일어난 줄 안다. }
  var LRect := TabClientRect(AIndex);
  if LRect.IsEmpty then
  begin
    Exit;
  end;

  var LLeft := GetContentLeft;
  var LRight := GetContentRight;

  if LRect.Left < LLeft then
  begin
    Dec(FScrollOffset, LLeft - LRect.Left);
  end
  else
  if LRect.Right > LRight then
  begin
    Inc(FScrollOffset, LRect.Right - LRight);
  end
  else
  begin
    Exit;
  end;

  ClampScroll;
  CalcTabWidths;
  Invalidate;
end;

function TTabSet.WantKeyDlgCode: Word;
begin
  Result := DLGC_WANTARROWS;
end;

procedure TTabSet.DoEnter;
begin
  inherited;

  Invalidate;
end;

procedure TTabSet.DoExit;
begin
  inherited;

  Invalidate;
end;

procedure TTabSet.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;

  if FItems.Count = 0 then
  begin
    Exit;
  end;

  var LNew: Integer;
  case Key of
    VK_LEFT:
      begin
        LNew := FTabIndex - 1;
        if LNew < 0 then
        begin
          LNew := 0;
        end;
      end;

    VK_RIGHT:
      begin
        LNew := FTabIndex + 1;
        if LNew > FItems.Count - 1 then
        begin
          LNew := FItems.Count - 1;
        end;
      end;

    VK_HOME:
      begin
        LNew := 0;
      end;

    VK_END:
      begin
        LNew := FItems.Count - 1;
      end;
  else
    Exit;
  end;

  Key := 0;
  TabIndex := LNew;

  { 주의: 설정한 값이 아니라 <b>실제로 정해진</b> FTabIndex 로 맞춘다 —
    OnChange 가 거부하면 옮겨지지 않는다. }
  EnsureTabVisible(FTabIndex);
end;

procedure TTabSet.SetActiveTabColor(AValue: TColor);
begin
  if FActiveTabColor <> AValue then
  begin
    FActiveTabColor := AValue;
    Invalidate;
  end;
end;

procedure TTabSet.SetBaseLine(AValue: Boolean);
begin
  if FBaseLine <> AValue then
  begin
    FBaseLine := AValue;
    { 자리 계산은 그대로 — 가로선은 장식이라 다시 그리기만 하면 된다. }
    Invalidate;
  end;
end;

procedure TTabSet.SetInactiveTabColor(AValue: TColor);
begin
  if FInactiveTabColor <> AValue then
  begin
    FInactiveTabColor := AValue;
    Invalidate;
  end;
end;

procedure TTabSet.SetItems(AValue: TItems);
begin
  FItems.Assign(AValue);
end;

procedure TTabSet.SetPosition(AValue: TTabBarPosition);
begin
  if FPosition = AValue then
  begin
    Exit;
  end;

  FPosition := AValue;
  Invalidate;
end;

procedure TTabSet.SetMaxTabWidth(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FMaxTabWidth = AValue then
  begin
    Exit;
  end;

  FMaxTabWidth := AValue;
  CalcTabWidths;
  Invalidate;
end;

procedure TTabSet.SetTabAlign(AValue: TTabSetAlign);
begin
  if FTabAlign = AValue then
  begin
    Exit;
  end;

  FTabAlign := AValue;
  { 폭은 그대로고 <b>시작 자리</b>만 바뀐다 — CalcTabWidths 는 부를 것이 없다. }
  Invalidate;
end;

procedure TTabSet.SetTabIndent(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FTabIndent = AValue then
  begin
    Exit;
  end;

  FTabIndent := AValue;
  CalcTabWidths;
  Invalidate;
end;

procedure TTabSet.SetTabPadding(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FTabPadding = AValue then
  begin
    Exit;
  end;

  FTabPadding := AValue;
  CalcTabWidths;
  Invalidate;
end;

procedure TTabSet.SetShowFocusRect(AValue: Boolean);
begin
  if FShowFocusRect = AValue then
  begin
    Exit;
  end;

  FShowFocusRect := AValue;
  Invalidate;
end;

procedure TTabSet.SetTabStyle(AValue: TTabStyle);
begin
  if FTabStyle = AValue then
  begin
    Exit;
  end;

  FTabStyle := AValue;
  Invalidate;
end;

procedure TTabSet.SetTabIndex(AValue: Integer);
begin
  if AValue < -1 then
  begin
    AValue := -1;
  end;

  if AValue >= FItems.Count then
  begin
    AValue := FItems.Count - 1;
  end;

  { 주의: <b>바꾸는 중인 번호로 다시 세우라는 요청은 버린다</b>(아니면 EStackOverflow).
    OnChange 는 FTabIndex 를 바꾸기 <b>전</b>에 쏘므로, 그 안에서 화면을 맞추는 처리가 「탭이 아직 옛 번호다」라며 같은
    번호를 다시 세우면 OnChange 가 끝없이 되돌아온다. 곧 그 번호가 되므로 할 일이 없다. }
  if FChangingTo = AValue then
  begin
    Exit;
  end;

  if FTabIndex <> AValue then
  begin
    var LAllow := True;
    var LOuter := FChangingTo;
    FChangingTo := AValue;
    try
      if Assigned(FOnChange) then
        FOnChange(Self, AValue, LAllow);
    finally
      FChangingTo := LOuter;
    end;

    if LAllow then
    begin
      FTabIndex := AValue;

      { 주의: <b>여기서 <c>EnsureTabVisible</c> 을 부르지 않는다</b>. 목록·트리와 달리 탭 띠는 <b>코드가 세우는 시점에 폭이 아직 정해지지 않은</b>
        경우가 흔하다: 그때 끌어오면 엉뚱한 자리로 굴러가 <b>탭이 잘리고 넘김 화살표가 생긴다</b>.
        주의: 글쇠로 옮기는 <c>KeyDown</c> 은 <b>폭이 정해진 뒤</b>라 그쪽에서 부르는 것이 맞다. }
      Invalidate;
      if Assigned(FOnTabClick) then
        FOnTabClick(Self);
    end;
  end;
end;

procedure TTabSet.MetricsChanged;
begin
  inherited;
  CalcTabWidths;
  Invalidate;
end;

procedure TTabSet.CMMouseLeave(var AMsg: TMessage);
begin
  if (FHotIndex >= 0) or (FHotBtn >= 0) then
  begin
    FHotIndex := -1;
    FHotBtn := -1;
    ChangeHotPart(NO_PART);
    { 주의: 나가면 힌트도 거둔다 — 남겨 두면 다른 컨트롤 위에서 옛 탭 이름이 뜬다. }
    UpdateHotHint;
    Invalidate;
  end;
end;

procedure TTabSet.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  CalcTabWidths;

  { 핫패스 — 활성/비활성 스타일은 루프 밖에서 각 1회만 해석(탭마다 Resolve 금지). }
  var LStyleNormal := ResolvedStyle(ssNormal);
  var LStyleSelected := ResolvedStyle(ssSelected);

  { 배경 box — 미지정 시 기존 Theme('tab.bar') 폴백 = 회귀 0 }
  var LCtrlBg: TColor;
  if ResolveStyleColor(LStyleNormal.Bg, Theme('tab.bar'), LCtrlBg) then
  begin
    D2D.FillRect(ClientRect, LCtrlBg);
  end;

  { 탭 영역 }
  var LContentLeft := GetContentLeft;
  var LContentRight := GetContentRight;

  D2D.SetFont(Font.Name, Font.Size);

  { 탭 그리기 }
  var LShape := TTabStyleRenderer.DefaultParams(FTabStyle, FPosition, Sc(1.0));

  { 주의: <b>배경은 차례를 나눠 그린다 — 보통 탭 → 마우스 올린 탭 → 활성 탭</b> — 탭이 겹쳐 보이게.
    둥근 탭은 어깨 곡선이 제 칸 밖으로 나가 이웃 위에 얹힌다. 번호 순서대로 그리면 오른쪽 이웃의 배경이 활성 탭의
    오른쪽 어깨를 덮는다. 글자는 배경을 다 그린 뒤에 찍는다 — 이웃의 어깨가 글자를 덮지 않게. }
  for var LPass := 0 to 2 do
  begin
    var LX := LContentLeft - FScrollOffset;
    for var I := 0 to FItems.Count - 1 do
    begin
      var LTabLeft := LX;
      var LTabRight := LX + FTabWidths[I];
      LX := LTabRight;

      var LTabPass := 0;
      if I = FTabIndex then
      begin
        LTabPass := 2;
      end
      else
      if I = FHotIndex then
      begin
        LTabPass := 1;
      end;

      if (LTabPass <> LPass) or (LTabRight <= LContentLeft) or (LTabLeft >= LContentRight) then
      begin
        Continue;
      end;

      var LRect := Rect(Max(LTabLeft, LContentLeft), 0, Min(LTabRight, LContentRight), ClientHeight);

      { 주의: 배경 모양은 Vcl.TabStyleRenderer 가 단일 출처다 — Vcl.PageControl 과 같은 스타일 집합을
        쓴다. }
      var LOverlay := HotPartStyle('tab', I, I = FTabIndex);

      { 프로퍼티로 준 색이 시트·테마보다 우선한다(TPageControl 과 같은 규칙). 비활성 색은 hover 중이 아닐 때만. }
      if (I = FTabIndex) and (FActiveTabColor <> clNone) then
      begin
        LOverlay.Bg := FActiveTabColor;
      end
      else
      if (I <> FTabIndex) and (I <> FHotIndex) and (FInactiveTabColor <> clNone) then
      begin
        LOverlay.Bg := FInactiveTabColor;
      end;

      { 배경색은 hover 진행률만큼 흐른다(모양은 즉시 바뀐다 — 반쯤 그려진 탭은 없다). }
      TTabStyleRenderer.PaintBackground(D2D, LRect, FTabStyle,
        I = FTabIndex, I = FHotIndex, LShape, LOverlay);
    end;
  end;

  var LX := LContentLeft - FScrollOffset;
  for var I := 0 to FItems.Count - 1 do
  begin
    var LTabLeft := LX;
    var LTabRight := LX + FTabWidths[I];

    { 보이는 영역 안인지 확인 }
    if (LTabRight > LContentLeft) and (LTabLeft < LContentRight) then
    begin
      var LRect := Rect(Max(LTabLeft, LContentLeft), 0, Min(LTabRight, LContentRight), ClientHeight);

      if I = FTabIndex then
      begin
        { 활성 탭 텍스트 — ssSelected 스타일(미지정 시 테마 text 폴백) }
        var LSelFg: TColor;
        if not ResolveStyleColor(LStyleSelected.Fg, Theme('text'), LSelFg) then
        begin
          LSelFg := Theme('text');
        end;
        { 알약은 강조색 위에 글자가 놓인다. 기본 시트의 글자색(본문색)은 정한 색으로 보지 않는다. }
        if (FTabStyle = tsPill) and (LSelFg = Theme('text')) then
        begin
          var LPill: TColor;
          ResolveStyleColor(HotPartStyle('tab', I, True).Bg, Theme('accent'), LPill);
          LSelFg := TextColorOn(LPill);
        end;
        D2D.DrawTextRect(LRect, FItems[I].Caption, taCenter, LSelFg, 1.0, 0, True);

        { 활성 표시 — 플랫/도크는 바, 밑줄형은 밑줄. 배경으로 활성을 나타내는 스타일에서는
          렌더러가 아무것도 그리지 않으므로 여기서 분기하지 않는다.
          주의: 이 호출이 없으면 tsFlat/tsUnderline 에서 선택 탭이 글자색으로만 갈려 사실상
            표시되지 않는다. }
        var LAccent: TColor;
        ResolveStyleColor(LStyleSelected.BorderColor, Theme('accent'), LAccent);
        TTabStyleRenderer.PaintAccent(D2D, LRect, FTabStyle, LShape, LAccent, Sc(FTabPadding));

        { 켜 두면 키보드로 왔을 때 어느 탭에 있는지 점선으로 보여 준다. 기본은 끔
          (ShowFocusRect 참조). }
        if FShowFocusRect and Focused then
        begin
          var LFocusRect := LRect;
          LFocusRect.Inflate(-MulDiv(2, CurrentPPI, 96), -MulDiv(2, CurrentPPI, 96));
          D2D.DrawFocusRect(LFocusRect, LSelFg);
        end;
      end
      else
      begin
        { 비활성 탭 — ssNormal 텍스트색(미지정 시 기존 Theme('text') 폴백 = 회귀 0) }
        var LNormFg: TColor;
        if not ResolveStyleColor(LStyleNormal.Fg, Theme('text.secondary'), LNormFg) then
        begin
          LNormFg := Theme('text.secondary');
        end;
        D2D.DrawTextRect(LRect, FItems[I].Caption, taCenter, LNormFg, 1.0, 0, True);
      end;
    end;

    LX := LTabRight;
  end;

  { 탭 인접 가로선(baseline) — 활성 탭 구간만 끊어 활성 탭이 콘텐츠로 이어지게 한다.
    주의: <b>탭을 그린 <u>뒤</u>에 긋는다.</b> 먼저 그으면 활성 탭의 채우기가 그 선을 덮어
      끊긴 자리가 없어진다 — 「전부 긋고 활성 탭만 끊는다」가 성립하지 않는다.
    주의: 스크롤 단추는 이 뒤에 그린다 — 선이 단추 밑으로 지나가면 단추가 띠에서 떨어져 보인다. }
  if (FTabStyle = tsLine)
     or ((FTabStyle in [tsRounded, tsCompact, tsTrapezoid]) and FBaseLine) then
  begin
    var LBaseClr: TColor;
    ResolveStyleColor(LStyleNormal.BorderColor, Theme('border'), LBaseClr);

    { 콘텐츠와 맞닿는 변 — 띠가 아래에 있으면 위쪽이다. }
    var LBaseY := 0;
    if FPosition = tbpTop then
    begin
      LBaseY := ClientHeight - 1;
    end;

    var LActive := TabClientRect(FTabIndex);

    { 주의: 크롬 탭은 <b>어깨 끝까지</b> 끊는다 — 외곽선의 어깨는 본체에서 어깨 폭만큼 바깥으로 나가 거기서 이 선과
      만난다. 칸 폭만큼만 끊으면 선이 어깨 곡선 밑을 지나 탭 안으로 파고든다. }
    if (FTabStyle in [tsRounded, tsLine, tsCompact]) and not LActive.IsEmpty then
    begin
      var LFlare := LShape.Px(LShape.ShoulderWidth) - LShape.Px(LShape.Inset);
      Dec(LActive.Left, LFlare);
      Inc(LActive.Right, LFlare);
    end;

    { 스크롤로 활성 탭이 잘리면 잘린 자리에서 끊는다(탭 영역 밖까지 선을 지우지 않는다). }
    if LActive.Left < LContentLeft then
    begin
      LActive.Left := LContentLeft;
    end;

    if LActive.Right > LContentRight then
    begin
      LActive.Right := LContentRight;
    end;

    if LActive.Right > LActive.Left then
    begin
      if LActive.Left > 0 then
      begin
        D2D.DrawHLine(0, LActive.Left, LBaseY, LBaseClr);
      end;

      if LActive.Right < ClientWidth then
      begin
        D2D.DrawHLine(LActive.Right, ClientWidth, LBaseY, LBaseClr);
      end;
    end
    else
    begin
      D2D.DrawHLine(0, ClientWidth, LBaseY, LBaseClr);
    end;
  end;

  { 좌측 스크롤 버튼 }
  if FShowLeftBtn then
  begin
    var LBtnRect := Rect(0, 0, GetBtnSize, ClientHeight);
    D2D.FillRect(LBtnRect, Theme('tab.bar'));

    var LIconColor := Theme('text');
    if FHotBtn = 0 then
    begin
      var LHover: TColor;
      if IsDarkTheme then
      begin
        LHover := $4D4D4D;
      end
      else
      begin
        LHover := $D0D0D0;
      end;

      D2D.FillRect(LBtnRect, LHover, 0.7);
    end;

    SvgIcons.Draw('chevron-left', D2D,
      LBtnRect.Left + (LBtnRect.Width - 12) div 2,
      (ClientHeight - 12) div 2, 12, LIconColor);
  end;

  { 우측 스크롤 버튼 }
  if FShowRightBtn then
  begin
    var LBtnRect := Rect(ClientWidth - GetBtnSize, 0, ClientWidth, ClientHeight);
    D2D.FillRect(LBtnRect, Theme('tab.bar'));

    var LIconColor := Theme('text');
    if FHotBtn = 1 then
    begin
      var LHover: TColor;
      if IsDarkTheme then
      begin
        LHover := $4D4D4D;
      end
      else
      begin
        LHover := $D0D0D0;
      end;

      D2D.FillRect(LBtnRect, LHover, 0.7);
    end;

    SvgIcons.Draw('chevron-right', D2D,
      LBtnRect.Left + (LBtnRect.Width - 12) div 2,
      (ClientHeight - 12) div 2, 12, LIconColor);
  end;

  { 전체 테두리 + 개별 가장자리(A1 공통 규격). Border.Visible 기본 False 이고
    BorderEdges 기본 [] 라 설정하지 않으면 렌더 결과가 종전과 같다(회귀 0). }
  DrawBorder;
  DrawBorderEdges;
end;

procedure TTabSet.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if AButton <> mbLeft then
    Exit;

  { 스크롤 버튼 클릭 }
  if FShowLeftBtn and (AX < GetBtnSize) then
  begin
    ScrollLeft;
    Exit;
  end;

  if FShowRightBtn and (AX >= ClientWidth - GetBtnSize) then
  begin
    ScrollRight;
    Exit;
  end;

  { 탭 클릭 }
  var LIdx := HitTest(AX, AY);
  if (LIdx >= 0) and FItems[LIdx].Enabled then
    TabIndex := LIdx;
end;

procedure TTabSet.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LNewHot := HitTest(AX, AY);
  var LNewBtn := -1;

  if FShowLeftBtn and (AX < GetBtnSize) then
    LNewBtn := 0
  else
  if FShowRightBtn and (AX >= ClientWidth - GetBtnSize) then
    LNewBtn := 1;

  if (LNewHot <> FHotIndex) or (LNewBtn <> FHotBtn) then
  begin
    FHotIndex := LNewHot;
    FHotBtn := LNewBtn;
    ChangeHotPart(LNewHot);   { 탭 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    UpdateHotHint;
    Invalidate;
  end;
end;

procedure TTabSet.UpdateHotHint;
begin
  { 주의: <b>줄인 글자는 어딘가에서 온전히 읽혀야 한다.</b> <c>…</c> 로 줄이는 것은 자리를
    아끼는 일이지 <b>이름을 지우는</b> 일이 아니다 — 「원가족(외가 3대)」과 「원가족(친가
    3대)」이 둘 다 「원가족(외…」로 보이면 탭이 구별을 못 한다.
    주의: <b>줄어들지 않은 탭에는 힌트를 두지 않는다</b> — 보이는 글자를 그대로 되풀이하는
    말풍선은 가리기만 한다. }
  var LHint := '';

  if (FHotIndex >= 0) and (FHotIndex < FItems.Count)
    and (FHotIndex <= High(FTabWidths)) then
  begin
    var LCaption := FItems[FHotIndex].Caption;
    if MeasureTextWidth(LCaption) + Sc(FTabPadding) * 2 > FTabWidths[FHotIndex] then
    begin
      LHint := LCaption;
    end;
  end;

  if Hint <> LHint then
  begin
    Hint := LHint;
    { 주의: 힌트를 <b>지금</b> 새로 띄우게 한다. 탭 사이를 옮겨 다닐 때 창이 이미 떠 있으면
      VCL 은 글만 바뀐 것을 알아채지 못하고 옛 글을 계속 보인다. }
    Application.CancelHint;
  end;

  { 주의: <c>ShowHint</c> 는 건드리지 않는다 — 여기서 끄면 <c>ParentShowHint</c> 연결이
    끊겨 그 뒤로 부모 설정을 따라가지 않는다. 힌트가 비면 VCL 이 알아서 안 띄운다. }
end;

function TTabSet.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  Result := True;
  if AWheelDelta > 0 then
    ScrollLeft
  else
    ScrollRight;
end;

procedure TTabSet.Resize;
begin
  inherited;
  ClampScroll;
  CalcTabWidths;

  // 주의: 통째로 다시 그린다 — Windows 는 넓어질 때 새로 드러난 띠만 무효화한다. 오른쪽 정렬 탭은 폭이 바뀌면 자리가
  //   통째로 옮겨 가므로, 옛 자리에 그려 둔 것(옆 판의 경계선 등)이 잔상으로 남는다.
  Invalidate;
end;

function TTabSet.TabClientRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= FItems.Count) or (AIndex > High(FTabWidths)) then
  begin
    Exit;
  end;

  var LX := GetContentLeft - FScrollOffset;
  for var I := 0 to AIndex - 1 do
  begin
    LX := LX + FTabWidths[I];
  end;

  Result := Rect(LX, 0, LX + FTabWidths[AIndex], ClientHeight);
end;

function TTabSet.UIARole: TUIARole;
begin
  Result := urTab;
end;

function TTabSet.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TTabSet.UIAValue: string;
begin
  // 탭셋 자체는 단일 Value 를 갖지 않는다(선택된 탭 캡션은 항목 프래그먼트의 Name).
  Result := '';
end;

function TTabSet.UIASelectionKey: NativeInt;
begin
  Result := FTabIndex;
end;

function TTabSet.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection];
end;

function TTabSet.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TTabSet.UIAInvoke;
begin
  // 탭셋 루트는 Invoke 대상 아님(no-op).
end;

function TTabSet.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TTabSet.UIAToggle;
begin
  // no-op.
end;

function TTabSet.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TTabSet.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TTabSet.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  Result := nil;
  if FItems.Count = 0 then
  begin
    Exit;
  end;

  // CalcTabWidths 는 Paint/Resize/ItemsChanged 경로에서 이미 호출되지만, UIA 조회 시점에
  // 폭 배열이 비어있을 가능성(초기 표시 전)을 방어하기 위해 재계산한다.
  CalcTabWidths;

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FItems.Count - 1 do
    begin
      var LClientRect := TabClientRect(I);
      var LTopLeft := ClientToScreen(LClientRect.TopLeft);
      var LBotRight := ClientToScreen(LClientRect.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urTabItem;
      LElement.Name := FItems[I].Caption;
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := (I = FTabIndex);
      LElement.Enabled := FItems[I].Enabled;
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TTabSet.UIAElementInvoke(const AId: Integer);
begin
  // 탭 활성화: 선택과 동일(탭은 클릭 즉시 전환).
  if (AId < 0) or (AId >= FItems.Count) or not FItems[AId].Enabled then
  begin
    Exit;
  end;

  TabIndex := AId;
end;

procedure TTabSet.UIAElementSelect(const AId: Integer);
begin
  if (AId < 0) or (AId >= FItems.Count) or not FItems[AId].Enabled then
  begin
    Exit;
  end;

  TabIndex := AId;
end;

procedure TTabSet.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 탭 항목은 확장/축소 개념 없음(no-op).
end;

function TTabSet.UIASelected: Boolean;
begin
  // 탭셋 루트는 선택 항목형 컨트롤 아님(Selection 컨테이너).
  Result := False;
end;

procedure TTabSet.UIASelectSelf;
begin
  // no-op.
end;

procedure TTabSet.UIAElementToggle(const AId: Integer);
begin
  // 탭 항목은 체크 토글 개념 없음(no-op).
end;

function TTabSet.UIARange: TUIARange;
begin
  // 탭셋은 RangeValue 패턴 미지원(Selection 패턴 사용) — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TTabSet.UIARangeSetValue(const AValue: Double);
begin
  // no-op.
end;

function TTabSet.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TTabSet.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
