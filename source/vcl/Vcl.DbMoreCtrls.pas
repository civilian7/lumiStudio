/// <summary>
///   DB 연동 컨트롤 — 증감·스크롤바, 글꼴·선·무늬 콤보, 색 팔레트, 체크·라디오 묶음, 드롭다운 단추, 좌우 목록,
///   검색 상자, 폴더 고르기, 이름/값 표와 표시 전용(게이지·흐르는 글자; 바코드는 Vcl.DbBarcode).
/// </summary>
/// <remarks>
///   <c>Vcl.DataControls</c>·<c>Vcl.DbValueCtrls</c> 와 같은 계약이다: <c>DataSource</c>·<c>DataField</c> 로 데이터셋에 잇거나
///   <c>BindTo</c> 로 다른 소스(JSON·XML)에 잇는다. 사용자가 값을 바꾸면 레코드를 편집 상태로 올리고,
///   레코드가 저장될 때 필드에 쓴다.
///   주의: 편집 상태로 올리지 못하면(읽기 전용 데이터셋·필드) 화면 값을 필드 값으로 <b>되돌린다</b> —
///   화면만 바뀌고 저장되지 않는 값을 남기지 않는다.
/// </remarks>
unit Vcl.DbMoreCtrls;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.UITypes,
  Vcl.WinControls,
  Vcl.Graphics,
  Data.DB,
  Vcl.UpDown,
  Vcl.RangeControls,
  Vcl.FontTypes,
  Vcl.FontComboBox,
  Vcl.LineCombos,
  Vcl.BrushComboBox,
  Vcl.ColorButton,
  Vcl.FontStyleGroup,
  Vcl.CheckControls,
  Vcl.CheckGroup,
  Vcl.DropDownButton,
  Vcl.ListBox,
  Vcl.DualListBox,
  Vcl.WinXCtrls,
  Vcl.Shell.ShellCtrls,
  Vcl.TreeView,
  Vcl.ValEdit,
  Vcl.Gauge,
  Vcl.ScrollText,
  System.DataBinding,
  Vcl.DbFieldLink;
{$ENDREGION}

type
  /// <summary>증감 단추. <c>Position</c> 을 정수 필드와 양방향으로 잇는다. 필드가 NULL 이면 <c>Min</c> 을 보인다.</summary>
  /// <remarks>
  ///   주의: 편집으로 치는 것은 <b>단추·키로 한 조작</b>뿐이다. 코드가 <c>Position</c> 에 넣은 값은 필드에 쓰지 않는다
  ///   (조상이 그 경로에서는 <c>OnClick</c> 을 내지 않는다).
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBUpDown = class(TUpDown)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnClick: TUpDownClickEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalClick(ASender: TObject; AButton: TUpDownButton);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>이을 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>단추나 키로 값을 올리고 내렸을 때 발생한다.</summary>
    property OnClick: TUpDownClickEvent read FUserOnClick write FUserOnClick;
  end;

  /// <summary>스크롤바. <c>Position</c> 을 정수 필드와 양방향으로 잇는다. 필드가 NULL 이면 <c>Min</c> 을 보인다.</summary>
  /// <remarks>
  ///   주의: 조상은 코드가 <c>Position</c> 에 넣은 값에도 <c>OnChange</c> 를 낸다 — 그래서 코드로 옮긴 위치도
  ///   편집으로 쳐서 필드에 쓴다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBScrollBar = class(TScrollBar)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnChange: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalOnChange(ASender: TObject);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>이을 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>위치가 바뀌면 발생한다(사용자 조작과 필드 변화 모두).</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>글꼴 콤보. 글꼴 이름(<c>SelectedFont</c>)을 문자열 필드와 양방향으로 잇는다. 필드가 NULL 이면 칸을 비운다.</summary>
  /// <remarks>
  ///   주의: 필드에 쓰는 것은 <b>확정한 값</b>뿐이다(목록에서 고르기·Enter·포커스 이동). 치는 도중의 글자는 쓰지 않는다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBFontComboBox = class(TFontComboBox)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnFontChange: TFontNameEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalFontChange(ASender: TObject; const AName: string);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>이을 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>사용자가 글꼴을 확정했을 때 발생한다.</summary>
    property OnFontChange: TFontNameEvent read FUserOnFontChange write FUserOnFontChange;
  end;

  /// <summary>글꼴 크기 콤보. 크기(<c>SelectedSize</c>)를 실수 필드와 양방향으로 잇는다. 필드가 NULL 이면 칸을 비운다.</summary>
  /// <remarks>
  ///   주의: 필드에 쓰는 것은 <b>확정한 값</b>뿐이다(목록에서 고르기·Enter·포커스 이동). 숫자로 읽히지 않는 글자는
  ///   조상이 확정으로 치지 않으므로 필드에 가지 않는다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBFontSizeComboBox = class(TFontSizeComboBox)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnSizeChange: TFontSizeEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalSizeChange(ASender: TObject; ASize: Double);
  protected
    /// <summary>글자를 고치는 즉시 편집을 시작한다. <c>OnSizeChange</c> 는 칸을 떠날 때 온다.</summary>
    procedure DoChange; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>이을 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>사용자가 크기를 확정했을 때 발생한다.</summary>
    property OnSizeChange: TFontSizeEvent read FUserOnSizeChange write FUserOnSizeChange;
  end;

  /// <summary>선모양 콤보. 고른 모양(<c>Kind</c>)의 서수를 정수 필드와 양방향으로 잇는다.</summary>
  /// <remarks>
  ///   주의: 필드가 NULL 이거나 목록에 없는 서수면 <b>고른 것이 없는 상태</b>(<c>ItemIndex = -1</c>)로 둔다 —
  ///   그대로 두면 앞 레코드의 모양이 이 레코드의 값처럼 보인다. 그 상태에서 <c>Kind</c> 는 <c>lskSolid</c> 를 돌려준다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBLineStyleComboBox = class(TLineStyleComboBox)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnChange: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalOnChange(ASender: TObject);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>이을 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>고른 값이 바뀌면 발생한다.</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>선굵기 콤보. 고른 굵기(<c>LineWidth</c>)를 실수 필드와 양방향으로 잇는다.</summary>
  /// <remarks>
  ///   주의: 목록에 없는 굵기는 <b>가장 가까운 항목</b>으로 보인다(조상의 규칙). 사용자가 고르기 전에는 필드 값을
  ///   건드리지 않으므로 보기만 해서는 값이 바뀌지 않는다.
  ///   주의: 필드가 NULL 이면 고른 것이 없는 상태(<c>ItemIndex = -1</c>)로 둔다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBLineWidthComboBox = class(TLineWidthComboBox)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnChange: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalOnChange(ASender: TObject);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>이을 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>고른 값이 바뀌면 발생한다.</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>채우기 무늬 콤보. 고른 무늬(<c>BrushStyle</c>)의 서수를 정수 필드와 양방향으로 잇는다.</summary>
  /// <remarks>
  ///   주의: 필드가 NULL 이거나 <c>TBrushStyle</c> 범위 밖이면 고른 것이 없는 상태(<c>ItemIndex = -1</c>)로 둔다.
  ///   그 상태에서 <c>BrushStyle</c> 은 <c>bsSolid</c> 를 돌려준다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBBrushComboBox = class(TBrushComboBox)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnChange: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalOnChange(ASender: TObject);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>이을 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>고른 값이 바뀌면 발생한다.</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>색 팔레트. 고른 색(<c>Selected</c>)을 <c>TColor</c> 값 그대로 정수 필드와 양방향으로 잇는다. 필드가 NULL 이면 <c>clNone</c>.</summary>
  /// <remarks>
  ///   사용자가 색을 고르면 <c>Selected</c> 를 그 색으로 옮긴 뒤 필드에 쓴다(조상은 고른 색을 알리기만 하고
  ///   <c>Selected</c> 는 호출측에 맡긴다). <c>OnPick</c> 은 그 뒤에 그대로 발생한다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBColorPalette = class(TColorPalette)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
  protected
    /// <summary>고른 색을 <c>Selected</c> 와 필드에 옮긴 뒤 조상의 통지를 낸다.</summary>
    /// <param name="AColor">사용자가 고른 색.</param>
    procedure DoPick(AColor: TColor); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>이을 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
  end;

  /// <summary>글꼴 스타일 단추 묶음. 켜진 속성(<c>Features</c>)을 비트마스크로 정수 필드와 양방향으로 잇는다. 필드가 NULL 이면 모두 끈다.</summary>
  /// <remarks>비트 번호는 <c>Ord(TFontFeature)</c> 다 — 굵게 1, 기울임 2, 밑줄 4, 취소선 8, 위 첨자 16, 아래 첨자 32.</remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBFontStyleGroup = class(TFontStyleGroup)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnFeatureToggle: TFontFeatureEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalFeatureToggle(ASender: TObject; AFeature: TFontFeature; AOn: Boolean);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>이을 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>사용자가 속성 단추를 켜고 껐을 때 발생한다.</summary>
    property OnFeatureToggle: TFontFeatureEvent read FUserOnFeatureToggle write FUserOnFeatureToggle;
  end;

  /// <summary>라디오 단추 하나. 필드 글자가 <c>ValueChecked</c> 와 같으면 켜지고, 누르면 <c>ValueChecked</c> 를 필드에 쓴다.</summary>
  /// <remarks>
  ///   한 필드의 선택지마다 단추를 하나씩 두고 같은 <c>DataField</c>·<c>GroupIndex</c> 에 서로 다른
  ///   <c>ValueChecked</c> 를 준다. 필드가 NULL 이거나 어느 값과도 맞지 않으면 모두 꺼진다.
  ///   주의: 누르면 레코드를 편집 상태로 올리고 <b>그 자리에서</b> 필드에 쓴다(저장은 레코드를 저장할 때).
  ///   다른 컨트롤처럼 저장 때까지 미루면, 같은 필드의 다른 단추가 편집 진입 통지에 옛 값으로 되켜지면서
  ///   방금 누른 단추를 끈다.
  ///   주의: 비교는 <b>대소문자를 가린다</b>.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBRadioButton = class(TRadioButton)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnClick: TNotifyEvent;
    FValueChecked: string;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalClick(ASender: TObject);
    procedure RevertGroup;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>이을 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>이 단추가 뜻하는 필드 값. 필드 글자가 이것과 같으면 켜진다.</summary>
    property ValueChecked: string read FValueChecked write FValueChecked;
    /// <summary>눌러서 켰을 때 발생한다.</summary>
    property OnClick: TNotifyEvent read FUserOnClick write FUserOnClick;
  end;

  /// <summary>
  ///   체크 묶음. 켜진 항목을 <b>항목 번호의 비트마스크</b>로 정수 필드에, <c>StoreValues</c> 를 켜면 <b>저장값의 목록</b>으로
  ///   문자열 필드에 잇는다. 필드가 NULL 이면 모두 끈다.
  /// </summary>
  /// <remarks>
  ///   비트마스크에서는 항목 0 이 1, 항목 1 이 2, 항목 2 가 4 … 이다. 중간 상태(<c>scsGrayed</c>)는 꺼진 것으로 쓴다.
  ///   주의: 비트는 <b>항목의 자리</b>를 가리킨다. 항목을 끼워 넣거나 옮기거나 <c>Sorted</c> 로 순서가 바뀌면 이미 저장된
  ///   값이 다른 항목을 가리킨다 — 새 항목은 끝에만 더한다. 자리가 바뀔 수 있으면 <c>StoreValues</c> 를 쓴다.
  ///   주의: 32비트 정수 필드에는 31개, 64비트 필드에는 63개까지 담긴다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBCheckGroup = class(TCheckGroup)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnItemCheck: TCheckGroupItemEvent;
    FStoreValues: Boolean;
    FDelimiter: Char;
    { the items the field was last read for, see ItemsKey }
    FReadKey: string;
    { checked by the user and not written yet }
    FPending: Boolean;
    function  FieldParts: TArray<string>;
    function  FieldTextOfChecks: string;
    function  IndexOfPart(const APart: string): Integer;
    function  ItemsKey: string;
    procedure ReadAgain;
    procedure SetDelimiter(AValue: Char);
    procedure SetStoreValues(AValue: Boolean);
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalItemCheck(ASender: TObject; AIndex: Integer);
  protected
    /// <summary>레코드보다 늦게 온 항목, 자리나 저장값이 바뀐 항목에 필드 값을 다시 맞춘다. 필드는 바꾸지 않는다.</summary>
    procedure ItemsCountChanged; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>이을 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>켜진 항목을 자리의 비트 대신 <b>저장값</b>(<c>Value</c>, 없으면 캡션)으로 쓴다: <c>A,C</c>. 기본 False.</summary>
    /// <remarks>
    ///   <para>항목을 옮기거나 정렬하거나 가운데에 더해도 저장된 뜻이 그대로다. 문자열 필드에 잇는다. 저장값을 찾는 규칙은
    ///   라디오 그룹과 같고, 켜진 것이 없으면 NULL 을 쓴다.</para>
    ///   <para>필드에 있으나 항목에 없는 값은 보이지 않지만 <b>지우지 않는다</b> — 체크를 바꿔 저장해도 뒤에 남는다.</para>
    ///   <para>주의: 저장값이 비었거나 <c>Delimiter</c> 가 들어 있는 항목을 켜면, 또 목록이 필드보다 길면 쓸 때
    ///   <c>EDatabaseError</c> 가 난다. 잘린 목록을 저장하지 않는다.</para>
    ///   <para>주의: 이미 저장된 비트 값을 바꿔 주지는 않는다. 자료가 있는 필드에서 켜려면 자료를 먼저 옮긴다.</para>
    /// </remarks>
    property StoreValues: Boolean read FStoreValues write SetStoreValues default False;
    /// <summary><c>StoreValues</c> 일 때 필드 안에서 저장값을 가르는 글자(기본 쉼표).</summary>
    property Delimiter: Char read FDelimiter write SetDelimiter default ',';
    /// <summary>항목 하나의 체크 상태가 바뀌면 발생한다(사용자 조작과 필드 변화 모두).</summary>
    property OnItemCheck: TCheckGroupItemEvent read FUserOnItemCheck write FUserOnItemCheck;
  end;

  /// <summary>체크 목록 드롭다운 단추. 체크한 항목의 캡션을 <c>Delimiter</c> 로 이어 문자열 필드와 양방향으로 잇는다. 필드가 NULL 이면 모두 끈다.</summary>
  /// <remarks>
  ///   주의: 필드에 적힌 이름 중 <c>Items</c> 에 <b>없는 것은 보이지 않고</b>, 사용자가 체크를 바꿔 저장하면
  ///   필드에서도 사라진다. 캡션에 <c>Delimiter</c> 글자가 들어 있으면 나뉘어 읽힌다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBDropDownCheckBoxButton = class(TDropDownCheckBoxButton)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FDelimiter: Char;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
  protected
    /// <summary>목록에서 체크가 바뀐 것을 필드에 옮긴 뒤 조상의 통지(<c>OnCheckChange</c>)를 낸다.</summary>
    /// <param name="AContent">열려 있는 드롭다운 내용.</param>
    procedure DoContentPreview(AContent: TDropDownContent); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>이을 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>필드 안에서 이름을 가르는 글자(기본 쉼표).</summary>
    property Delimiter: Char read FDelimiter write FDelimiter default ',';
  end;

  /// <summary>좌우 목록. 오른쪽(고른) 목록의 문구를 <c>Delimiter</c> 로 이어 문자열 필드와 양방향으로 잇는다. 필드가 NULL 이면 고른 것이 없다.</summary>
  /// <remarks>
  ///   고를 수 있는 항목 전체는 미리 넣어 둔다(<c>AddAvailable</c>). 레코드가 바뀌면 필드에 적힌 순서대로 오른쪽에
  ///   옮겨 놓고 나머지는 왼쪽에 둔다.
  ///   주의: 필드에 적힌 이름 중 <b>어느 목록에도 없는 것은 보이지 않고</b>, 사용자가 항목을 옮겨 저장하면 필드에서도
  ///   사라진다. 문구에 <c>Delimiter</c> 글자가 들어 있으면 나뉘어 읽힌다.
  ///   주의: 잠긴 항목(<c>Locked</c>)도 필드 값을 따라 옮겨진다 — 잠금은 사용자 조작만 막는다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBDualListBox = class(TDualListBox)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FDelimiter: Char;
    FUserOnMove: TDualMoveEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalMove(ASender: TObject; AToSelected: Boolean);
  protected
    /// <summary>데이터 소스에 이어져 있으면 고른 목록을 <c>.dfm</c> 에 쓰지 않는다 — 그것은 필드 값에서 온다.</summary>
    /// <returns>쓸 것이면 True.</returns>
    function  IsSelectedItemsStored: Boolean; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>이을 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>필드 안에서 이름을 가르는 글자(기본 쉼표).</summary>
    property Delimiter: Char read FDelimiter write FDelimiter default ',';
    /// <summary>사용자가 항목을 옮길 때마다 발생한다.</summary>
    property OnMove: TDualMoveEvent read FUserOnMove write FUserOnMove;
  end;

  /// <summary>검색 상자. 글자를 문자열 필드와 양방향으로 잇는다. 필드가 NULL 이면 칸을 비운다.</summary>
  /// <remarks>
  ///   <c>OnTextChanged</c> 는 글자 변화를 모아서 알리지만(<c>ChangeDelay</c>), 필드에는 친 글자가 바로 이어진다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBSearchBox = class(TSearchBox)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
  protected
    /// <summary>사용자가 바꾼 글자를 필드에 옮긴 뒤 조상의 통지(<c>OnTextChanged</c>)를 낸다.</summary>
    /// <param name="AText">바뀐 검색어.</param>
    procedure DoTextChanged(const AText: string); override;
    procedure TextTyped; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>이을 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
  end;

  /// <summary>폴더 고르기 칸. 고른 경로(<c>Path</c>)를 문자열 필드와 양방향으로 잇는다. 필드가 NULL 이면 칸을 비운다.</summary>
  /// <remarks>필드의 경로가 지금 이 컴퓨터에 없어도 글자 그대로 보인다 — 있는지는 드롭다운을 열 때만 본다.</remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBShellTreeComboBox = class(TShellTreeComboBox)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnChange: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalOnChange(ASender: TObject);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>이을 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>사용자가 폴더를 골랐을 때 발생한다.</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>여러 칸 목록 드롭다운 단추. 고른 행의 <c>KeyColumn</c> 칸 글자를 문자열 필드와 양방향으로 잇는다.</summary>
  /// <remarks>
  ///   필드 값과 <c>KeyColumn</c> 칸이 같은 <b>첫 행</b>을 고른 것으로 보이고, 단추에는 그 행의 첫 칸을 적는다
  ///   (조상이 고를 때 하는 것과 같다).
  ///   주의: 필드가 NULL 이거나 맞는 행이 없으면 고른 것이 없는 상태(<c>SelectedRow = -1</c>)가 되고 단추 글자를 비운다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBListButton = class(TListButton)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FKeyColumn: Integer;
    FUserOnSelect: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalSelect(ASender: TObject);
    function  KeyOfRow(ARow: Integer; const AKey: string): Boolean;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>이을 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>필드에 담을 값이 있는 칸 번호(0부터, 기본 0).</summary>
    property KeyColumn: Integer read FKeyColumn write FKeyColumn default 0;
    /// <summary>사용자가 행을 골라 확정했을 때 발생한다.</summary>
    property OnSelect: TNotifyEvent read FUserOnSelect write FUserOnSelect;
  end;

  /// <summary>트리 드롭다운 단추. 고른 노드의 <b>경로</b>(뿌리부터 노드 글자를 <c>PathDelimiter</c> 로 이은 것)를 문자열 필드와 양방향으로 잇는다.</summary>
  /// <remarks>
  ///   노드 글자만 담으면 가지가 달라도 이름이 같은 노드를 가르지 못해 경로를 담는다.
  ///   주의: 조상의 <c>SelectedNode</c> 는 드롭다운에서 고를 때만 바뀌고 밖에서 넣을 길이 없다. 그래서 이 클래스가
  ///   <c>SelectedNode</c> 를 <b>다시 선언</b>해 필드가 가리키는 노드를 돌려준다 — 변수를 조상 타입
  ///   (<c>TDropDownTreeViewButton</c>)으로 잡고 읽으면 마지막으로 <b>드롭다운에서 고른</b> 노드가 나온다.
  ///   주의: 필드가 NULL 이거나 경로에 맞는 노드가 없으면 <c>SelectedNode</c> 는 nil 이고 단추 글자를 비운다.
  ///   노드 글자에 <c>PathDelimiter</c> 가 들어 있으면 경로가 어긋난다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBDropDownTreeViewButton = class(TDropDownTreeViewButton)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FNodePath: string;
    FPathDelimiter: Char;
    FUserOnSelect: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    function  FindNode(const APath: string): TTreeNode;
    function  GetSelectedNode: TTreeNode;
    procedure InternalSelect(ASender: TObject);
    function  PathOf(ANode: TTreeNode): string;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
    /// <summary>필드가 가리키는(또는 방금 고른) 노드. 없으면 nil.</summary>
    /// <remarks>주의: 경로로 매번 찾는다 — 노드를 지우거나 이름을 바꾼 뒤에도 사라진 노드를 가리키지 않는다.</remarks>
    property SelectedNode: TTreeNode read GetSelectedNode;
    /// <summary>고른 노드의 경로. 필드에 담기는 값 그대로다.</summary>
    property SelectedPath: string read FNodePath;
  published
    /// <summary>이을 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>경로에서 노드 글자를 가르는 글자(기본 <c>/</c>).</summary>
    property PathDelimiter: Char read FPathDelimiter write FPathDelimiter default '/';
    /// <summary>사용자가 노드를 골라 확정했을 때 발생한다.</summary>
    property OnSelect: TNotifyEvent read FUserOnSelect write FUserOnSelect;
  end;

  /// <summary>이름/값 표. 행들을 <c>이름=값</c> 줄로 적어 메모·문자열 필드 하나와 양방향으로 잇는다.</summary>
  /// <remarks>
  ///   <c>RowsFromField</c> 가 꺼져 있으면(기본) 행은 컨트롤에 정해 둔 그대로이고 값만 이름으로 찾아 채운다 —
  ///   필드에 없는 이름은 빈 값이 되고, 필드가 NULL 이면 모든 값이 빈다. 켜면 레코드마다 필드의 줄로 행을 다시 만든다.
  ///   주의: 꺼진 상태에서 필드에만 있는 이름은 <b>보이지 않고</b>, 사용자가 값을 고쳐 저장하면 필드에서도 사라진다.
  ///   주의: 값에 줄바꿈이 들어 있으면 다음 줄이 다른 행으로 읽힌다. 이름에는 <c>=</c> 를 쓸 수 없다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBValueListEditor = class(TValueListEditor)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FRowsFromField: Boolean;
    FUserOnValueChanged: TValueListEditChangeEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalValueChanged(ASender: TObject; AIndex: Integer; const AKey, AValue: string);
    procedure SetRowsFromField(AValue: Boolean);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>이을 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>켜면 레코드마다 필드의 줄로 행을 다시 만든다. 끄면(기본) 정해 둔 행에 값만 채운다.</summary>
    /// <remarks>주의: 켜 두면 코드나 디자이너로 넣어 둔 행은 필드를 읽는 순간 지워진다.</remarks>
    property RowsFromField: Boolean read FRowsFromField write SetRowsFromField default False;
    /// <summary>사용자가 값을 고쳐 확정했을 때 발생한다.</summary>
    property OnValueChanged: TValueListEditChangeEvent read FUserOnValueChanged write FUserOnValueChanged;
  end;

  /// <summary>게이지. 숫자 필드의 값을 <c>Value</c> 로 <b>보여 주기만</b> 한다. 필드가 NULL 이면 <c>Minimum</c> 을 가리킨다.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBGauge = class(TGauge)
  strict private
    FLink: TDBFieldLink;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>보여 줄 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
  end;

  /// <summary>흐르는 글자판. 문자열·메모 필드의 내용을 <c>Lines</c> 로 <b>보여 주기만</b> 한다. 필드가 NULL 이면 비운다.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBScrollText = class(TScrollText)
  strict private
    FLink: TDBFieldLink;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>보여 줄 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

resourcestring
  SCheckGroupValueNotStored = 'The value "%s" of the item "%s" cannot be stored in a list separated by "%s"';
  SCheckGroupListTooLong = 'The checked values "%s" do not fit in the field %s';

const
  { 비트마스크로 담을 수 있는 항목 수 — 부호 비트를 뺀 Int64. }
  C_MASK_BITS = 63;

{ 「이름=값」 한 줄을 가른다. 빈 줄이면 False. '=' 가 없으면 줄 전체가 이름이고 값은 비어 있다. }
function SplitKeyValue(const ALine: string; out AKey, AValue: string): Boolean;
begin
  AKey := '';
  AValue := '';

  if ALine.Trim = '' then
  begin
    Exit(False);
  end;

  var LPos := ALine.IndexOf('=');
  if LPos < 0 then
  begin
    AKey := ALine;
  end
  else
  begin
    AKey := ALine.Substring(0, LPos);
    AValue := ALine.Substring(LPos + 1);
  end;

  Result := True;
end;

{$REGION 'TDBUpDown'}

constructor TDBUpDown.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnClick := InternalClick;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBUpDown.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBUpDown.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      Position := Integer(FLink.Binding.GetAsInteger);
    end
    else
    begin
      Position := Min;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBUpDown.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBUpDown.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBUpDown.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBUpDown.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBUpDown.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBUpDown.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBUpDown.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetAsInteger(Position);
end;

procedure TDBUpDown.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBUpDown.InternalClick(ASender: TObject; AButton: TUpDownButton);
begin
  { 끝값에서 더 누르면 값은 그대로인데 이벤트는 온다 — 바뀐 것이 없으면 레코드를 편집 상태로 올리지 않는다. }
  if FLink.Binding.IsNull or (FLink.Binding.GetAsInteger <> Position) then
  begin
    UserChanged;
  end;

  if Assigned(FUserOnClick) then
  begin
    FUserOnClick(Self, AButton);
  end;
end;

{$ENDREGION}

{$REGION 'TDBScrollBar'}

constructor TDBScrollBar.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBScrollBar.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBScrollBar.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      Position := Integer(FLink.Binding.GetAsInteger);
    end
    else
    begin
      Position := Min;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBScrollBar.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBScrollBar.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBScrollBar.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBScrollBar.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBScrollBar.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBScrollBar.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBScrollBar.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetAsInteger(Position);
end;

procedure TDBScrollBar.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBScrollBar.InternalOnChange(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TDBFontComboBox'}

constructor TDBFontComboBox.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnFontChange := InternalFontChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBFontComboBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBFontComboBox.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      SelectedFont := FLink.Binding.GetText;
    end
    else
    begin
      SelectedFont := '';
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBFontComboBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBFontComboBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBFontComboBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBFontComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBFontComboBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBFontComboBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBFontComboBox.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetText(SelectedFont);
end;

procedure TDBFontComboBox.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBFontComboBox.InternalFontChange(ASender: TObject; const AName: string);
begin
  UserChanged;

  if Assigned(FUserOnFontChange) then
  begin
    FUserOnFontChange(Self, AName);
  end;
end;

{$ENDREGION}

{$REGION 'TDBFontSizeComboBox'}

constructor TDBFontSizeComboBox.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnSizeChange := InternalSizeChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBFontSizeComboBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBFontSizeComboBox.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      SelectedSize := FLink.Binding.GetAsFloat;
    end
    else
    begin
      { 주의: 0 을 먼저 넣는다. 조상은 「마지막으로 알린 크기」와 같은 값은 확정으로 알리지 않는데, 글자만 비우면
        그 기준이 앞 레코드의 크기로 남아 같은 크기를 고른 조작이 필드에 가지 않는다. }
      SelectedSize := 0;
      Text := '';
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBFontSizeComboBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBFontSizeComboBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBFontSizeComboBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBFontSizeComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBFontSizeComboBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBFontSizeComboBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBFontSizeComboBox.UpdateData(ASender: TObject);
begin
  if (SelectedSize <= 0) and (string(Text).Trim <> '') then
  begin
    DatabaseError(SLangDef('grid.edit.invalid', '값이 올바르지 않습니다'));
  end;

  if SelectedSize <= 0 then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetAsFloat(SelectedSize);
  end;
end;

procedure TDBFontSizeComboBox.DoChange;
begin
  inherited DoChange;

  UserChanged;
end;

procedure TDBFontSizeComboBox.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBFontSizeComboBox.InternalSizeChange(ASender: TObject; ASize: Double);
begin
  UserChanged;

  if Assigned(FUserOnSizeChange) then
  begin
    FUserOnSizeChange(Self, ASize);
  end;
end;

{$ENDREGION}

{$REGION 'TDBLineStyleComboBox'}

constructor TDBLineStyleComboBox.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBLineStyleComboBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBLineStyleComboBox.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    var LIndex := -1;
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      var LValue := FLink.Binding.GetAsInteger;
      if (LValue >= Ord(Low(TLineStyleKind))) and (LValue <= Ord(High(TLineStyleKind))) then
      begin
        LIndex := Integer(LValue);
      end;
    end;

    ItemIndex := LIndex;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBLineStyleComboBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBLineStyleComboBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBLineStyleComboBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBLineStyleComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBLineStyleComboBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBLineStyleComboBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBLineStyleComboBox.UpdateData(ASender: TObject);
begin
  if ItemIndex < 0 then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetAsInteger(Ord(Kind));
  end;
end;

procedure TDBLineStyleComboBox.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBLineStyleComboBox.InternalOnChange(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TDBLineWidthComboBox'}

constructor TDBLineWidthComboBox.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBLineWidthComboBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBLineWidthComboBox.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      LineWidth := FLink.Binding.GetAsFloat;
    end
    else
    begin
      ItemIndex := -1;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBLineWidthComboBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBLineWidthComboBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBLineWidthComboBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBLineWidthComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBLineWidthComboBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBLineWidthComboBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBLineWidthComboBox.UpdateData(ASender: TObject);
begin
  if ItemIndex < 0 then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetAsFloat(LineWidth);
  end;
end;

procedure TDBLineWidthComboBox.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBLineWidthComboBox.InternalOnChange(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TDBBrushComboBox'}

constructor TDBBrushComboBox.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBBrushComboBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBBrushComboBox.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    var LKnown := False;
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      var LValue := FLink.Binding.GetAsInteger;
      if (LValue >= Ord(Low(TBrushStyle))) and (LValue <= Ord(High(TBrushStyle))) then
      begin
        BrushStyle := TBrushStyle(LValue);
        LKnown := True;
      end;
    end;

    if not LKnown then
    begin
      ItemIndex := -1;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBBrushComboBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBBrushComboBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBBrushComboBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBBrushComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBBrushComboBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBBrushComboBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBBrushComboBox.UpdateData(ASender: TObject);
begin
  if ItemIndex < 0 then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetAsInteger(Ord(BrushStyle));
  end;
end;

procedure TDBBrushComboBox.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBBrushComboBox.InternalOnChange(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TDBColorPalette'}

constructor TDBColorPalette.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBColorPalette.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBColorPalette.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      Selected := TColor(FLink.Binding.GetAsInteger);
    end
    else
    begin
      Selected := clNone;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBColorPalette.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBColorPalette.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBColorPalette.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBColorPalette.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBColorPalette.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBColorPalette.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBColorPalette.UpdateData(ASender: TObject);
begin
  if Selected = clNone then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetAsInteger(Selected);
  end;
end;

procedure TDBColorPalette.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBColorPalette.DoPick(AColor: TColor);
begin
  Selected := AColor;
  UserChanged;

  inherited DoPick(AColor);
end;

{$ENDREGION}

{$REGION 'TDBFontStyleGroup'}

constructor TDBFontStyleGroup.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnFeatureToggle := InternalFeatureToggle;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBFontStyleGroup.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBFontStyleGroup.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    var LFeatures: TFontFeatures := [];
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      var LMask := FLink.Binding.GetAsInteger;
      for var LFeature := Low(TFontFeature) to High(TFontFeature) do
      begin
        if (LMask and (Int64(1) shl Ord(LFeature))) <> 0 then
        begin
          Include(LFeatures, LFeature);
        end;
      end;
    end;

    Features := LFeatures;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBFontStyleGroup.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBFontStyleGroup.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBFontStyleGroup.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBFontStyleGroup.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBFontStyleGroup.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBFontStyleGroup.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBFontStyleGroup.UpdateData(ASender: TObject);
begin
  var LMask: Int64 := 0;
  var LFeatures := Features;
  for var LFeature := Low(TFontFeature) to High(TFontFeature) do
  begin
    if LFeature in LFeatures then
    begin
      LMask := LMask or (Int64(1) shl Ord(LFeature));
    end;
  end;

  FLink.Binding.SetAsInteger(LMask);
end;

procedure TDBFontStyleGroup.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBFontStyleGroup.InternalFeatureToggle(ASender: TObject; AFeature: TFontFeature; AOn: Boolean);
begin
  UserChanged;

  if Assigned(FUserOnFeatureToggle) then
  begin
    FUserOnFeatureToggle(Self, AFeature, AOn);
  end;
end;

{$ENDREGION}

{$REGION 'TDBRadioButton'}

constructor TDBRadioButton.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnClick := InternalClick;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBRadioButton.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBRadioButton.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    Checked := FLink.Binding.IsBound and not FLink.Binding.IsNull and (FLink.Binding.GetText = FValueChecked);
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBRadioButton.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBRadioButton.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBRadioButton.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBRadioButton.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBRadioButton.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBRadioButton.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBRadioButton.UpdateData(ASender: TObject);
begin
  // 꺼진 단추는 쓸 값이 없다 — 같은 필드의 켜진 단추가 쓴다.
  if Checked then
  begin
    FLink.Binding.SetText(FValueChecked);
  end;
end;

procedure TDBRadioButton.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    { 주의: 여기서 바로 쓴다. 편집 상태로 들어가는 통지에 같은 필드의 다른 단추가 옛 값으로 되켜지면서 이 단추를
      껐을 수 있다 — 필드가 바뀌면 묶음의 단추가 모두 새 값으로 다시 맞춰진다. }
    FLink.Binding.SetText(FValueChecked);
    Checked := True;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    RevertGroup;
  end;
end;

procedure TDBRadioButton.InternalClick(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnClick) then
  begin
    FUserOnClick(Self);
  end;
end;

procedure TDBRadioButton.RevertGroup;
begin
  DataChange(Self);

  if Parent = nil then
  begin
    Exit;
  end;

  { 주의: 이 단추를 켜는 순간 조상이 같은 묶음의 다른 단추를 껐다. 이 단추만 되돌리면 묶음 전체가 꺼진 채
    남으므로 묶음의 단추들도 제 필드 값으로 되돌린다. }
  for var I := 0 to Parent.ControlCount - 1 do
  begin
    var LControl := Parent.Controls[I];
    if (LControl <> Self) and (LControl is TDBRadioButton) and (TDBRadioButton(LControl).GroupIndex = GroupIndex) then
    begin
      TDBRadioButton(LControl).DataChange(LControl);
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TDBCheckGroup'}

constructor TDBCheckGroup.Create(AOwner: TComponent);
begin
  inherited;

  FDelimiter := ',';
  inherited OnItemCheck := InternalItemCheck;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBCheckGroup.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBCheckGroup.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    FPending := False;
    FReadKey := ItemsKey;

    var LOn: TArray<Boolean> := nil;
    SetLength(LOn, ItemList.Count);
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      if FStoreValues then
      begin
        for var LPart in FieldParts do
        begin
          var LIndex := IndexOfPart(LPart);
          if LIndex >= 0 then
          begin
            LOn[LIndex] := True;
          end;
        end;
      end
      else
      begin
        var LMask := FLink.Binding.GetAsInteger;
        for var I := 0 to High(LOn) do
        begin
          LOn[I] := (I < C_MASK_BITS) and ((LMask and (Int64(1) shl I)) <> 0);
        end;
      end;
    end;

    for var I := 0 to High(LOn) do
    begin
      Checked[I] := LOn[I];
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

{ the values in the field, as they are written there }
function TDBCheckGroup.FieldParts: TArray<string>;
begin
  Result := nil;
  if FLink.Binding.IsNull then
  begin
    Exit;
  end;

  for var LPart in FLink.Binding.GetText.Split([FDelimiter]) do
  begin
    if LPart.Trim <> '' then
    begin
      Result := Result + [LPart];
    end;
  end;
end;

{ -1: no item has it. "A, B" written by another program is A and B }
function TDBCheckGroup.IndexOfPart(const APart: string): Integer;
begin
  Result := ItemList.IndexOfValue(APart);
  if Result < 0 then
  begin
    Result := ItemList.IndexOfValue(APart.Trim);
  end;
end;

{ the checked items' values, then those of the field that no item has: they were not seen, so nobody took them away }
function TDBCheckGroup.FieldTextOfChecks: string;
begin
  var LParts: TArray<string> := nil;
  for var I := 0 to ItemList.Count - 1 do
  begin
    if not Checked[I] then
    begin
      Continue;
    end;

    var LValue := ItemList[I].StoredValue;
    if (LValue.Trim = '') or LValue.Contains(FDelimiter) then
    begin
      raise EDatabaseError.CreateFmt(SCheckGroupValueNotStored, [LValue, ItemList[I].Caption, FDelimiter]);
    end;
    LParts := LParts + [LValue];
  end;

  for var LPart in FieldParts do
  begin
    if IndexOfPart(LPart) < 0 then
    begin
      LParts := LParts + [LPart];
    end;
  end;

  Result := string.Join(FDelimiter, LParts);

  { a text field cuts what is too long without a word: the last value would be lost or become another }
  var LField := FLink.Binding.FieldInfo;
  if (LField.DataType = dtString) and (LField.Size > 0) and (Length(Result) > LField.Size) then
  begin
    raise EDatabaseError.CreateFmt(SCheckGroupListTooLong, [Result, LField.Name]);
  end;
end;

{ which items there are, in which order, with which values - not whether they are checked }
function TDBCheckGroup.ItemsKey: string;
begin
  Result := '';
  for var I := 0 to ItemList.Count - 1 do
  begin
    Result := Result + ItemList[I].ID.ToString + '=' + ItemList[I].StoredValue + #0;
  end;
end;

procedure TDBCheckGroup.ItemsCountChanged;
begin
  inherited;

  { checking an item comes here too: that is no other item }
  if FUpdatingFromField or (csDestroying in ComponentState) or (ItemsKey = FReadKey) then
  begin
    Exit;
  end;

  ReadAgain;
end;

procedure TDBCheckGroup.ReadAgain;
begin
  { what the user has checked is not taken back }
  if not FPending and FLink.Binding.IsBound then
  begin
    DataChange(Self);
  end;
end;

procedure TDBCheckGroup.SetDelimiter(AValue: Char);
begin
  if FDelimiter <> AValue then
  begin
    FDelimiter := AValue;
    ReadAgain;
  end;
end;

procedure TDBCheckGroup.SetStoreValues(AValue: Boolean);
begin
  if FStoreValues <> AValue then
  begin
    FStoreValues := AValue;
    ReadAgain;
  end;
end;

function TDBCheckGroup.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBCheckGroup.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBCheckGroup.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBCheckGroup.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBCheckGroup.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBCheckGroup.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBCheckGroup.UpdateData(ASender: TObject);
begin
  if FStoreValues then
  begin
    var LText := FieldTextOfChecks;
    if LText = '' then
    begin
      FLink.Binding.Clear;
    end
    else
    begin
      FLink.Binding.SetText(LText);
    end;

    FPending := False;
    Exit;
  end;

  var LMask: Int64 := 0;
  for var I := 0 to ItemList.Count - 1 do
  begin
    if (I < C_MASK_BITS) and Checked[I] then
    begin
      LMask := LMask or (Int64(1) shl I);
    end;
  end;

  FLink.Binding.SetAsInteger(LMask);
  FPending := False;
end;

procedure TDBCheckGroup.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FPending := True;
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBCheckGroup.InternalItemCheck(ASender: TObject; AIndex: Integer);
begin
  UserChanged;

  if Assigned(FUserOnItemCheck) then
  begin
    FUserOnItemCheck(Self, AIndex);
  end;
end;

{$ENDREGION}

{$REGION 'TDBDropDownCheckBoxButton'}

constructor TDBDropDownCheckBoxButton.Create(AOwner: TComponent);
begin
  inherited;

  FDelimiter := ',';

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBDropDownCheckBoxButton.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBDropDownCheckBoxButton.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    var LNames: TArray<string> := nil;
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      LNames := FLink.Binding.GetText.Split([FDelimiter]);
    end;

    for var I := 0 to Items.Count - 1 do
    begin
      var LChecked := False;
      for var LName in LNames do
      begin
        if LName.Trim = Items[I].Caption then
        begin
          LChecked := True;
          Break;
        end;
      end;

      Items[I].Checked := LChecked;
    end;

    Invalidate;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBDropDownCheckBoxButton.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBDropDownCheckBoxButton.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBDropDownCheckBoxButton.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBDropDownCheckBoxButton.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBDropDownCheckBoxButton.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBDropDownCheckBoxButton.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBDropDownCheckBoxButton.UpdateData(ASender: TObject);
begin
  var LText := string.Join(FDelimiter, CheckedCaptions);
  if LText = '' then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetText(LText);
  end;
end;

procedure TDBDropDownCheckBoxButton.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBDropDownCheckBoxButton.DoContentPreview(AContent: TDropDownContent);
begin
  UserChanged;

  // 되돌렸을 수 있다 — 열려 있는 목록도 지금 체크 상태로 다시 그린다.
  if AContent <> nil then
  begin
    AContent.Invalidate;
  end;

  inherited DoContentPreview(AContent);
end;

{$ENDREGION}

{$REGION 'TDBDualListBox'}

constructor TDBDualListBox.Create(AOwner: TComponent);
begin
  inherited;

  FDelimiter := ',';
  inherited OnMove := InternalMove;

  FLink.Setup(Self, DataChange, UpdateData);
end;

function TDBDualListBox.IsSelectedItemsStored: Boolean;
begin
  Result := (GetDataSource = nil) and inherited IsSelectedItemsStored;
end;

procedure TDBDualListBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBDualListBox.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    var LNames: TArray<string> := nil;
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      LNames := FLink.Binding.GetText.Split([FDelimiter]);
    end;

    // 고른 것을 모두 왼쪽으로 돌려보낸 뒤 필드에 적힌 순서대로 다시 옮긴다 — 오른쪽의 순서가 필드와 같아진다.
    while Selected.Items.Count > 0 do
    begin
      Selected.Items[0].Collection := Available.Items;
    end;

    for var LName in LNames do
    begin
      var LCaption := LName.Trim;
      for var I := 0 to Available.Items.Count - 1 do
      begin
        if Available.Items[I].Caption = LCaption then
        begin
          Available.Items[I].Collection := Selected.Items;
          Break;
        end;
      end;
    end;

    Available.SelectedIndex := -1;
    Selected.SelectedIndex := -1;
    Available.Invalidate;
    Selected.Invalidate;

    { 주의: 가운데 단추의 켜짐 상태는 조상이 비공개로 계산한다. 조상이 목록의 체크 클릭에 걸어 둔 처리기가 그 계산만
      하므로 그것을 부른다 — 부르지 않으면 항목이 건너왔는데도 「모두 옮기기」가 꺼진 채 남는다. }
    if Assigned(Available.OnCheckClick) then
    begin
      Available.OnCheckClick(Available, -1);
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBDualListBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBDualListBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBDualListBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBDualListBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBDualListBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBDualListBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBDualListBox.UpdateData(ASender: TObject);
begin
  var LText := string.Join(FDelimiter, SelectedCaptions);
  if LText = '' then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetText(LText);
  end;
end;

procedure TDBDualListBox.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBDualListBox.InternalMove(ASender: TObject; AToSelected: Boolean);
begin
  UserChanged;

  if Assigned(FUserOnMove) then
  begin
    FUserOnMove(Self, AToSelected);
  end;
end;

{$ENDREGION}

{$REGION 'TDBSearchBox'}

constructor TDBSearchBox.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBSearchBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBSearchBox.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      SetText(FLink.Binding.GetText);
    end
    else
    begin
      SetText('');
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBSearchBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBSearchBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBSearchBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBSearchBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBSearchBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBSearchBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBSearchBox.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetText(Text);
end;

procedure TDBSearchBox.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBSearchBox.TextTyped;
begin
  inherited TextTyped;

  { 모아서 알릴 때까지 기다리지 않는다. 치자마자 저장해도 필드에 들어가게 }
  UserChanged;
end;

procedure TDBSearchBox.DoTextChanged(const AText: string);
begin
  { 고른 제안과 지우기 단추. 모아서 늦게 온 것은 이미 저장된 글이니 레코드를 다시 고치지 않는다 }
  if FLink.Binding.IsBound and (FLink.Binding.GetText <> AText) then
  begin
    UserChanged;
  end;

  inherited DoTextChanged(AText);
end;

{$ENDREGION}

{$REGION 'TDBShellTreeComboBox'}

constructor TDBShellTreeComboBox.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBShellTreeComboBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBShellTreeComboBox.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      Path := FLink.Binding.GetText;
    end
    else
    begin
      Path := '';
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBShellTreeComboBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBShellTreeComboBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBShellTreeComboBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBShellTreeComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBShellTreeComboBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBShellTreeComboBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBShellTreeComboBox.UpdateData(ASender: TObject);
begin
  if Path = '' then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetText(Path);
  end;
end;

procedure TDBShellTreeComboBox.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBShellTreeComboBox.InternalOnChange(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TDBListButton'}

constructor TDBListButton.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnSelect := InternalSelect;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBListButton.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBListButton.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    var LRow := -1;
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      var LKey := FLink.Binding.GetText;
      for var I := 0 to Rows.Count - 1 do
      begin
        if KeyOfRow(I, LKey) then
        begin
          LRow := I;
          Break;
        end;
      end;
    end;

    SelectedRow := LRow;

    if (LRow >= 0) and (Length(Rows[LRow].Cells) > 0) then
    begin
      Caption := Rows[LRow].Cells[0];
    end
    else
    begin
      Caption := '';
    end;

    Invalidate;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBListButton.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBListButton.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBListButton.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBListButton.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBListButton.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBListButton.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBListButton.UpdateData(ASender: TObject);
begin
  var LRow := SelectedRow;
  if (LRow >= 0) and (LRow < Rows.Count) and (FKeyColumn >= 0) and (FKeyColumn < Length(Rows[LRow].Cells)) then
  begin
    FLink.Binding.SetText(Rows[LRow].Cells[FKeyColumn]);
  end
  else
  begin
    FLink.Binding.Clear;
  end;
end;

procedure TDBListButton.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBListButton.InternalSelect(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnSelect) then
  begin
    FUserOnSelect(Self);
  end;
end;

function TDBListButton.KeyOfRow(ARow: Integer; const AKey: string): Boolean;
begin
  var LCells := Rows[ARow].Cells;
  Result := (FKeyColumn >= 0) and (FKeyColumn < Length(LCells)) and (LCells[FKeyColumn] = AKey);
end;

{$ENDREGION}

{$REGION 'TDBDropDownTreeViewButton'}

constructor TDBDropDownTreeViewButton.Create(AOwner: TComponent);
begin
  inherited;

  FPathDelimiter := '/';
  inherited OnSelect := InternalSelect;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBDropDownTreeViewButton.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBDropDownTreeViewButton.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      FNodePath := FLink.Binding.GetText;
    end
    else
    begin
      FNodePath := '';
    end;

    var LNode := FindNode(FNodePath);
    if LNode <> nil then
    begin
      Caption := LNode.Text;
    end
    else
    begin
      Caption := '';
    end;

    Invalidate;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBDropDownTreeViewButton.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBDropDownTreeViewButton.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBDropDownTreeViewButton.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBDropDownTreeViewButton.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBDropDownTreeViewButton.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBDropDownTreeViewButton.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBDropDownTreeViewButton.UpdateData(ASender: TObject);
begin
  if FNodePath = '' then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetText(FNodePath);
  end;
end;

procedure TDBDropDownTreeViewButton.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

function TDBDropDownTreeViewButton.FindNode(const APath: string): TTreeNode;
begin
  Result := nil;
  if APath = '' then
  begin
    Exit;
  end;

  var LNodes := RootNodes;
  for var LName in APath.Split([FPathDelimiter]) do
  begin
    var LFound: TTreeNode := nil;
    if LNodes <> nil then
    begin
      for var I := 0 to LNodes.Count - 1 do
      begin
        if LNodes[I].Text = LName then
        begin
          LFound := LNodes[I];
          Break;
        end;
      end;
    end;

    if LFound = nil then
    begin
      Exit(nil);
    end;

    Result := LFound;
    LNodes := LFound.Children;
  end;
end;

function TDBDropDownTreeViewButton.GetSelectedNode: TTreeNode;
begin
  Result := FindNode(FNodePath);
end;

procedure TDBDropDownTreeViewButton.InternalSelect(ASender: TObject);
begin
  var LNode := inherited SelectedNode;
  if LNode <> nil then
  begin
    FNodePath := PathOf(LNode);
  end;

  UserChanged;

  if Assigned(FUserOnSelect) then
  begin
    FUserOnSelect(Self);
  end;
end;

function TDBDropDownTreeViewButton.PathOf(ANode: TTreeNode): string;
begin
  Result := ANode.Text;

  var LParent := ANode.Parent;
  while LParent <> nil do
  begin
    Result := LParent.Text + FPathDelimiter + Result;
    LParent := LParent.Parent;
  end;
end;

{$ENDREGION}

{$REGION 'TDBValueListEditor'}

constructor TDBValueListEditor.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnValueChanged := InternalValueChanged;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBValueListEditor.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBValueListEditor.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    var LLines := TStringList.Create;
    try
      if FLink.Binding.IsBound and not FLink.Binding.IsNull then
      begin
        LLines.Text := FLink.Binding.GetText;
      end;

      var LKey: string;
      var LValue: string;

      if FRowsFromField then
      begin
        Clear;
        for var I := 0 to LLines.Count - 1 do
        begin
          if SplitKeyValue(LLines[I], LKey, LValue) then
          begin
            Items.Add(LKey, LValue);
          end;
        end;
      end
      else
      begin
        for var I := 0 to Items.Count - 1 do
        begin
          var LFound := '';
          for var J := 0 to LLines.Count - 1 do
          begin
            if SplitKeyValue(LLines[J], LKey, LValue) and (LKey = Items[I].Key) then
            begin
              LFound := LValue;
              Break;
            end;
          end;

          SetValue(I, LFound);
        end;
      end;
    finally
      LLines.Free;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBValueListEditor.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBValueListEditor.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBValueListEditor.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBValueListEditor.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBValueListEditor.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBValueListEditor.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBValueListEditor.UpdateData(ASender: TObject);
begin
  if Items.Count = 0 then
  begin
    FLink.Binding.Clear;
    Exit;
  end;

  var LLines := TStringList.Create;
  try
    // 마지막 줄 뒤에 줄바꿈을 붙이지 않는다 — 붙이면 읽고 쓸 때마다 필드 글자가 달라진다.
    LLines.TrailingLineBreak := False;
    for var I := 0 to Items.Count - 1 do
    begin
      LLines.Add(Items[I].Key + '=' + Items[I].Value);
    end;

    FLink.Binding.SetText(LLines.Text);
  finally
    LLines.Free;
  end;
end;

procedure TDBValueListEditor.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBValueListEditor.InternalValueChanged(ASender: TObject; AIndex: Integer; const AKey, AValue: string);
begin
  UserChanged;

  if Assigned(FUserOnValueChanged) then
  begin
    FUserOnValueChanged(Self, AIndex, AKey, AValue);
  end;
end;

procedure TDBValueListEditor.SetRowsFromField(AValue: Boolean);
begin
  if FRowsFromField = AValue then
  begin
    Exit;
  end;

  FRowsFromField := AValue;

  // 행을 만드는 규칙이 달라졌다 — 로드 중이 아니면 지금 필드로 다시 맞춘다.
  if not (csLoading in ComponentState) then
  begin
    DataChange(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TDBGauge'}

constructor TDBGauge.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

procedure TDBGauge.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBGauge.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound and not FLink.Binding.IsNull then
  begin
    Value := FLink.Binding.GetAsFloat;
  end
  else
  begin
    Value := Minimum;
  end;
end;

function TDBGauge.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBGauge.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBGauge.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBGauge.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBGauge.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBGauge.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}


{$REGION 'TDBScrollText'}

constructor TDBScrollText.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

procedure TDBScrollText.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBScrollText.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound and not FLink.Binding.IsNull then
  begin
    Lines.Text := FLink.Binding.GetText;
  end
  else
  begin
    Lines.Clear;
  end;
end;

function TDBScrollText.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBScrollText.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBScrollText.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBScrollText.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBScrollText.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBScrollText.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

end.
