/// <summary>
///   DB 연동 컨트롤 — 편집 칸 파생(비밀번호·파일·폴더·계산기), 표시 전용(배지·링크·플랩·뷰어), 서명판(BLOB), 기간(필드 둘).
/// </summary>
/// <remarks>
///   <c>Vcl.DataControls</c>·<c>Vcl.DbValueCtrls</c> 와 같은 계약이다: <c>DataSource</c>·<c>DataField</c> 로 데이터셋에 잇거나
///   <c>BindTo</c> 로 다른 소스에 잇는다.
/// </remarks>
unit Vcl.DbExtraCtrls;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Vcl.WinControls,
  Data.DB,
  Vcl.ButtonEdit,
  Vcl.Calculator,
  Vcl.Buttons,
  Vcl.Labels,
  Vcl.FlapDisplay,
  Vcl.TextViewer,
  Vcl.HtmlViewer,
  Vcl.HexViewer,
  Vcl.SignaturePad,
  Vcl.DateRangePicker,
  System.DataBinding,
  Vcl.DbFieldLink;
{$ENDREGION}

type
  /// <summary>비밀번호 입력 칸. 글자를 문자열 필드와 양방향으로 잇는다.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDbPasswordEdit = class(TPasswordEdit)
  strict private
    FLink: TDbFieldLink;
    FUpdatingFromField: Boolean;
    procedure ActiveChange(ASender: TObject);
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    function  GetReadOnly: Boolean;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDbReadOnly(AValue: Boolean);
    procedure UpdateData(ASender: TObject);
    procedure UpdateEffectiveReadOnly;
  protected
    procedure DoChange; override;
    procedure DoExit; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>치던 것을 값으로 확정한다(OnExit 없이). <see cref="TControl.FinishEdit"/> 참조.</summary>
    function FinishEdit: Boolean; override;
    /// <summary>TFieldDataLink 를 생성하고 DataChange/UpdateData/ActiveChange 이벤트를 연결합니다.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>현재 바인딩된 필드(런타임 전용). DataSource/DataField 가 미설정이거나
    ///   필드를 찾지 못하면 nil 입니다.</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   <c>TDataSet</c> 이 아닌 소스(JSON·XML 등)를 직접 붙입니다.
    /// </summary>
    /// <param name="ABinding">붙일 바인딩. <c>nil</c> 이면 <c>DataSource</c> 경로로 돌아갑니다.</param>
    /// <remarks>
    ///   지정하면 <c>DataSource</c>/<c>DataField</c> 는 무시됩니다 — 둘을 섞어 쓰지 마십시오.
    ///   소스가 값 변화를 알리면 화면이 <b>자동으로</b> 갱신됩니다(데이터셋 경로와 같은 동작).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>바인딩할 필드명. DataSource 의 데이터셋에서 이 이름의 필드를 찾아 연동합니다.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>바인딩할 TDataSource. 필드 값 조회/편집 반영이 이 데이터소스를 통해 이루어집니다.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>사용자가 설정한 읽기전용 의도(FDataLink.ReadOnly 에 위임). 실제 편집 가능 여부는
    ///   여기에 데이터셋/필드의 CanModify 상태까지 결합해 상속 ReadOnly 에 반영된다.</summary>
    property ReadOnly: Boolean read GetReadOnly write SetDbReadOnly default False;
  end;

  /// <summary>파일 경로 입력 칸. 경로를 문자열 필드와 양방향으로 잇는다.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDbFileEdit = class(TFileEdit)
  strict private
    FLink: TDbFieldLink;
    procedure ActiveChange(ASender: TObject);
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    function  GetReadOnly: Boolean;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDbReadOnly(AValue: Boolean);
    procedure UpdateData(ASender: TObject);
    procedure UpdateEffectiveReadOnly;
  protected
    procedure DoChange; override;
    procedure DoExit; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>치던 것을 값으로 확정한다(OnExit 없이). <see cref="TControl.FinishEdit"/> 참조.</summary>
    function FinishEdit: Boolean; override;
    /// <summary>TFieldDataLink 를 생성하고 DataChange/UpdateData/ActiveChange 이벤트를 연결합니다.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>현재 바인딩된 필드(런타임 전용). DataSource/DataField 가 미설정이거나
    ///   필드를 찾지 못하면 nil 입니다.</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   <c>TDataSet</c> 이 아닌 소스(JSON·XML 등)를 직접 붙입니다.
    /// </summary>
    /// <param name="ABinding">붙일 바인딩. <c>nil</c> 이면 <c>DataSource</c> 경로로 돌아갑니다.</param>
    /// <remarks>
    ///   지정하면 <c>DataSource</c>/<c>DataField</c> 는 무시됩니다 — 둘을 섞어 쓰지 마십시오.
    ///   소스가 값 변화를 알리면 화면이 <b>자동으로</b> 갱신됩니다(데이터셋 경로와 같은 동작).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>바인딩할 필드명. DataSource 의 데이터셋에서 이 이름의 필드를 찾아 연동합니다.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>바인딩할 TDataSource. 필드 값 조회/편집 반영이 이 데이터소스를 통해 이루어집니다.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>사용자가 설정한 읽기전용 의도(FDataLink.ReadOnly 에 위임). 실제 편집 가능 여부는
    ///   여기에 데이터셋/필드의 CanModify 상태까지 결합해 상속 ReadOnly 에 반영된다.</summary>
    property ReadOnly: Boolean read GetReadOnly write SetDbReadOnly default False;
  end;

  /// <summary>폴더 경로 입력 칸. 경로를 문자열 필드와 양방향으로 잇는다.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDbDirectoryEdit = class(TDirectoryEdit)
  strict private
    FLink: TDbFieldLink;
    procedure ActiveChange(ASender: TObject);
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    function  GetReadOnly: Boolean;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDbReadOnly(AValue: Boolean);
    procedure UpdateData(ASender: TObject);
    procedure UpdateEffectiveReadOnly;
  protected
    procedure DoChange; override;
    procedure DoExit; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>치던 것을 값으로 확정한다(OnExit 없이). <see cref="TControl.FinishEdit"/> 참조.</summary>
    function FinishEdit: Boolean; override;
    /// <summary>TFieldDataLink 를 생성하고 DataChange/UpdateData/ActiveChange 이벤트를 연결합니다.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>현재 바인딩된 필드(런타임 전용). DataSource/DataField 가 미설정이거나
    ///   필드를 찾지 못하면 nil 입니다.</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   <c>TDataSet</c> 이 아닌 소스(JSON·XML 등)를 직접 붙입니다.
    /// </summary>
    /// <param name="ABinding">붙일 바인딩. <c>nil</c> 이면 <c>DataSource</c> 경로로 돌아갑니다.</param>
    /// <remarks>
    ///   지정하면 <c>DataSource</c>/<c>DataField</c> 는 무시됩니다 — 둘을 섞어 쓰지 마십시오.
    ///   소스가 값 변화를 알리면 화면이 <b>자동으로</b> 갱신됩니다(데이터셋 경로와 같은 동작).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>바인딩할 필드명. DataSource 의 데이터셋에서 이 이름의 필드를 찾아 연동합니다.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>바인딩할 TDataSource. 필드 값 조회/편집 반영이 이 데이터소스를 통해 이루어집니다.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>사용자가 설정한 읽기전용 의도(FDataLink.ReadOnly 에 위임). 실제 편집 가능 여부는
    ///   여기에 데이터셋/필드의 CanModify 상태까지 결합해 상속 ReadOnly 에 반영된다.</summary>
    property ReadOnly: Boolean read GetReadOnly write SetDbReadOnly default False;
  end;

  /// <summary>계산기 입력 칸. <c>Value</c> 를 숫자 필드와 양방향으로 잇는다. 빈 칸은 NULL. 새 화면에는
  ///   <c>TDbNumberEdit</c>(<c>Vcl.DbNumberEdit</c>)를 쓴다.</summary>
  [ComponentPlatforms(pfidWindows)]
  {$WARN SYMBOL_DEPRECATED OFF}
  TDbCalcEdit = class(TCalcEdit)
  {$WARN SYMBOL_DEPRECATED ON}
  strict private
    FLink: TDbFieldLink;
    procedure ActiveChange(ASender: TObject);
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    function  GetReadOnly: Boolean;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDbReadOnly(AValue: Boolean);
    procedure UpdateData(ASender: TObject);
    procedure UpdateEffectiveReadOnly;
  protected
    procedure DoChange; override;
    procedure DoExit; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>치던 것을 값으로 확정한다(OnExit 없이). <see cref="TControl.FinishEdit"/> 참조.</summary>
    function FinishEdit: Boolean; override;
    /// <summary>TFieldDataLink 를 생성하고 DataChange/UpdateData/ActiveChange 이벤트를 연결합니다.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>현재 바인딩된 필드(런타임 전용). DataSource/DataField 가 미설정이거나
    ///   필드를 찾지 못하면 nil 입니다.</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   <c>TDataSet</c> 이 아닌 소스(JSON·XML 등)를 직접 붙입니다.
    /// </summary>
    /// <param name="ABinding">붙일 바인딩. <c>nil</c> 이면 <c>DataSource</c> 경로로 돌아갑니다.</param>
    /// <remarks>
    ///   지정하면 <c>DataSource</c>/<c>DataField</c> 는 무시됩니다 — 둘을 섞어 쓰지 마십시오.
    ///   소스가 값 변화를 알리면 화면이 <b>자동으로</b> 갱신됩니다(데이터셋 경로와 같은 동작).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>바인딩할 필드명. DataSource 의 데이터셋에서 이 이름의 필드를 찾아 연동합니다.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>바인딩할 TDataSource. 필드 값 조회/편집 반영이 이 데이터소스를 통해 이루어집니다.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>사용자가 설정한 읽기전용 의도(FDataLink.ReadOnly 에 위임). 실제 편집 가능 여부는
    ///   여기에 데이터셋/필드의 CanModify 상태까지 결합해 상속 ReadOnly 에 반영된다.</summary>
    property ReadOnly: Boolean read GetReadOnly write SetDbReadOnly default False;
  end deprecated 'TDbNumberEdit 를 쓰십시오';

  /// <summary>배지. 필드 값을 <c>Caption</c> 으로 <b>보여 주기만</b> 한다.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDbBadge = class(TBadge)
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

  /// <summary>링크 라벨. 필드 값을 <c>Caption</c> 으로 <b>보여 주기만</b> 한다.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDbLinkLabel = class(TLinkLabel)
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

  /// <summary>플랩 표시판. 필드 값을 <c>Text</c> 로 <b>보여 주기만</b> 한다.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDbFlapDisplay = class(TFlapDisplay)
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

  /// <summary>텍스트 뷰어. 문자열·메모 필드의 내용을 <b>보여 주기만</b> 한다.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDbTextViewer = class(TTextViewer)
  strict private
    FLink: TDbFieldLink;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
  protected
    /// <summary>데이터 소스에 이어져 있으면 줄을 <c>.dfm</c> 에 쓰지 않는다 — 내용은 필드에서 온다.</summary>
    /// <returns>쓸 것이면 True.</returns>
    function  IsLinesStored: Boolean; override;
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

  /// <summary>HTML 뷰어. 문자열·메모 필드의 HTML 을 <b>보여 주기만</b> 한다.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDbHtmlViewer = class(THtmlViewer)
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

  /// <summary>헥스 뷰어. BLOB 필드의 바이트를 <b>보여 주기만</b> 한다.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDbHexViewer = class(THexViewer)
  strict private
    FLink: TDbFieldLink;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
  protected
    /// <summary>데이터 소스에 이어져 있으면 바이트를 <c>.dfm</c> 에 쓰지 않는다 — 내용은 필드에서 온다.</summary>
    /// <returns>쓸 것이면 True.</returns>
    function  IsDataStored: Boolean; override;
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

  /// <summary>
  ///   서명판. 그린 서명을 BLOB 필드와 양방향으로 잇는다(서명판 자체의 저장 형식 그대로). 빈 서명은 NULL.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TDbSignaturePad = class(TSignaturePad)
  strict private
    FLink: TDbFieldLink;
    FUpdatingFromField: Boolean;
    FUserOnChange: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure InternalOnChange(ASender: TObject);
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>이을 BLOB 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>서명이 바뀌면 발생한다(사용자 조작과 필드 변화 모두).</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>
  ///   기간 선택. 시작일(<c>StartDate</c>)과 끝일(<c>EndDate</c>)을 날짜 필드 둘과 양방향으로 잇는다. 비어 있는 날짜는 NULL.
  /// </summary>
  /// <remarks>두 필드는 같은 데이터 소스에 있어야 한다.</remarks>
  [ComponentPlatforms(pfidWindows)]
  TDbDateRangePicker = class(TDateRangePicker)
  strict private
    FStartLink: TDbFieldLink;
    FEndLink: TDbFieldLink;
    FUpdatingFromField: Boolean;
    FUserOnRangeChange: TDateRangeEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataSource: TDataSource;
    function  GetEndDataField: string;
    function  GetStartDataField: string;
    procedure InternalRangeChange(ASender: TObject);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetEndDataField(const AValue: string);
    procedure SetStartDataField(const AValue: string);
    procedure UpdateEnd(ASender: TObject);
    procedure UpdateStart(ASender: TObject);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>이을 데이터 소스(두 필드 공통).</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>시작일을 담는 필드 이름.</summary>
    property StartDataField: string read GetStartDataField write SetStartDataField;
    /// <summary>끝일을 담는 필드 이름.</summary>
    property EndDataField: string read GetEndDataField write SetEndDataField;
    /// <summary>기간이 바뀌면 발생한다(사용자 조작과 필드 변화 모두).</summary>
    property OnRangeChange: TDateRangeEvent read FUserOnRangeChange write FUserOnRangeChange;
  end;

implementation

{$REGION 'TDbPasswordEdit'}

constructor TDbPasswordEdit.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData, ActiveChange);
end;

procedure TDbPasswordEdit.ActiveChange(ASender: TObject);
begin
  UpdateEffectiveReadOnly;
end;

procedure TDbPasswordEdit.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDbPasswordEdit.DataChange(ASender: TObject);
begin
  // 필드 값을 옮기는 동안의 변경은 사용자 입력이 아니다 — DoChange 가 편집으로 치지 않게 표시한다.
  FUpdatingFromField := True;
  try
  if FLink.Binding.IsBound then
  begin
    Text := FLink.Binding.GetText;
  end
  else
  begin
    Text := '';

    if (csDesigning in ComponentState) and (FLink.DataField <> '') then
    begin
      Placeholder := '[' + FLink.DataField + ']';
    end;
  end;
  finally
    FUpdatingFromField := False;
  end;

  UpdateEffectiveReadOnly;
end;

procedure TDbPasswordEdit.DoChange;
begin
  inherited DoChange;

  if FUpdatingFromField then
  begin
    Exit;
  end;

  if FLink.Binding.IsBound then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end;
  end;
end;

function TDbPasswordEdit.FinishEdit: Boolean;
begin
  Result := inherited FinishEdit;
  FLink.FinishEdit;
end;

procedure TDbPasswordEdit.DoExit;
begin
  if FLink.Binding.IsEditing then
  begin
    try
      FLink.Binding.CommitRecord;
    except
      SelectAll;
      SetFocus;
      raise;
    end;
  end;

  inherited DoExit;
end;

function TDbPasswordEdit.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbPasswordEdit.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbPasswordEdit.GetField: TField;
begin
  Result := FLink.Field;
end;

function TDbPasswordEdit.GetReadOnly: Boolean;
begin
  Result := FLink.ReadOnly;
end;

procedure TDbPasswordEdit.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbPasswordEdit.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbPasswordEdit.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbPasswordEdit.SetDbReadOnly(AValue: Boolean);
begin
  FLink.ReadOnly := AValue;
  UpdateEffectiveReadOnly;
end;

procedure TDbPasswordEdit.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetText(Text);
end;

procedure TDbPasswordEdit.UpdateEffectiveReadOnly;
begin
  if FLink.DataSource = nil then
  begin
    SetReadOnly(FLink.ReadOnly);

    Exit;
  end;

  { 주의: 사용자 의도를 섞는 이유는 TDbEdit.UpdateEffectiveReadOnly 참조.
    Binding 검사는 방어다 — 이 경로에서는 실제로 nil 이 아니다. GetDataSource 가
    FDataLink.DataSource 를 읽으므로 위의 DataSource 검사를 통과했다면 FDataLink 가 있고,
    그러면 GetBinding 이 FBinding 을 만들어 돌려준다. TDbEdit 과 형태를 맞춰 둔다. }
  var LBinding := FLink.Binding;
  SetReadOnly(FLink.ReadOnly or (LBinding = nil) or not LBinding.CanModify);
end;

{$ENDREGION}

{$REGION 'TDbFileEdit'}

constructor TDbFileEdit.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData, ActiveChange);
end;

procedure TDbFileEdit.ActiveChange(ASender: TObject);
begin
  UpdateEffectiveReadOnly;
end;

procedure TDbFileEdit.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDbFileEdit.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound then
  begin
    SetText(FLink.Binding.GetText);
  end
  else
  begin
    SetText('');

    if (csDesigning in ComponentState) and (FLink.DataField <> '') then
    begin
      Placeholder := '[' + FLink.DataField + ']';
    end;
  end;

  UpdateEffectiveReadOnly;
end;

procedure TDbFileEdit.DoChange;
begin
  inherited DoChange;

  if FLink.Binding.IsBound then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end;
  end;
end;

function TDbFileEdit.FinishEdit: Boolean;
begin
  Result := inherited FinishEdit;
  FLink.FinishEdit;
end;

procedure TDbFileEdit.DoExit;
begin
  if FLink.Binding.IsEditing then
  begin
    try
      FLink.Binding.CommitRecord;
    except
      SelectAll;
      SetFocus;
      raise;
    end;
  end;

  inherited DoExit;
end;

function TDbFileEdit.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbFileEdit.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbFileEdit.GetField: TField;
begin
  Result := FLink.Field;
end;

function TDbFileEdit.GetReadOnly: Boolean;
begin
  Result := FLink.ReadOnly;
end;

procedure TDbFileEdit.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbFileEdit.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbFileEdit.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbFileEdit.SetDbReadOnly(AValue: Boolean);
begin
  FLink.ReadOnly := AValue;
  UpdateEffectiveReadOnly;
end;

procedure TDbFileEdit.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetText(Text);
end;

procedure TDbFileEdit.UpdateEffectiveReadOnly;
begin
  if FLink.DataSource = nil then
  begin
    SetReadOnly(FLink.ReadOnly);

    Exit;
  end;

  { 주의: 사용자 의도를 섞는 이유는 TDbEdit.UpdateEffectiveReadOnly 참조.
    Binding 검사는 방어다 — 이 경로에서는 실제로 nil 이 아니다. GetDataSource 가
    FDataLink.DataSource 를 읽으므로 위의 DataSource 검사를 통과했다면 FDataLink 가 있고,
    그러면 GetBinding 이 FBinding 을 만들어 돌려준다. TDbEdit 과 형태를 맞춰 둔다. }
  var LBinding := FLink.Binding;
  SetReadOnly(FLink.ReadOnly or (LBinding = nil) or not LBinding.CanModify);
end;

{$ENDREGION}

{$REGION 'TDbDirectoryEdit'}

constructor TDbDirectoryEdit.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData, ActiveChange);
end;

procedure TDbDirectoryEdit.ActiveChange(ASender: TObject);
begin
  UpdateEffectiveReadOnly;
end;

procedure TDbDirectoryEdit.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDbDirectoryEdit.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound then
  begin
    SetText(FLink.Binding.GetText);
  end
  else
  begin
    SetText('');

    if (csDesigning in ComponentState) and (FLink.DataField <> '') then
    begin
      Placeholder := '[' + FLink.DataField + ']';
    end;
  end;

  UpdateEffectiveReadOnly;
end;

procedure TDbDirectoryEdit.DoChange;
begin
  inherited DoChange;

  if FLink.Binding.IsBound then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end;
  end;
end;

function TDbDirectoryEdit.FinishEdit: Boolean;
begin
  Result := inherited FinishEdit;
  FLink.FinishEdit;
end;

procedure TDbDirectoryEdit.DoExit;
begin
  if FLink.Binding.IsEditing then
  begin
    try
      FLink.Binding.CommitRecord;
    except
      SelectAll;
      SetFocus;
      raise;
    end;
  end;

  inherited DoExit;
end;

function TDbDirectoryEdit.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbDirectoryEdit.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbDirectoryEdit.GetField: TField;
begin
  Result := FLink.Field;
end;

function TDbDirectoryEdit.GetReadOnly: Boolean;
begin
  Result := FLink.ReadOnly;
end;

procedure TDbDirectoryEdit.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbDirectoryEdit.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbDirectoryEdit.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbDirectoryEdit.SetDbReadOnly(AValue: Boolean);
begin
  FLink.ReadOnly := AValue;
  UpdateEffectiveReadOnly;
end;

procedure TDbDirectoryEdit.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetText(Text);
end;

procedure TDbDirectoryEdit.UpdateEffectiveReadOnly;
begin
  if FLink.DataSource = nil then
  begin
    SetReadOnly(FLink.ReadOnly);

    Exit;
  end;

  { 주의: 사용자 의도를 섞는 이유는 TDbEdit.UpdateEffectiveReadOnly 참조.
    Binding 검사는 방어다 — 이 경로에서는 실제로 nil 이 아니다. GetDataSource 가
    FDataLink.DataSource 를 읽으므로 위의 DataSource 검사를 통과했다면 FDataLink 가 있고,
    그러면 GetBinding 이 FBinding 을 만들어 돌려준다. TDbEdit 과 형태를 맞춰 둔다. }
  var LBinding := FLink.Binding;
  SetReadOnly(FLink.ReadOnly or (LBinding = nil) or not LBinding.CanModify);
end;

{$ENDREGION}

{$REGION 'TDbCalcEdit'}

constructor TDbCalcEdit.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData, ActiveChange);
end;

procedure TDbCalcEdit.ActiveChange(ASender: TObject);
begin
  UpdateEffectiveReadOnly;
end;

procedure TDbCalcEdit.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDbCalcEdit.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound then
  begin
    // 숫자 필드의 값을 그대로 옮긴다 — 글자를 거치면 자릿수 구분·소수점 표기에 따라 다르게 읽힌다.
    if FLink.Binding.IsNull then
    begin
      SetText('');
    end
    else
    begin
      Value := FLink.Binding.GetAsFloat;
    end;
  end
  else
  begin
    SetText('');

    if (csDesigning in ComponentState) and (FLink.DataField <> '') then
    begin
      Placeholder := '[' + FLink.DataField + ']';
    end;
  end;

  UpdateEffectiveReadOnly;
end;

procedure TDbCalcEdit.DoChange;
begin
  inherited DoChange;

  if FLink.Binding.IsBound then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end;
  end;
end;

function TDbCalcEdit.FinishEdit: Boolean;
begin
  Result := inherited FinishEdit;
  if Result then
  begin
    FLink.FinishEdit;
  end;
end;

procedure TDbCalcEdit.DoExit;
begin
  if FLink.Binding.IsEditing then
  begin
    try
      FLink.Binding.CommitRecord;
    except
      SelectAll;
      SetFocus;
      raise;
    end;
  end;

  inherited DoExit;
end;

function TDbCalcEdit.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbCalcEdit.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbCalcEdit.GetField: TField;
begin
  Result := FLink.Field;
end;

function TDbCalcEdit.GetReadOnly: Boolean;
begin
  Result := FLink.ReadOnly;
end;

procedure TDbCalcEdit.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbCalcEdit.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbCalcEdit.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDbCalcEdit.SetDbReadOnly(AValue: Boolean);
begin
  FLink.ReadOnly := AValue;
  UpdateEffectiveReadOnly;
end;

procedure TDbCalcEdit.UpdateData(ASender: TObject);
begin
  if not CheckTyped(False) then
  begin
    DatabaseError(RuleError);
  end;

  if Trim(Text) = '' then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetAsFloat(Value);
  end;
end;

procedure TDbCalcEdit.UpdateEffectiveReadOnly;
begin
  if FLink.DataSource = nil then
  begin
    SetReadOnly(FLink.ReadOnly);

    Exit;
  end;

  { 주의: 사용자 의도를 섞는 이유는 TDbEdit.UpdateEffectiveReadOnly 참조.
    Binding 검사는 방어다 — 이 경로에서는 실제로 nil 이 아니다. GetDataSource 가
    FDataLink.DataSource 를 읽으므로 위의 DataSource 검사를 통과했다면 FDataLink 가 있고,
    그러면 GetBinding 이 FBinding 을 만들어 돌려준다. TDbEdit 과 형태를 맞춰 둔다. }
  var LBinding := FLink.Binding;
  SetReadOnly(FLink.ReadOnly or (LBinding = nil) or not LBinding.CanModify);
end;

{$ENDREGION}

{$REGION 'TDbBadge'}

constructor TDbBadge.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

procedure TDbBadge.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound and not FLink.Binding.IsNull then
  begin
    Caption := FLink.Binding.GetText;
  end
  else
  begin
    Caption := '';
  end;
end;

procedure TDbBadge.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDbBadge.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbBadge.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbBadge.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbBadge.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbBadge.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbBadge.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDbLinkLabel'}

constructor TDbLinkLabel.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

procedure TDbLinkLabel.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound and not FLink.Binding.IsNull then
  begin
    Caption := FLink.Binding.GetText;
  end
  else
  begin
    Caption := '';
  end;
end;

procedure TDbLinkLabel.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDbLinkLabel.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbLinkLabel.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbLinkLabel.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbLinkLabel.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbLinkLabel.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbLinkLabel.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDbFlapDisplay'}

constructor TDbFlapDisplay.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

procedure TDbFlapDisplay.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound and not FLink.Binding.IsNull then
  begin
    Text := FLink.Binding.GetText;
  end
  else
  begin
    Text := '';
  end;
end;

procedure TDbFlapDisplay.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDbFlapDisplay.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbFlapDisplay.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbFlapDisplay.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbFlapDisplay.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbFlapDisplay.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbFlapDisplay.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDbTextViewer'}

constructor TDbTextViewer.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

function TDbTextViewer.IsLinesStored: Boolean;
begin
  Result := (GetDataSource = nil) and inherited IsLinesStored;
end;

procedure TDbTextViewer.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound and not FLink.Binding.IsNull then
  begin
    Text := FLink.Binding.GetText;
  end
  else
  begin
    Text := '';
  end;
end;

procedure TDbTextViewer.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDbTextViewer.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbTextViewer.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbTextViewer.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbTextViewer.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbTextViewer.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbTextViewer.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDbHtmlViewer'}

constructor TDbHtmlViewer.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

procedure TDbHtmlViewer.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound and not FLink.Binding.IsNull then
  begin
    Html := FLink.Binding.GetText;
  end
  else
  begin
    Html := '';
  end;
end;

procedure TDbHtmlViewer.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDbHtmlViewer.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbHtmlViewer.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbHtmlViewer.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbHtmlViewer.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbHtmlViewer.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbHtmlViewer.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDbHexViewer'}

constructor TDbHexViewer.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

function TDbHexViewer.IsDataStored: Boolean;
begin
  Result := (GetDataSource = nil) and inherited IsDataStored;
end;

procedure TDbHexViewer.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound and not FLink.Binding.IsNull then
  begin
    Data := FLink.Binding.GetAsBytes;
  end
  else
  begin
    Data := nil;
  end;
end;

procedure TDbHexViewer.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDbHexViewer.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbHexViewer.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbHexViewer.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbHexViewer.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbHexViewer.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbHexViewer.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDbSignaturePad'}

constructor TDbSignaturePad.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDbSignaturePad.DataChange(ASender: TObject);
begin
  // 필드 값을 화면에 옮기는 중임을 표시한다 — InternalOnChange 가 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    var LBytes: TBytes := nil;
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      LBytes := FLink.Binding.GetAsBytes;
    end;

    if Length(LBytes) = 0 then
    begin
      Clear;
      Exit;
    end;

    var LStream := TBytesStream.Create(LBytes);
    try
      try
        LoadFromStream(LStream);
      except
        // 서명판 형식이 아닌 바이트다 — 빈 판으로 둔다(레코드를 넘길 때마다 예외를 내지 않는다).
        on E: Exception do
        begin
          Clear;
        end;
      end;
    finally
      LStream.Free;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

procedure TDbSignaturePad.InternalOnChange(ASender: TObject);
begin
  if (not FUpdatingFromField) and FLink.Binding.IsBound then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end
    else
    begin
      // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
      DataChange(Self);
    end;
  end;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

procedure TDbSignaturePad.UpdateData(ASender: TObject);
begin
  if IsEmpty then
  begin
    FLink.Binding.Clear;
    Exit;
  end;

  var LStream := TBytesStream.Create;
  try
    SaveToStream(LStream);
    FLink.Binding.SetAsBytes(Copy(LStream.Bytes, 0, LStream.Size));
  finally
    LStream.Free;
  end;
end;

procedure TDbSignaturePad.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDbSignaturePad.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDbSignaturePad.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDbSignaturePad.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDbSignaturePad.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDbSignaturePad.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDbSignaturePad.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDbDateRangePicker'}

constructor TDbDateRangePicker.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnRangeChange := InternalRangeChange;

  FStartLink.Setup(Self, DataChange, UpdateStart);
  FEndLink.Setup(Self, DataChange, UpdateEnd);
end;

procedure TDbDateRangePicker.DataChange(ASender: TObject);
begin
  FUpdatingFromField := True;
  try
    var LStart: TDate := 0;
    var LEnd: TDate := 0;

    if FStartLink.Binding.IsBound and not FStartLink.Binding.IsNull then
    begin
      LStart := Trunc(FStartLink.Binding.GetAsDateTime);
    end;

    if FEndLink.Binding.IsBound and not FEndLink.Binding.IsNull then
    begin
      LEnd := Trunc(FEndLink.Binding.GetAsDateTime);
    end;

    { 주의: 시작일은 끝일을 넘지 못하게 조상의 설정자가 당긴다. 새 기간이 지금 기간보다 뒤에 있으면
      시작일부터 넣을 때 옛 끝일에 걸려 잘린다 — 먼저 비우고 넣는다. }
    StartDate := 0;
    EndDate := LEnd;
    StartDate := LStart;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDbDateRangePicker.GetDataSource: TDataSource;
begin
  Result := FStartLink.DataSource;
end;

function TDbDateRangePicker.GetEndDataField: string;
begin
  Result := FEndLink.DataField;
end;

function TDbDateRangePicker.GetStartDataField: string;
begin
  Result := FStartLink.DataField;
end;

procedure TDbDateRangePicker.InternalRangeChange(ASender: TObject);
begin
  if not FUpdatingFromField then
  begin
    var LEditing := True;

    if FStartLink.Binding.IsBound then
    begin
      LEditing := FStartLink.Binding.BeginEdit;
      if LEditing then
      begin
        FStartLink.Binding.MarkModified;
      end;
    end;

    if LEditing and FEndLink.Binding.IsBound then
    begin
      LEditing := FEndLink.Binding.BeginEdit;
      if LEditing then
      begin
        FEndLink.Binding.MarkModified;
      end;
    end;

    if not LEditing then
    begin
      // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
      DataChange(Self);
    end;
  end;

  if Assigned(FUserOnRangeChange) then
  begin
    FUserOnRangeChange(Self);
  end;
end;

procedure TDbDateRangePicker.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FStartLink.Notify(AComponent, AOperation);
  FEndLink.Notify(AComponent, AOperation);
end;

procedure TDbDateRangePicker.SetDataSource(AValue: TDataSource);
begin
  FStartLink.DataSource := AValue;
  FEndLink.DataSource := AValue;
end;

procedure TDbDateRangePicker.SetEndDataField(const AValue: string);
begin
  FEndLink.DataField := AValue;
end;

procedure TDbDateRangePicker.SetStartDataField(const AValue: string);
begin
  FStartLink.DataField := AValue;
end;

procedure TDbDateRangePicker.UpdateEnd(ASender: TObject);
begin
  if EndDate = 0 then
  begin
    FEndLink.Binding.Clear;
  end
  else
  begin
    FEndLink.Binding.SetAsDateTime(EndDate);
  end;
end;

procedure TDbDateRangePicker.UpdateStart(ASender: TObject);
begin
  if StartDate = 0 then
  begin
    FStartLink.Binding.Clear;
  end
  else
  begin
    FStartLink.Binding.SetAsDateTime(StartDate);
  end;
end;

{$ENDREGION}

end.
