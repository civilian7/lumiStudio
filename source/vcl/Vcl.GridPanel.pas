/// <summary>
///   행/열 그리드 배치 컨테이너. VCL TGridPanel 간소 대응 SC D2D 버전.
/// </summary>
unit Vcl.GridPanel;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.Classes,
  System.Generics.Collections,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Base.Controls,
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
    procedure Assign(ASource: TPersistent); override;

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
    FEditClass: string;
    FPickList: TStrings;
    FMargins: TPadding;
    FRow: Integer;
    FRowSpan: Integer;
    FTextColor: TColor;
    FUnits: string;

    procedure SetAlignment(AValue: TAlignment);
    procedure SetBackColor(AValue: TColor);
    procedure SetCaption(const AValue: string);
    procedure SetCellKind(AValue: TGridCellKind);
    procedure SetControlAlign(AValue: TGridContentAlign);
    function  GetControlName: string;
    procedure SetEditClass(const AValue: string);
    procedure SetPickList(AValue: TStrings);
    function  IsPickListStored: Boolean;
    procedure MarginsChanged(ASender: TObject);
    procedure SetMargins(AValue: TPadding);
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
    /// <summary>컨트롤이 든 칸인가 — 아직 이름만 있고 컨트롤을 못 찾은 것도 그렇다.</summary>
    function  HasControl: Boolean;
    /// <summary>컨트롤을 빼도 남길 것이 있는 칸인가(글자·바탕색·합친 칸).</summary>
    function  HasCell: Boolean;
    /// <summary>칸은 두고 컨트롤만 뺍니다. 주의: 통지하지 않는다 — 배치·해제 중에 부른다.</summary>
    procedure ReleaseControl;
    /// <summary><c>ASource</c> 의 컨트롤과 그 놓임새를 이 칸으로 가져옵니다. 주의: 통지하지 않는다.</summary>
    procedure TakeControl(ASource: TGridPlacementItem);
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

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
    property ControlName: string read GetControlName write SetControlName;
    /// <summary>
    ///   이 칸을 고칠 편집기의 클래스 이름(<c>TEdit</c>·<c>TComboBox</c> …). 비우면(기본) 고칠 수 없는 글자 칸입니다.
    /// </summary>
    /// <remarks>
    ///   평소에는 <see cref="Caption"/> 을 글자로 그리기만 하고, 칸을 누르거나 Tab·F2·Enter 로 들어올 때 편집기를
    ///   <b>그때 만들어</b> 칸에 놓습니다. 마치면(Enter·Tab·다른 곳을 누름) 값이 <c>Caption</c> 으로 돌아오고
    ///   Esc 는 버립니다. 늘 보여야 하는 컨트롤(단추 등)은 <see cref="ControlName"/> 으로 미리 넣어 두십시오 —
    ///   그런 칸에서는 이 값을 쓰지 않습니다.
    ///   <para><c>GridCellEditClasses</c> 의 이름은 그대로 쓸 수 있습니다. 다른 컨트롤은 앱이 <c>RegisterClass</c>
    ///   로 등록해야 합니다.</para>
    /// </remarks>
    property EditClass: string read FEditClass write SetEditClass;
    /// <summary>편집기가 콤보 상자일 때 고를 값들.</summary>
    property PickList: TStrings read FPickList write SetPickList stored IsPickListStored;
    /// <summary>
    ///   칸 벽과 컨트롤 사이의 여백 — 왼쪽·위·오른쪽·아래(96DPI 논리 px, 기본 0: 칸 전체를 차지).
    /// </summary>
    /// <remarks>
    ///   주의: 여백을 칸보다 크게 줘도 컨트롤은 <b>칸 밖으로 나가지 않습니다</b> — 줄어들 뿐입니다.
    ///   <para>컨트롤 자신의 <c>AlignWithMargins</c> 를 켰다면 그 <c>Margins</c> 도 더합니다. 글자의 여백은
    ///   패널의 <c>CellPadding</c> 입니다.</para>
    /// </remarks>
    property Margins: TPadding read FMargins write SetMargins;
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

    /// <summary>그 포인터가 이 컬렉션의 항목이면 그 번호, 아니면 −1.</summary>
    function  IndexOfItem(AItem: Pointer): Integer;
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
  /// <summary>칸 편집기를 만들었을 때.</summary>
  TGridCellEditorEvent = procedure(ASender: TObject; AItem: TGridPlacementItem; AEditor: TControl) of object;
  /// <summary>칸 편집이 끝나 값이 바뀔 때. <c>AText</c> 를 고쳐 넣거나 <c>AAccept</c> 를 False 로 해 편집을 계속하게 할 수 있다.</summary>
  TGridCellEditedEvent = procedure(ASender: TObject; AItem: TGridPlacementItem; var AText: string;
    var AAccept: Boolean) of object;

  TCustomGridPanel = class(TCustomContainer, IDesignCells, ITabCells)
  private
    { 다음 EndEdit 는 값만 넣고 편집기를 열어 둔다(FinishEdit 를 제자리에서) }
    FEditorStays: Boolean;
    FTypedKeptBack: Boolean;   // 취소로 포커스가 떠나는 중 — 고치던 칸을 그대로 둔다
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
    { 칸을 채우지 않는 자식의 제 크기 — 칸이 좁아 줄였다가 넓어지면 되돌린다. }
    FOwnSizes: TDictionary<TControl, TSize>;
    { 지금 고치는 칸과 그 편집기. 끝난 편집기는 숨겨 두었다가 다음 편집이 끝날 때 해제한다 — 편집은 편집기 자신의
      키·포커스 처리 안에서 끝나므로 그 자리에서 해제할 수 없다. }
    FEditItem: TGridPlacementItem;
    FEditor: TControl;
    FEndedEditor: TControl;
    { 편집기에 값을 넣은 직후 읽은 값 — 그대로면 고치지 않은 것이다(날짜·수의 표기가 저절로 바뀌지 않게). }
    FEditStart: string;
    { 마지막으로 고친 칸 — F2·Enter 로 다시 들어간다. }
    FCurrentItem: TGridPlacementItem;
    FOnCreateEditor: TGridCellEditorEvent;
    FOnCellEdited: TGridCellEditedEvent;

    { 배치가 스스로 자식을 놓는 중 — 그 SetBounds 는 자식이 움직인 것이 아니다. }
    FPlacing: Boolean;

    function  HasEditCells: Boolean;
    function  HasTabCells: Boolean;
    function  EditorHasPopup: Boolean;
    procedure EditorExit(ASender: TObject);
    procedure EditorKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    { 항목이 없어진다 — 고치던 칸이면 편집기도 거둔다. }
    procedure ForgetItem(AItem: TGridPlacementItem);
    procedure HideEditor;
    function  MoveTab(AFrom: Vcl.Base.Controls.TControl; AStops: TList; ABackwards: Boolean): Boolean;

    procedure PlaceChildren;
    { 디자이너가 자식을 AX, AY 에 놓았다: 그 칸으로 보낸다(그 칸의 컨트롤과는 자리를 바꾼다). 음수면 제 칸으로 되돌린다. }
    procedure DesignPlaceChild(AChild: Vcl.Base.Controls.TControl; AX, AY: Integer);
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
    { 열(행)을 끼우거나 지운 만큼 밴드와 배치를 옮긴다 }
    procedure InsertBand(ABands: TGridBands; AIndex: Integer);
    procedure DeleteBand(ABands: TGridBands; AIndex: Integer);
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
    function  TakesChildKey(AFrom: Vcl.Base.Controls.TControl; AKey: Word; AShift: TShiftState): Boolean; override;
    /// <summary>그 칸을 지금 고칠 수 있는지. 칸을 누르고 Tab 으로 도는 모든 길이 이것을 묻는다.</summary>
    function  CanEdit(AItem: TGridPlacementItem): Boolean; virtual;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    { 칸에 놓는 동안은 바탕 배치를 막는다 — Align 이 있는 자식의 SetBounds 가 그것을 불러 판 전체로 되돌린다. }
    procedure LayoutChildren; override;
    { 자식이 스스로 움직이거나 커졌다(코드의 SetBounds·글자에 맞춘 라벨): 칸 안으로 다시 놓는다. }
    procedure ChildBoundsChanged(AChild: Vcl.Base.Controls.TControl); override;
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

    /// <summary>고치던 칸을 확정한다. False 면 값이 거부되어 편집기가 남았다.</summary>
    function  HoldsTyped: Boolean; override;
    procedure KeepBackTyped(AOn: Boolean); override;
    procedure DropTyped; override;
    function  FinishEdit: Boolean; override;
    /// <summary><see cref="Vcl.Base.Controls.TControl.InputUnread"/> 참조.</summary>
    function InputUnread(out AReason: string): Boolean; override;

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
    /// <summary>
    ///   그 칸의 편집을 시작합니다 — <see cref="TGridPlacementItem.EditClass"/> 의 편집기를 만들어 놓습니다.
    /// </summary>
    /// <returns>고칠 수 없는 칸이거나, 고치던 다른 칸의 값이 거부되면 False.</returns>
    function  EditCell(ACol, ARow: Integer): Boolean;
    /// <summary>하던 편집을 끝냅니다. <c>AAccept</c> 가 False 면 고친 값을 버립니다.</summary>
    /// <returns><see cref="OnCellEdited"/> 가 값을 거부해 편집이 계속되면 False.</returns>
    function  EndEdit(AAccept: Boolean = True): Boolean;
    /// <summary>지금 떠 있는 편집기(없으면 nil).</summary>
    property Editor: TControl read FEditor;
    /// <summary>
    ///   그 칸을 차지한 배치 항목 — 합친 덩어리면 안쪽 어느 칸으로 물어도 같은 항목이다. 없으면 nil.
    /// </summary>
    /// <remarks>글자 항목과 컨트롤 항목이 한 칸에 함께 있으면 글자 항목을 돌려준다.</remarks>
    function  CellItemAt(ACol, ARow: Integer): TGridPlacementItem;
    /// <summary>
    ///   칸 범위를 <b>합친 덩어리가 잘리지 않는</b> 가장 작은 범위로 넓힙니다. 격자 밖은 잘라 냅니다.
    /// </summary>
    procedure ExpandRange(var ACol, ARow, AColSpan, ARowSpan: Integer);
    /// <summary>
    ///   칸 범위를 하나로 합칩니다. 글자는 왼쪽 위부터 차례로 이어 붙이고, 색·글꼴은 첫 항목의 것을 씁니다.
    /// </summary>
    /// <remarks>범위에 걸친 덩어리는 통째로 들어갑니다(<see cref="ExpandRange"/>).</remarks>
    /// <returns>합친 칸의 항목. 범위에 컨트롤이 둘 이상이면 합치지 않고 nil.</returns>
    function  MergeCells(ACol, ARow, AColSpan, ARowSpan: Integer): TGridPlacementItem;
    /// <summary>그 칸이 든 덩어리를 다시 나눕니다. 내용은 왼쪽 위 칸에 남습니다.</summary>
    procedure UnmergeCells(ACol, ARow: Integer);
    /// <summary>
    ///   열과 행의 수를 정합니다. 늘리면 끝에 더하고, 줄이면 끝에서 지웁니다(<see cref="DeleteColumn"/> 참조).
    /// </summary>
    procedure SetGridSize(AColCount, ARowCount: Integer);
    /// <summary><c>AIndex</c> 자리에 열을 끼웁니다. 그 자리를 걸치는 덩어리는 한 칸 넓어집니다.</summary>
    procedure InsertColumn(AIndex: Integer);
    /// <summary><c>AIndex</c> 자리에 행을 끼웁니다. 그 자리를 걸치는 덩어리는 한 칸 높아집니다.</summary>
    procedure InsertRow(AIndex: Integer);
    /// <summary>
    ///   열을 지웁니다. 걸친 덩어리는 한 칸 줄고, 그 열의 글자 칸은 없어지며, 컨트롤은 남아 빈 칸으로 흘러갑니다.
    ///   마지막 한 열은 지우지 않습니다.
    /// </summary>
    procedure DeleteColumn(AIndex: Integer);
    /// <summary>행을 지웁니다 — 규칙은 <see cref="DeleteColumn"/> 과 같습니다.</summary>
    procedure DeleteRow(AIndex: Integer);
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
    ///   칸 글자의 안쪽 여백(96DPI 논리 px). 컨트롤의 여백은 칸마다 <see cref="TGridPlacementItem.Margins"/> 입니다.
    /// </summary>
    /// <remarks>
    ///   주의: 칸 경계선과 글자가 맞붙으면 표가 답답해 보인다. 컨트롤은 칸 전체를 차지하므로 이 값을 쓰지 않는다.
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
    /// <summary>칸의 편집기를 만들어 값을 넣은 뒤 — 범위·서식 등 편집기를 더 꾸밀 자리.</summary>
    property OnCreateEditor: TGridCellEditorEvent read FOnCreateEditor write FOnCreateEditor;
    /// <summary>칸을 고친 값이 <c>Caption</c> 으로 들어가기 직전.</summary>
    property OnCellEdited: TGridCellEditedEvent read FOnCellEdited write FOnCellEdited;
  end;

  [ComponentPlatforms(pfidWindows)]
  TGridPanel = class(TCustomGridPanel)
  end;

/// <summary>등록하지 않고도 <see cref="TGridPlacementItem.EditClass"/> 에 쓸 수 있는 클래스 이름들.</summary>
function GridCellEditClasses: TArray<string>;

implementation

{$REGION 'uses'}
uses
  System.TypInfo,
  System.DateUtils,
  System.Decimals,
  Vcl.Edit,
  Vcl.ButtonEdit,
  Vcl.ComboBox,
  Vcl.Memo,
  Vcl.Mask,
  Vcl.Samples.Spin,
  Vcl.DateTimePicker,
  Vcl.CheckControls,
  Vcl.ColorButton,
  System.Math,
  System.Lang;
{$ENDREGION}

{$REGION 'TGridBand'}


constructor TGridBand.Create(ACollection: TCollection);
begin
  inherited;

  FSizeStyle := gssPercent;
  FValue     := 50.0;
end;

procedure TGridBand.Assign(ASource: TPersistent);
begin
  if ASource is TGridBand then
  begin
    FSizeStyle := TGridBand(ASource).FSizeStyle;
    FValue := TGridBand(ASource).FValue;
    Changed(False);

    Exit;
  end;

  inherited;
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
  FPickList := TStringList.Create;
  FMargins := TPadding.Create;
  FMargins.OnChange := MarginsChanged;
end;

destructor TGridPlacementItem.Destroy;
begin
  if Assigned(Collection) and (Collection.Owner is TCustomGridPanel) then
  begin
    TCustomGridPanel(Collection.Owner).ForgetItem(Self);
  end;

  inherited;
  FreeAndNil(FMargins);
  FreeAndNil(FPickList);
end;

procedure TGridPlacementItem.SetEditClass(const AValue: string);
begin
  if FEditClass <> AValue then
  begin
    FEditClass := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetPickList(AValue: TStrings);
begin
  FPickList.Assign(AValue);
end;

function TGridPlacementItem.IsPickListStored: Boolean;
begin
  Result := FPickList.Count > 0;
end;

procedure TGridPlacementItem.MarginsChanged(ASender: TObject);
begin
  Changed(False);
end;

procedure TGridPlacementItem.SetMargins(AValue: TPadding);
begin
  FMargins.Assign(AValue);
  Changed(False);
end;

function TGridPlacementItem.GetControlName: string;
begin
  { 컨트롤의 이름이 바뀌었으면(디자이너에서 Name 을 고침) 저장되는 이름도 그것이다. }
  if Assigned(FControl) and (FControl.Name <> '') then
  begin
    Exit(FControl.Name);
  end;

  Result := FControlName;
end;

function TGridPlacementItem.HasControl: Boolean;
begin
  Result := Assigned(FControl) or (FControlName <> '');
end;

function TGridPlacementItem.HasCell: Boolean;
begin
  Result := (FCol >= 0) and (FRow >= 0) and
    ((FCaption <> '') or (FEditClass <> '') or (FBackColor <> clNone) or (FColSpan > 1) or (FRowSpan > 1));
end;

procedure TGridPlacementItem.ReleaseControl;
begin
  FControl := nil;
  FControlName := '';
  FControlAlign := gcaFill;
  var LNotify := FMargins.OnChange;
  FMargins.OnChange := nil;
  FMargins.SetBounds(0, 0, 0, 0);
  FMargins.OnChange := LNotify;
end;

procedure TGridPlacementItem.TakeControl(ASource: TGridPlacementItem);
begin
  FControlName := ASource.ControlName;
  FControl := ASource.FControl;
  FControlAlign := ASource.FControlAlign;
  var LNotify := FMargins.OnChange;
  FMargins.OnChange := nil;
  FMargins.Assign(ASource.FMargins);
  FMargins.OnChange := LNotify;
end;

procedure TGridPlacementItem.Assign(ASource: TPersistent);
begin
  if ASource is TGridPlacementItem then
  begin
    var LSrc := TGridPlacementItem(ASource);
    TakeControl(LSrc);
    FEditClass := LSrc.FEditClass;
    FPickList.Assign(LSrc.FPickList);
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

function TGridPlacements.IndexOfItem(AItem: Pointer): Integer;
begin
  for var I := 0 to Count - 1 do
  begin
    if Pointer(Items[I]) = AItem then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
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
    { 고칠 칸이 있으면 Tab 으로 들어올 수 있어야 한다. }
    if not (csDesigning in TCustomGridPanel(Owner).ComponentState) and TCustomGridPanel(Owner).HasEditCells then
    begin
      TCustomGridPanel(Owner).TabStop := True;
    end;

    TCustomGridPanel(Owner).BandChanged;
  end;
end;

{$ENDREGION}

{$REGION '칸 편집기'}
resourcestring
  SCellEditClassUnknown = '칸 편집기 클래스 "%s" 를 찾을 수 없습니다. RegisterClass 로 등록해야 합니다.';

var
  GridPanelTexts: array[0..0] of TResStringItem;

type
  TCellEditClass = class of TComponent;

const
  { 앱이 등록하지 않아도 되는 편집기 }
  CELL_EDIT_CLASSES: array[0..8] of TCellEditClass = (TEdit, TComboBox, TSpinEdit, TDateTimePicker, TCheckBox, TMemo,
    TMaskEdit, TButtonEdit, TColorButton);

function GridCellEditClasses: TArray<string>;
begin
  Result := nil;
  for var LClass in CELL_EDIT_CLASSES do
  begin
    Result := Result + [string(LClass.ClassName)];
  end;
end;

function FindCellEditClass(const AName: string): TComponentClass;
begin
  for var LClass in CELL_EDIT_CLASSES do
  begin
    if SameText(LClass.ClassName, AName) then
    begin
      Exit(LClass);
    end;
  end;

  var LFound := GetClass(AName);
  if (LFound = nil) or not LFound.InheritsFrom(TCustomControl) then
  begin
    raise EClassNotFound.Create(SRes(@SCellEditClassUnknown, [AName]));
  end;

  Result := TComponentClass(LFound);
end;

function ReadCellDate(const AText: string; out AValue: TDateTime): Boolean;
begin
  { 저장된 날짜는 대개 ISO 꼴이다 — PC 의 날짜 형식보다 먼저 읽는다. }
  Result := TryISO8601ToDate(AText.Trim, AValue, False) or TryStrToDateTime(AText.Trim, AValue);
end;

{ 칸의 글자를 편집기에 넣는다. 모르는 컨트롤은 published 인 Text·Checked·Value·Caption 에서 처음 있는 것을 쓴다. }
procedure WriteEditor(AEditor: TControl; const AText: string; APickList: TStrings);
begin
  if AEditor is TComboBox then
  begin
    var LCombo := TComboBox(AEditor);
    LCombo.Items.Assign(APickList);
    { 목록에 없는 값도 보이게 한다 — 고르기 전용 콤보는 목록에 없는 글자를 보이지 못한다. }
    if (AText <> '') and (LCombo.Items.IndexOf(AText) < 0) then
    begin
      LCombo.Items.Insert(0, AText);
    end;

    LCombo.Text := AText;
  end
  else
  if AEditor is TSpinEdit then
  begin
    var LValue: TDecimal;
    if not TryReadNumber(AText, LValue) then
    begin
      LValue := 0;
    end;

    { 적힌 자릿수만큼 — 1.50 은 두 자리다 }
    var LNumber := AText.Trim;
    var LPoint := LNumber.LastIndexOfAny(['.', FormatSettings.DecimalSeparator]);
    { 기본 범위(0..100)로 값이 잘리지 않게 넓혀 둔다. 좁히는 것은 OnCreateEditor 의 몫이다. }
    TSpinEdit(AEditor).DecimalPlaces := LNumber.Length - LPoint - 1;
    TSpinEdit(AEditor).Min := -MaxDouble;
    TSpinEdit(AEditor).Max := MaxDouble;
    TSpinEdit(AEditor).Value := LValue.ToDouble;
  end
  else
  if AEditor is TCustomEdit then
  begin
    TCustomEdit(AEditor).Text := AText;
  end
  else
  if AEditor is TMemo then
  begin
    TMemo(AEditor).Text := AText;
  end
  else
  if AEditor is TDateTimePicker then
  begin
    var LDate: TDateTime;
    if not ReadCellDate(AText, LDate) then
    begin
      LDate := System.SysUtils.Date;
    end;

    TDateTimePicker(AEditor).DateTime := LDate;
  end
  else
  if AEditor is TColorButton then
  begin
    var LColor: Integer;
    TColorButton(AEditor).Color := if IdentToColor(AText, LColor) or TryStrToInt(AText, LColor) then TColor(LColor) else clBlack;
  end
  else
  begin
    for var LName in ['Text', 'Checked', 'Value', 'Caption'] do
    begin
      if IsPublishedProp(AEditor, LName) then
      begin
        if LName = 'Checked' then
        begin
          SetOrdProp(AEditor, LName, Ord(SameText(AText, 'True')));
        end
        else
        begin
          SetPropValue(AEditor, LName, AText);
        end;

        Break;
      end;
    end;
  end;
end;

function ReadEditor(AEditor: TControl): string;
begin
  Result := '';
  if AEditor is TSpinEdit then
  begin
    Result := FloatToStrF(TSpinEdit(AEditor).Value, ffFixed, 18, TSpinEdit(AEditor).DecimalPlaces,
      TFormatSettings.Invariant);
  end
  else
  if AEditor is TCustomEdit then
  begin
    Result := TCustomEdit(AEditor).Text;
  end
  else
  if AEditor is TMemo then
  begin
    Result := TMemo(AEditor).Text;
  end
  else
  if AEditor is TDateTimePicker then
  begin
    Result := FormatDateTime('yyyy-mm-dd', TDateTimePicker(AEditor).DateTime);
  end
  else
  if AEditor is TColorButton then
  begin
    Result := ColorToString(TColorButton(AEditor).Color);
  end
  else
  begin
    for var LName in ['Text', 'Checked', 'Value', 'Caption'] do
    begin
      if IsPublishedProp(AEditor, LName) then
      begin
        if LName = 'Checked' then
        begin
          Exit(BoolToStr(GetOrdProp(AEditor, LName) <> 0, True));
        end;

        Exit(string(GetPropValue(AEditor, LName, True)));
      end;
    end;
  end;
end;

type
  { 편집기마다 published 로 내지 않은 것이 있다 }
  TEditorPeek = class(TCustomControl);
  TDateEditorPeek = class(TDateTimePicker);

function TCustomGridPanel.CanEdit(AItem: TGridPlacementItem): Boolean;
begin
  Result := Assigned(AItem) and (AItem.EditClass <> '') and (AItem.Col >= 0) and (AItem.Row >= 0) and Enabled and
    not (csDesigning in ComponentState) and ((AItem = FEditItem) or not AItem.HasControl);
end;

function TCustomGridPanel.HasEditCells: Boolean;
begin
  for var I := 0 to FControlCollection.Count - 1 do
  begin
    if FControlCollection[I].EditClass <> '' then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function TCustomGridPanel.HasTabCells: Boolean;
begin
  Result := False;
  for var I := 0 to FControlCollection.Count - 1 do
  begin
    if CanEdit(FControlCollection[I]) then
    begin
      Exit(True);
    end;
  end;
end;

function TCustomGridPanel.EditCell(ACol, ARow: Integer): Boolean;
begin
  var LItem := CellItemAt(ACol, ARow);
  if not CanEdit(LItem) then
  begin
    Exit(False);
  end;

  if LItem = FEditItem then
  begin
    FEditor.SetFocus;
    Exit(True);
  end;

  if not EndEdit then
  begin
    Exit(False);
  end;

  { OnCellEdited 가 칸을 지웠을 수도 있다 }
  LItem := CellItemAt(ACol, ARow);
  if not CanEdit(LItem) then
  begin
    Exit(False);
  end;

  var LEditor := FindCellEditClass(LItem.EditClass).Create(Self) as TControl;
  try
    LEditor.Visible := False;
    LEditor.Parent := Self;
    if LEditor is TCustomEdit then
    begin
      TCustomEdit(LEditor).Standalone := False;
      TCustomEdit(LEditor).ShowClearButton := False;
      TCustomEdit(LEditor).SpecialKeys := [eskReturn, eskEscape];
    end
    else
    if LEditor is TDateTimePicker then
    begin
      TDateTimePicker(LEditor).ShowBorder := False;
    end;

    if IsPublishedProp(LEditor, 'Alignment') and not (LEditor is TCheckBox) then
    begin
      SetOrdProp(LEditor, 'Alignment', Ord(if LItem.CellKind = gckValue then taRightJustify else LItem.Alignment));
    end;

    if (LEditor is TCustomEdit) or (LEditor is TMemo) or (LEditor is TDateTimePicker) then
    begin
      var LFont := TEditorPeek(LEditor).Font;
      LFont.Assign(Font);
      if LItem.FontName <> '' then
      begin
        LFont.Name := LItem.FontName;
      end;

      if LItem.FontSize > 0 then
      begin
        LFont.Size := LItem.FontSize;
      end;

      LFont.Style := LItem.FontStyle;
    end;

    WriteEditor(LEditor, LItem.Caption, LItem.PickList);
    if Assigned(FOnCreateEditor) then
    begin
      FOnCreateEditor(Self, LItem, LEditor);
    end;

    TEditorPeek(LEditor).OnExit := EditorExit;
    TEditorPeek(LEditor).OnKeyDown := EditorKeyDown;
  except
    LEditor.Free;
    raise;
  end;

  FEditStart := ReadEditor(LEditor);
  FEditor := LEditor;
  FEditItem := LItem;
  FCurrentItem := LItem;
  { 배치는 미리 넣은 컨트롤과 같은 길로 한다 — 칸 전체·여백·칸을 벗어나지 않음이 그대로 지켜진다. }
  LItem.FControl := LEditor;
  LEditor.Visible := True;
  Realign;
  Invalidate;
  LEditor.SetFocus;
  if LEditor is TCustomEdit then
  begin
    TCustomEdit(LEditor).SelectAll;
  end;

  Result := True;
end;

procedure TCustomGridPanel.HideEditor;
begin
  var LEditor := FEditor;
  if Assigned(FEditItem) then
  begin
    FEditItem.FControl := nil;
  end;

  FEditItem := nil;
  FEditor := nil;
  if LEditor = nil then
  begin
    Exit;
  end;

  FreeAndNil(FEndedEditor);
  FEndedEditor := LEditor;
  LEditor.Visible := False;
  Realign;
  Invalidate;
end;

function TCustomGridPanel.EndEdit(AAccept: Boolean): Boolean;
begin
  Result := True;
  var LStays := FEditorStays;
  FEditorStays := False;
  if (FEditor = nil) or (AAccept and FTypedKeptBack) then
  begin
    Exit;
  end;

  var LItem := FEditItem;
  var LText := ReadEditor(FEditor);
  if AAccept and (LText <> FEditStart) then
  begin
    var LAccept := True;
    if Assigned(FOnCellEdited) then
    begin
      FOnCellEdited(Self, LItem, LText, LAccept);
    end;

    if not LAccept then
    begin
      if Assigned(FEditor) then
      begin
        FEditor.SetFocus;
      end;

      Exit(False);
    end;

    { 이벤트가 편집을 끝내거나 칸을 지웠으면 넣을 곳이 없다 }
    if FEditItem <> LItem then
    begin
      Exit;
    end;

    { 제자리에서 확정한다: 값만 넣고 치던 칸은 그대로 둔다 }
    if LStays then
    begin
      FEditStart := LText;
    end
    else
    begin
      HideEditor;
    end;

    LItem.Caption := LText;
  end
  else
  if not LStays then
  begin
    HideEditor;
  end;
end;

procedure TCustomGridPanel.ForgetItem(AItem: TGridPlacementItem);
begin
  if FCurrentItem = AItem then
  begin
    FCurrentItem := nil;
  end;

  if FEditItem = AItem then
  begin
    HideEditor;
  end;
end;

function TCustomGridPanel.EditorHasPopup: Boolean;
begin
  { 목록·달력이 떠 있으면 포커스도 Enter·Esc 도 그것의 것이다. }
  Result := ((FEditor is TDropdownEdit) and TDropdownEdit(FEditor).DroppedDown) or
    ((FEditor is TDateTimePicker) and TDateEditorPeek(FEditor).IsDropdownOpen);
end;

procedure TCustomGridPanel.EditorExit(ASender: TObject);
begin
  if (ASender = FEditor) and not EditorHasPopup then
  begin
    EndEdit;
  end;
end;

procedure TCustomGridPanel.EditorKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if (ASender <> FEditor) or EditorHasPopup then
  begin
    Exit;
  end;

  case AKey of
    VK_RETURN:
      begin
        { 여러 줄 편집기의 Enter 는 줄바꿈이다. 마치려면 Ctrl+Enter. }
        if (FEditor is TMemo) and not (ssCtrl in AShift) then
        begin
          Exit;
        end;

        AKey := 0;
        if not FEditor.FinishEdit then
        begin
          Exit;
        end;

        var LWindow := FEditor.WindowControl;
        if Assigned(LWindow) then
        begin
          LWindow.FocusNext(False);
        end;
      end;

    VK_ESCAPE:
      begin
        AKey := 0;
        EndEdit(False);
        SetFocus;
      end;
  end;
end;

function TCustomGridPanel.TakesChildKey(AFrom: Vcl.Base.Controls.TControl; AKey: Word; AShift: TShiftState): Boolean;
begin
  { 편집기가 Enter·Esc 를 스스로 받지 않는 종류(날짜·체크)일 때 — 폼의 기본·취소 단추보다 먼저다. }
  Result := False;
  if Assigned(FEditor) and FEditor.HoldsControl(AFrom) then
  begin
    var LKey := AKey;
    EditorKeyDown(FEditor, LKey, AShift);
    Result := LKey = 0;
  end;
end;

function TCustomGridPanel.InputUnread(out AReason: string): Boolean;
begin
  { 편집기가 읽지 못한 것은 편집기가 먼저 답한다 }
  Result := Assigned(FEditor) and not EditorHasPopup and not FinishEdit;
  AReason := if Result then SLangDef('grid.edit.invalid', '값이 올바르지 않습니다') else '';
end;

function TCustomGridPanel.HoldsTyped: Boolean;
begin
  Result := Assigned(FEditor) and not (csDestroying in ComponentState);
end;

procedure TCustomGridPanel.KeepBackTyped(AOn: Boolean);
begin
  FTypedKeptBack := AOn;
end;

procedure TCustomGridPanel.DropTyped;
begin
  if HoldsTyped then
  begin
    EndEdit(False);
  end;
end;

function TCustomGridPanel.FinishEdit: Boolean;
begin
  if Assigned(FEditor) and not EditorHasPopup then
  begin
    if not FEditor.FinishEdit then
    begin
      Exit(False);
    end;

    FEditorStays := Vcl.Base.Controls.FinishingInPlace;
    if not EndEdit then
    begin
      Exit(False);
    end;
  end;

  Result := inherited FinishEdit;
end;

procedure TCustomGridPanel.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LCol, LRow: Integer;
  if (AButton = mbLeft) and not (csDesigning in ComponentState) and HasEditCells and
    DesignCellAt(AX, AY, LCol, LRow) and not EditCell(LCol, LRow) then
  begin
    { 고칠 수 없는 칸을 눌렀다: 하던 편집을 마친다 }
    EndEdit;
  end;
end;

procedure TCustomGridPanel.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if ((AKey = VK_F2) or (AKey = VK_RETURN)) and (FEditor = nil) and HasEditCells then
  begin
    var LItem := FCurrentItem;
    for var I := 0 to FControlCollection.Count - 1 do
    begin
      if (LItem = nil) and CanEdit(FControlCollection[I]) then
      begin
        LItem := FControlCollection[I];
      end;
    end;

    if Assigned(LItem) and EditCell(LItem.Col, LItem.Row) then
    begin
      AKey := 0;
    end;
  end;
end;

function TCustomGridPanel.MoveTab(AFrom: Vcl.Base.Controls.TControl; AStops: TList; ABackwards: Boolean): Boolean;
begin
  Result := False;
  { 멈출 곳을 칸 차례(행 먼저)로 늘어놓는다: 고칠 칸은 그 항목, 미리 넣은 컨트롤은 그 안의 멈출 컨트롤들. }
  var LStops := TList.Create;
  try
    var LFrom := -1;
    for var R := 0 to FRowCollection.Count - 1 do
    begin
      for var C := 0 to FColumnCollection.Count - 1 do
      begin
        for var I := 0 to FControlCollection.Count - 1 do
        begin
          var LItem := FControlCollection[I];
          if (LItem.Col <> C) or (LItem.Row <> R) then
          begin
            Continue;
          end;

          if CanEdit(LItem) then
          begin
            if (LItem = FEditItem) or ((AFrom = Self) and (LItem = FCurrentItem)) then
            begin
              LFrom := LStops.Count;
            end;

            LStops.Add(LItem);
          end
          else
          if Assigned(LItem.Control) then
          begin
            for var K := 0 to AStops.Count - 1 do
            begin
              if LItem.Control.HoldsControl(Vcl.Base.Controls.TControl(AStops[K])) then
              begin
                LStops.Add(AStops[K]);
              end;
            end;
          end;
        end;
      end;
    end;

    { 칸을 정하지 않은 자식은 뒤에 }
    for var K := 0 to AStops.Count - 1 do
    begin
      var LStop := Vcl.Base.Controls.TControl(AStops[K]);
      if (LStop <> Self) and (LStop <> FEditor) and HoldsControl(LStop) and (LStops.IndexOf(LStop) < 0) then
      begin
        LStops.Add(LStop);
      end;
    end;

    if (LFrom < 0) and Assigned(AFrom) then
    begin
      LFrom := LStops.IndexOf(AFrom);
    end;

    { 값이 거부되면 그 칸에 머문다 }
    if not EndEdit then
    begin
      Exit(True);
    end;

    var LNext: Integer;
    if ABackwards then
    begin
      LNext := if AFrom = nil then LStops.Count - 1 else LFrom - 1;
    end
    else
    begin
      LNext := LFrom + 1;
    end;

    if (LNext < 0) or (LNext >= LStops.Count) then
    begin
      Exit;
    end;

    Result := True;
    if FControlCollection.IndexOfItem(LStops[LNext]) >= 0 then
    begin
      var LItem := TGridPlacementItem(LStops[LNext]);
      EditCell(LItem.Col, LItem.Row);
    end
    else
    begin
      Vcl.Base.Controls.TControl(LStops[LNext]).SetFocus;
    end;
  finally
    LStops.Free;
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

  FOwnSizes          := TDictionary<TControl, TSize>.Create;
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
  FreeAndNil(FOwnSizes);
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
    { 컨트롤이 선만큼 비켜 앉는다 }
    Realign;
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
  { 읽는 중에 들어온 자식은 파일의 항목이 이름으로 찾는다(ResolvePlacements) — 여기서 더하면 항목이 둘이 된다. }
  if not (csDesigning in ComponentState) or (ComponentState * [csLoading, csDestroying] <> []) then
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
  if not Assigned(LItem) then
  begin
    Exit;
  end;

  { 표의 칸은 컨트롤이 떠나도 남는다(Notification 과 같은 규칙) }
  if LItem.HasCell then
  begin
    LItem.ReleaseControl;
  end
  else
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

function TCustomGridPanel.CellItemAt(ACol, ARow: Integer): TGridPlacementItem;
begin
  Result := nil;
  for var I := 0 to FControlCollection.Count - 1 do
  begin
    var LItem := FControlCollection[I];
    if (LItem.Col < 0) or (LItem.Row < 0) or
      (ACol < LItem.Col) or (ACol >= LItem.Col + LItem.ColSpan) or
      (ARow < LItem.Row) or (ARow >= LItem.Row + LItem.RowSpan) then
    begin
      Continue;
    end;

    if (LItem.Control = nil) and (LItem.ControlName = '') then
    begin
      Exit(LItem);
    end;

    if Result = nil then
    begin
      Result := LItem;
    end;
  end;
end;

procedure TCustomGridPanel.ExpandRange(var ACol, ARow, AColSpan, ARowSpan: Integer);
begin
  var LRight := Min(ACol + Max(1, AColSpan), FColumnCollection.Count);
  var LBottom := Min(ARow + Max(1, ARowSpan), FRowCollection.Count);
  ACol := EnsureRange(ACol, 0, Max(0, FColumnCollection.Count - 1));
  ARow := EnsureRange(ARow, 0, Max(0, FRowCollection.Count - 1));
  LRight := Max(LRight, ACol + 1);
  LBottom := Max(LBottom, ARow + 1);

  { 덩어리 하나를 품으면 다른 덩어리에 걸칠 수 있다 — 더 넓어지지 않을 때까지 돈다. }
  var LGrown := True;
  while LGrown do
  begin
    LGrown := False;
    for var I := 0 to FControlCollection.Count - 1 do
    begin
      var LItem := FControlCollection[I];
      var LItemRight := Min(LItem.Col + LItem.ColSpan, FColumnCollection.Count);
      var LItemBottom := Min(LItem.Row + LItem.RowSpan, FRowCollection.Count);
      if (LItem.Col < 0) or (LItem.Row < 0) or (LItem.Col >= LRight) or (LItemRight <= ACol) or
        (LItem.Row >= LBottom) or (LItemBottom <= ARow) then
      begin
        Continue;
      end;

      if (LItem.Col < ACol) or (LItem.Row < ARow) or (LItemRight > LRight) or (LItemBottom > LBottom) then
      begin
        ACol := Min(ACol, LItem.Col);
        ARow := Min(ARow, LItem.Row);
        LRight := Max(LRight, LItemRight);
        LBottom := Max(LBottom, LItemBottom);
        LGrown := True;
      end;
    end;
  end;

  AColSpan := LRight - ACol;
  ARowSpan := LBottom - ARow;
end;

function TCustomGridPanel.MergeCells(ACol, ARow, AColSpan, ARowSpan: Integer): TGridPlacementItem;
begin
  Result := nil;
  if not EndEdit then
  begin
    Exit;
  end;

  ExpandRange(ACol, ARow, AColSpan, ARowSpan);

  { 범위 안의 항목을 왼쪽 위부터 모은다(한 칸에 글자와 컨트롤이 함께 있을 수도 있다). }
  var LInside: TArray<TGridPlacementItem> := nil;
  var LKept: TGridPlacementItem := nil;
  for var R := ARow to ARow + ARowSpan - 1 do
  begin
    for var C := ACol to ACol + AColSpan - 1 do
    begin
      for var I := 0 to FControlCollection.Count - 1 do
      begin
        var LItem := FControlCollection[I];
        if (LItem.Col <> C) or (LItem.Row <> R) then
        begin
          Continue;
        end;

        LInside := LInside + [LItem];
        if Assigned(LItem.Control) or (LItem.ControlName <> '') then
        begin
          if Assigned(LKept) then
          begin
            Exit;
          end;

          LKept := LItem;
        end;
      end;
    end;
  end;

  FControlCollection.BeginUpdate;
  try
    if Length(LInside) = 0 then
    begin
      LKept := FControlCollection.Add;
    end
    else
    if LKept = nil then
    begin
      LKept := LInside[0];
    end;

    var LText := '';
    for var LItem in LInside do
    begin
      if LItem.Caption <> '' then
      begin
        LText := LText + (if LText = '' then '' else ' ') + LItem.Caption;
      end;

      if LItem <> LKept then
      begin
        LItem.Free;
      end;
    end;

    LKept.Caption := LText;
    LKept.Col := ACol;
    LKept.Row := ARow;
    LKept.ColSpan := AColSpan;
    LKept.RowSpan := ARowSpan;
    Result := LKept;
  finally
    FControlCollection.EndUpdate;
  end;
end;

procedure TCustomGridPanel.UnmergeCells(ACol, ARow: Integer);
begin
  EndEdit;
  FControlCollection.BeginUpdate;
  try
    for var I := 0 to FControlCollection.Count - 1 do
    begin
      var LItem := FControlCollection[I];
      if (LItem.Col >= 0) and (LItem.Row >= 0) and
        (ACol >= LItem.Col) and (ACol < LItem.Col + LItem.ColSpan) and
        (ARow >= LItem.Row) and (ARow < LItem.Row + LItem.RowSpan) then
      begin
        LItem.ColSpan := 1;
        LItem.RowSpan := 1;
      end;
    end;
  finally
    FControlCollection.EndUpdate;
  end;
end;

procedure TCustomGridPanel.InsertBand(ABands: TGridBands; AIndex: Integer);
begin
  EndEdit;
  AIndex := EnsureRange(AIndex, 0, ABands.Count);
  var LIsColumn := ABands = FColumnCollection;

  FControlCollection.BeginUpdate;
  try
    { 옆 밴드의 크기를 물려받는다 — 비율은 서로 견주는 값이라 새 밴드가 옆과 같은 폭이 된다. }
    var LNeighbour: TGridBand := nil;
    if ABands.Count > 0 then
    begin
      LNeighbour := ABands[Max(0, AIndex - 1)];
    end;

    var LBand := ABands.Add;
    if Assigned(LNeighbour) then
    begin
      LBand.SizeStyle := LNeighbour.SizeStyle;
      LBand.Value := LNeighbour.Value;
    end;
    LBand.Index := AIndex;

    for var I := 0 to FControlCollection.Count - 1 do
    begin
      var LItem := FControlCollection[I];
      if LIsColumn then
      begin
        if LItem.Col >= AIndex then
        begin
          LItem.Col := LItem.Col + 1;
        end
        else
        if (LItem.Col >= 0) and (LItem.Col + LItem.ColSpan > AIndex) then
        begin
          LItem.ColSpan := LItem.ColSpan + 1;
        end;
      end
      else
      begin
        if LItem.Row >= AIndex then
        begin
          LItem.Row := LItem.Row + 1;
        end
        else
        if (LItem.Row >= 0) and (LItem.Row + LItem.RowSpan > AIndex) then
        begin
          LItem.RowSpan := LItem.RowSpan + 1;
        end;
      end;
    end;
  finally
    FControlCollection.EndUpdate;
  end;
end;

procedure TCustomGridPanel.DeleteBand(ABands: TGridBands; AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= ABands.Count) or (ABands.Count = 1) then
  begin
    Exit;
  end;

  EndEdit;

  var LIsColumn := ABands = FColumnCollection;

  FControlCollection.BeginUpdate;
  try
    ABands[AIndex].Free;

    for var I := FControlCollection.Count - 1 downto 0 do
    begin
      var LItem := FControlCollection[I];
      var LStart := if LIsColumn then LItem.Col else LItem.Row;
      var LSpan := if LIsColumn then LItem.ColSpan else LItem.RowSpan;
      if (LStart < 0) or (LStart + LSpan <= AIndex) then
      begin
        Continue;
      end;

      if LStart > AIndex then
      begin
        Dec(LStart);
      end
      else
      if LSpan > 1 then
      begin
        Dec(LSpan);
      end
      else
      begin
        if (LItem.Control = nil) and (LItem.ControlName = '') then
        begin
          LItem.Free;
        end
        else
        begin
          LItem.Col := -1;
          LItem.Row := -1;
          LItem.ColSpan := 1;
          LItem.RowSpan := 1;
        end;

        Continue;
      end;

      if LIsColumn then
      begin
        LItem.Col := LStart;
        LItem.ColSpan := LSpan;
      end
      else
      begin
        LItem.Row := LStart;
        LItem.RowSpan := LSpan;
      end;
    end;
  finally
    FControlCollection.EndUpdate;
  end;
end;

procedure TCustomGridPanel.InsertColumn(AIndex: Integer);
begin
  InsertBand(FColumnCollection, AIndex);
end;

procedure TCustomGridPanel.InsertRow(AIndex: Integer);
begin
  InsertBand(FRowCollection, AIndex);
end;

procedure TCustomGridPanel.DeleteColumn(AIndex: Integer);
begin
  DeleteBand(FColumnCollection, AIndex);
end;

procedure TCustomGridPanel.DeleteRow(AIndex: Integer);
begin
  DeleteBand(FRowCollection, AIndex);
end;

procedure TCustomGridPanel.SetGridSize(AColCount, ARowCount: Integer);
begin
  AColCount := Max(1, AColCount);
  ARowCount := Max(1, ARowCount);

  while FColumnCollection.Count < AColCount do
  begin
    InsertColumn(FColumnCollection.Count);
  end;

  while FColumnCollection.Count > AColCount do
  begin
    DeleteColumn(FColumnCollection.Count - 1);
  end;

  while FRowCollection.Count < ARowCount do
  begin
    InsertRow(FRowCollection.Count);
  end;

  while FRowCollection.Count > ARowCount do
  begin
    DeleteRow(FRowCollection.Count - 1);
  end;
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
  if (AOperation = opRemove) and (AComponent = FEndedEditor) then
  begin
    FEndedEditor := nil;
  end;

  if (AOperation = opRemove) and (AComponent = FEditor) then
  begin
    { 편집기가 밖에서 해제됐다 — 칸은 글자로 돌아간다. }
    if Assigned(FEditItem) then
    begin
      FEditItem.FControl := nil;
    end;

    FEditItem := nil;
    FEditor := nil;
  end;

  if (AOperation = opRemove) and (FControlCollection <> nil) and (AComponent is TControl) then
  begin
    if Assigned(FOwnSizes) then
    begin
      FOwnSizes.Remove(TControl(AComponent));
    end;

    for var I := FControlCollection.Count - 1 downto 0 do
    begin
      if FControlCollection[I].Control <> AComponent then
      begin
        Continue;
      end;

      { 표의 칸은 컨트롤이 지워져도 남는다 — 바탕색·글자·합친 칸이 함께 사라지면 표가 무너진다. }
      if FControlCollection[I].HasCell then
      begin
        FControlCollection[I].ReleaseControl;
      end
      else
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

  { 편집기에는 테두리가 없으므로 고치는 칸을 테두리로 보인다 }
  if Assigned(FEditItem) then
  begin
    D2D.DrawRect(CellRect(FEditItem.Col, FEditItem.Row, FEditItem.ColSpan, FEditItem.RowSpan), Theme('accent'), 1.0, 1.0);
  end;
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

    { 고치는 칸의 글자는 편집기에 있다 }
    if (LItem.Caption = '') or (LItem = FEditItem) then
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

{ ARect 안쪽으로 여백만큼 — 여백이 아무리 커도(음수여도) ARect 를 벗어나지 않는다. }
function InsetWithin(const ARect: TRect; AMargins: TMargins; APPI: Integer): TRect;
begin
  Result.Left := EnsureRange(ARect.Left + MulDiv(AMargins.Left, APPI, 96), ARect.Left, Max(ARect.Left, ARect.Right));
  Result.Top := EnsureRange(ARect.Top + MulDiv(AMargins.Top, APPI, 96), ARect.Top, Max(ARect.Top, ARect.Bottom));
  Result.Right := EnsureRange(ARect.Right - MulDiv(AMargins.Right, APPI, 96), Result.Left, Max(Result.Left, ARect.Right));
  Result.Bottom := EnsureRange(ARect.Bottom - MulDiv(AMargins.Bottom, APPI, 96), Result.Top, Max(Result.Top, ARect.Bottom));
end;

procedure TCustomGridPanel.AlignControls(AControl: TControl; var ARect: TRect);
begin
  { 바탕 배치가 먼저다 — 그것이 앵커대로 늘린 자식도 뒤에서 제 칸으로 돌아온다. }
  inherited;

  if FPlacing or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  FPlacing := True;
  try
    PlaceChildren;
  finally
    FPlacing := False;
  end;
end;

procedure TCustomGridPanel.LayoutChildren;
begin
  if not FPlacing then
  begin
    inherited;
  end;
end;

procedure TCustomGridPanel.ChildBoundsChanged(AChild: Vcl.Base.Controls.TControl);
begin
  inherited;

  if FPlacing or (csDestroying in ComponentState) or not (AChild is TControl) then
  begin
    Exit;
  end;

  { 디자이너가 끄는 동안은 따라가게 둔다 — 놓으면 DesignPlaceChild 가 칸에 넣는다. }
  FOwnSizes.AddOrSetValue(TControl(AChild), TSize.Create(TControl(AChild).Width, TControl(AChild).Height));
  if (csDesigning in ComponentState) or (csLoading in ComponentState) or (AChild.Align <> alNone) then
  begin
    Exit;
  end;

  Realign;
end;

procedure TCustomGridPanel.PlaceChildren;
var
  LColWidths: TArray<Integer>;
  LRowHeights: TArray<Integer>;
  LCtrlIdx: Integer;
begin
  if csDesigning in ComponentState then
  begin
    ResolvePlacements;
  end;

  LColWidths  := CalcBandSizes(FColumnCollection, ClientWidth  - Padding.Left - Padding.Right);
  LRowHeights := CalcBandSizes(FRowCollection,    ClientHeight - Padding.Top  - Padding.Bottom);

  var LNCols := Length(LColWidths);
  var LNRows := Length(LRowHeights);

  if (LNCols = 0) or (LNRows = 0) then
  begin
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
  { 경계선은 칸의 왼쪽·위 한 픽셀(마지막 칸은 오른쪽·아래도)에 그린다 — 칸을 채운 컨트롤이 그것을 가리지 않게 한다. }
  var LLine := Ord(FGridLines);

  { 주의: <b>글자만 있는 칸도 자리를 차지한다.</b> 라벨로 쓰는 칸을 비어 있다고 보면,
    칸을 지정하지 않은 자식이 흘러들어 <b>글자 위에 겹쳐</b> 놓인다 — 화면에서는
    "라벨이 사라졌다" 로 보이고 원인을 배치에서 찾기 어렵다. }
  for var I := 0 to FControlCollection.Count - 1 do
  begin
    var LCell := FControlCollection[I];
    { 글자가 없어도 합쳐 둔 칸은 한 덩어리다 — 안쪽에 선도, 흘러드는 자식도 없다. }
    if Assigned(LCell.Control) or
      (LCell.Caption = '') and (LCell.ColSpan = 1) and (LCell.RowSpan = 1) then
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

      if not LCtrl.Visible then
      begin
        Continue;
      end;

      var LPlace := PlacementOf(LCtrl);
      var LFixed := (LPlace.Col >= 0) and (LPlace.Row >= 0);

      { 칸을 정한 자식은 Align 이 있어도 제 칸이다. 칸이 없는 정렬 자식은 판 전체에 대한 것이라 두고 간다. }
      if not LFixed and (LCtrl.Align <> alNone) then
      begin
        Continue;
      end;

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

      var LCellRect := Rect(LColX[LCol] + LLine, LRowY[LRow] + LLine,
        LColX[LColEnd] - LLine * Ord(LColEnd = LNCols), LRowY[LRowEnd] - LLine * Ord(LRowEnd = LNRows));

      var LAlign := gcaFill;
      var LOwnItem := FControlCollection.FindByControl(LCtrl);
      if Assigned(LOwnItem) then
      begin
        LAlign := LOwnItem.ControlAlign;
        LCellRect := InsetWithin(LCellRect, LOwnItem.Margins, CurrentPPI);
      end;

      if (LCtrl is TCustomWinControl) and TCustomWinControl(LCtrl).AlignWithMargins then
      begin
        LCellRect := InsetWithin(LCellRect, TCustomWinControl(LCtrl).Margins, CurrentPPI);
      end;

      { 주의: <b>채우지 않는 자리에서는 자식의 크기를 그대로 둔다</b> — 단추가 칸 높이만큼
        늘어나면 표가 아니라 덩어리로 보인다. 칸보다 크면 칸에 맞춰 줄이기만 한다. }
      var LOwnSize: TSize;
      if not FOwnSizes.TryGetValue(LCtrl, LOwnSize) then
      begin
        LOwnSize := TSize.Create(LCtrl.Width, LCtrl.Height);
        FOwnSizes.Add(LCtrl, LOwnSize);
      end;

      var LW := Min(LOwnSize.cx, LCellRect.Width);
      var LH := Min(LOwnSize.cy, LCellRect.Height);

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
end;

procedure TCustomGridPanel.DesignPlaceChild(AChild: Vcl.Base.Controls.TControl; AX, AY: Integer);
begin
  if not (AChild is TControl) or (AChild.Parent <> Self) then
  begin
    Exit;
  end;

  var LCol, LRow: Integer;
  if (AX < 0) or (AY < 0) or not DesignCellAt(AX, AY, LCol, LRow) then
  begin
    Realign;
    Exit;
  end;

  ResolvePlacements;
  FControlCollection.BeginUpdate;
  try
    var LItem := FControlCollection.FindByControl(TControl(AChild));
    if LItem = nil then
    begin
      LItem := FControlCollection.Add;
      LItem.Control := TControl(AChild);
    end;

    var LTarget := CellItemAt(LCol, LRow);
    if (LTarget = nil) and LItem.HasCell then
    begin
      { 떠나는 칸에 남길 것이 있다: 컨트롤만 새 칸으로 간다 }
      LTarget := FControlCollection.Add;
      LTarget.Col := LCol;
      LTarget.Row := LRow;
    end;

    if LTarget = nil then
    begin
      LItem.Col := LCol;
      LItem.Row := LRow;
    end
    else
    if LTarget <> LItem then
    begin
      var LMoved := FControlCollection.Add;
      try
        LMoved.TakeControl(LItem);
        if LTarget.HasControl then
        begin
          { 그 칸의 컨트롤과 자리를 바꾼다 }
          LItem.TakeControl(LTarget);
        end
        else
        if LItem.HasCell then
        begin
          LItem.ReleaseControl;
        end
        else
        begin
          LItem.Free;
        end;

        LTarget.TakeControl(LMoved);
      finally
        LMoved.Free;
      end;
    end;
  finally
    FControlCollection.EndUpdate;
  end;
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
    if Assigned(LCell.Control) or (LCell.Col < 0) or (LCell.Row < 0) then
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
  GridPanelTexts[0].Res := @SCellEditClassUnknown; GridPanelTexts[0].Name := 'SCellEditClassUnknown';
  RegisterLangStrings('Vcl.GridPanel', GridPanelTexts);

finalization
  UnregisterLangStrings(GridPanelTexts);

end.
