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
  TDbUpDown = class(TUpDown)
  strict private
    FLink: TDbFieldLink;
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
  TDbScrollBar = class(TScrollBar)
  strict private
    FLink: TDbFieldLink;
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
  TDbFontComboBox = class(TFontComboBox)
  strict private
    FLink: TDbFieldLink;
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
  TDbFontSizeComboBox = class(TFontSizeComboBox)
  strict private
    FLink: TDbFieldLink;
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
  TDbLineStyleComboBox = class(TLineStyleComboBox)
  strict private
    FLink: TDbFieldLink;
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
  TDbLineWidthComboBox = class(TLineWidthComboBox)
  strict private
    FLink: TDbFieldLink;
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
  TDbBrushComboBox = class(TBrushComboBox)
  strict private
    FLink: TDbFieldLink;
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
  TDbColorPalette = class(TColorPalette)
  strict private
    FLink: TDbFieldLink;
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
  TDbFontStyleGroup = class(TFontStyleGroup)
  strict private
    FLink: TDbFieldLink;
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
  TDbRadioButton = class(TRadioButton)
  strict private
    FLink: TDbFieldLink;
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

  /// <summary>체크 묶음. 켜진 항목을 <b>항목 번호의 비트마스크</b>로 정수 필드와 양방향으로 잇는다. 필드가 NULL 이면 모두 끈다.</summary>
  /// <remarks>
  ///   항목 0 이 비트 1, 항목 1 이 비트 2 … 이다. 중간 상태(<c>scsGrayed</c>)는 꺼진 것으로 쓴다.
  ///   주의: 비트는 <b>항목의 자리</b>를 가리킨다. 항목을 끼워 넣거나 <c>Sorted</c> 로 순서가 바뀌면 저장된 값이
  ///   다른 항목을 가리킨다 — 새 항목은 끝에만 덧붙인다.
  ///   주의: 32비트 정수 필드에는 31개, 64비트 필드에는 63개까지 담긴다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDbCheckGroup = class(TCheckGroup)
  strict private
    FLink: TDbFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnItemCheck: TCheckGroupItemEvent;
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
    /// <summary>항목 하나의 체크 상태가 바뀌면 발생한다(사용자 조작과 필드 변화 모두).</summary>
    property OnItemCheck: TCheckGroupItemEvent read FUserOnItemCheck write FUserOnItemCheck;
  end;

  /// <summary>체크 목록 드롭다운 단추. 체크한 항목의 캡션을 <c>Delimiter</c> 로 이어 문자열 필드와 양방향으로 잇는다. 필드가 NULL 이면 모두 끈다.</summary>
  /// <remarks>
  ///   주의: 필드에 적힌 이름 중 <c>Items</c> 에 <b>없는 것은 보이지 않고</b>, 사용자가 체크를 바꿔 저장하면
  ///   필드에서도 사라진다. 캡션에 <c>Delimiter</c> 글자가 들어 있으면 나뉘어 읽힌다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDbDropDownCheckBoxButton = class(TDropDownCheckBoxButton)
  strict private
    FLink: TDbFieldLink;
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
  TDbDualListBox = class(TDualListBox)
  strict private
    FLink: TDbFieldLink;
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
  ///   주의: 조상은 글자 변화를 <b>200ms 모아서</b> 알린다. 치자마자 그 안에 레코드를 저장하면 마지막 글자들은
  ///   아직 편집으로 잡히지 않아 필드에 가지 않는다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDbSearchBox = class(TSearchBox)
  strict private
    FLink: TDbFieldLink;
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
  TDbShellTreeComboBox = class(TShellTreeComboBox)
  strict private
    FLink: TDbFieldLink;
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
  TDbListButton = class(TListButton)
  strict private
    FLink: TDbFieldLink;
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
  TDbDropDownTreeViewButton = class(TDropDownTreeViewButton)
  strict private
    FLink: TDbFieldLink;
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
  TDbValueListEditor = class(TValueListEditor)
  strict private
    FLink: TDbFieldLink;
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
  TDbGauge = class(TGauge)
  strict private
    FLink: TDbFieldLink;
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
  TDbScrollText = class(TScrollText)
  strict private
    FLink: TDbFieldLink;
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

{$REGION 'TDbUpDown'}

constructor TDbUpDown.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnClick := InternalClick;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDbUpDown.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbUpDown.DataChange(ASender: TObject);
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

function TDbUpDown.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbUpDown.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbUpDown.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbUpDown.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbUpDown.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbUpDown.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbUpDown.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetAsInteger(Position);
end;

procedure TDbUpDown.UserChanged;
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

procedure TDbUpDown.InternalClick(ASender: TObject; AButton: TUpDownButton);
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

{$REGION 'TDbScrollBar'}

constructor TDbScrollBar.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDbScrollBar.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbScrollBar.DataChange(ASender: TObject);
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

function TDbScrollBar.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbScrollBar.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbScrollBar.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbScrollBar.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbScrollBar.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbScrollBar.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbScrollBar.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetAsInteger(Position);
end;

procedure TDbScrollBar.UserChanged;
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

procedure TDbScrollBar.InternalOnChange(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TDbFontComboBox'}

constructor TDbFontComboBox.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnFontChange := InternalFontChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDbFontComboBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbFontComboBox.DataChange(ASender: TObject);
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

function TDbFontComboBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbFontComboBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbFontComboBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbFontComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbFontComboBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbFontComboBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbFontComboBox.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetText(SelectedFont);
end;

procedure TDbFontComboBox.UserChanged;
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

procedure TDbFontComboBox.InternalFontChange(ASender: TObject; const AName: string);
begin
  UserChanged;

  if Assigned(FUserOnFontChange) then
  begin
    FUserOnFontChange(Self, AName);
  end;
end;

{$ENDREGION}

{$REGION 'TDbFontSizeComboBox'}

constructor TDbFontSizeComboBox.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnSizeChange := InternalSizeChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDbFontSizeComboBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbFontSizeComboBox.DataChange(ASender: TObject);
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

function TDbFontSizeComboBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbFontSizeComboBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbFontSizeComboBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbFontSizeComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbFontSizeComboBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbFontSizeComboBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbFontSizeComboBox.UpdateData(ASender: TObject);
begin
  if SelectedSize <= 0 then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetAsFloat(SelectedSize);
  end;
end;

procedure TDbFontSizeComboBox.UserChanged;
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

procedure TDbFontSizeComboBox.InternalSizeChange(ASender: TObject; ASize: Double);
begin
  UserChanged;

  if Assigned(FUserOnSizeChange) then
  begin
    FUserOnSizeChange(Self, ASize);
  end;
end;

{$ENDREGION}

{$REGION 'TDbLineStyleComboBox'}

constructor TDbLineStyleComboBox.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDbLineStyleComboBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbLineStyleComboBox.DataChange(ASender: TObject);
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

function TDbLineStyleComboBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbLineStyleComboBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbLineStyleComboBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbLineStyleComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbLineStyleComboBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbLineStyleComboBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbLineStyleComboBox.UpdateData(ASender: TObject);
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

procedure TDbLineStyleComboBox.UserChanged;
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

procedure TDbLineStyleComboBox.InternalOnChange(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TDbLineWidthComboBox'}

constructor TDbLineWidthComboBox.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDbLineWidthComboBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbLineWidthComboBox.DataChange(ASender: TObject);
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

function TDbLineWidthComboBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbLineWidthComboBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbLineWidthComboBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbLineWidthComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbLineWidthComboBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbLineWidthComboBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbLineWidthComboBox.UpdateData(ASender: TObject);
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

procedure TDbLineWidthComboBox.UserChanged;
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

procedure TDbLineWidthComboBox.InternalOnChange(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TDbBrushComboBox'}

constructor TDbBrushComboBox.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDbBrushComboBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbBrushComboBox.DataChange(ASender: TObject);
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

function TDbBrushComboBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbBrushComboBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbBrushComboBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbBrushComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbBrushComboBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbBrushComboBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbBrushComboBox.UpdateData(ASender: TObject);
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

procedure TDbBrushComboBox.UserChanged;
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

procedure TDbBrushComboBox.InternalOnChange(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TDbColorPalette'}

constructor TDbColorPalette.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDbColorPalette.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbColorPalette.DataChange(ASender: TObject);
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

function TDbColorPalette.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbColorPalette.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbColorPalette.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbColorPalette.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbColorPalette.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbColorPalette.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbColorPalette.UpdateData(ASender: TObject);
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

procedure TDbColorPalette.UserChanged;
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

procedure TDbColorPalette.DoPick(AColor: TColor);
begin
  Selected := AColor;
  UserChanged;

  inherited DoPick(AColor);
end;

{$ENDREGION}

{$REGION 'TDbFontStyleGroup'}

constructor TDbFontStyleGroup.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnFeatureToggle := InternalFeatureToggle;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDbFontStyleGroup.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbFontStyleGroup.DataChange(ASender: TObject);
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

function TDbFontStyleGroup.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbFontStyleGroup.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbFontStyleGroup.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbFontStyleGroup.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbFontStyleGroup.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbFontStyleGroup.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbFontStyleGroup.UpdateData(ASender: TObject);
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

procedure TDbFontStyleGroup.UserChanged;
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

procedure TDbFontStyleGroup.InternalFeatureToggle(ASender: TObject; AFeature: TFontFeature; AOn: Boolean);
begin
  UserChanged;

  if Assigned(FUserOnFeatureToggle) then
  begin
    FUserOnFeatureToggle(Self, AFeature, AOn);
  end;
end;

{$ENDREGION}

{$REGION 'TDbRadioButton'}

constructor TDbRadioButton.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnClick := InternalClick;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDbRadioButton.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbRadioButton.DataChange(ASender: TObject);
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

function TDbRadioButton.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbRadioButton.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbRadioButton.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbRadioButton.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbRadioButton.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbRadioButton.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbRadioButton.UpdateData(ASender: TObject);
begin
  // 꺼진 단추는 쓸 값이 없다 — 같은 필드의 켜진 단추가 쓴다.
  if Checked then
  begin
    FLink.Binding.SetText(FValueChecked);
  end;
end;

procedure TDbRadioButton.UserChanged;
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

procedure TDbRadioButton.InternalClick(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnClick) then
  begin
    FUserOnClick(Self);
  end;
end;

procedure TDbRadioButton.RevertGroup;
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
    if (LControl <> Self) and (LControl is TDbRadioButton) and (TDbRadioButton(LControl).GroupIndex = GroupIndex) then
    begin
      TDbRadioButton(LControl).DataChange(LControl);
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TDbCheckGroup'}

constructor TDbCheckGroup.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnItemCheck := InternalItemCheck;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDbCheckGroup.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbCheckGroup.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    var LMask: Int64 := 0;
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      LMask := FLink.Binding.GetAsInteger;
    end;

    for var I := 0 to ItemList.Count - 1 do
    begin
      Checked[I] := (I < C_MASK_BITS) and ((LMask and (Int64(1) shl I)) <> 0);
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDbCheckGroup.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbCheckGroup.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbCheckGroup.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbCheckGroup.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbCheckGroup.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbCheckGroup.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbCheckGroup.UpdateData(ASender: TObject);
begin
  var LMask: Int64 := 0;
  for var I := 0 to ItemList.Count - 1 do
  begin
    if (I < C_MASK_BITS) and Checked[I] then
    begin
      LMask := LMask or (Int64(1) shl I);
    end;
  end;

  FLink.Binding.SetAsInteger(LMask);
end;

procedure TDbCheckGroup.UserChanged;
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

procedure TDbCheckGroup.InternalItemCheck(ASender: TObject; AIndex: Integer);
begin
  UserChanged;

  if Assigned(FUserOnItemCheck) then
  begin
    FUserOnItemCheck(Self, AIndex);
  end;
end;

{$ENDREGION}

{$REGION 'TDbDropDownCheckBoxButton'}

constructor TDbDropDownCheckBoxButton.Create(AOwner: TComponent);
begin
  inherited;

  FDelimiter := ',';

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDbDropDownCheckBoxButton.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbDropDownCheckBoxButton.DataChange(ASender: TObject);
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

function TDbDropDownCheckBoxButton.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbDropDownCheckBoxButton.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbDropDownCheckBoxButton.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbDropDownCheckBoxButton.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbDropDownCheckBoxButton.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbDropDownCheckBoxButton.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbDropDownCheckBoxButton.UpdateData(ASender: TObject);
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

procedure TDbDropDownCheckBoxButton.UserChanged;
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

procedure TDbDropDownCheckBoxButton.DoContentPreview(AContent: TDropDownContent);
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

{$REGION 'TDbDualListBox'}

constructor TDbDualListBox.Create(AOwner: TComponent);
begin
  inherited;

  FDelimiter := ',';
  inherited OnMove := InternalMove;

  FLink.Setup(Self, DataChange, UpdateData);
end;

function TDbDualListBox.IsSelectedItemsStored: Boolean;
begin
  Result := (GetDataSource = nil) and inherited IsSelectedItemsStored;
end;

procedure TDbDualListBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbDualListBox.DataChange(ASender: TObject);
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

function TDbDualListBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbDualListBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbDualListBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbDualListBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbDualListBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbDualListBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbDualListBox.UpdateData(ASender: TObject);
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

procedure TDbDualListBox.UserChanged;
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

procedure TDbDualListBox.InternalMove(ASender: TObject; AToSelected: Boolean);
begin
  UserChanged;

  if Assigned(FUserOnMove) then
  begin
    FUserOnMove(Self, AToSelected);
  end;
end;

{$ENDREGION}

{$REGION 'TDbSearchBox'}

constructor TDbSearchBox.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDbSearchBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbSearchBox.DataChange(ASender: TObject);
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

function TDbSearchBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbSearchBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbSearchBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbSearchBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbSearchBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbSearchBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbSearchBox.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetText(Text);
end;

procedure TDbSearchBox.UserChanged;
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

procedure TDbSearchBox.DoTextChanged(const AText: string);
begin
  UserChanged;

  inherited DoTextChanged(AText);
end;

{$ENDREGION}

{$REGION 'TDbShellTreeComboBox'}

constructor TDbShellTreeComboBox.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDbShellTreeComboBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbShellTreeComboBox.DataChange(ASender: TObject);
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

function TDbShellTreeComboBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbShellTreeComboBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbShellTreeComboBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbShellTreeComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbShellTreeComboBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbShellTreeComboBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbShellTreeComboBox.UpdateData(ASender: TObject);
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

procedure TDbShellTreeComboBox.UserChanged;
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

procedure TDbShellTreeComboBox.InternalOnChange(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TDbListButton'}

constructor TDbListButton.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnSelect := InternalSelect;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDbListButton.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbListButton.DataChange(ASender: TObject);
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

function TDbListButton.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbListButton.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbListButton.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbListButton.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbListButton.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbListButton.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbListButton.UpdateData(ASender: TObject);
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

procedure TDbListButton.UserChanged;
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

procedure TDbListButton.InternalSelect(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnSelect) then
  begin
    FUserOnSelect(Self);
  end;
end;

function TDbListButton.KeyOfRow(ARow: Integer; const AKey: string): Boolean;
begin
  var LCells := Rows[ARow].Cells;
  Result := (FKeyColumn >= 0) and (FKeyColumn < Length(LCells)) and (LCells[FKeyColumn] = AKey);
end;

{$ENDREGION}

{$REGION 'TDbDropDownTreeViewButton'}

constructor TDbDropDownTreeViewButton.Create(AOwner: TComponent);
begin
  inherited;

  FPathDelimiter := '/';
  inherited OnSelect := InternalSelect;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDbDropDownTreeViewButton.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbDropDownTreeViewButton.DataChange(ASender: TObject);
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

function TDbDropDownTreeViewButton.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbDropDownTreeViewButton.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbDropDownTreeViewButton.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbDropDownTreeViewButton.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbDropDownTreeViewButton.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbDropDownTreeViewButton.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbDropDownTreeViewButton.UpdateData(ASender: TObject);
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

procedure TDbDropDownTreeViewButton.UserChanged;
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

function TDbDropDownTreeViewButton.FindNode(const APath: string): TTreeNode;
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

function TDbDropDownTreeViewButton.GetSelectedNode: TTreeNode;
begin
  Result := FindNode(FNodePath);
end;

procedure TDbDropDownTreeViewButton.InternalSelect(ASender: TObject);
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

function TDbDropDownTreeViewButton.PathOf(ANode: TTreeNode): string;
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

{$REGION 'TDbValueListEditor'}

constructor TDbValueListEditor.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnValueChanged := InternalValueChanged;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDbValueListEditor.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbValueListEditor.DataChange(ASender: TObject);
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

function TDbValueListEditor.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbValueListEditor.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbValueListEditor.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbValueListEditor.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbValueListEditor.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbValueListEditor.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbValueListEditor.UpdateData(ASender: TObject);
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

procedure TDbValueListEditor.UserChanged;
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

procedure TDbValueListEditor.InternalValueChanged(ASender: TObject; AIndex: Integer; const AKey, AValue: string);
begin
  UserChanged;

  if Assigned(FUserOnValueChanged) then
  begin
    FUserOnValueChanged(Self, AIndex, AKey, AValue);
  end;
end;

procedure TDbValueListEditor.SetRowsFromField(AValue: Boolean);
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

{$REGION 'TDbGauge'}

constructor TDbGauge.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

procedure TDbGauge.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbGauge.DataChange(ASender: TObject);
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

function TDbGauge.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbGauge.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbGauge.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbGauge.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbGauge.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbGauge.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}


{$REGION 'TDbScrollText'}

constructor TDbScrollText.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

procedure TDbScrollText.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDbScrollText.DataChange(ASender: TObject);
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

function TDbScrollText.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbScrollText.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbScrollText.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbScrollText.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbScrollText.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbScrollText.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

end.
