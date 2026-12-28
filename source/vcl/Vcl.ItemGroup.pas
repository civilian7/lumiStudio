/// <summary>
///   항목 그룹의 <b>공통 베이스</b>. 캡션 띠·항목 배치·히트테스트·호버·키보드 탐색·UIA
///   노출을 담당하고, "항목 하나를 어떻게 그리고 어떻게 켜는가"만 파생에게 맡깁니다.
///   TRadioGroup(단일 선택)과 TCheckGroup(다중 선택)이 이 베이스를 공유합니다.
///   주의: 두 컨트롤이 다른 것은 글리프·상태·활성화 규칙 셋뿐이고 나머지는 전부 같다 —
///   따로 두면 한쪽만 고쳐지는 날이 온다(캡션 띠 높이 계산이 특히 그렇다: Paint·IndexAt·
///   UIAElements 셋이 <b>같은 값</b>을 봐야 클릭 위치와 읽어 주는 위치가 어긋나지 않는다).
/// </summary>
unit Vcl.ItemGroup;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Container,
  Vcl.Items,
  Vcl.UIAProvider,
  Vcl.Direct2D,
  Vcl.Glyphs,
  Vcl.GroupTitleRenderer;
{$ENDREGION}

type
  /// <summary>
  ///   테마 지원 라디오 버튼 그룹. VCL TRadioGroup 대응.
  ///   TRadioButton 자식 없이 D2D로 직접 렌더링합니다.
  ///   테두리(ShowBorder/BorderColor/CornerRadius)는 base 에서 관리합니다.
  /// </summary>
  TCustomItemGroup = class(TCustomContainer, IAccessibleControl, IErrorState, IValidatable)
  private
    FCaptionAlignment: TAlignment;
    FItems: TItems;
    FColumns: Integer;
    { 검증 — Required 면 아무것도 고르지 않은 상태가 실패다. }
    FErrorText: string;
    FSavedHint: TSavedHint;
    FRequired: Boolean;
    FOnValidate: TValidateInputEvent;
  private
    { IErrorState · IValidatable 구현 — 인터페이스로만 불리므로 private 이면 된다. }
    procedure SetErrorText(const AValue: string);
    function  GetErrorText: string;
    function  ValidateInput(out AError: string): Boolean;
  private
    FContentMarginLeft: Integer;
    FContentMarginTop: Integer;
    FHeaderColor: TColor;
    FHeaderFont: TFont;
    FHeaderHeight: Integer;
    FHoverIndex: Integer;
    FTitleStyle: TGroupTitleStyle;

    FOnClick: TNotifyEvent;

    function  CaptionBandHeight: Integer;
    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    function  IndexAt(AX, AY: Integer): Integer;
    procedure ItemsChanged(ASender: TObject; AItem: TCollectionItem);
    procedure HeaderFontChanged(ASender: TObject);
    procedure SetCaptionAlignment(AValue: TAlignment);
    procedure SetContentMarginLeft(AValue: Integer);
    procedure SetContentMarginTop(AValue: Integer);
    procedure SetHeaderColor(AValue: TColor);
    procedure SetHeaderFont(AValue: TFont);
    function  IsHeaderFontStored: Boolean;
    function  IsItemsStored: Boolean;
    procedure SetHeaderHeight(AValue: Integer);
    procedure SetColumns(AValue: Integer);
    function  GetItemIndex: Integer;
    procedure SetItemIndex(AValue: Integer);
    function  GetItemEnabled(AIndex: Integer): Boolean;
    procedure SetItemEnabled(AIndex: Integer; AValue: Boolean);
    procedure SetItems(AValue: TItems);
    procedure SetTitleStyle(AValue: TGroupTitleStyle);
    /// <summary>현재 상태를 공통 렌더러 파라미터로 옮긴다.</summary>
    function  TitleParams: TGroupTitleParams;
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
  protected
    { ActivateItem 직전의 포커스 항목 — 파생이 「바뀌었는가」를 가린다(라디오의 같은 항목 재클릭). }
    FPrevIndex: Integer;
    { IAccessibleControl — 라디오 그룹은 <b>자식 컨트롤 없이</b> 항목을 직접 그리므로, 각 항목을
      UIA 요소(urRadioButton + SelectionItem)로 노출해야 스크린 리더가 선택지를 읽을 수 있다.
      주의: 이것이 없으면 TCustomContainer 의 기본 urGroup 으로만 보이고
        <b>항목이 하나도 노출되지 않는다</b>. }
    function  UIARole: TUIARole; override;
    function  UIAName: string; override;
    function  UIAValue: string; override;
    function  UIASelectionKey: NativeInt; override;
    function  UIAPatterns: TUIAPatterns; override;
    function  UIAElements: TUIAElements; override;
    procedure UIAElementInvoke(const AId: Integer); override;
    procedure UIAElementSelect(const AId: Integer); override;

    function  PaintsChosenColor: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    function  WantKeyDlgCode: Word; override;

    { ── 파생이 채우는 세 가지 — 이것 말고는 라디오와 체크가 같다 ── }

    /// <summary>항목 글리프의 반지름(device px). 글리프 자리와 라벨 시작 위치를 정한다.</summary>
    function  ItemGlyphRadius: Integer; virtual;
    /// <summary>항목 하나의 글리프를 그린다(라디오 원 / 체크 상자).</summary>
    /// <param name="AGlyphRect">글리프가 놓일 정사각 영역.</param>
    /// <param name="AIndex">항목 인덱스.</param>
    procedure DrawItemGlyph(const AGlyphRect: TRect; AIndex: Integer); virtual; abstract;
    /// <summary>항목이 <b>켜진</b> 상태인가(라디오=선택됨 / 체크=체크됨).</summary>
    function  IsItemOn(AIndex: Integer): Boolean; virtual; abstract;
    /// <summary>항목을 눌렀을 때 할 일(라디오=선택 / 체크=토글). 통지도 여기서 한다.</summary>
    procedure ActivateItem(AIndex: Integer); virtual; abstract;
    /// <summary>키보드로 <b>포커스 항목</b>이 옮겨졌을 때. 라디오는 이때 곧 선택이다.</summary>
    /// <remarks>기본 구현은 아무것도 하지 않는다(체크 그룹은 이동만 하고 토글은 Space 로).</remarks>
    procedure FocusItemChanged; virtual;
    /// <summary>UIA 에서 항목 하나가 갖는 역할(라디오 버튼 / 체크박스).</summary>
    function  ItemUIARole: TUIARole; virtual; abstract;
    /// <summary>UIA 에서 항목 하나가 광고할 패턴.</summary>
    function  ItemUIAPatterns: TUIAPatterns; virtual; abstract;

    /// <summary><c>OnClick</c> 을 발생시킨다(파생의 활성화 처리에서 부른다).</summary>
    procedure DoItemClick; virtual;
    /// <summary>항목 목록이 바뀐 뒤 호출된다.</summary>
    /// <remarks>
    ///   주의: 항목과 <b>나란히 가는 상태</b>를 가진 파생(체크 그룹의 켜짐 배열)이 길이를 맞출
    ///   자리다. 이 훅이 없으면 항목을 지운 뒤 옛 상태가 그대로 남아, 다음에 추가한 항목이
    ///   <b>이미 켜진 채로</b> 나타난다.
    /// </remarks>
    procedure ItemsCountChanged; virtual;

    /// <summary>포커스(현재) 항목 인덱스. 라디오에서는 곧 선택 항목이다.</summary>
    property FocusIndex: Integer read GetItemIndex write SetItemIndex;
    /// <summary>마우스가 올라와 있는 항목 인덱스(-1=없음). 글리프의 호버 표현에 쓴다.</summary>
    property HoverIndex: Integer read FHoverIndex;
    /// <summary>항목 목록(파생이 내부에서 쓰는 통로).</summary>
    property ItemList: TItems read FItems;
    /// <summary>컬렉션에 담을 항목 클래스. 파생이 자기 항목형을 쓰려면 재정의한다.</summary>
    /// <remarks>주의: 생성자에서 불린다 — 파생 필드에 기대지 말 것(아직 초기화 전이다).</remarks>
    function  GetItemClass: TCollectionItemClass; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>항목이 모두 들어가는 높이 — 제목 띠, 줄들, 그리고 <b>위와 같은 아래 여백</b>.</summary>
    /// <remarks>주의: 항목은 제목 띠 바로 아래부터 고정 줄 높이로 그린다 — 높이를 바깥에서 따로
    ///   어림하면(예: 항목 수 × 26) 아래만 남아 위아래 여백이 달라진다. 배치하는 쪽은 이 값을 쓴다.</remarks>
    function PreferredHeight: Integer;


    /// <summary><c>AddControl&lt;T&gt;</c> 가 넘긴 글자를 <b>자체 캡션</b>에 넣습니다.</summary>
    /// <param name="AValue">표시할 글자(그룹 제목).</param>
    /// <returns>항상 True.</returns>
    /// <remarks>
    ///   주의: 조상 <c>TCustomControl</c> 은 글자를 받지 않는다고 답한다 — 재정의하지 않으면
    ///   <c>AddControl</c> 이 「글자를 받지 않는다」며 <c>EControlError</c> 를 낸다
    ///   (<c>TGroupBox</c> 가 같은 까닭으로 같은 재정의를 가지고 있다).
    ///   파생 <c>TRadioGroup</c>·<c>TCheckGroup</c> 이 이것을 상속한다.
    /// </remarks>
    function  SetDisplayText(const AValue: string): Boolean; override;
    /// <summary>
    ///   항목 하나의 활성 여부(기본 <c>True</c>). 끄면 흐리게 그려지고 마우스·키보드로
    ///   고를 수 없습니다.
    /// </summary>
    /// <param name="AIndex">항목 인덱스.</param>
    /// <remarks>
    ///   주의: VCL <c>TRadioGroup.Buttons[i].Enabled</c> 를 대신합니다 — SC 그룹은 자식
    ///   컨트롤 없이 직접 그리므로 <c>Buttons</c> 배열이 없습니다.
    ///   주의: <c>Items</c> 를 바꾸면 <b>모두 활성으로 돌아갑니다</b>(인덱스가 어긋난 상태를
    ///   남기지 않기 위해서). 목록을 다시 채운 뒤 필요한 것을 다시 끄십시오.
    /// </remarks>
    property ItemEnabled[AIndex: Integer]: Boolean read GetItemEnabled write SetItemEnabled;
  published
    { 상속 프로퍼티 재노출 — public 이 아니라 published 여야 오브젝트 인스펙터에 보이고
      .dfm 에 저장된다. }
    property Align;
    property AlignWithMargins;
    property Anchors;
    property Constraints;
    property Enabled;
    property Font;
    property Height;
    property Hint;
    property ParentShowHint;
    property ShowHint;
    property TabStop default True;
    property Visible;
    property Width;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    /// <summary>그룹 캡션 텍스트. 상단에 표시됩니다.</summary>
    property Caption;
    /// <summary>
    ///   캡션 가로 위치(왼쪽/가운데/오른쪽). 기본 taLeftJustify.
    /// </summary>
    property CaptionAlignment: TAlignment read FCaptionAlignment write SetCaptionAlignment default taLeftJustify;
    /// <summary>
    ///   제목 표시 방식. 기본 <c>gtsEmbedded</c>(캡션이 상단 테두리를 끊는 전통 그룹 상자)라
    ///   <b>기존 외형과 동일</b>하다. 렌더는 <see cref="TGroupTitleRenderer"/> 가 담당하므로
    ///   <c>TGroupBox</c> 와 모양이 어긋나지 않는다(A3 공통 규격).
    /// </summary>
    property TitleStyle: TGroupTitleStyle read FTitleStyle write SetTitleStyle default gtsEmbedded;
    /// <summary>
    ///   항목 영역의 <b>좌측</b> 여백(96DPI 논리 px, 기본 8). 라디오 글리프가 테두리에
    ///   너무 붙어 보일 때 키운다.
    /// </summary>
    property ContentMarginLeft: Integer read FContentMarginLeft write SetContentMarginLeft default 8;
    /// <summary>
    ///   제목 띠와 첫 항목 사이 <b>추가</b> 여백(96DPI 논리 px, 기본 0).
    ///   제목이 없으면 컨트롤 상단과 첫 항목 사이 여백이 된다.
    /// </summary>
    property ContentMarginTop: Integer read FContentMarginTop write SetContentMarginTop default 0;
    /// <summary>
    ///   제목 띠 배경색. <c>clNone</c>(기본)이면 테마를 따른다.
    ///   <c>TitleStyle = gtsHeaderBar</c> 일 때 눈에 띈다.
    /// </summary>
    property HeaderColor: TColor read FHeaderColor write SetHeaderColor default clNone;
    /// <summary>
    ///   제목 글꼴. 기본은 컨트롤 <c>Font</c> 를 굵게 쓴 것과 같다 — 이 프로퍼티를
    ///   건드리면 그때부터 여기 지정한 글꼴을 쓴다.
    /// </summary>
    property HeaderFont: TFont read FHeaderFont write SetHeaderFont stored IsHeaderFontStored;
    /// <summary>
    ///   제목 띠 높이(96DPI 논리 px). <b>0(기본)이면 글꼴에서 자동 계산</b>.
    /// </summary>
    property HeaderHeight: Integer read FHeaderHeight write SetHeaderHeight default 0;
    /// <summary>항목 목록. 변경 시 다시 그립니다.</summary>
    /// <remarks>
    ///   주의: 항목마다 캡션·아이콘·활성 여부를 따로 줍니다 — 상태가 항목에 붙어 있으므로
    ///   항목을 더해도 비활성이 풀리지 않습니다.
    /// </remarks>
    property Items: TItems read FItems write SetItems stored IsItemsStored;
    /// <summary>선택된 항목 인덱스 (기본 -1 = 없음).</summary>
    property ItemIndex: Integer read GetItemIndex write SetItemIndex default -1;
    /// <summary>검증 실패 사유(<c>IErrorState</c>). 비어 있지 않으면 테두리가 오류색이 되고 힌트로 사유가 뜹니다.</summary>
    property ErrorText: string read FErrorText write SetErrorText;
    /// <summary>True 면 하나를 골라야 합니다 — <c>ItemIndex = -1</c> 이면 저장 시점 검증에 걸립니다.</summary>
    /// <remarks>문구의 항목 이름은 <c>Caption</c>, 없으면 이 컨트롤을 가리키는 <c>TLabel</c> 캡션입니다.</remarks>
    property Required: Boolean read FRequired write FRequired default False;
    /// <summary>앱 규칙(<c>IValidatable</c>). <c>Required</c> 를 통과한 뒤 불리며 <c>AError</c> 를 채우면 실패입니다.</summary>
    property OnValidate: TValidateInputEvent read FOnValidate write FOnValidate;
    /// <summary>항목 배치 열 수 (기본 1, 최소 1).</summary>
    property Columns: Integer read FColumns write SetColumns default 1;
    /// <summary>항목 선택 시 발생하는 이벤트.</summary>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.Style,
  Vcl.Themes,
  System.Lang,           { SLangDef — 검증 기본 문구 }
  Vcl.Labels;         { TLabel.CaptionFor — 검증 문구의 항목 이름 }
{$ENDREGION}

/// <summary>글꼴이 새로 만든 <c>TFont</c> 와 같은지 — 제목 글꼴의 <c>.dfm</c> 저장 판정.</summary>
function FontIsFresh(AFont: TFont): Boolean;
begin
  var LFresh := TFont.Create;
  try
    Result := SameText(AFont.Name, LFresh.Name) and (AFont.Height = LFresh.Height)
      and (AFont.Style = LFresh.Style) and (AFont.Color = LFresh.Color)
      and (AFont.Charset = LFresh.Charset) and (AFont.Pitch = LFresh.Pitch)
      and (AFont.Orientation = LFresh.Orientation) and (AFont.Quality = LFresh.Quality);
  finally
    LFresh.Free;
  end;
end;

{ 96DPI 기준 논리 상수 }
const
  C_CAP_PAD  = 6;   // 캡션 상단/좌우 패딩
  C_CAP_H    = 18;  // 캡션 텍스트 행 높이
  C_ITEM_H   = 22;  // 항목 행 높이
  C_RADIO_R  = 6;   // 라디오 글리프 반경
  { C_DOT_R 는 공용 글리프(TGlyphs.DrawRadio)가 내부 점 크기를 자체 계산하면서 불필요해졌다. }
  C_ITEM_PAD = 4;   // 글리프 → 텍스트 패딩
  C_LEFT_PAD = 8;   // 행 좌측 패딩 기본값(ContentMarginLeft 의 초기값)

{$REGION 'TCustomItemGroup'}

constructor TCustomItemGroup.Create(AOwner: TComponent);
begin
  inherited;

  FItems := TItems.Create(Self, GetItemClass);
  FItems.OnChange := ItemsChanged;
  FColumns    := 1;
  FHoverIndex := -1;
  FCaptionAlignment := taLeftJustify;
  FTitleStyle := gtsEmbedded;   { 기존 외형(테두리를 끊는 캡션) 유지 }
  FContentMarginLeft := C_LEFT_PAD;   { 기본값에서 외형 불변 }
  FContentMarginTop := 0;
  FHeaderColor := clNone;
  FHeaderHeight := 0;
  FHeaderFont := TFont.Create;
  FHeaderFont.OnChange := HeaderFontChanged;

  { 현재값+dfm stored 기본값을 함께 설정 — 디자이너 설정 소실 방지 }
  Border.InitDefaults(True, bscRectangle, clNone, 0);
  TabStop    := True;

  Width  := 185;
  Height := 105;
end;

destructor TCustomItemGroup.Destroy;
begin
  FreeAndNil(FHeaderFont);
  FreeAndNil(FItems);

  inherited;
end;

function TCustomItemGroup.GetItemClass: TCollectionItemClass;
begin
  Result := TItem;
end;

function TCustomItemGroup.GetItemEnabled(AIndex: Integer): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex < FItems.Count) and FItems[AIndex].Enabled;
end;

procedure TCustomItemGroup.SetItemEnabled(AIndex: Integer; AValue: Boolean);
begin
  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  { 세터가 Changed 를 부르고, 그것이 ItemsChanged 를 거쳐 다시 그린다. }
  FItems[AIndex].Enabled := AValue;
end;

procedure TCustomItemGroup.ItemsChanged(ASender: TObject; AItem: TCollectionItem);
begin
  { 주의: 항목별 활성 상태를 되돌리지 않는다 — 상태가 항목에 붙어 다니므로 되돌릴 것이 없다. }

  ItemsCountChanged;
  Invalidate;
end;

// 캡션 밴드(항목이 시작되는 상단 오프셋) 높이.
// 캡션이 있으면 캡션 행 높이, 없으면 작은 상단 여백. Paint·IndexAt 공유.
function TCustomItemGroup.CaptionBandHeight: Integer;
begin
  { 주의: 띠 높이는 공통 렌더러가 정한다 — 렌더와 히트테스트(IndexAt)·항목 배치가 반드시 같은
    값을 써야 하므로 여기서 따로 계산하지 않는다. 캡션이 없거나 gtsNone 이면 0 이 오므로
    그때는 최소 상단 여백만 남긴다(기존 동작과 동일). }
  Result := TGroupTitleRenderer.BandHeight(D2D, TitleParams);
  if Result = 0 then
  begin
    Result := MulDiv(C_CAP_PAD, CurrentPPI, 96);
  end;

  { ContentMarginTop 은 여기서 더한다 — Paint·IndexAt·UIAElements 가 모두 이 함수를
    거치므로 한 곳만 고치면 셋이 자동으로 같이 밀린다(따로 더하면 클릭 위치가 어긋난다). }
  Inc(Result, MulDiv(FContentMarginTop, CurrentPPI, 96));
end;

function TCustomItemGroup.TitleParams: TGroupTitleParams;
begin
  Result := Default(TGroupTitleParams);
  Result.Text := Caption;
  Result.Style := FTitleStyle;
  Result.Alignment := FCaptionAlignment;
  { 제목 글꼴 — HeaderFont 를 건드리지 않았고 Font 를 정했으면 그것. }
  { 주의: 아무도 정하지 않은 제목은 HeaderFont 의 처음 값으로 그린다 — 컨트롤의 글꼴(system.font)과 다르다. }
  if not FontIsFresh(FHeaderFont) or not FontIsChosen then
  begin
    Result.FontName := FHeaderFont.Name;
    Result.FontSize := FHeaderFont.Size;
    Result.Bold := fsBold in FHeaderFont.Style;
  end
  else
  begin
    Result.FontName := Font.Name;
    Result.FontSize := Font.Size;
    Result.Bold := fsBold in Font.Style;
  end;

  Result.PPI := CurrentPPI;

  if FHeaderHeight > 0 then
  begin
    Result.BandHeightPx := MulDiv(FHeaderHeight, CurrentPPI, 96);
  end;
end;

procedure TCustomItemGroup.HeaderFontChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TCustomItemGroup.SetContentMarginLeft(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FContentMarginLeft <> AValue then
  begin
    FContentMarginLeft := AValue;
    Invalidate;
  end;
end;

procedure TCustomItemGroup.SetContentMarginTop(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FContentMarginTop <> AValue then
  begin
    FContentMarginTop := AValue;
    Invalidate;
  end;
end;

procedure TCustomItemGroup.SetHeaderColor(AValue: TColor);
begin
  if FHeaderColor <> AValue then
  begin
    FHeaderColor := AValue;
    Invalidate;
  end;
end;

function TCustomItemGroup.IsHeaderFontStored: Boolean;
begin
  Result := not FontIsFresh(FHeaderFont);
end;

function TCustomItemGroup.IsItemsStored: Boolean;
begin
  Result := FItems.Count > 0;
end;

procedure TCustomItemGroup.SetHeaderFont(AValue: TFont);
begin
  FHeaderFont.Assign(AValue);
end;

procedure TCustomItemGroup.SetHeaderHeight(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FHeaderHeight <> AValue then
  begin
    FHeaderHeight := AValue;
    Invalidate;
  end;
end;

procedure TCustomItemGroup.SetCaptionAlignment(AValue: TAlignment);
begin
  if FCaptionAlignment <> AValue then
  begin
    FCaptionAlignment := AValue;
    Invalidate;
  end;
end;

procedure TCustomItemGroup.SetTitleStyle(AValue: TGroupTitleStyle);
begin
  if FTitleStyle <> AValue then
  begin
    FTitleStyle := AValue;
    Invalidate;
  end;
end;

{$REGION 'TCustomItemGroup UIA'}
function TCustomItemGroup.UIARole: TUIARole;
begin
  { 컨테이너 자체는 그룹 — 선택지는 UIAElements 가 개별 라디오로 노출한다. }
  Result := urGroup;
end;

function TCustomItemGroup.UIAName: string;
begin
  Result := UIACaptionName(Caption);
end;

function TCustomItemGroup.UIAValue: string;
begin
  { 현재 선택된 항목 텍스트 — 스크린 리더가 그룹만 읽어도 상태를 알 수 있게 한다. }
  if (GetItemIndex >= 0) and (GetItemIndex < FItems.Count) then
  begin
    Result := FItems[GetItemIndex].Caption;
  end
  else
  begin
    Result := '';
  end;
end;

function TCustomItemGroup.UIASelectionKey: NativeInt;
begin
  Result := GetItemIndex;
end;

function TCustomItemGroup.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection];
end;

function TCustomItemGroup.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  Result := nil;
  if FItems.Count = 0 then
  begin
    Exit;
  end;

  { 주의: 좌표는 Paint·IndexAt 과 <b>같은 계산</b>을 써야 한다. 여기서 따로 구하면 스크린 리더가
    가리키는 위치와 실제 클릭 위치가 어긋난다(A3/A7 에서 겪은 것과 같은 종류의 함정). }
  var LCapH := CaptionBandHeight;
  var LItemH := MulDiv(C_ITEM_H, CurrentPPI, 96);
  var LNCols := Max(1, FColumns);
  var LColW := ClientWidth div LNCols;

  if (LColW <= 0) or (LItemH <= 0) then
  begin
    Exit;
  end;

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FItems.Count - 1 do
    begin
      var LRow := I div LNCols;
      var LCol := I mod LNCols;

      var LClientRect := Rect(LCol * LColW, LCapH + LRow * LItemH,
        LCol * LColW + LColW, LCapH + LRow * LItemH + LItemH);

      var LTopLeft := ClientToScreen(LClientRect.TopLeft);
      var LBotRight := ClientToScreen(LClientRect.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := ItemUIARole;
      LElement.Name := UIACaptionName(FItems[I].Caption);
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := ItemUIAPatterns;
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := IsItemOn(I);
      LElement.Enabled := Enabled and GetItemEnabled(I);
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TCustomItemGroup.UIAElementInvoke(const AId: Integer);
begin
  UIAElementSelect(AId);
end;

procedure TCustomItemGroup.UIAElementSelect(const AId: Integer);
begin
  if (AId < 0) or (AId >= FItems.Count) then
  begin
    Exit;
  end;

  { 주의: 마우스 클릭과 <b>같은 경로</b>로 보낸다 — 보조기술로 누른 것과 손으로 누른 것이
    다르게 동작하면 그 차이는 아무도 눈치채지 못한 채 남는다. 그러니 마우스처럼 비활성(항목·그룹)은 막는다. }
  if not Enabled or not GetItemEnabled(AId) then
  begin
    Exit;
  end;

  FPrevIndex := GetItemIndex;
  FItems.FollowedIndex := AId;
  ActivateItem(AId);
  Invalidate;
end;
{$ENDREGION}

function TCustomItemGroup.PreferredHeight: Integer;
begin
  var LBand := CaptionBandHeight;
  var LRows := (FItems.Count + Max(1, FColumns) - 1) div Max(1, FColumns);
  { 위 여백: 테두리 윗선에서 첫 줄까지(제목 띠 중 선 아래 부분) — 아래에도 같은 만큼 }
  var LFrame := TGroupTitleRenderer.FrameRect(D2D, Rect(0, 0, Max(Width, 100), 1000), TitleParams);
  var LGap := Max(LBand - LFrame.Top, MulDiv(C_CAP_PAD, CurrentPPI, 96));
  Result := LBand + LRows * MulDiv(C_ITEM_H, CurrentPPI, 96) + LGap;
end;

function TCustomItemGroup.IndexAt(AX, AY: Integer): Integer;
var
  LCapH: Integer;
  LItemH: Integer;
  LNCols: Integer;
  LNRows: Integer;
begin
  Result := -1;

  if FItems.Count = 0 then
  begin
    Exit;
  end;

  LCapH  := CaptionBandHeight;
  LItemH := MulDiv(C_ITEM_H, CurrentPPI, 96);
  LNCols := Max(1, FColumns);
  LNRows := (FItems.Count + LNCols - 1) div LNCols;

  if AY < LCapH then
  begin
    Exit;
  end;

  var LColW := ClientWidth div LNCols;
  if (LColW <= 0) or (LItemH <= 0) then
  begin
    Exit;   // 컨트롤이 열 수보다 좁거나 항목 높이 0 — 0 나눗셈 방지
  end;

  var LRelY := AY - LCapH;
  var LRow  := LRelY div LItemH;
  var LCol  := AX div LColW;

  if (LRow < 0) or (LRow >= LNRows) or (LCol < 0) or (LCol >= LNCols) then
  begin
    Exit;
  end;

  var LIdx := LRow * LNCols + LCol;

  if LIdx < FItems.Count then
  begin
    Result := LIdx;
  end;
end;

function TCustomItemGroup.PaintsChosenColor: Boolean;
begin
  Result := True;
end;

procedure TCustomItemGroup.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LCapH: Integer;
  LItemH: Integer;
  LRadioR: Integer;
  LItemPad: Integer;
  LLeftPad: Integer;
begin
  { 배경·전경·테두리 — 스타일 시트가 값을 주면 그것을, 없으면 기존 테마 토큰을 쓴다.
    Paint 안에서 여러 번 읽으므로 한 번만 해석해 재사용한다. }
  var LBg: TColor;
  { 스타일이 정하지 않으면 부모가 칠한 색 — TGroupBox 와 같은 규칙 }
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, ParentBgColor, LBg);

  var LFg: TColor;
  if not ChosenTextColor(ssNormal, LFg) then
  begin
    var LTextStyle := ResolvedStyle(ssNormal);
    KeepTextReadable(LTextStyle, LBg);
    ResolveStyleColor(LTextStyle.Fg, Theme('text'), LFg);
  end;

  D2D.Clear(LBg);

  LCapH := CaptionBandHeight;

  { 테두리 + 제목 — 공통 렌더러(TGroupTitleRenderer)에 위임한다. TGroupBox 와 같은 코드를
    쓰므로 두 컨트롤의 제목 모양이 어긋나지 않는다(A3 공통 규격). }
  var LParams := TitleParams;
  LParams.BgColor := LBg;
  if FHeaderColor <> clNone then
  begin
    { gtsHeaderBar 에서는 띠 배경, gtsEmbedded 에서는 테두리를 끊는 색이다. }
    LParams.BgColor := FHeaderColor;
  end;
  LParams.TextColor := LFg;
  LParams.BorderColor := Border.Color;
  if LParams.BorderColor = clNone then
  begin
    ResolveStyleColor(ResolvedStyle(ssNormal).BorderColor, Theme('border'), LParams.BorderColor);
  end;

  if Border.Visible then
  begin
    TGroupTitleRenderer.PaintFrame(D2D, ClientRect, LParams,
      MulDiv(Border.Width, CurrentPPI, 96));
  end;

  TGroupTitleRenderer.PaintTitle(D2D, ClientRect, LParams);

  if FItems.Count = 0 then
  begin
    Exit;
  end;

  LItemH   := MulDiv(C_ITEM_H, CurrentPPI, 96);
  LRadioR  := ItemGlyphRadius;
  LItemPad := MulDiv(C_ITEM_PAD, CurrentPPI, 96);
  LLeftPad := MulDiv(FContentMarginLeft, CurrentPPI, 96);

  D2D.SetFont(Font.Name, Font.Size, False);

  var LNCols := Max(1, FColumns);
  var LColW  := ClientWidth div LNCols;

  for var I := 0 to FItems.Count - 1 do
  begin
    var LRow := I div LNCols;
    var LCol := I mod LNCols;

    var LItemX := LCol * LColW;
    var LItemY := LCapH + LRow * LItemH;

    { 호버 배경 — 진행률만큼 차오르고 빠진다. }
    var LHoverT := PartHoverAlpha(I);
    if LHoverT > 0.001 then
    begin
      var LHovRect := TRect.Create(LItemX, LItemY, LItemX + LColW, LItemY + LItemH);
      D2D.FillRect(LHovRect, Theme('border'), 0.3 * LHoverT);
    end;

    { 라디오 글리프 — 공용 렌더러(TGlyphs)에 위임한다.
      주의: 여기서 직접 그리면 <b>TRadioButton 과 모양이 달라지고</b>(공용은 accent 로 채운 도넛),
        선 굵기 DPI 스케일과 호버·비활성 상태 표현을 따로 챙겨야 한다. }
    var LCX := LItemX + LLeftPad + LRadioR;
    var LCY := LItemY + LItemH div 2;

    DrawItemGlyph(TRect.Create(LCX - LRadioR, LCY - LRadioR,
      LCX + LRadioR, LCY + LRadioR), I);

    { 라벨 — 꺼진 항목은 흐리게(컨트롤 전체 비활성과 같은 투명도). }
    var LTextX := LItemX + LLeftPad + LRadioR * 2 + LItemPad;
    var LTextRect := TRect.Create(LTextX, LItemY, LItemX + LColW, LItemY + LItemH);
    var LTextAlpha: Single := 1.0;
    if not GetItemEnabled(I) then
    begin
      LTextAlpha := 0.4;
    end;

    D2D.DrawTextRect(LTextRect, FItems[I].Caption, taLeftJustify, LFg, LTextAlpha, 0);

    { 키보드 커서 — 포커스가 있는 항목을 점선으로 두른다.
      주의: 이것이 없으면 <b>체크그룹은 화살표로 FocusIndex 를 옮겨도 화면이 전혀 바뀌지 않고</b>,
        라디오그룹은 포커스=선택이라 탭으로 들어와도 달라지는 것이 없다.
      주의: <c>Focused</c> 로 막는다 — 포커스가 없는데 점선이 남아 있으면 지금 키가 어디로
        가는지 되레 헷갈린다. }
    if Focused and Enabled and (I = FocusIndex) then
    begin
      D2D.DrawFocusRect(TRect.Create(LItemX + 1, LItemY + 1,
        LItemX + LColW - 1, LItemY + LItemH - 1), LFg, 0.55);
    end;
  end;

  { 검증 실패 — 테두리를 오류색으로 덧그린다. }
  if (FErrorText <> '') and Enabled then
  begin
    D2D.DrawRect(Rect(0, 0, Width, Height), Theme('status.danger'), 1.0, 1.5);
  end;
end;

procedure TCustomItemGroup.SetErrorText(const AValue: string);
begin
  if FErrorText = AValue then
  begin
    Exit;
  end;

  FErrorText := AValue;
  ApplyErrorHint(Self, FErrorText, FSavedHint);
  Invalidate;
end;

function TCustomItemGroup.GetErrorText: string;
begin
  Result := FErrorText;
end;

function TCustomItemGroup.ValidateInput(out AError: string): Boolean;
begin
  AError := '';

  if FRequired and (GetItemIndex < 0) then
  begin
    var LName := StringReplace(Caption, '&', '', [rfReplaceAll]);
    if LName = '' then
    begin
      LName := TLabel.CaptionFor(Self);
    end;

    if LName = '' then
    begin
      LName := Name;
    end;

    AError := LName + ': ' + SLangDef('input.select', '항목을 고르십시오.');
  end;

  if (AError = '') and Assigned(FOnValidate) then
  begin
    FOnValidate(Self, AError);
  end;

  Result := AError = '';
end;

procedure TCustomItemGroup.KeyDown(var Key: Word; Shift: TShiftState);
var
  LNew: Integer;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  LNew := GetItemIndex;

  case Key of
    VK_UP, VK_LEFT, VK_DOWN, VK_RIGHT:
    begin
      { 주의: 비활성 항목은 건너뛴다 — 라디오는 옮기면 곧 선택이라, 들르기만 해도 고를 수 없는 항목이 골라지고 OnClick 이 났다.
        한 바퀴를 돌아도 갈 곳이 없으면 제자리다. }
      var LStep := 1;
      if Key in [VK_UP, VK_LEFT] then
      begin
        LStep := -1;
      end;

      for var LTry := 1 to FItems.Count do
      begin
        LNew := LNew + LStep;
        if LNew < 0 then
        begin
          LNew := FItems.Count - 1;
        end
        else
        if LNew >= FItems.Count then
        begin
          LNew := 0;
        end;

        if GetItemEnabled(LNew) then
        begin
          Break;
        end;
      end;

      if not GetItemEnabled(LNew) then
      begin
        LNew := GetItemIndex;
      end;
    end;

    VK_SPACE:
    begin
      { 주의: 스페이스로 켠다 — 체크 그룹에서는 이것이 <b>유일한</b> 키보드 토글 수단이다
        (화살표는 포커스만 옮긴다). 라디오에서는 이미 선택된 항목을 다시 눌러도
        아무 일도 일어나지 않는다. }
      if (GetItemIndex >= 0) and (GetItemIndex < FItems.Count) and GetItemEnabled(GetItemIndex) then
      begin
        ActivateItem(GetItemIndex);
        Invalidate;
      end;

      Key := 0;

      Exit;
    end;
  else
    begin
      inherited;
      Exit;
    end;
  end;

  if (FItems.Count > 0) and (LNew >= 0) and (LNew < FItems.Count) and (LNew <> GetItemIndex) then
  begin
    FItems.FollowedIndex := LNew;
    Invalidate;

    { 주의: 라디오는 "옮기면 곧 선택"이고 체크는 "옮기기만" 한다 — 그 차이만 파생이 정한다. }
    FocusItemChanged;
  end;

  Key := 0;
end;

procedure TCustomItemGroup.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
var
  LIdx: Integer;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  LIdx := IndexAt(AX, AY);

  if (LIdx >= 0) and GetItemEnabled(LIdx) then
  begin
    { 눌린 항목으로 포커스를 옮긴 뒤 파생에게 넘긴다. 주의: 같은 항목을 다시 눌러도 넘긴다 —
      체크 그룹은 그때 꺼져야 한다(라디오만 "이미 선택됨"이면 할 일이 없다). }
    FPrevIndex := GetItemIndex;
    FItems.FollowedIndex := LIdx;
    ActivateItem(LIdx);
    Invalidate;
  end;
end;

procedure TCustomItemGroup.MouseMove(AShift: TShiftState; AX, AY: Integer);
var
  LIdx: Integer;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  LIdx := IndexAt(AX, AY);

  if LIdx <> FHoverIndex then
  begin
    FHoverIndex := LIdx;
    ChangeHotPart(LIdx);   { 항목 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;
end;

procedure TCustomItemGroup.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  if FHoverIndex <> -1 then
  begin
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

function TCustomItemGroup.WantKeyDlgCode: Word;
begin
  { 항목 사이를 화살표로 옮기므로 방향키를 폼 탐색에 빼앗기지 않는다. Space 는 항목을
    켜는 데 쓰므로 함께 받는다. }
  Result := DLGC_WANTARROWS or DLGC_WANTCHARS;
end;

function TCustomItemGroup.ItemGlyphRadius: Integer;
begin
  Result := MulDiv(C_RADIO_R, CurrentPPI, 96);
end;

procedure TCustomItemGroup.FocusItemChanged;
begin
  { 기본은 무동작 — 포커스만 옮긴다. }
end;

procedure TCustomItemGroup.DoItemClick;
begin
  if Assigned(FOnClick) then
  begin
    FOnClick(Self);
  end;
end;

procedure TCustomItemGroup.ItemsCountChanged;
begin
  { 기본은 무동작. }
end;

function TCustomItemGroup.SetDisplayText(const AValue: string): Boolean;
begin
  Caption := AValue;
  Result := True;
end;

procedure TCustomItemGroup.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  Invalidate;
end;

procedure TCustomItemGroup.SetItems(AValue: TItems);
begin
  FItems.Assign(AValue);
end;

function TCustomItemGroup.GetItemIndex: Integer;
begin
  Result := if Assigned(FItems) then FItems.FollowedIndex else -1;
end;

procedure TCustomItemGroup.SetItemIndex(AValue: Integer);
begin
  if AValue < -1 then
  begin
    AValue := -1;
  end;

  if (FItems.Count > 0) and (AValue >= FItems.Count) then
  begin
    AValue := FItems.Count - 1;
  end;

  if GetItemIndex <> AValue then
  begin
    FItems.FollowedIndex := AValue;
    Invalidate;
  end;
end;

procedure TCustomItemGroup.SetColumns(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FColumns <> AValue then
  begin
    FColumns := AValue;
    Invalidate;
  end;
end;

{$ENDREGION}

end.
