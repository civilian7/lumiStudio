/// <summary>
///   행/열 그리드 배치 컨테이너. VCL TGridPanel 간소 대응 SC D2D 버전.
/// </summary>
unit Vcl.GridPanel;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Color,
  Vcl.Controls,
  Vcl.Container,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.UITypes;      { Theme() — 칸 경계선·글자색의 기본값을 토큰으로 묻는다 }
{$ENDREGION}

type
  /// <summary>
  ///   그리드 셀 크기 스타일.
  /// </summary>
  TGridSizeStyle = (
    gssAbsolute,
    gssPercent,
    gssAuto
  );

  /// <summary>
  ///   그리드 열/행 정의 아이템.
  /// </summary>
  TGridBand = class(TCollectionItem)
  private
    FSizeStyle: TGridSizeStyle;
    FValue: Double;

    procedure SetSizeStyle(AValue: TGridSizeStyle);
    procedure SetValue(AValue: Double);
  public
    constructor Create(ACollection: TCollection); override;

  published
    /// <summary>크기 스타일 (기본 gssPercent).</summary>
    /// <remarks>
    ///   주의: <b><c>gssAuto</c> 는 "내용 크기" 가 아니다</b> — 절대·비율 밴드가 가져가고 <b>남은
    ///   공간을 auto 밴드끼리 균등 분배</b>한다. 자식의 크기를 재지 않는다.
    ///   <para>섞어 쓸 수 있다: 절대 밴드가 먼저 자리를 가져가고, 남은 길이를 비율 밴드가
    ///   나누고, 그 나머지를 auto 가 균등하게 갖는다.</para>
    /// </remarks>
    property SizeStyle: TGridSizeStyle read FSizeStyle write SetSizeStyle default gssPercent;
    /// <summary>크기 값. gssAbsolute: 픽셀(96DPI 논리), gssPercent: 백분율(0-100), gssAuto: 무시.</summary>
    property Value: Double read FValue write SetValue;
  end;

  TCustomGridPanel = class;

  /// <summary>
  ///   그리드 열/행 컬렉션.
  /// </summary>
  TGridBands = class(TControlOwnedCollection)
  private
    function GetItem(AIndex: Integer): TGridBand;
    procedure SetItem(AIndex: Integer; AValue: TGridBand);
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>컬렉션에 새 밴드를 추가합니다(기본 <c>gssPercent</c>).</summary>
    function Add: TGridBand; overload;
    /// <summary>
    ///   크기까지 지정해 새 밴드를 추가합니다 — 코드로 레이아웃을 조립할 때 한 줄로 끝난다.
    /// </summary>
    /// <param name="AValue">크기 값. <c>gssAbsolute</c>=픽셀(96DPI 논리),
    ///   <c>gssPercent</c>=백분율(0~100), <c>gssAuto</c>=무시.</param>
    /// <param name="ASizeStyle">크기 스타일(기본 <c>gssPercent</c>).</param>
    /// <returns>추가된 밴드.</returns>
    function Add(AValue: Double; ASizeStyle: TGridSizeStyle = gssPercent): TGridBand; overload;
    /// <summary>
    ///   밴드를 한 번에 다시 정의합니다 — 기존 밴드를 <b>모두 지우고</b> 주어진 값으로 채운다.
    /// </summary>
    /// <param name="AValues">각 밴드의 크기 값. 빈 배열이면 아무것도 하지 않는다.</param>
    /// <param name="ASizeStyle">모든 밴드에 적용할 크기 스타일(기본 <c>gssPercent</c>).</param>
    /// <remarks>
    ///   주의: <c>BeginUpdate</c>/<c>EndUpdate</c> 로 감싸므로 밴드마다 재배치가 일어나지 않는다.
    /// </remarks>
    procedure SetBands(const AValues: array of Double; ASizeStyle: TGridSizeStyle = gssPercent);
    /// <summary>인덱스로 밴드에 접근합니다.</summary>
    property Items[AIndex: Integer]: TGridBand read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   자식 하나의 셀 배치. <b>지정하지 않은 자식은 행 우선으로 흘러</b> 들어간다.
  /// </summary>
  /// <remarks>
  ///   <c>Col</c>/<c>Row</c> 가 −1 이면 "빈 칸에 알아서" 라는 뜻이고, 0 이상이면 그 칸에
  ///   고정한다. 병합(span)은 두 경우 모두 적용된다.
  ///   <para>주의: 코드에서 값을 주고받는 <b>가벼운 판</b>이다. 저장되는 실체는
  ///   <see cref="TGridPlacementItem"/> 이고, 이 레코드는 그것을 읽고 쓰는 통로다.</para>
  /// </remarks>
  TGridPlacement = record
    /// <summary>대상 자식.</summary>
    Control: TControl;
    /// <summary>고정할 열. −1 이면 자동.</summary>
    Col: Integer;
    /// <summary>고정할 행. −1 이면 자동.</summary>
    Row: Integer;
    /// <summary>가로로 합칠 칸 수(1 이상).</summary>
    ColSpan: Integer;
    /// <summary>세로로 합칠 칸 수(1 이상).</summary>
    RowSpan: Integer;
  end;

  /// <summary>칸 안에서 자식 컨트롤이 앉는 자리.</summary>
  /// <remarks>
  ///   주의: <c>gcaFill</c> 이 아니면 컨트롤은 <b>자기 크기를 지킨다</b> — 칸을 채우지 않으므로
  ///   같은 칸의 <c>Caption</c> 이 함께 보인다. 합친 제목 칸 오른쪽에 단추를 얹는 식이다.
  /// </remarks>
  TGridContentAlign = (
    /// <summary>칸을 꽉 채운다(기본) — 폭도 높이도 칸을 따라간다.</summary>
    gcaFill,
    /// <summary>폭만 칸을 채우고 <b>높이는 자기 것</b>을 지킨다. 세로는 가운데.</summary>
    gcaFillWidth,
    /// <summary>왼쪽에 붙인다. 크기는 자기 것, 세로는 가운데.</summary>
    gcaLeft,
    /// <summary>가운데에 놓는다. 크기는 자기 것.</summary>
    gcaCenter,
    /// <summary>오른쪽에 붙인다. 크기는 자기 것, 세로는 가운데.</summary>
    gcaRight
  );

  /// <summary>칸이 글자를 어떻게 다루는지.</summary>
  TGridCellKind = (
    /// <summary>보통 글자 — <c>Alignment</c> 대로 그린다.</summary>
    gckText,
    /// <summary>수치 + 단위 — 수치를 오른쪽 정렬하고 단위를 그 뒤에 붙인다.</summary>
    gckValue
  );

  /// <summary>
  ///   자식 하나의 셀 배치 — <b>폼 디자이너에서 편집되고 <c>.dfm</c> 에 저장되는</b> 항목.
  /// </summary>
  /// <remarks>
  ///   주의: <b>컨트롤을 <u>이름</u>으로 붙든다.</b> 컬렉션 항목은 다른 컴포넌트를 가리키는
  ///   포인터를 스트리밍할 수 없다 — <c>.dfm</c> 이 실을 수 있는 것은 값과 이름뿐이다.
  ///   그래서 저장되는 것은 <see cref="ControlName"/> 이고, <c>Loaded</c> 에서 그 이름을
  ///   같은 폼의 컨트롤로 되살린다. 런타임에 코드로 만든(이름 없는) 자식은
  ///   <see cref="Control"/> 에 직접 대입하면 된다 — 저장 대상이 아니므로 이름이 필요 없다.
  /// </remarks>
  TGridPlacementItem = class(TCollectionItem)
  private
    FAlignment: TAlignment;
    FBackColor: TColor;
    FCaption: string;
    FCellKind: TGridCellKind;
    FCol: Integer;
    FColSpan: Integer;
    FControl: TControl;
    FControlAlign: TGridContentAlign;
    FControlName: string;
    FFontName: string;
    FFontSize: Integer;
    FFontStyle: TFontStyles;
    FRow: Integer;
    FRowSpan: Integer;
    FTextColor: TColor;
    FUnits: string;

    procedure SetAlignment(AValue: TAlignment);
    procedure SetBackColor(AValue: TColor);
    procedure SetCaption(const AValue: string);
    procedure SetCellKind(AValue: TGridCellKind);
    procedure SetControlAlign(AValue: TGridContentAlign);
    procedure SetUnits(const AValue: string);
    procedure SetFontName(const AValue: string);
    procedure SetFontSize(AValue: Integer);
    procedure SetFontStyle(AValue: TFontStyles);
    procedure SetCol(AValue: Integer);
    procedure SetColSpan(AValue: Integer);
    procedure SetControl(AValue: TControl);
    procedure SetControlName(const AValue: string);
    procedure SetRow(AValue: Integer);
    procedure SetRowSpan(AValue: Integer);
    procedure SetTextColor(AValue: TColor);
  protected
    /// <summary>오브젝트 인스펙터의 목록에 보일 한 줄.</summary>
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;

    /// <summary>다른 항목의 값을 복사합니다.</summary>
    /// <param name="ASource">복사할 원본.</param>
    procedure Assign(ASource: TPersistent); override;

    /// <summary>
    ///   배치 대상 자식. <b>스트리밍되지 않습니다</b> — 저장은 <see cref="ControlName"/> 이 맡습니다.
    /// </summary>
    property Control: TControl read FControl write SetControl;
  published
    /// <summary>
    ///   <b>컨트롤 없이</b> 이 칸에 그릴 글자. 채워 두면 칸이 라벨처럼 쓰입니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>칸의 기본 쓰임이 라벨입니다.</b> 항목을 추가하고 칸과 글자만 주면
    ///   <c>TLabel</c> 을 따로 만들지 않아도 됩니다 — 화면에 라벨이 수백 개인 화면에서
    ///   컨트롤이 수백 개 생기지 않는다는 뜻입니다(패널 하나가 다 그립니다).
    ///   <para><see cref="Control"/> 이 지정된 항목에서는 <b>무시됩니다</b> —
    ///   그 칸은 컨트롤의 것이고, 글자는 그 컨트롤이 그립니다.</para>
    /// </remarks>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   글자를 다루는 방식 — 보통 글자인지, <b>수치 + 단위</b> 인지.
    /// </summary>
    /// <remarks>
    ///   주의: <c>gckValue</c> 는 <see cref="Alignment"/> 를 <b>무시</b>합니다. 수치는 언제나
    ///   오른쪽 정렬이고 단위가 그 뒤에 붙습니다 — 그러려고 있는 종류입니다.
    /// </remarks>
    property CellKind: TGridCellKind read FCellKind write SetCellKind default gckText;
    /// <summary>
    ///   <c>gckValue</c> 일 때 수치 뒤에 붙일 단위(<c>mg/dL</c>·<c>%</c>·<c>원</c> 등).
    /// </summary>
    /// <remarks>
    ///   주의: <b>단위 자리는 열 전체에서 같은 폭</b>입니다 — 그 열의 가장 긴 단위에 맞춥니다.
    ///   그래야 단위 길이가 달라도(<c>%</c> 와 <c>mg/dL</c>) <b>숫자가 줄 맞춰</b> 섭니다.
    ///   단위를 각자 붙이면 숫자 끝이 들쭉날쭉해져 읽기 어려워집니다.
    /// </remarks>
    property Units: string read FUnits write SetUnits;
    /// <summary><see cref="Caption"/> 의 가로 정렬(기본 왼쪽). <c>gckValue</c> 에서는 쓰이지 않습니다.</summary>
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    /// <summary><see cref="Caption"/> 의 글자색. <c>clNone</c> 이면 테마의 <c>text</c>.</summary>
    property TextColor: TColor read FTextColor write SetTextColor default clNone;
    /// <summary>
    ///   칸 배경색. <c>clNone</c>(기본)이면 칠하지 않습니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>컨트롤이 들어간 칸에도 칠합니다</b> — 항목명 열에 옅은 바탕을 까는 것이
    ///   표에서 가장 흔한 쓰임이고, 그 칸에 컨트롤이 있을 수도 있다.
    ///   병합된 칸은 <b>합친 넓이 전체</b>가 칠해집니다.
    /// </remarks>
    property BackColor: TColor read FBackColor write SetBackColor default clNone;
    /// <summary>칸 글꼴 이름. 비우면(기본) 패널의 <c>Font</c> 를 씁니다.</summary>
    property FontName: string read FFontName write SetFontName;
    /// <summary>칸 글꼴 크기(pt). 0(기본)이면 패널의 <c>Font.Size</c>.</summary>
    property FontSize: Integer read FFontSize write SetFontSize default 0;
    /// <summary>칸 글꼴 스타일 — 굵게·기울임만 반영됩니다(밑줄·취소선은 그리지 않습니다).</summary>
    property FontStyle: TFontStyles read FFontStyle write SetFontStyle default [];
    /// <summary>배치할 자식의 <c>Name</c>. 폼 디자이너에서 고르는 값입니다.</summary>
    property ControlName: string read FControlName write SetControlName;
    /// <summary>
    ///   칸 안에서 자식이 앉는 자리(기본 <c>gcaFill</c> — 칸을 꽉 채웁니다).
    /// </summary>
    /// <remarks>
    ///   주의: <b>채우지 않으면 자식은 자기 크기를 지킵니다</b> — 단추가 칸 높이만큼 늘어나
    ///   어색해지는 것을 막고, 같은 칸의 <see cref="Caption"/> 도 함께 보입니다.
    ///   합친 제목 칸 위에 글자를 두고 오른쪽에 단추를 얹는 것이 그 쓰임입니다.
    ///   <para>주의: <c>gcaFill</c> 일 때는 글자를 그리지 않습니다 — 어차피 컨트롤이 덮습니다.</para>
    /// </remarks>
    property ControlAlign: TGridContentAlign read FControlAlign write SetControlAlign default gcaFill;
    /// <summary>고정할 열(0 기준). −1 이면 빈 칸으로 흘려보냅니다.</summary>
    property Col: Integer read FCol write SetCol default -1;
    /// <summary>고정할 행(0 기준). −1 이면 빈 칸으로 흘려보냅니다.</summary>
    property Row: Integer read FRow write SetRow default -1;
    /// <summary>가로로 합칠 칸 수(1 이상).</summary>
    property ColSpan: Integer read FColSpan write SetColSpan default 1;
    /// <summary>세로로 합칠 칸 수(1 이상).</summary>
    property RowSpan: Integer read FRowSpan write SetRowSpan default 1;
  end;

  /// <summary>셀 배치 항목의 컬렉션.</summary>
  TGridPlacements = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TGridPlacementItem;
    procedure SetItem(AIndex: Integer; AValue: TGridPlacementItem);
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>컬렉션을 만듭니다.</summary>
    /// <param name="AOwner">소유 패널.</param>
    constructor Create(AOwner: TPersistent);

    /// <summary>빈 배치 항목을 추가합니다.</summary>
    function  Add: TGridPlacementItem; overload;
    /// <summary>자식과 칸을 한 번에 지정해 추가합니다.</summary>
    /// <param name="AControl">배치할 자식.</param>
    /// <param name="ACol">열(0 기준).</param>
    /// <param name="ARow">행(0 기준).</param>
    /// <param name="AColSpan">가로 병합 칸 수.</param>
    /// <param name="ARowSpan">세로 병합 칸 수.</param>
    /// <returns>추가된 항목.</returns>
    function  Add(AControl: TControl; ACol, ARow: Integer;
      AColSpan: Integer = 1; ARowSpan: Integer = 1): TGridPlacementItem; overload;
    /// <summary>글자 칸을 한 줄로 추가합니다(컨트롤 없이 라벨로 쓰는 칸).</summary>
    /// <param name="ACol">열(0 기준).</param>
    /// <param name="ARow">행(0 기준).</param>
    /// <param name="ACaption">칸에 그릴 글자.</param>
    /// <returns>추가된 항목 — 이어서 색·글꼴을 손볼 수 있습니다.</returns>
    function  AddText(ACol, ARow: Integer; const ACaption: string): TGridPlacementItem;
    /// <summary>
    ///   <b>수치 + 단위</b> 칸을 한 줄로 추가합니다 — 수치는 오른쪽 정렬, 단위는 그 뒤.
    /// </summary>
    /// <param name="ACol">열(0 기준).</param>
    /// <param name="ARow">행(0 기준).</param>
    /// <param name="AValue">수치 글자(예: '104', '1,250').</param>
    /// <param name="AUnits">단위(예: 'mg/dL', '%', '원').</param>
    /// <returns>추가된 항목.</returns>
    function  AddValue(ACol, ARow: Integer; const AValue, AUnits: string): TGridPlacementItem;
    /// <summary>
    ///   그 칸의 <b>글자 항목</b>을 찾습니다(컨트롤이 없는 항목). 없으면 nil.
    /// </summary>
    /// <remarks>
    ///   주의: 한 칸에 <b>항목이 둘</b>일 수 있다 — 글자 한 줄과 그 위에 얄은 단추는
    ///   각각 한 항목이다(<c>ControlAlign</c> 가 <c>gcaFill</c> 이 아닌 때). 그래서 여기는
    ///   <b>컨트롤이 없는</b> 항목만 돌려준다 — 아니면 글자를 단추 항목에 써넣어
    ///   단추 밑에 글자가 깔리는 일이 생긴다.
    /// </remarks>
    /// <param name="ACol">열(0 기준).</param>
    /// <param name="ARow">행(0 기준).</param>
    /// <returns>배치 항목 또는 nil.</returns>
    function  FindByCell(ACol, ARow: Integer): TGridPlacementItem;
    /// <summary>그 자식의 배치 항목을 찾습니다. 없으면 nil.</summary>
    /// <param name="AControl">찾을 자식.</param>
    /// <returns>배치 항목 또는 nil.</returns>
    function  FindByControl(AControl: TControl): TGridPlacementItem;
    /// <summary>이름으로 배치 항목을 찾습니다(대소문자 무시). 없으면 nil.</summary>
    /// <param name="AName">자식의 <c>Name</c>.</param>
    /// <returns>배치 항목 또는 nil.</returns>
    function  FindByName(const AName: string): TGridPlacementItem;

    /// <summary>인덱스로 항목에 접근합니다.</summary>
    property Items[AIndex: Integer]: TGridPlacementItem read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   자식을 <b>행·열 격자</b>에 배치하는 컨테이너. 각 칸의 크기는 절대값·비율·자동 중
  ///   하나로 지정합니다.
  /// </summary>
  TCustomGridPanel = class(TCustomContainer)
  private
    FCellPadding: Integer;
    FColumnCollection: TGridBands;
    FControlCollection: TGridPlacements;
    FFlatCellControls: Boolean;
    FGridLineColor: TColor;
    FGridLines: Boolean;
    FRowCollection: TGridBands;
    FUnitWidth: Integer;

    { 마지막 배치에서 각 칸이 <b>어느 덩어리</b>에 속했는지 — 병합 안쪽 선을 지우는 데 쓴다.
      −1 은 빈 칸. AlignControls 가 채우고 PaintGridLines 가 읽는다(배치가 늘 먼저 돈다). }
    FCellOwner: TArray<Integer>;
    FOwnerCols: Integer;
    FOwnerRows: Integer;
    { 디자인 중 마지막으로 놓아 준 자식 자리 — 디자이너가 자식을 끌었는지(자리가 달라졌는지) 알아본다. }
    FDesignPlaced: TDictionary<TControl, TRect>;

    /// <summary>
    ///   디자인 중 자식을 끌어 놓았으면 놓인 자리(자식 가운데)의 칸으로 배치를 옮긴다 — 그 칸의 다른 자식과는 자리를 바꾼다.
    /// </summary>
    procedure DesignDropChild(AControl: TControl; const AColX, ARowY: TArray<Integer>);
    /// <summary>점이 든 칸(열·행). 격자 밖이면 False.</summary>
    function  DesignCellAt(AX, AY: Integer; out ACol, ARow: Integer): Boolean;

    procedure SetCellPadding(AValue: Integer);
    procedure SetColumnCollection(AValue: TGridBands);
    procedure SetFlatCellControls(AValue: Boolean);
    procedure SetControlCollection(AValue: TGridPlacements);
    procedure SetGridLineColor(AValue: TColor);
    procedure SetGridLines(AValue: Boolean);
    procedure SetUnitWidth(AValue: Integer);
    /// <summary>자식의 배치 정보를 컬렉션에 반영한다(없으면 항목을 만든다).</summary>
    procedure SetPlacement(const AValue: TGridPlacement);
    procedure SetRowCollection(AValue: TGridBands);
    /// <summary>자식이 붙거나 떨어질 때 VCL 이 보내는 통지.</summary>
    procedure CMControlChange(var AMsg: TCMControlChange); message CM_CONTROLCHANGE;
    function  IsControlCollectionStored: Boolean;
  protected
    /// <summary>디자인 중 글 칸(컨트롤 없이 글만 있는 배치) → 그 배치.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    /// <summary>디자인 중 글 칸을 끌어 놓은 칸으로 옮긴다(그 칸의 배치와 자리를 바꾼다).</summary>
    procedure DesignDropItem(AItem: TPersistent; AX, AY: Integer); override;
    { 주의: private 이었던 것을 protected 로 올린다 — 파생(TLayoutPanel)이 <b>같은</b> 배치
      규칙으로 칸 좌표를 구해야 한다. 규칙을 두 벌 두면 한쪽만 고쳐지는 날이 온다. }
    function  CalcBandSizes(ABands: TGridBands; ATotal: Integer): TArray<Integer>;
    function  PlacementOf(AControl: TControl): TGridPlacement;
    procedure AlignControls(AControl: TControl; var ARect: TRect); override;
    /// <summary>자식이 붙고 떨어질 때 — 디자인타임에서는 배치 항목을 함께 만들고 지운다.</summary>
    /// <remarks>
    ///   주의: 디자이너에서 컨트롤을 끌어다 놓는 순간 항목이 생겨야 <b>오브젝트 인스펙터에서
    ///   칸을 지정</b>할 수 있다. 항목이 없으면 그 자식은 자동 흐름으로만 들어가고,
    ///   칸을 지정할 방법이 코드밖에 없다(이 컨트롤이 오래 그런 상태였다).
    ///   런타임에는 만들지 않는다 — 코드로 놓는 쪽은 <see cref="SetCell"/> 이 항목을 만든다.
    /// </remarks>
    /// <param name="AControl">붙거나 떨어진 자식.</param>
    /// <param name="AInserting">True 면 붙는 중.</param>
    procedure ChangeChild(AControl: TControl; AInserting: Boolean);
    /// <summary>
    ///   <c>.dfm</c> 을 다 읽은 뒤 이름으로 저장된 배치를 실제 컨트롤로 되살린다.
    /// </summary>
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    /// <summary>배경·칸 글자·칸 경계선을 한 번의 D2D 세션에서 그린다.</summary>
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>
    ///   그 자식이 앉은 <b>칸의 바탕색</b>을 돌려준다 — 칸마다 색이 다르기 때문이다.
    /// </summary>
    /// <remarks>
    ///   주의: 이것이 없으면 짙은 칸 위에 얹은 둥근 컨트롤의 <b>모서리만 패널 바탕색</b>으로
    ///   메워져 네 귀퉁이가 밝게 뜬다. 자식은 자기 뒤가 무슨 색인지 부모에게 묻는데,
    ///   격자는 <b>자리마다 다른 색</b>이라 한 색으로 답할 수 없다.
    /// </remarks>
    /// <param name="AChild">묻는 자식.</param>
    /// <returns>그 칸의 바탕색. 칸에 색이 없으면 패널의 배경색.</returns>
    function  PaintedBgColorFor(AChild: TControl): TColor; override;
    /// <summary><c>BackColor</c> 가 지정된 칸의 바탕을 칠한다(컨트롤이 든 칸도 포함).</summary>
    procedure PaintCellBackgrounds;
    /// <summary>컨트롤이 없는 칸의 <c>Caption</c> 을 그린다 — 칸을 라벨로 쓰는 길.</summary>
    procedure PaintCaptions;
    /// <summary>그 항목의 글꼴을 캔버스에 건다(비어 있는 값은 패널 <c>Font</c> 로 채운다).</summary>
    /// <param name="AItem">글꼴을 가져올 항목.</param>
    procedure ApplyItemFont(AItem: TGridPlacementItem);
    /// <summary>열마다 <b>가장 긴 단위</b>의 폭을 잰다 — 수치 오른쪽에 비워 둘 자리.</summary>
    /// <returns>열 인덱스별 단위 폭(px). 단위가 없는 열은 0.</returns>
    function  MeasureUnitGutters: TArray<Integer>;
    /// <summary>칸 경계선을 그린다(<see cref="GridLines"/> 가 켜졌을 때만).</summary>
    procedure PaintGridLines;
    /// <summary>
    ///   창 핸들이 생긴 뒤 배치를 한 번 더 돌린다.
    /// </summary>
    /// <remarks>
    ///   주의: <b><c>Loaded</c> 에서 부른 <c>Realign</c> 은 아무 일도 하지 않는다.</b>
    ///   VCL 의 <c>TWinControl.AlignControl</c> 이 <c>not HandleAllocated</c> 면 그냥
    ///   빠져나가기 때문이다. 이 패널은 크기가 <c>.dfm</c> 에 고정돼 있어 그 뒤로 크기가
    ///   바뀌는 일도 없으니, <b>배치가 영영 한 번도 돌지 않는다</b> — 자식이 디자인 시절
    ///   좌표에 그대로 남는다.
    /// </remarks>
    procedure CreateWnd; override;
    /// <summary>이름으로 저장된 배치를 지금 폼의 컨트롤과 다시 잇는다.</summary>
    procedure ResolvePlacements;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   컬렉션 변경 시 호출되어 자식을 재배치하고 다시 그립니다.
    /// </summary>
    procedure BandChanged;

    /// <summary>
    ///   자식을 <b>여러 칸에 걸치게</b> 합니다(셀 병합). 위치는 여전히 행 우선 흐름으로 정합니다.
    /// </summary>
    /// <remarks>
    ///   주의: 이것으로 <b>비정형 그리드</b>를 만든다 — 지정하지 않은 자식은 한 칸씩 순서대로 들어간다.
    /// </remarks>
    /// <param name="AControl">대상 자식.</param>
    /// <param name="AColSpan">가로로 합칠 칸 수(1 이상).</param>
    /// <param name="ARowSpan">세로로 합칠 칸 수(1 이상).</param>
    procedure SetSpan(AControl: TControl; AColSpan, ARowSpan: Integer);
    /// <summary>자식을 지정한 칸에 고정하고(선택적으로) 병합합니다.</summary>
    /// <param name="AControl">대상 자식.</param>
    /// <param name="ACol">열 인덱스(0 기준).</param>
    /// <param name="ARow">행 인덱스(0 기준).</param>
    /// <param name="AColSpan">가로로 합칠 칸 수(기본 1).</param>
    /// <param name="ARowSpan">세로로 합칠 칸 수(기본 1).</param>
    procedure SetCell(AControl: TControl; ACol, ARow: Integer;
      AColSpan: Integer = 1; ARowSpan: Integer = 1);
    /// <summary>
    ///   그 칸의 <b>글자를 넣거나 바꿉니다</b> — 없으면 만들고, 있으면 글자만 갈아 끼웁니다.
    /// </summary>
    /// <remarks>
    ///   라벨을 수백 개 놓는 화면을 위한 지름길이다. 처음 한 번과 갱신할 때가
    ///   <b>같은 호출</b>이라, 「처음이면 Add 아니면 Caption」 분기를 호출측에 두지 않는다.
    ///   <para>주의: <b>인자는 열·행 순서다</b>(<c>ACol, ARow</c>) — 이 컴포넌트의 다른 멤버
    ///   (<c>SetCell</c>·<c>CellRect</c>·<c>AddText</c>)와 같고, VCL <c>TStringGrid.Cells[ACol, ARow]</c>
    ///   와도 같다. 둘 다 <c>Integer</c> 라 <b>바꿔 넣어도 컴파일된다</b> — 순서를 한 벌로
    ///   묶어 두는 것이 그것을 막는 유일한 방법이다.</para>
    /// </remarks>
    /// <param name="ACol">열 인덱스(0 기준).</param>
    /// <param name="ARow">행 인덱스(0 기준).</param>
    /// <param name="AText">칸에 그릴 글자.</param>
    /// <returns>그 칸의 배치 항목 — 이어서 색·글꼴·정렬을 손볼 수 있습니다.</returns>
    /// <example>
    ///   <code>
    ///   Grid.SetLabel(0, 0, '환자명');
    ///   Grid.SetLabel(1, 0, '%s (%d세)', [LName, LAge]);
    ///   Grid.SetLabel(0, 1, '합계').FontStyle := [fsBold];
    ///   </code>
    /// </example>
    function  SetLabel(ACol, ARow: Integer; const AText: string): TGridPlacementItem; overload;
    /// <summary>
    ///   서식으로 칸 글자를 넣거나 바꿉니다 — <c>Format(AFormat, AArgs)</c> 결과를 씁니다.
    /// </summary>
    /// <param name="ACol">열 인덱스(0 기준).</param>
    /// <param name="ARow">행 인덱스(0 기준).</param>
    /// <param name="AFormat">서식 문자열.</param>
    /// <param name="AArgs">서식 인자.</param>
    /// <returns>그 칸의 배치 항목.</returns>
    /// <exception cref="EConvertError">서식과 인자가 맞지 않으면 발생합니다.</exception>
    function  SetLabel(ACol, ARow: Integer; const AFormat: string;
      const AArgs: array of const): TGridPlacementItem; overload;
    /// <summary>
    ///   그 칸을 <b>수치 + 단위</b> 칸으로 넣거나 바꿉니다 — <c>SetLabel</c> 의 수치 판.
    /// </summary>
    /// <remarks>
    ///   수치는 오른쪽 정렬되고 단위는 그 뒤에 붙는다. 단위 자리 폭은 열 전체가 같아
    ///   <c>'%'</c> 든 <c>'mmol/L'</c> 든 숫자 끝이 한 줄로 선다(<see cref="UnitWidth"/>).
    /// </remarks>
    /// <param name="ACol">열 인덱스(0 기준).</param>
    /// <param name="ARow">행 인덱스(0 기준).</param>
    /// <param name="AValue">수치 글자.</param>
    /// <param name="AUnits">단위.</param>
    /// <returns>그 칸의 배치 항목.</returns>
    function  SetValue(ACol, ARow: Integer; const AValue, AUnits: string): TGridPlacementItem;
    /// <summary>모든 셀 배치 지정을 지웁니다 — 자식이 다시 한 칸씩 순서대로 흐릅니다.</summary>
    procedure ClearPlacements;
    /// <summary>
    ///   그 칸이 차지하는 사각형(클라이언트 좌표). 밴드가 없거나 범위를 벗어나면 빈 사각형.
    /// </summary>
    /// <param name="ACol">열 인덱스(0 기준).</param>
    /// <param name="ARow">행 인덱스(0 기준).</param>
    /// <remarks>주의: 배치(<c>AlignControls</c>)와 <b>같은 계산</b>을 쓴다 — 안내선과 실제 자리가
    ///   어긋나지 않도록 한 곳에서 낸다.</remarks>
    function  CellRect(ACol, ARow: Integer): TRect; overload;
    /// <summary>
    ///   병합까지 셈한 칸 사각형 — <c>ACol..ACol+AColSpan-1</c>, <c>ARow..ARow+ARowSpan-1</c>.
    /// </summary>
    /// <param name="ACol">시작 열(0 기준).</param>
    /// <param name="ARow">시작 행(0 기준).</param>
    /// <param name="AColSpan">가로 병합 칸 수(1 이상).</param>
    /// <param name="ARowSpan">세로 병합 칸 수(1 이상).</param>
    /// <returns>클라이언트 좌표 사각형. 범위를 벗어나면 빈 사각형.</returns>
    function  CellRect(ACol, ARow, AColSpan, ARowSpan: Integer): TRect; overload;


  published
    { 상속 프로퍼티 재노출 — public 이 아니라 published 여야 오브젝트 인스펙터에 보이고
      .dfm 에 저장된다. }
    property Align;
    property AlignWithMargins;
    property Anchors;
    property Color;
    property Constraints;
    property Enabled;
    property Font;
    property Height;
    property Hint;
    property Margins;
    property Padding;
    property ParentShowHint;
    property ShowHint;
    property Visible;
    property Width;
    property OnClick;
    property OnMouseDown;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseMove;
    property OnMouseUp;
    property OnResize;
    /// <summary>열 정의 컬렉션. gssPercent/gssAbsolute/gssAuto 조합으로 열 너비를 결정합니다.</summary>
    property ColumnCollection: TGridBands read FColumnCollection write SetColumnCollection;
    /// <summary>행 정의 컬렉션. gssPercent/gssAbsolute/gssAuto 조합으로 행 높이를 결정합니다.</summary>
    property RowCollection: TGridBands read FRowCollection write SetRowCollection;
    /// <summary>
    ///   자식이 어느 칸에 들어갈지 — <b>폼 디자이너에서 편집되고 <c>.dfm</c> 에 저장됩니다</b>.
    /// </summary>
    /// <remarks>
    ///   주의: 디자이너에서 자식을 얹으면 항목이 자동으로 생깁니다. 항목의 <c>Col</c>/<c>Row</c> 를
    ///   −1 로 두면 그 자식은 <b>빈 칸으로 흘러</b> 들어갑니다.
    ///   <para>코드에서는 <see cref="SetCell"/>·<see cref="SetSpan"/> 이 같은 컬렉션을 고칩니다 —
    ///   두 길이 <b>한 저장소</b>를 본다는 것이 요점입니다.</para>
    /// </remarks>
    property ControlCollection: TGridPlacements read FControlCollection write SetControlCollection stored IsControlCollectionStored;
    /// <summary>칸 경계선을 그릴지(기본 False).</summary>
    /// <remarks>
    ///   주의: <b>병합된 덩어리 안쪽에는 선을 긋지 않습니다</b> — 합친 칸이 하나로 보여야
    ///   합친 것이다. 바깥 테두리와 덩어리 경계만 남습니다.
    /// </remarks>
    property GridLines: Boolean read FGridLines write SetGridLines default False;
    /// <summary>칸 경계선 색. <c>clNone</c> 이면 테마의 <c>border</c> 를 씁니다.</summary>
    property GridLineColor: TColor read FGridLineColor write SetGridLineColor default clNone;
    /// <summary>
    ///   칸 안쪽 여백(96DPI 논리 px). 글자와 자식 컨트롤이 이만큼 안으로 들어갑니다.
    /// </summary>
    /// <remarks>
    ///   주의: 칸 경계선과 내용이 맞붙으면 표가 답답해 보인다. 여백은 <b>칸마다</b> 적용되므로
    ///   컨트롤을 넣든 글자를 쓰든 같은 자리에서 시작한다.
    /// </remarks>
    property CellPadding: Integer read FCellPadding write SetCellPadding default 3;
    /// <summary>
    ///   칸에 넣은 자식의 <b>자체 테두리를 지울지</b>(기본 True).
    /// </summary>
    /// <remarks>
    ///   주의: 칸 경계선 안에 컨트롤 테두리가 또 있으면 선이 두 겹으로 보인다. 칸에 들어간
    ///   <see cref="Vcl.Controls.TBorderedControl"/> 파생의 <c>Border.Visible</c> 을 끈다.
    ///   <para>주의: <b>디자인타임에는 건드리지 않는다</b> — 자식의 프로퍼티를 바꾸면 그 값이
    ///   <c>.dfm</c> 에 저장돼, 나중에 이 옵션을 꺼도 테두리가 돌아오지 않는다.</para>
    /// </remarks>
    property FlatCellControls: Boolean read FFlatCellControls write SetFlatCellControls default True;
    /// <summary>
    ///   <c>gckValue</c> 칸에서 <b>단위가 차지할 폭</b>(96DPI 논리 px). 0(기본)이면
    ///   그 열의 가장 긴 단위를 재서 자동으로 정합니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>자동이 늘 좋은 것은 아니다.</b> 열마다 잰 폭이 다르면 <b>열끼리</b> 숫자 끝이
    ///   어긋나 보이고, 값이 바뀌어 긴 단위가 사라지면 그 열만 폭이 줄어 화면이 움찔한다.
    ///   여러 열을 나란히 놓거나 값이 자주 바뀌는 화면에서는 <b>고정 폭</b>을 주십시오.
    ///   <para>지정한 폭보다 단위가 길면 그 단위는 잘립니다 — 가장 긴 단위에 맞춰 잡으십시오.</para>
    /// </remarks>
    property UnitWidth: Integer read FUnitWidth write SetUnitWidth default 0;
  end;

  [ComponentPlatforms(pfidWindows)]
  TGridPanel = class(TCustomGridPanel)
  end;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

{$REGION 'TGridBand'}


constructor TGridBand.Create(ACollection: TCollection);
begin
  inherited;

  FSizeStyle := gssPercent;
  FValue     := 50.0;
end;

procedure TGridBand.SetSizeStyle(AValue: TGridSizeStyle);
begin
  if FSizeStyle <> AValue then
  begin
    FSizeStyle := AValue;
    Changed(False);
  end;
end;

procedure TGridBand.SetValue(AValue: Double);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FValue <> AValue then
  begin
    FValue := AValue;
    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TGridBands'}

constructor TGridBands.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TGridBand);
end;

procedure TGridBands.Update(AItem: TCollectionItem);
begin
  inherited;

  if Owner is TCustomGridPanel then
  begin
    (Owner as TCustomGridPanel).BandChanged;
  end;
end;

function TGridBands.Add: TGridBand;
begin
  Result := TGridBand(inherited Add);
end;

function TGridBands.Add(AValue: Double; ASizeStyle: TGridSizeStyle): TGridBand;
begin
  Result := Add;
  { 스타일을 먼저 정한다 — Value 세터가 스타일에 따라 값을 클램프하는 경우를 대비. }
  Result.SizeStyle := ASizeStyle;
  Result.Value := AValue;
end;

procedure TGridBands.SetBands(const AValues: array of Double; ASizeStyle: TGridSizeStyle);
begin
  if Length(AValues) = 0 then
  begin
    Exit;
  end;

  { 밴드마다 Update → 재배치가 도는 것을 막는다. }
  BeginUpdate;
  try
    Clear;
    for var I := Low(AValues) to High(AValues) do
    begin
      Add(AValues[I], ASizeStyle);
    end;
  finally
    EndUpdate;
  end;
end;

function TGridBands.GetItem(AIndex: Integer): TGridBand;
begin
  Result := TGridBand(inherited GetItem(AIndex));
end;

procedure TGridBands.SetItem(AIndex: Integer; AValue: TGridBand);
begin
  inherited SetItem(AIndex, AValue);
end;

{$ENDREGION}

{$REGION 'TGridPlacementItem'}

constructor TGridPlacementItem.Create(ACollection: TCollection);
begin
  inherited;

  { 기본은 <b>자동 흐름</b> — 항목만 생기고 칸을 안 정한 자식은 항목이 없는 자식과 똑같이 놓인다. }
  FCol := -1;
  FRow := -1;
  FColSpan := 1;
  FRowSpan := 1;
  FTextColor := clNone;
  FBackColor := clNone;
end;

procedure TGridPlacementItem.Assign(ASource: TPersistent);
begin
  if ASource is TGridPlacementItem then
  begin
    var LSrc := TGridPlacementItem(ASource);
    FControlName := LSrc.FControlName;
    FControl := LSrc.FControl;
    FControlAlign := LSrc.FControlAlign;
    FCaption := LSrc.FCaption;
    FCellKind := LSrc.FCellKind;
    FUnits := LSrc.FUnits;
    FAlignment := LSrc.FAlignment;
    FTextColor := LSrc.FTextColor;
    FBackColor := LSrc.FBackColor;
    FFontName := LSrc.FFontName;
    FFontSize := LSrc.FFontSize;
    FFontStyle := LSrc.FFontStyle;
    FCol := LSrc.FCol;
    FRow := LSrc.FRow;
    FColSpan := LSrc.FColSpan;
    FRowSpan := LSrc.FRowSpan;
    Changed(False);

    Exit;
  end;

  inherited;
end;

function TGridPlacementItem.GetDisplayName: string;
begin
  { 컨트롤이 없으면 글자가 그 칸의 정체다 — 목록에서 무엇인지 바로 보이게. }
  var LName := FControlName;
  if (LName = '') and (FCaption <> '') then
  begin
    LName := '"' + FCaption + '"';
  end;

  if LName = '' then
  begin
    LName := '(빈 칸)';
  end;

  if (FCol < 0) or (FRow < 0) then
  begin
    Result := Format('%s — 자동', [LName]);

    Exit;
  end;

  Result := Format('%s — %d행 %d열', [LName, FRow, FCol]);
  if (FColSpan > 1) or (FRowSpan > 1) then
  begin
    Result := Result + Format(' (%dx%d)', [FRowSpan, FColSpan]);
  end;
end;

procedure TGridPlacementItem.SetAlignment(AValue: TAlignment);
begin
  if FAlignment <> AValue then
  begin
    FAlignment := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetCellKind(AValue: TGridCellKind);
begin
  if FCellKind <> AValue then
  begin
    FCellKind := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetControlAlign(AValue: TGridContentAlign);
begin
  if FControlAlign <> AValue then
  begin
    FControlAlign := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetUnits(const AValue: string);
begin
  if FUnits <> AValue then
  begin
    FUnits := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetBackColor(AValue: TColor);
begin
  if FBackColor <> AValue then
  begin
    FBackColor := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetFontName(const AValue: string);
begin
  if FFontName <> AValue then
  begin
    FFontName := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetFontSize(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FFontSize <> AValue then
  begin
    FFontSize := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetFontStyle(AValue: TFontStyles);
begin
  if FFontStyle <> AValue then
  begin
    FFontStyle := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetTextColor(AValue: TColor);
begin
  if FTextColor <> AValue then
  begin
    FTextColor := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetCol(AValue: Integer);
begin
  if FCol <> AValue then
  begin
    FCol := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetColSpan(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FColSpan <> AValue then
  begin
    FColSpan := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetControl(AValue: TControl);
begin
  if FControl = AValue then
  begin
    Exit;
  end;

  FControl := AValue;

  if Assigned(FControl) then
  begin
    { 주의: <b>통지를 받겠다고 등록해야 Notification 이 온다.</b> 폼에 얹은 컨트롤의 Owner 는
      대개 <b>폼</b>이고 이 패널은 Parent 일 뿐이다 — Owner 가 아니면 그 컨트롤이 해제돼도
      이쪽으로 통지가 오지 않아, 항목에 해제된 포인터가 남는다.
      주의: FreeNotification 은 여러 번 불러도 안전하다(중복 등록하지 않는다). }
    if Collection.Owner is TComponent then
    begin
      FControl.FreeNotification(TComponent(Collection.Owner));
    end;

    { 이름이 있으면 저장용 이름도 함께 맞춘다 — 코드로 붙였다가 폼을 저장해도 이어진다. }
    if FControl.Name <> '' then
    begin
      FControlName := FControl.Name;
    end;
  end;

  Changed(False);
end;

procedure TGridPlacementItem.SetControlName(const AValue: string);
begin
  if FControlName = AValue then
  begin
    Exit;
  end;

  FControlName := AValue;

  { 이름이 바뀌면 붙들고 있던 컨트롤은 더 이상 그 이름이 아니다 — 다시 풀게 둔다. }
  FControl := nil;
  Changed(False);
end;

procedure TGridPlacementItem.SetRow(AValue: Integer);
begin
  if FRow <> AValue then
  begin
    FRow := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetRowSpan(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FRowSpan <> AValue then
  begin
    FRowSpan := AValue;
    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TGridPlacements'}

constructor TGridPlacements.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TGridPlacementItem);
end;

function TGridPlacements.Add: TGridPlacementItem;
begin
  Result := TGridPlacementItem(inherited Add);
end;

function TGridPlacements.Add(AControl: TControl; ACol, ARow: Integer;
  AColSpan, ARowSpan: Integer): TGridPlacementItem;
begin
  Result := Add;
  Result.Control := AControl;
  Result.Col := ACol;
  Result.Row := ARow;
  Result.ColSpan := AColSpan;
  Result.RowSpan := ARowSpan;
end;

function TGridPlacements.AddText(ACol, ARow: Integer;
  const ACaption: string): TGridPlacementItem;
begin
  Result := Add(nil, ACol, ARow);
  Result.Caption := ACaption;
end;

function TGridPlacements.AddValue(ACol, ARow: Integer;
  const AValue, AUnits: string): TGridPlacementItem;
begin
  Result := Add(nil, ACol, ARow);
  Result.Caption := AValue;
  Result.Units := AUnits;
  Result.CellKind := gckValue;
end;

function TGridPlacements.FindByCell(ACol, ARow: Integer): TGridPlacementItem;
begin
  for var I := 0 to Count - 1 do
  begin
    var LItem := Items[I];
    if (LItem.Control = nil) and (LItem.Col = ACol) and (LItem.Row = ARow) then
    begin
      Exit(LItem);
    end;
  end;

  Result := nil;
end;

function TGridPlacements.FindByControl(AControl: TControl): TGridPlacementItem;
begin
  Result := nil;
  if AControl = nil then
  begin
    Exit;
  end;

  for var I := 0 to Count - 1 do
  begin
    if Items[I].Control = AControl then
    begin
      Exit(Items[I]);
    end;
  end;

  { 아직 이름을 풀지 못한 항목도 이 자식의 것일 수 있다(.dfm 로드 직후). }
  if AControl.Name <> '' then
  begin
    Result := FindByName(AControl.Name);
  end;
end;

function TGridPlacements.FindByName(const AName: string): TGridPlacementItem;
begin
  Result := nil;
  if AName = '' then
  begin
    Exit;
  end;

  for var I := 0 to Count - 1 do
  begin
    if SameText(Items[I].ControlName, AName) then
    begin
      Exit(Items[I]);
    end;
  end;
end;

function TGridPlacements.GetItem(AIndex: Integer): TGridPlacementItem;
begin
  Result := TGridPlacementItem(inherited Items[AIndex]);
end;

procedure TGridPlacements.SetItem(AIndex: Integer; AValue: TGridPlacementItem);
begin
  inherited SetItem(AIndex, AValue);
end;

procedure TGridPlacements.Update(AItem: TCollectionItem);
begin
  inherited;

  if Owner is TCustomGridPanel then
  begin
    TCustomGridPanel(Owner).BandChanged;
  end;
end;

{$ENDREGION}

{$REGION 'TGridPanel'}

function TCustomGridPanel.IsControlCollectionStored: Boolean;
begin
  Result := ControlCollection.Count > 0;
end;

constructor TCustomGridPanel.Create(AOwner: TComponent);
begin
  inherited;

  FColumnCollection  := TGridBands.Create(Self);
  FControlCollection := TGridPlacements.Create(Self);
  FRowCollection     := TGridBands.Create(Self);
  FGridLineColor     := clNone;
  FCellPadding       := 3;
  FFlatCellControls  := True;

  { 기본 2열 × 1행 }
  FColumnCollection.Add;
  FColumnCollection.Add;
  FRowCollection.Add;
  FRowCollection[0].SizeStyle := gssPercent;
  FRowCollection[0].Value     := 100.0;

  Width  := 185;
  Height := 105;
end;

destructor TCustomGridPanel.Destroy;
begin
  FreeAndNil(FDesignPlaced);
  FreeAndNil(FControlCollection);
  FreeAndNil(FColumnCollection);
  FreeAndNil(FRowCollection);
  inherited;
end;

procedure TCustomGridPanel.BandChanged;
begin
  Realign;
  Invalidate;
end;

function TCustomGridPanel.CalcBandSizes(ABands: TGridBands; ATotal: Integer): TArray<Integer>;
var
  LN: Integer;
  LFixed: Integer;
  LPctSum: Double;
  LAutoCount: Integer;
  LRemain: Integer;
  LIdx: Integer;
begin
  LN := ABands.Count;
  if LN = 0 then
  begin
    Exit(nil);
  end;

  SetLength(Result, LN);

  LFixed     := 0;
  LPctSum    := 0;
  LAutoCount := 0;

  { 1차 패스: 절댓값 먼저, 백분율/auto 합산 }
  for var I := 0 to LN - 1 do
  begin
    var LBand := ABands[I];
    if LBand.SizeStyle = gssAbsolute then
    begin
      Result[I] := MulDiv(Round(LBand.Value), CurrentPPI, 96);
      Inc(LFixed, Result[I]);
    end
    else
    if LBand.SizeStyle = gssPercent then
    begin
      LPctSum := LPctSum + LBand.Value;
    end
    else
    begin
      Inc(LAutoCount);
    end;
  end;

  LRemain := Max(0, ATotal - LFixed);

  { 2차 패스: 백분율 — 마지막 percent 밴드에 잔여 보정으로 합계가 정확히 LRemain이 되도록 }
  var LLastPctIdx := -1;
  for var I := 0 to LN - 1 do
  begin
    if ABands[I].SizeStyle = gssPercent then
    begin
      LLastPctIdx := I;
    end;
  end;

  var LPctAssigned := 0;
  for var I := 0 to LN - 1 do
  begin
    if ABands[I].SizeStyle = gssPercent then
    begin
      if LPctSum > 0 then
      begin
        if I = LLastPctIdx then
        begin
          Result[I] := LRemain - LPctAssigned;
        end
        else
        begin
          Result[I] := Round(LRemain * (ABands[I].Value / LPctSum));
          Inc(LPctAssigned, Result[I]);
        end;
      end
      else
      begin
        Result[I] := 0;
      end;
    end;
  end;

  { 3차 패스: auto — 남은 공간 균등분배 }
  if LAutoCount > 0 then
  begin
    var LPctUsed := 0;
    for var I := 0 to LN - 1 do
    begin
      if ABands[I].SizeStyle = gssPercent then
      begin
        Inc(LPctUsed, Result[I]);
      end;
    end;

    var LAutoRemain := Max(0, LRemain - LPctUsed);
    var LAutoSize   := LAutoRemain div LAutoCount;

    LIdx := 0;
    for var I := 0 to LN - 1 do
    begin
      if ABands[I].SizeStyle = gssAuto then
      begin
        if LIdx < LAutoCount - 1 then
          Result[I] := LAutoSize
        else
          Result[I] := LAutoRemain - LAutoSize * (LAutoCount - 1);

        Inc(LIdx);
      end;
    end;
  end;
end;

function TCustomGridPanel.PlacementOf(AControl: TControl): TGridPlacement;
begin
  { 지정이 없으면 한 칸짜리로 순서대로 흘러 들어간다. }
  Result := Default(TGridPlacement);
  Result.Control := AControl;
  Result.Col := -1;
  Result.Row := -1;
  Result.ColSpan := 1;
  Result.RowSpan := 1;

  var LItem := FControlCollection.FindByControl(AControl);
  if LItem = nil then
  begin
    Exit;
  end;

  Result.Col := LItem.Col;
  Result.Row := LItem.Row;
  Result.ColSpan := LItem.ColSpan;
  Result.RowSpan := LItem.RowSpan;
end;

procedure TCustomGridPanel.SetPlacement(const AValue: TGridPlacement);
begin
  if AValue.Control = nil then
  begin
    Exit;
  end;

  var LItem := FControlCollection.FindByControl(AValue.Control);
  if LItem = nil then
  begin
    LItem := FControlCollection.Add;
  end;

  { Control 세터가 FreeNotification 등록과 이름 동기화를 함께 한다. }
  LItem.Control := AValue.Control;
  LItem.Col := AValue.Col;
  LItem.Row := AValue.Row;
  LItem.ColSpan := AValue.ColSpan;
  LItem.RowSpan := AValue.RowSpan;
end;

procedure TCustomGridPanel.SetControlCollection(AValue: TGridPlacements);
begin
  FControlCollection.Assign(AValue);
end;

procedure TCustomGridPanel.SetCellPadding(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FCellPadding <> AValue then
  begin
    FCellPadding := AValue;
    BandChanged;
  end;
end;

procedure TCustomGridPanel.SetFlatCellControls(AValue: Boolean);
begin
  if FFlatCellControls <> AValue then
  begin
    FFlatCellControls := AValue;
    BandChanged;
  end;
end;

procedure TCustomGridPanel.SetGridLineColor(AValue: TColor);
begin
  if FGridLineColor <> AValue then
  begin
    FGridLineColor := AValue;
    Invalidate;
  end;
end;

procedure TCustomGridPanel.SetGridLines(AValue: Boolean);
begin
  if FGridLines <> AValue then
  begin
    FGridLines := AValue;
    Invalidate;
  end;
end;

procedure TCustomGridPanel.SetUnitWidth(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FUnitWidth <> AValue then
  begin
    FUnitWidth := AValue;
    Invalidate;
  end;
end;

procedure TCustomGridPanel.CMControlChange(var AMsg: TCMControlChange);
begin
  inherited;

  ChangeChild(AMsg.Control, AMsg.Inserting);
end;

procedure TCustomGridPanel.ChangeChild(AControl: TControl; AInserting: Boolean);
begin
  if not (csDesigning in ComponentState) or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  if AInserting then
  begin
    if FControlCollection.FindByControl(AControl) = nil then
    begin
      FControlCollection.Add.Control := AControl;
    end;

    Exit;
  end;

  var LItem := FControlCollection.FindByControl(AControl);
  if Assigned(LItem) then
  begin
    LItem.Free;
  end;
end;

procedure TCustomGridPanel.Loaded;
begin
  inherited;

  ResolvePlacements;
  BandChanged;
end;

procedure TCustomGridPanel.CreateWnd;
begin
  inherited;

  { 이름으로 저장된 배치가 아직 안 풀렸으면 여기서 한 번 더 — 자식이 이 시점에는 다 있다. }
  ResolvePlacements;
  Realign;
end;

procedure TCustomGridPanel.ResolvePlacements;
begin
  for var I := 0 to FControlCollection.Count - 1 do
  begin
    var LItem := FControlCollection[I];
    if Assigned(LItem.Control) or (LItem.ControlName = '') then
    begin
      Continue;
    end;

    { 주의: <b>자식 중에서만</b> 찾는다. 폼 전체에서 이름으로 찾으면 이 패널 밖의 컨트롤을
      끌어와 배치하려 들 수 있다 — 배치는 자기 자식에게만 뜻이 있다. }
    for var K := 0 to ControlCount - 1 do
    begin
      if SameText(Controls[K].Name, LItem.ControlName) then
      begin
        LItem.Control := Controls[K];
        Break;
      end;
    end;
  end;
end;

procedure TCustomGridPanel.SetSpan(AControl: TControl; AColSpan, ARowSpan: Integer);
begin
  if AControl = nil then
  begin
    Exit;
  end;

  var LPlace := PlacementOf(AControl);
  LPlace.ColSpan := Max(1, AColSpan);
  LPlace.RowSpan := Max(1, ARowSpan);
  SetPlacement(LPlace);
end;

function TCustomGridPanel.SetLabel(ACol, ARow: Integer; const AText: string): TGridPlacementItem;
begin
  Result := FControlCollection.FindByCell(ACol, ARow);
  if Assigned(Result) then
  begin
    Result.Caption := AText;
    Exit;
  end;

  Result := FControlCollection.AddText(ACol, ARow, AText);
end;

function TCustomGridPanel.SetLabel(ACol, ARow: Integer; const AFormat: string;
  const AArgs: array of const): TGridPlacementItem;
begin
  Result := SetLabel(ACol, ARow, Format(AFormat, AArgs));
end;

function TCustomGridPanel.SetValue(ACol, ARow: Integer; const AValue, AUnits: string): TGridPlacementItem;
begin
  Result := FControlCollection.FindByCell(ACol, ARow);
  if not Assigned(Result) then
  begin
    Result := FControlCollection.AddValue(ACol, ARow, AValue, AUnits);
    Exit;
  end;

  { 이미 글자 칸이던 자리도 수치 칸으로 바뀐다 — 종류를 함께 세워야 단위가 그려진다. }
  Result.CellKind := gckValue;
  Result.Caption := AValue;
  Result.Units := AUnits;
end;

procedure TCustomGridPanel.SetCell(AControl: TControl; ACol, ARow: Integer;
  AColSpan, ARowSpan: Integer);
begin
  if AControl = nil then
  begin
    Exit;
  end;

  var LPlace := PlacementOf(AControl);
  LPlace.Col := Max(0, ACol);
  LPlace.Row := Max(0, ARow);
  LPlace.ColSpan := Max(1, AColSpan);
  LPlace.RowSpan := Max(1, ARowSpan);
  SetPlacement(LPlace);
end;

procedure TCustomGridPanel.ClearPlacements;
begin
  if FControlCollection.Count = 0 then
  begin
    Exit;
  end;

  FControlCollection.Clear;
  BandChanged;
end;

procedure TCustomGridPanel.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  { 배치 항목은 컨트롤 참조를 들고 있다 — 자식이 사라지면 함께 지운다. }
  if (AOperation = opRemove) and (FControlCollection <> nil) and (AComponent is TControl) then
  begin
    if Assigned(FDesignPlaced) then
    begin
      FDesignPlaced.Remove(TControl(AComponent));
    end;

    for var I := FControlCollection.Count - 1 downto 0 do
    begin
      if FControlCollection[I].Control = AComponent then
      begin
        FControlCollection[I].Free;
      end;
    end;
  end;
end;

procedure TCustomGridPanel.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 주의: <b><c>inherited</c> 를 부르면 안 된다</b> — 베이스의 <c>Paint</c> 는
    <c>BeginD2DPaint</c> 로 열고 <b><c>EndDraw</c> 로 닫는다</b>. 그 뒤에 그린 것은
    세션 밖이라 <b>조용히 버려진다</b>(선도 글자도 나오지 않고 오류도 없다 — 실측).
    베이스가 하던 일(<c>DrawContainerFrame</c>)을 이 세션 안에서 직접 한다. }

  DrawContainerFrame(D2D);

  { 배경 → 글자 → 선. 배경이 글자를 덮지 않고, 선이 배경 위에 남는 순서다. }
  PaintCellBackgrounds;
  PaintCaptions;
  PaintGridLines;
end;

procedure TCustomGridPanel.PaintGridLines;
begin
  if not FGridLines then
  begin
    Exit;
  end;

  { 주의: 배치와 <b>같은 계산</b>을 쓴다 — 선을 따로 계산하면 반올림 한 픽셀 때문에
    컨트롤 가장자리와 선이 어긋난다(CellRect 주석과 같은 이유). }
  var LColWidths := CalcBandSizes(FColumnCollection, ClientWidth - Padding.Left - Padding.Right);
  var LRowHeights := CalcBandSizes(FRowCollection, ClientHeight - Padding.Top - Padding.Bottom);
  if (Length(LColWidths) = 0) or (Length(LRowHeights) = 0) then
  begin
    Exit;
  end;

  var LColor := FGridLineColor;
  if LColor = clNone then
  begin
    LColor := Theme('border');
  end;

  var LRight := Padding.Left;
  for var C := 0 to High(LColWidths) do
  begin
    Inc(LRight, LColWidths[C]);
  end;

  var LBottom := Padding.Top;
  for var R := 0 to High(LRowHeights) do
  begin
    Inc(LBottom, LRowHeights[R]);
  end;

  { 바깥 테두리는 언제나 한 바퀴. }
  D2D.DrawRect(Rect(Padding.Left, Padding.Top, LRight, LBottom), LColor, 1);

  var LNCols := Length(LColWidths);
  var LNRows := Length(LRowHeights);

  { 칸 시작 좌표 — AlignControls 와 같은 누적. }
  var LColX: TArray<Integer>;
  SetLength(LColX, LNCols + 1);
  LColX[0] := Padding.Left;
  for var C := 0 to LNCols - 1 do
  begin
    LColX[C + 1] := LColX[C] + LColWidths[C];
  end;

  var LRowY: TArray<Integer>;
  SetLength(LRowY, LNRows + 1);
  LRowY[0] := Padding.Top;
  for var R := 0 to LNRows - 1 do
  begin
    LRowY[R + 1] := LRowY[R] + LRowHeights[R];
  end;

  { 주의: <b>합친 칸 안쪽에는 선을 긋지 않는다.</b> 두 이웃 칸이 <b>같은 덩어리</b>면 그 사이
    경계는 없는 것이다 — 선이 지나가면 합친 것으로 보이지 않는다.
    소유 맵은 배치(AlignControls)가 남긴 것이다. 아직 배치가 돌지 않았거나 격자 크기가
    달라졌으면 맵을 믿지 않고 전부 긋는다. }
  var LHasMap := (Length(FCellOwner) = LNCols * LNRows) and
    (FOwnerCols = LNCols) and (FOwnerRows = LNRows);

  { 세로 선 — 열 사이. }
  for var C := 1 to LNCols - 1 do
  begin
    for var R := 0 to LNRows - 1 do
    begin
      if LHasMap then
      begin
        var LLeftOwner := FCellOwner[R * LNCols + C - 1];
        var LRightOwner := FCellOwner[R * LNCols + C];
        if (LLeftOwner >= 0) and (LLeftOwner = LRightOwner) then
        begin
          Continue;   { 같은 덩어리 안 — 경계가 아니다 }
        end;
      end;

      D2D.DrawVLine(LColX[C], LRowY[R], LRowY[R + 1], LColor);
    end;
  end;

  { 가로 선 — 행 사이. }
  for var R := 1 to LNRows - 1 do
  begin
    for var C := 0 to LNCols - 1 do
    begin
      if LHasMap then
      begin
        var LTopOwner := FCellOwner[(R - 1) * LNCols + C];
        var LBottomOwner := FCellOwner[R * LNCols + C];
        if (LTopOwner >= 0) and (LTopOwner = LBottomOwner) then
        begin
          Continue;
        end;
      end;

      D2D.DrawHLine(LColX[C], LColX[C + 1], LRowY[R], LColor);
    end;
  end;
end;

function TCustomGridPanel.PaintedBgColorFor(AChild: TControl): TColor;
begin
  var LItem := FControlCollection.FindByControl(AChild);
  if Assigned(LItem) and (LItem.BackColor <> clNone) then
  begin
    Exit(LItem.BackColor);
  end;

  Result := inherited PaintedBgColorFor(AChild);
end;

procedure TCustomGridPanel.PaintCellBackgrounds;
begin
  for var I := 0 to FControlCollection.Count - 1 do
  begin
    var LItem := FControlCollection[I];
    if LItem.BackColor = clNone then
    begin
      Continue;
    end;

    { 주의: 컨트롤이 든 칸도 칠한다 — 항목명 열에 바탕을 까는 것이 표에서 가장 흔한 쓰임이다.
      자식은 그 위에 자기 창으로 그려지므로 순서 문제는 없다. }
    var LRect := CellRect(LItem.Col, LItem.Row, LItem.ColSpan, LItem.RowSpan);
    if not LRect.IsEmpty then
    begin
      D2D.FillRect(LRect, LItem.BackColor);
    end;
  end;
end;

procedure TCustomGridPanel.ApplyItemFont(AItem: TGridPlacementItem);
begin
  var LName := AItem.FontName;
  if LName = '' then
  begin
    LName := Font.Name;
  end;

  var LSize := AItem.FontSize;
  if LSize <= 0 then
  begin
    LSize := Font.Size;
  end;

  D2D.SetFont(LName, LSize, fsBold in AItem.FontStyle, fsItalic in AItem.FontStyle);
end;

function TCustomGridPanel.MeasureUnitGutters: TArray<Integer>;
begin
  SetLength(Result, FColumnCollection.Count);
  if Length(Result) = 0 then
  begin
    Exit;
  end;

  var LFixed := 0;
  if FUnitWidth > 0 then
  begin
    LFixed := MulDiv(FUnitWidth, CurrentPPI, 96);
  end;

  { 주의: <b>열마다</b> 가장 긴 단위를 재 둔다 — 그 폭만큼 오른쪽을 비워야 단위 길이가 달라도
    숫자 끝이 한 줄로 선다. 칸마다 제 단위 폭으로 밀면 줄이 어긋난다. }
  for var I := 0 to FControlCollection.Count - 1 do
  begin
    var LItem := FControlCollection[I];
    if (LItem.CellKind <> gckValue) or (LItem.Units = '') then
    begin
      Continue;
    end;

    if (LItem.Col < 0) or (LItem.Col > High(Result)) or Assigned(LItem.Control) then
    begin
      Continue;
    end;

    if LFixed > 0 then
    begin
      Result[LItem.Col] := LFixed;

      Continue;
    end;

    ApplyItemFont(LItem);

    { 주의: 잰 값에 <b>여유 두 픽셀</b>을 준다 — 안티에일리어싱과 반올림 때문에 잰 폭이
      실제 그려지는 폭보다 한두 픽셀 모자랄 수 있고, 그러면 마지막 글자가 '…' 로 잘린다. }
    var LWidth := D2D.TextWidth(LItem.Units) + 2;
    if LWidth > Result[LItem.Col] then
    begin
      Result[LItem.Col] := LWidth;
    end;
  end;
end;

procedure TCustomGridPanel.PaintCaptions;
begin
  if FControlCollection.Count = 0 then
  begin
    Exit;
  end;

  var LTextColor := Theme('text');
  var LGutters := MeasureUnitGutters;
  var LGap := MulDiv(4, CurrentPPI, 96);

  { 칸마다 글꼴이 다를 수 있다 — 바뀐 항목에서만 다시 지정하고, 기본으로 되돌릴 때도
    한 번만 부른다(SetFont 는 포맷 캐시를 다시 뒤진다). }
  var LFontSet := False;
  D2D.SetFont(Font.Name, Font.Size);

  for var I := 0 to FControlCollection.Count - 1 do
  begin
    var LItem := FControlCollection[I];

    if LItem.Caption = '' then
    begin
      Continue;
    end;

    { 주의: 칸을 <b>꽉 채우는</b> 컨트롤이 있으면 글자는 그리지 않는다 — 어차피 덮인다.
      채우지 않는 자리(오른쪽 끝 단추 등)라면 글자와 컨트롤이 <b>같은 칸에 함께</b> 산다. }
    if Assigned(LItem.Control) and (LItem.ControlAlign = gcaFill) then
    begin
      Continue;
    end;

    var LRect := CellRect(LItem.Col, LItem.Row, LItem.ColSpan, LItem.RowSpan);
    if LRect.IsEmpty then
    begin
      Continue;
    end;

    var LOwnFont := (LItem.FontName <> '') or (LItem.FontSize > 0) or
      (LItem.FontStyle * [fsBold, fsItalic] <> []);

    if LOwnFont then
    begin
      ApplyItemFont(LItem);
      LFontSet := True;
    end
    else
    if LFontSet then
    begin
      { 앞 칸이 자기 글꼴을 썼으면 되돌린다 — 안 그러면 그 뒤 칸이 남의 글꼴로 그려진다.
        주의: 단위 폭을 재느라 SetFont 를 이미 건드렸으므로, 이 되돌리기는 반드시 필요하다. }
      D2D.SetFont(Font.Name, Font.Size);
      LFontSet := False;
    end;

    var LColor := LItem.TextColor;
    if LColor = clNone then
    begin
      LColor := LTextColor;
    end;

    { 주의: 글자도 자식 컨트롤과 <b>같은 여백</b>에서 시작한다 — 한쪽만 들여쓰면 라벨 칸과
      입력 칸의 글자 왼쪽이 어긋나 보인다.
      주의: DrawTextRect 의 패딩은 <b>좌우 양쪽</b>에 먹으므로 사각형을 좁히지 않고 그대로 넘긴다. }
    var LPad := MulDiv(FCellPadding, CurrentPPI, 96) + 2;

    var LUnitW := 0;
    if (LItem.CellKind = gckValue) and (LItem.Col >= 0) and (LItem.Col <= High(LGutters)) then
    begin
      LUnitW := LGutters[LItem.Col];
    end;

    { 주의: 단위가 차지할 자리 = 단위 폭 + 숫자와의 간격 + <b>오른쪽 여백</b>.
      여백을 빼먹으면 단위 사각형이 그만큼 좁아져 '…' 로 잘린다('mg/dL' 이
      'mg/...' 로 나왔다). 자리를 재는 쪽과 그리는 쪽이 같은 셈을 해야 한다. }
    var LGutter := 0;
    if LUnitW > 0 then
    begin
      LGutter := LUnitW + LGap + LPad;
    end;

    if LGutter = 0 then
    begin
      D2D.DrawTextRect(LRect, LItem.Caption, LItem.Alignment, LColor, 1.0, LPad);

      Continue;
    end;

    { 수치는 단위 자리를 뺀 폭에서 오른쪽 정렬 — 단위가 길든 짧든 숫자 끝이 같은 x 에 온다. }
    var LNumRect := LRect;
    LNumRect.Right := LRect.Right - LGutter;
    D2D.DrawTextRect(LNumRect, LItem.Caption, taRightJustify, LColor, 1.0, LPad);

    { 단위는 그 자리에서 왼쪽 정렬 — 패딩을 0 으로 두어야 숫자와의 간격이 LGap 그대로다. }
    var LUnitRect := Rect(LRect.Right - LPad - LUnitW, LRect.Top,
      LRect.Right - LPad, LRect.Bottom);
    D2D.DrawTextRect(LUnitRect, LItem.Units, taLeftJustify, LColor, 1.0, 0);
  end;
end;

function TCustomGridPanel.CellRect(ACol, ARow: Integer): TRect;
begin
  Result := CellRect(ACol, ARow, 1, 1);
end;

function TCustomGridPanel.CellRect(ACol, ARow, AColSpan, ARowSpan: Integer): TRect;
begin
  Result := TRect.Empty;

  var LColWidths := CalcBandSizes(FColumnCollection, ClientWidth - Padding.Left - Padding.Right);
  var LRowHeights := CalcBandSizes(FRowCollection, ClientHeight - Padding.Top - Padding.Bottom);

  if (ACol < 0) or (ACol > High(LColWidths)) or (ARow < 0) or (ARow > High(LRowHeights)) then
  begin
    Exit;
  end;

  { AlignControls 와 같은 누적 방식 — 반올림 오차까지 같아야 안내선이 자리와 맞는다. }
  var LX := Padding.Left;
  for var C := 0 to ACol - 1 do
  begin
    Inc(LX, LColWidths[C]);
  end;

  var LY := Padding.Top;
  for var R := 0 to ARow - 1 do
  begin
    Inc(LY, LRowHeights[R]);
  end;

  var LColEnd := Min(ACol + Max(1, AColSpan), Length(LColWidths));
  var LRowEnd := Min(ARow + Max(1, ARowSpan), Length(LRowHeights));

  var LW := 0;
  for var C := ACol to LColEnd - 1 do
  begin
    Inc(LW, LColWidths[C]);
  end;

  var LH := 0;
  for var R := ARow to LRowEnd - 1 do
  begin
    Inc(LH, LRowHeights[R]);
  end;

  Result := Rect(LX, LY, LX + LW, LY + LH);
end;

procedure TCustomGridPanel.AlignControls(AControl: TControl; var ARect: TRect);
var
  LColWidths: TArray<Integer>;
  LRowHeights: TArray<Integer>;
  LCtrlIdx: Integer;
begin
  LColWidths  := CalcBandSizes(FColumnCollection, ClientWidth  - Padding.Left - Padding.Right);
  LRowHeights := CalcBandSizes(FRowCollection,    ClientHeight - Padding.Top  - Padding.Bottom);

  var LNCols := Length(LColWidths);
  var LNRows := Length(LRowHeights);

  if (LNCols = 0) or (LNRows = 0) then
  begin
    inherited;
    Exit;
  end;

  { 칸 시작 좌표를 미리 누적해 둔다 — 병합 칸의 크기는 걸친 밴드들의 합이라 인덱스로
    바로 꺼낼 수 있어야 한다. }
  var LColX: TArray<Integer>;
  SetLength(LColX, LNCols + 1);
  LColX[0] := Padding.Left;
  for var C := 0 to LNCols - 1 do
  begin
    LColX[C + 1] := LColX[C] + LColWidths[C];
  end;

  var LRowY: TArray<Integer>;
  SetLength(LRowY, LNRows + 1);
  LRowY[0] := Padding.Top;
  for var R := 0 to LNRows - 1 do
  begin
    LRowY[R + 1] := LRowY[R] + LRowHeights[R];
  end;

  if csDesigning in ComponentState then
  begin
    DesignDropChild(AControl, LColX, LRowY);
  end;

  { 점유 표 — 병합 칸이 차지한 자리를 뒤따르는 자식이 다시 쓰지 않도록 한다. }
  var LTaken: TArray<Boolean>;
  SetLength(LTaken, LNCols * LNRows);

  { 소유 맵 — 어느 칸이 어느 덩어리에 속하는지. 병합 안쪽 선을 지우려면 이 정보가 필요한데,
    주의: <b>흘려 넣은 자식의 자리는 여기서만 알 수 있다</b>(그리기 쪽에서 다시 계산할 수 없다).
    그래서 배치가 돌 때 기록해 두고 PaintGridLines 가 그것을 읽는다. }
  FOwnerCols := LNCols;
  FOwnerRows := LNRows;
  SetLength(FCellOwner, LNCols * LNRows);
  for var I := 0 to High(FCellOwner) do
  begin
    FCellOwner[I] := -1;
  end;

  var LOwnerId := 0;
  var LPad := MulDiv(FCellPadding, CurrentPPI, 96);

  { 주의: <b>글자만 있는 칸도 자리를 차지한다.</b> 라벨로 쓰는 칸을 비어 있다고 보면,
    칸을 지정하지 않은 자식이 흘러들어 <b>글자 위에 겹쳐</b> 놓인다 — 화면에서는
    "라벨이 사라졌다" 로 보이고 원인을 배치에서 찾기 어렵다. }
  for var I := 0 to FControlCollection.Count - 1 do
  begin
    var LCell := FControlCollection[I];
    if Assigned(LCell.Control) or (LCell.Caption = '') then
    begin
      Continue;
    end;

    if (LCell.Col < 0) or (LCell.Row < 0) then
    begin
      Continue;
    end;

    var LCellColEnd := Min(LCell.Col + LCell.ColSpan, LNCols);
    var LCellRowEnd := Min(LCell.Row + LCell.RowSpan, LNRows);
    Inc(LOwnerId);
    for var R := LCell.Row to LCellRowEnd - 1 do
    begin
      for var C := LCell.Col to LCellColEnd - 1 do
      begin
        if (R >= 0) and (R < LNRows) and (C >= 0) and (C < LNCols) then
        begin
          LTaken[R * LNCols + C] := True;
          FCellOwner[R * LNCols + C] := LOwnerId;
        end;
      end;
    end;
  end;

  { 배치를 두 번 돈다: ① 칸을 지정한 자식 먼저(자리 예약) ② 나머지를 빈 칸에 흘려보낸다.
    순서를 바꾸면 흐르는 자식이 고정 자식의 자리를 먼저 먹는다. }
  for var LPass := 0 to 1 do
  begin
    LCtrlIdx := 0;
    var LScanCell := 0;

    while LCtrlIdx < ControlCount do
    begin
      var LCtrl := Controls[LCtrlIdx];
      Inc(LCtrlIdx);

      if not LCtrl.Visible or (LCtrl.Align <> alNone) then
      begin
        Continue;
      end;

      var LPlace := PlacementOf(LCtrl);
      var LFixed := (LPlace.Col >= 0) and (LPlace.Row >= 0);

      if LFixed <> (LPass = 0) then
      begin
        Continue;
      end;

      var LCol := LPlace.Col;
      var LRow := LPlace.Row;

      if not LFixed then
      begin
        { 빈 칸을 앞에서부터 찾는다. 병합 폭이 남은 열보다 크면 그 줄에서는 건너뛴다. }
        LCol := -1;
        while LScanCell < LNCols * LNRows do
        begin
          var LTryCol := LScanCell mod LNCols;
          var LTryRow := LScanCell div LNCols;
          Inc(LScanCell);

          if LTaken[LTryRow * LNCols + LTryCol] then
          begin
            Continue;
          end;

          if LTryCol + LPlace.ColSpan > LNCols then
          begin
            Continue;
          end;

          LCol := LTryCol;
          LRow := LTryRow;
          Break;
        end;

        if LCol < 0 then
        begin
          Continue;   { 남은 칸이 없다 — 이 자식은 배치하지 않는다 }
        end;
      end;

      if (LCol >= LNCols) or (LRow >= LNRows) then
      begin
        Continue;
      end;

      var LColEnd := Min(LCol + LPlace.ColSpan, LNCols);
      var LRowEnd := Min(LRow + LPlace.RowSpan, LNRows);

      Inc(LOwnerId);
      for var R := LRow to LRowEnd - 1 do
      begin
        for var C := LCol to LColEnd - 1 do
        begin
          LTaken[R * LNCols + C] := True;
          FCellOwner[R * LNCols + C] := LOwnerId;
        end;
      end;

      { 주의: 칸 안쪽 여백만큼 들여 놓는다 — 경계선과 내용이 맞붙지 않게. }
      var LCellRect := Rect(LColX[LCol] + LPad, LRowY[LRow] + LPad,
        LColX[LColEnd] - LPad, LRowY[LRowEnd] - LPad);

      var LAlign := gcaFill;
      var LOwnItem := FControlCollection.FindByControl(LCtrl);
      if Assigned(LOwnItem) then
      begin
        LAlign := LOwnItem.ControlAlign;
      end;

      { 주의: <b>채우지 않는 자리에서는 자식의 크기를 그대로 둔다</b> — 단추가 칸 높이만큼
        늘어나면 표가 아니라 덩어리로 보인다. 칸보다 크면 칸에 맞춰 줄이기만 한다. }
      if LAlign <> gcaFill then
      begin
        { 주의: 가장자리에서 한 번 더 들여놓는다 — 칸을 채우지 않는 컨트롤이 칸 벽에 붙으면
          답답해 보인다. 채우는 컨트롤은 원래 벽까지 가는 것이 맞으므로 건드리지 않는다. }
        LCellRect.Inflate(-LPad, 0);
      end;

      var LW := Min(LCtrl.Width, LCellRect.Width);
      var LH := Min(LCtrl.Height, LCellRect.Height);

      case LAlign of
        gcaFill:
          LCtrl.SetBounds(LCellRect.Left, LCellRect.Top,
            Max(0, LCellRect.Width), Max(0, LCellRect.Height));

        gcaFillWidth:
          LCtrl.SetBounds(LCellRect.Left,
            LCellRect.Top + (LCellRect.Height - LH) div 2,
            Max(0, LCellRect.Width), LH);

        gcaLeft:
          LCtrl.SetBounds(LCellRect.Left,
            LCellRect.Top + (LCellRect.Height - LH) div 2, LW, LH);

        gcaCenter:
          LCtrl.SetBounds(LCellRect.Left + (LCellRect.Width - LW) div 2,
            LCellRect.Top + (LCellRect.Height - LH) div 2, LW, LH);

        gcaRight:
          LCtrl.SetBounds(LCellRect.Right - LW,
            LCellRect.Top + (LCellRect.Height - LH) div 2, LW, LH);
      end;

      if csDesigning in ComponentState then
      begin
        if not Assigned(FDesignPlaced) then
        begin
          FDesignPlaced := TDictionary<TControl, TRect>.Create;
        end;

        FDesignPlaced.AddOrSetValue(LCtrl, LCtrl.BoundsRect);
      end;

      { 주의: 칸 경계선 안에 컨트롤 테두리가 또 있으면 선이 두 겹으로 보인다.
        디자인타임에는 건드리지 않는다 — 자식 프로퍼티를 바꾸면 .dfm 에 저장돼
        나중에 이 옵션을 꺼도 테두리가 돌아오지 않는다. }
      if FFlatCellControls and not (csDesigning in ComponentState) and
         (LCtrl is TBorderedControl) then
      begin
        TBorderedControl(LCtrl).Border.Visible := False;
      end;
    end;
  end;

  inherited;
end;

function CellIndexAt(const AEdges: TArray<Integer>; AValue: Integer): Integer;
begin
  for var I := 0 to High(AEdges) - 1 do
  begin
    if (AValue >= AEdges[I]) and (AValue < AEdges[I + 1]) then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

procedure TCustomGridPanel.DesignDropChild(AControl: TControl; const AColX, ARowY: TArray<Integer>);
begin
  if not Assigned(AControl) or (AControl.Parent <> Self) or not Assigned(FDesignPlaced) then
  begin
    Exit;
  end;

  { 마지막으로 놓아 준 자리 그대로면 끈 것이 아니다(속성·크기 변경 등). 처음 보는 자식(팔레트에서 막 놓음)은 흐름 배치에 맡긴다. }
  var LPrev: TRect;
  if not FDesignPlaced.TryGetValue(AControl, LPrev) or (LPrev = AControl.BoundsRect) then
  begin
    Exit;
  end;

  var LItem := FControlCollection.FindByControl(AControl);
  if not Assigned(LItem) then
  begin
    Exit;
  end;

  var LCol := CellIndexAt(AColX, AControl.Left + AControl.Width div 2);
  var LRow := CellIndexAt(ARowY, AControl.Top + AControl.Height div 2);
  var LOldCol := CellIndexAt(AColX, LPrev.CenterPoint.X);
  var LOldRow := CellIndexAt(ARowY, LPrev.CenterPoint.Y);
  if (LCol < 0) or (LRow < 0) or ((LCol = LOldCol) and (LRow = LOldRow)) then
  begin
    Exit;
  end;

  { 그 칸을 차지한 다른 배치와 자리를 바꾼다 — 옛 자리가 흐름(-1)이었으면 그쪽도 흐름으로. 주의: 필드에 바로 쓴다:
    배치 중이라 세터가 다시 배치를 부르면 안 된다. }
  for var I := 0 to FControlCollection.Count - 1 do
  begin
    var LOther := FControlCollection[I];
    if (LOther <> LItem) and (LOther.FCol = LCol) and (LOther.FRow = LRow) then
    begin
      LOther.FCol := LItem.FCol;
      LOther.FRow := LItem.FRow;
    end;
  end;

  LItem.FCol := LCol;
  LItem.FRow := LRow;
  DesignModified(Self);
end;

function TCustomGridPanel.DesignCellAt(AX, AY: Integer; out ACol, ARow: Integer): Boolean;
begin
  ACol := -1;
  ARow := -1;
  for var C := 0 to FColumnCollection.Count - 1 do
  begin
    for var R := 0 to FRowCollection.Count - 1 do
    begin
      if PtInRect(CellRect(C, R), Point(AX, AY)) then
      begin
        ACol := C;
        ARow := R;
        Exit(True);
      end;
    end;
  end;

  Result := False;
end;

function TCustomGridPanel.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;
  for var I := 0 to FControlCollection.Count - 1 do
  begin
    var LCell := FControlCollection[I];
    if Assigned(LCell.Control) or (LCell.Caption = '') or (LCell.Col < 0) or (LCell.Row < 0) then
    begin
      Continue;
    end;

    if PtInRect(CellRect(LCell.Col, LCell.Row, LCell.ColSpan, LCell.RowSpan), Point(AX, AY)) then
    begin
      Exit(LCell);
    end;
  end;
end;

procedure TCustomGridPanel.DesignDropItem(AItem: TPersistent; AX, AY: Integer);
begin
  if not (AItem is TGridPlacementItem) then
  begin
    Exit;
  end;

  var LItem := TGridPlacementItem(AItem);
  var LCol, LRow: Integer;
  if not DesignCellAt(AX, AY, LCol, LRow) or ((LCol = LItem.Col) and (LRow = LItem.Row)) then
  begin
    Exit;
  end;

  for var I := 0 to FControlCollection.Count - 1 do
  begin
    var LOther := FControlCollection[I];
    if (LOther <> LItem) and (LOther.Col = LCol) and (LOther.Row = LRow) then
    begin
      LOther.FCol := LItem.Col;
      LOther.FRow := LItem.Row;
    end;
  end;

  LItem.FCol := LCol;
  LItem.FRow := LRow;
  Realign;
  Invalidate;
  DesignModified(Self);
  DesignSelect(Self, LItem);
end;

procedure TCustomGridPanel.SetColumnCollection(AValue: TGridBands);
begin
  FColumnCollection.Assign(AValue);
end;

procedure TCustomGridPanel.SetRowCollection(AValue: TGridBands);
begin
  FRowCollection.Assign(AValue);
end;

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TGridPanel]);

end.
