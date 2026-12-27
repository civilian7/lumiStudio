/// <summary>
///   바코드 표시 컨트롤 — 인코딩은 <c>FBBarcode</c>(libzint), 그리기는 여기서 한다.
/// </summary>
/// <remarks>
///   주의: 이 컨트롤의 존재 이유는 "예쁘게 보이는 것"이 아니라 <b>인쇄해서 리더가 읽는 것</b>이다.
///   그래서 화면 경로는 안티앨리어싱을 끄고 모듈 폭을 정수로 <b>내림</b> 스냅한다. 리더는
///   바의 절대 폭이 아니라 <b>폭 비율</b>로 해독하므로, 반올림해서 어떤 바는 3px 어떤 바는
///   2px 이 되면 그 순간 판독이 무너진다.
///   인쇄·PDF 경로는 반대로 스냅하지 않는다 — 래스터화를 디바이스 해상도에 맡기는 쪽이
///   정확하다. 두 경로는 <c>RenderTo</c> 하나를 공유하고 스냅 여부만 다르다.
/// </remarks>
unit Vcl.Barcode;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Vcl.WinControls,
  Vcl.Graphics,
  System.Barcode.Types,
  System.Barcode.Options,
  Vcl.Controls,
  Vcl.Canvas,
  Vcl.Direct2D,
  Vcl.Printers,
  Vcl.UIAProvider;
{$ENDREGION}

const
  /// <summary>로고가 덮어도 안전하다고 보는 심볼 면적 비율의 상한.</summary>
  /// <remarks>
  ///   주의: 오류정정 한도(H ≈ 30%)보다 훨씬 낮게 잡는다. 오류정정은 <b>코드워드(8모듈)</b>
  ///   단위로 블록마다 한도가 있는데, 로고는 오류를 흩뿌리지 않고 <b>한 덩어리로 뭉쳐</b>
  ///   특정 블록을 통째로 날린다. 인터리빙이 완화해 주지만 한계가 있다.
  /// </remarks>
  BARCODE_LOGO_SAFE_COVERAGE = 0.20;

  /// <summary>모듈과 배경 사이에 요구되는 최소 명암비.</summary>
  /// <remarks>
  ///   주의: 리더는 색이 아니라 <b>밝기 차</b>로 모듈을 읽는다. 브랜드 색을 쓰더라도 이 비율
  ///   아래로 내려가면 조명이 나쁘거나 카메라가 낮은 기기에서 먼저 실패한다.
  ///   WCAG 본문 대비 기준과 같은 4.5:1 을 쓴다 — 별도 QR 규격 수치가 아니라, 업계가
  ///   공통으로 권하는 값이다. 검정/흰색은 21:1 로 여유가 크다.
  /// </remarks>
  BARCODE_MIN_CONTRAST = 4.5;

type
  /// <summary>
  ///   바코드 컨트롤. <c>Data</c> 를 <c>Symbology</c> 규격으로 인코딩해 그린다.
  /// </summary>
  /// <remarks>
  ///   인코딩 실패는 예외가 아니라 <see cref="ErrorText"/> 로 알린다 — 디자이너에서
  ///   잘못된 데이터를 넣어도 폼이 죽으면 안 되기 때문이다. 이때는 컨트롤 자리에
  ///   사유가 텍스트로 표시된다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TBarcode = class(TCustomControl, IAccessibleControl, IPrintable)
  private
    FAngle: TBarcodeAngle;
    FAztec: TBarcodeAztecSettings;
    FBarColor: TColor;
    FComposite: TBarcodeCompositeSettings;
    FData: string;
    FDataMatrix: TBarcodeDataMatrixSettings;
    FGeometry: TBarcodeGeometry;
    FGeometryValid: Boolean;
    FGS1: Boolean;
    FGS1Syntax: TBarcodeGS1Syntax;
    FLogo: TPicture;
    FLogoAutoErrorLevel: Boolean;
    FLogoPadColor: TColorArgb;
    FLogoPadding: Single;
    FLogoRgba: TArray<TColorArgb>;
    FLogoRgbaH: Integer;
    FLogoRgbaValid: Boolean;
    FLogoRgbaW: Integer;
    FLogoSize: Single;
    FMaxiCode: TBarcodeMaxiCodeSettings;
    FModuleWidth: Integer;
    FRenderedModuleWidth: Single;
    FOptions: TBarcodeOptions;
    FPdf417: TBarcodePdf417Settings;
    FQR: TBarcodeQRSettings;
    FQuietZones: Boolean;
    FShowText: Boolean;
    FSymbology: TBarcodeSymbology;
    FText: TBarcodeTextSettings;
    FTooSmallLogged: Boolean;
    { UIA 값 변경 통지의 직전 값 — 같은 값을 되풀이해 보내지 않기 위한 기준선. }
    FUIAValueLast: string;

    FOnEncoded: TNotifyEvent;
    function  BuildOptions: TBarcodeOptions;
    function  GetErrorText: string;
    function  GetGeometry: TBarcodeGeometry;
    function  GetIsEncoded: Boolean;
    function  GetLogo: TPicture;
    function  GetLogoCoverage: Single;
    function  GetLogoCoverageExceeded: Boolean;
    function  GetContrastRatio: Single;
    function  GetContrastTooLow: Boolean;
    function  GetLogoRgba: TArray<TColorArgb>;
    function  HasLogo: Boolean;
    procedure LogoChanged(ASender: TObject);
    procedure SettingsChanged(ASender: TObject);
    /// <summary>배치만 바뀌는 설정 — 다시 인코딩할 것 없이 다시 그리기만 한다.</summary>
    procedure LayoutChanged(ASender: TObject);
    procedure SetAngle(const AValue: TBarcodeAngle);
    procedure SetAztec(const AValue: TBarcodeAztecSettings);
    procedure SetText(const AValue: TBarcodeTextSettings);
    procedure SetBarColor(const AValue: TColor);
    procedure SetComposite(const AValue: TBarcodeCompositeSettings);
    procedure SetData(const AValue: string);
    procedure SetDataMatrix(const AValue: TBarcodeDataMatrixSettings);
    procedure SetGS1(const AValue: Boolean);
    procedure SetGS1Syntax(const AValue: TBarcodeGS1Syntax);
    procedure SetLogo(const AValue: TPicture);
    procedure SetMaxiCode(const AValue: TBarcodeMaxiCodeSettings);
    procedure SetPdf417(const AValue: TBarcodePdf417Settings);
    procedure SetQR(const AValue: TBarcodeQRSettings);
    procedure SetLogoAutoErrorLevel(const AValue: Boolean);
    procedure SetLogoPadding(const AValue: Single);
    procedure SetLogoSize(const AValue: Single);
    procedure SetModuleWidth(const AValue: Integer);
    procedure SetQuietZones(const AValue: Boolean);
    procedure SetShowText(const AValue: Boolean);
    procedure SetSymbology(const AValue: TBarcodeSymbology);
    function  IsLogoSizeStored: Boolean;
    function  IsLogoPaddingStored: Boolean;
  protected
    function  UsesStyleFont: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>인코딩 결과를 버리고 다음 그리기 때 다시 인코딩하게 한다.</summary>
    procedure InvalidateGeometry;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary><c>BarColor</c> 와 <c>Color</c> 사이의 명암비(1.0 ~ 21.0).</summary>
    /// <remarks>
    ///   주의: 리더는 색이 아니라 밝기 차로 모듈을 읽는다. 브랜드 색을 쓸 때 이 값을 확인할 것.
    ///   검정/흰색이면 21, 같은 색이면 1 이다.
    /// </remarks>
    property ContrastRatio: Single read GetContrastRatio;
    /// <summary>명암비가 <c>BARCODE_MIN_CONTRAST</c> 미만인지.</summary>
    /// <remarks>
    ///   주의: 참이어도 그리기를 막지 않는다 — 실제 판독은 인쇄·조명·기기에 달려 있어
    ///   컨트롤이 단정할 수 없다. 호스트가 사용자에게 알릴 수 있게 노출만 한다.
    /// </remarks>
    property ContrastTooLow: Boolean read GetContrastTooLow;
    /// <summary>마지막으로 그린 모듈 하나의 장치 픽셀 폭. 아직 안 그렸으면 0.</summary>
    /// <remarks>
    ///   <para>주의: 판독 가능성을 좌우하는 <b>단 하나의 수치</b>다. 모듈이 몇 픽셀이냐가
    ///   리더가 격자를 잡을 수 있느냐를 정한다. 화면에서 3px 이하면 로고 없이도
    ///   빠듯하고, 로고를 얹으면 대개 못 읽는다.</para>
    ///
    ///   <para>주의: <b>오류정정을 올리면 이 값이 줄어든다.</b> 같은 데이터라도 EC 를 올리면
    ///   모듈 수가 늘어나는데 컨트롤 크기는 그대로이기 때문이다. 로고를 넣으려면
    ///   EC 만 올릴 것이 아니라 <b>컨트롤도 키워야</b> 한다.</para>
    /// </remarks>
    property RenderedModuleWidth: Single read FRenderedModuleWidth;
    /// <summary>로고(+여백)가 심볼 면적에서 차지하는 비율(0~1). 로고가 없으면 0.</summary>
    property LogoCoverage: Single read GetLogoCoverage;
    /// <summary>로고 면적이 안전 상한(<c>BARCODE_LOGO_SAFE_COVERAGE</c>)을 넘었는지.</summary>
    /// <remarks>
    ///   주의: 넘어도 그리기를 막지 않는다 — 판독 여부는 리더·인쇄 품질·거리에 달려 있어
    ///   컨트롤이 단정할 수 없다. 호스트가 사용자에게 알릴 수 있게 노출만 한다.
    /// </remarks>
    property LogoCoverageExceeded: Boolean read GetLogoCoverageExceeded;

    /// <summary>
    ///   현재 인코딩 결과를 주어진 캔버스·영역에 그린다. 화면·인쇄·내보내기가 모두
    ///   이 하나를 쓴다.
    /// </summary>
    /// <param name="ACanvas">그릴 캔버스. 이미 <c>BeginDraw</c> 된 상태여야 한다.</param>
    /// <param name="ABounds">그릴 영역. 결과는 이 안에 <b>가운데 정렬</b>된다.</param>
    /// <param name="ASnapToInteger">
    ///   True 면 모듈 폭을 정수로 내림 스냅한다(화면). False 면 연속 배율을 쓴다(인쇄·벡터).
    /// </param>
    /// <returns>그렸으면 True. 인코딩 실패이거나 모듈 폭이 1 미만이면 False.</returns>
    function  RenderTo(ACanvas: TCanvasBase; const ABounds: TRectF;
      ASnapToInteger: Boolean): Boolean;

    /// <summary>
    ///   지금 설정으로 다시 인코딩한다. <c>Options</c> 를 직접 고친 뒤 부른다.
    /// </summary>
    /// <remarks>
    ///   <c>TControl.Refresh</c> 와 이름을 겹치지 않게 했다 — 겹치면 조상 메서드를
    ///   가려 <c>Refresh</c> 를 부른 기존 코드가 조용히 다른 일을 하게 된다.
    /// </remarks>
    procedure Reencode;

    /// <summary>
    ///   zint 에 그대로 넘어가는 인코딩 옵션. 바꾼 뒤에는 <see cref="Reencode"/> 를 부른다.
    /// </summary>
    /// <remarks>
    ///   <para>여기 있는 값 중 컨트롤이 <b>덮어쓰는 것</b>이 있다 — <c>ShowText</c>,
    ///   <c>OutputOptions</c> 의 quiet zone 비트, 그리고 <c>InputMode</c>(<see cref="GS1"/>
    ///   가 켜져 있을 때)다. 여기서 지정해도 소용없다.</para>
    ///
    ///   <para>주의: <c>Option1</c>~<c>Option3</c>·<c>Eci</c> 도 <b>지금 심볼로지에 맞는
    ///   설정 객체가 있으면 그쪽이 이깁니다</b>(QR·PDF417·DataMatrix·Aztec·MaxiCode).
    ///   그 다섯 계열에서 이 레코드로 옵션을 넣으면 <b>조용히 무시</b>되므로,
    ///   <see cref="QR"/> 같은 타입 있는 프로퍼티를 쓰십시오. 이 레코드는 설정 객체가
    ///   없는 심볼로지(Code128 계열의 <c>Height</c>·<c>BorderWidth</c> 등)와
    ///   zint 를 직접 다뤄야 할 때를 위한 탈출구입니다.</para>
    ///
    ///   <para>주의: <b>무시되는 것은 그 넷뿐입니다.</b> <c>Height</c>·<c>WhitespaceWidth</c>·
    ///   <c>WhitespaceHeight</c>·<c>BorderWidth</c>·<c>OutputOptions</c> 는 크기·여백이라
    ///   심볼로지와 무관하고, 설정 객체를 쓰는 계열에서도 <b>그대로 반영됩니다</b>.
    ///   다만 <c>Height</c> 는 설정 객체가 정했으면(PDF417 의
    ///   <see cref="TBarcodePdf417Settings.RowHeight"/>) 그쪽이 이깁니다.</para>
    /// </remarks>
    property Options: TBarcodeOptions read FOptions write FOptions;

    /// <summary>인코딩에 성공해 그릴 것이 있는지.</summary>
    property IsEncoded: Boolean read GetIsEncoded;

    /// <summary>인코딩 실패 사유. 성공이면 빈 문자열.</summary>
    property ErrorText: string read GetErrorText;

    // IPrintable — 바코드는 언제나 한 장이다.
    /// <summary>인쇄 배치를 계산하고 필요한 페이지 수를 돌려줍니다.</summary>
    function  PreparePrint(const APage: TPrintPageInfo): Integer;
    /// <summary>한 페이지를 그립니다. 반드시 <c>PreparePrint</c> 뒤에 호출됩니다.</summary>
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);

    // IAccessibleControl — 그림이지만 값을 가진다(Data 를 읽어 준다).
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
  published
    /// <summary>바·문자 색. 배경은 <c>Color</c>.</summary>
    property BarColor: TColor read FBarColor write SetBarColor default clBlack;

    /// <summary>인코딩할 데이터. 심볼로지가 요구하는 형식을 지켜야 한다.</summary>
    property Data: string read FData write SetData;

    /// <summary>
    ///   <c>Data</c> 를 GS1 데이터로 해석할지. 응용 식별자(AI)를 <c>GS1Syntax</c> 가
    ///   정하는 괄호로 적는다 — 예: <c>(01)09501101530003(10)LOT-A</c>.
    /// </summary>
    /// <remarks>
    ///   <para>주의: AI 검증은 zint 가 한다 — 우리가 AI 표를 들고 있지 않다. GS1 명세가
    ///   바뀌어도 zint 를 올리면 따라간다.</para>
    ///
    ///   <para>주의: 모든 심볼로지가 GS1 을 받는 것은 아니다. 받는지 확인하려면
    ///   <c>TBarcodeEngine.Caps(Symbology)</c> 를 본다 — 못 받는 심볼로지에 켜면
    ///   인코딩이 실패하고 <see cref="ErrorText"/> 에 사유가 담긴다.</para>
    ///
    ///   <para>주의: Composite 심볼로지에서는 이 스위치가 <b>쓰이지 않는다</b> — Composite 는
    ///   언제나 GS1 이고 괄호 표기는 <c>Composite.GS1Syntax</c> 가 정한다.</para>
    /// </remarks>
    property GS1: Boolean read FGS1 write SetGS1 default False;
    /// <summary>GS1 응용 식별자를 어떤 괄호로 적었는지. 기본은 소괄호.</summary>
    property GS1Syntax: TBarcodeGS1Syntax read FGS1Syntax write SetGS1Syntax
      default gsParenthesis;

    /// <summary>심볼 가운데에 얹을 로고 그림. 비워 두면 얹지 않는다.</summary>
    /// <remarks>
    ///   <para>로고 QR 은 별도 규격이 아니라 <b>오류정정 여유분을 잡아먹는</b> 것이다.
    ///   로고가 가린 모듈은 디코더에게 훼손된 데이터이고 Reed-Solomon 이 그걸 복원한다.
    ///   따라서 <b>복원할 수 있는 만큼만</b> 가릴 수 있다.</para>
    ///
    ///   <para>주의: 덮으면 안 되는 자리가 있다 — 파인더 패턴 3개, 타이밍 패턴, 정렬 패턴,
    ///   포맷·버전 정보. 그래서 <b>정중앙</b>에만 얹는다(순수 데이터 영역).</para>
    ///
    ///   <para>주의: QR 이 아닌 심볼로지에는 쓰지 말 것. 1D 바코드는 오류정정이 없거나
    ///   미약하고, 가리면 그냥 못 읽는다. 컨트롤이 막지는 않는다 — 어떤 심볼로지를
    ///   어떻게 쓸지는 사용자의 판단이기 때문이다.</para>
    /// </remarks>
    property Logo: TPicture read GetLogo write SetLogo;
    /// <summary>로고 한 변이 심볼 한 변에서 차지하는 비율(0~1). 기본 0.22.</summary>
    /// <remarks>
    ///   면적으로는 이 값의 제곱이다 — 0.22 면 약 4.8%. 안전 상한(면적 20%)에 해당하는
    ///   값은 약 0.45 이지만, 거기까지 채우면 대개 읽히지 않는다.
    /// </remarks>
    property LogoSize: Single read FLogoSize write SetLogoSize stored IsLogoSizeStored;
    /// <summary>로고 둘레 여백의 두께(심볼 한 변 대비 비율). 기본 0.02.</summary>
    /// <remarks>
    ///   주의: 없으면 로고 가장자리가 데이터 모듈과 맞붙는다. 리더의 이진화에서 그 경계가
    ///   번지면 <b>이웃 모듈까지</b> 망가져, 덮은 면적보다 훨씬 큰 손상이 된다.
    /// </remarks>
    property LogoPadding: Single read FLogoPadding write SetLogoPadding stored IsLogoPaddingStored;
    /// <summary>로고가 있으면 QR 오류정정을 최고(H)로 올려 인코딩할지. 기본 True.</summary>
    /// <remarks>
    ///   <para>주의: QR 기본 오류정정은 약 7%뿐이라, 로고를 얹으면 거의 확실히 읽히지 않는다.
    ///   로고가 있을 때만 <c>Options.Option1</c> 을 4(H, 약 30%)로 올려 인코딩한다.</para>
    ///
    ///   <para>주의: <b>QR 에만 적용한다.</b> <c>Option1</c> 의 뜻은 심볼로지마다 달라서,
    ///   다른 심볼에 4 를 넣으면 전혀 다른 설정을 건드리게 된다.</para>
    ///
    ///   <para>주의: 사용자가 <c>Options.Option1</c> 을 직접 정했으면 그 값을 존중한다 —
    ///   명시적 설정을 덮어쓰지 않는다.</para>
    ///
    ///   <para>주의: <b>올리는 것은 공짜가 아니다.</b> EC 를 올리면 같은 데이터라도 모듈 수가
    ///   늘어난다(예: 37 → 45). 컨트롤 크기가 그대로면 모듈 하나가 <b>오히려 작아져</b>
    ///   4px 에서 3px 이 되고, 그 상태에서 로고까지 얹으면 읽히지 않는다.
    ///   실제로 데모에서 이 조합으로 실패했다.</para>
    ///
    ///   <para>따라서 로고를 넣을 때는 EC 만 올릴 것이 아니라 <b>컨트롤도 함께 키워야</b>
    ///   한다. 얼마나 커야 하는지는 <see cref="RenderedModuleWidth"/> 로 확인한다 —
    ///   화면이면 6px 이상, 인쇄면 X-dimension 규격을 따른다.</para>
    /// </remarks>
    property LogoAutoErrorLevel: Boolean read FLogoAutoErrorLevel write SetLogoAutoErrorLevel default True;
    /// <summary>
    ///   바 하나의 폭(px). 0(기본)이면 컨트롤 폭에 맞춰 자동 계산합니다.
    /// </summary>
    /// <remarks>
    ///   주의: 인쇄·판독을 고려한다면 <b>정수</b>로 고정하십시오 — 자동 계산이 소수로 떨어지면
    ///   바 경계가 픽셀에 맞지 않아 스캐너가 읽지 못할 수 있습니다.
    /// </remarks>
    property ModuleWidth: Integer read FModuleWidth write SetModuleWidth default 0;

    /// <summary>규격 quiet zone(여백)을 넣을지. 인쇄용이면 켜 두어야 한다.</summary>
    property QuietZones: Boolean read FQuietZones write SetQuietZones default True;

    /// <summary>사람이 읽는 텍스트(HRT)를 함께 그릴지.</summary>
    property ShowText: Boolean read FShowText write SetShowText default True;

    /// <summary>HRT 글꼴·위치.</summary>
    /// <remarks>주의: <c>ShowText</c> 가 False 면 이 설정은 쓰이지 않는다.</remarks>
    property Text: TBarcodeTextSettings read FText write SetText;

    /// <summary>심볼을 90도 단위로 돌려 그린다.</summary>
    /// <remarks>
    ///   <para>주의: <b>인코딩은 그대로다</b> — 돌리는 것은 그리기뿐이라 데이터·오류정정이
    ///   달라지지 않는다. HRT 도 같이 돌아간다.</para>
    ///
    ///   <para>주의: 90·270 도에서는 컨트롤의 <b>가로가 심볼의 세로</b>가 된다. 모듈 폭은
    ///   컨트롤 높이로 정해지므로, 세로로 세운 바코드가 안 읽히면 폭이 아니라
    ///   <b>높이</b>를 키워야 한다 — <see cref="RenderedModuleWidth"/> 로 확인할 것.</para>
    /// </remarks>
    property Angle: TBarcodeAngle read FAngle write SetAngle default ba0;

    /// <summary>바코드 규격. 주의: 서수가 .dfm 에 저장되므로 열거형 순서를 바꾸면 안 된다.</summary>
    property Symbology: TBarcodeSymbology read FSymbology write SetSymbology
      default bcsCode128;

    /// <summary>QR 계열(QR·MicroQR·rMQR·HIBC QR) 설정.</summary>
    /// <remarks>주의: 다른 심볼로지를 고르면 이 값은 인코딩에 쓰이지 않는다 — 지워지지는
    ///   않으니 심볼로지를 되돌리면 그대로 살아난다.</remarks>
    property QR: TBarcodeQRSettings read FQR write SetQR;
    /// <summary>PDF417 계열(PDF417·Compact·MicroPDF417·HIBC) 설정.</summary>
    property Pdf417: TBarcodePdf417Settings read FPdf417 write SetPdf417;
    /// <summary>DataMatrix 계열(DataMatrix·HIBC DM) 설정.</summary>
    property DataMatrix: TBarcodeDataMatrixSettings read FDataMatrix write SetDataMatrix;
    /// <summary>Aztec 계열(Aztec·HIBC Aztec) 설정.</summary>
    property Aztec: TBarcodeAztecSettings read FAztec write SetAztec;
    /// <summary>MaxiCode 설정.</summary>
    property MaxiCode: TBarcodeMaxiCodeSettings read FMaxiCode write SetMaxiCode;
    /// <summary>GS1 Composite(<c>bcs*Cc</c>) 설정.</summary>
    /// <remarks>
    ///   주의: <b>Composite 심볼로지를 고르면 <c>Data</c> 의 뜻이 바뀐다</b> —
    ///   <c>Data</c> 는 <b>2D 성분</b>이 되고, <b>선형 성분</b>은
    ///   <c>Composite.Linear</c> 에 넣는다. 선형 성분을 비우면 인코딩이 실패하고
    ///   <see cref="ErrorText"/> 에 <c>No primary (linear component)</c> 가 담긴다.
    /// </remarks>
    property Composite: TBarcodeCompositeSettings read FComposite write SetComposite;

    /// <summary>인코딩이 끝날 때마다 발생. 실패해도 발생한다(<c>ErrorText</c> 로 판별).</summary>
    property OnEncoded: TNotifyEvent read FOnEncoded write FOnEncoded;

    property Align;
    property AlignWithMargins;
    property Anchors;
    property Color;
    property Constraints;
    property Enabled;
    property Hint;
    property ParentShowHint;
    property PopupMenu;
    property ShowHint;
    property Visible;
    property Width;
    property Height;
    property OnClick;
    property OnDblClick;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    property OnResize;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Barcode.Engine,
  Vcl.BitmapRaster,   { RasterizeGraphic — 옮길 수 없는 GDI 가 모여 있는 자리 }
  System.Lang,
  System.Log,
  Vcl.Style,
  Vcl.UIAutomation,   { UIA_ValueValuePropertyId }
  Vcl.Themes;
{$ENDREGION}

resourcestring
  SBarcodeEngineMissing = '바코드 엔진(lumibarcode.dll)을 불러오지 못했습니다: %s';
  SBarcodeNoData = '(바코드 데이터 없음)';
  SBarcodeTooSmall = '바코드를 그릴 수 없습니다 — 모듈 폭이 1px 미만입니다 (폭 %dpx, 필요 모듈 %.0f 개, %s).';

const
  { HRT 글꼴. 바코드 규격이 OCR-B 를 권하지만 시스템 기본에 없으므로, 폭이 일정하고
    숫자 판별이 쉬운 등폭 글꼴을 쓴다. 리더가 읽는 건 바지 글자가 아니다. }
  BARCODE_HRT_FONT = 'Consolas';

  { MaxiCode 육각형을 명목 크기의 몇 배로 그릴지. 1.0 이면 이웃과 맞닿아 뭉친다. }
  MAXICODE_HEX_INSET = 0.9;

  { 육각형 정점 — 짧은/긴 반지름의 배수다. zint 의 육각형은 <b>뾰족한 위</b> 방향이다.
    주의: 유닛 상수로 둔다 — 타입 있는 배열은 인라인 const 로 선언할 수 없다. }
  MAXICODE_HEX_X: array[0..5] of Single = (0, 1, 1, 0, -1, -1);
  MAXICODE_HEX_Y: array[0..5] of Single = (-1, -0.5, 0.5, 1, 0.5, -0.5);

{$REGION 'TBarcode'}

function TBarcode.IsLogoPaddingStored: Boolean;
begin
  Result := Abs(FLogoPadding - 0.02) > 1E-6;
end;

function TBarcode.IsLogoSizeStored: Boolean;
begin
  Result := Abs(FLogoSize - 0.22) > 1E-6;
end;

constructor TBarcode.Create(AOwner: TComponent);
begin
  inherited;

  Width := 200;
  Height := 100;

  FBarColor := clBlack;
  FModuleWidth := 0;
  FQuietZones := True;
  FShowText := True;
  FSymbology := bcsCode128;
  FOptions := TBarcodeOptions.Create;
  FGS1Syntax := gsParenthesis;

  FQR := TBarcodeQRSettings.Create;
  FQR.OnChange := SettingsChanged;
  FPdf417 := TBarcodePdf417Settings.Create;
  FPdf417.OnChange := SettingsChanged;
  FDataMatrix := TBarcodeDataMatrixSettings.Create;
  FDataMatrix.OnChange := SettingsChanged;
  FAztec := TBarcodeAztecSettings.Create;
  FAztec.OnChange := SettingsChanged;
  FMaxiCode := TBarcodeMaxiCodeSettings.Create;
  FMaxiCode.OnChange := SettingsChanged;
  FComposite := TBarcodeCompositeSettings.Create;
  FComposite.OnChange := SettingsChanged;

  { HRT 설정은 인코딩에 들어가지 않는다 — 다시 그리기만 하면 된다. }
  FText := TBarcodeTextSettings.Create;
  FText.OnChange := LayoutChanged;

  FLogoAutoErrorLevel := True;
  FLogoSize := 0.22;
  FLogoPadding := 0.02;
  { 여백은 밝은 쪽이어야 한다 — 리더는 밝기 대비로 모듈을 읽는다. }
  FLogoPadColor := TColorArgb.FromColor(clWhite);

  { 디자이너에 빈 사각형만 놓이면 무엇인지 알 수 없다 — 표본 데이터를 준다. }
  if csDesigning in ComponentState then
  begin
    FData := '12345678';
  end;
end;

function TBarcode.GetErrorText: string;
begin
  Result := GetGeometry.ErrorText;
end;

destructor TBarcode.Destroy;
begin
  { 주의: 알림을 먼저 끊는다 — 해제 도중 세터가 불려 이미 없는 컨트롤을 다시 그리게 되면
    거기서 나는 예외가 소멸을 중단시킨다. }
  FQR.OnChange := nil;
  FPdf417.OnChange := nil;
  FDataMatrix.OnChange := nil;
  FAztec.OnChange := nil;
  FMaxiCode.OnChange := nil;
  FComposite.OnChange := nil;
  FText.OnChange := nil;

  FreeAndNil(FText);
  FreeAndNil(FQR);
  FreeAndNil(FPdf417);
  FreeAndNil(FDataMatrix);
  FreeAndNil(FAztec);
  FreeAndNil(FMaxiCode);
  FreeAndNil(FComposite);
  FreeAndNil(FLogo);
  inherited;
end;

procedure TBarcode.SettingsChanged(ASender: TObject);
begin
  InvalidateGeometry;
end;

procedure TBarcode.SetQR(const AValue: TBarcodeQRSettings);
begin
  FQR.Assign(AValue);
end;

procedure TBarcode.SetPdf417(const AValue: TBarcodePdf417Settings);
begin
  FPdf417.Assign(AValue);
end;

procedure TBarcode.SetDataMatrix(const AValue: TBarcodeDataMatrixSettings);
begin
  FDataMatrix.Assign(AValue);
end;

procedure TBarcode.SetAztec(const AValue: TBarcodeAztecSettings);
begin
  FAztec.Assign(AValue);
end;

procedure TBarcode.SetMaxiCode(const AValue: TBarcodeMaxiCodeSettings);
begin
  FMaxiCode.Assign(AValue);
end;

procedure TBarcode.SetComposite(const AValue: TBarcodeCompositeSettings);
begin
  FComposite.Assign(AValue);
end;

procedure TBarcode.SetText(const AValue: TBarcodeTextSettings);
begin
  FText.Assign(AValue);
end;

procedure TBarcode.LayoutChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TBarcode.SetAngle(const AValue: TBarcodeAngle);
begin
  if FAngle <> AValue then
  begin
    FAngle := AValue;
    Invalidate;
  end;
end;

procedure TBarcode.SetGS1(const AValue: Boolean);
begin
  if FGS1 <> AValue then
  begin
    FGS1 := AValue;
    InvalidateGeometry;
  end;
end;

procedure TBarcode.SetGS1Syntax(const AValue: TBarcodeGS1Syntax);
begin
  if FGS1Syntax <> AValue then
  begin
    FGS1Syntax := AValue;
    if FGS1 then
    begin
      InvalidateGeometry;
    end;
  end;
end;

function TBarcode.BuildOptions: TBarcodeOptions;
begin
  { 주의: 심볼로지 계열에 맞는 설정 객체가 있으면 그것이 Option1~3·Eci 의 원천이다.
    없으면 Options 레코드를 그대로 쓴다 — 그래야 Code128 계열의 Height·BorderWidth
    같은 값이 살아남는다. }
  if BarcodeIsComposite(FSymbology) then
  begin
    Result := FComposite.ToOptions;
  end
  else
  if BarcodeIsQRFamily(FSymbology) then
  begin
    Result := FQR.ToOptions;
  end
  else
  if BarcodeIsPdf417Family(FSymbology) then
  begin
    Result := FPdf417.ToOptions;
  end
  else
  if BarcodeIsDataMatrixFamily(FSymbology) then
  begin
    Result := FDataMatrix.ToOptions;
  end
  else
  if BarcodeIsAztecFamily(FSymbology) then
  begin
    Result := FAztec.ToOptions;
  end
  else
  if BarcodeIsMaxiCodeFamily(FSymbology) then
  begin
    Result := FMaxiCode.ToOptions;
  end
  else
  begin
    Result := FOptions;

    Exit;
  end;

  { 설정 객체가 정하지 않는 값은 Options 에서 가져온다 — 여백·테두리는
    심볼로지와 무관하다. }

  { 주의: 높이는 <b>설정 객체가 정했으면 그쪽이 이긴다</b>(PDF417 의 RowHeight).
    Option1~3·Eci 와 같은 규칙이다 — 안 정했을 때만 Options 에서 가져온다.
    무조건 덮어쓰면 타입 있는 프로퍼티로 넣은 값이 <b>조용히 지워진다</b>. }
  if Result.Height = 0 then
  begin
    Result.Height := FOptions.Height;
  end;

  Result.WhitespaceWidth := FOptions.WhitespaceWidth;
  Result.WhitespaceHeight := FOptions.WhitespaceHeight;
  Result.BorderWidth := FOptions.BorderWidth;
  Result.OutputOptions := FOptions.OutputOptions;
end;

function TBarcode.GetLogo: TPicture;
begin
  { 프로퍼티 편집기가 접근하는 순간 인스턴스가 필요하므로 지연 생성한다. }
  if not Assigned(FLogo) then
  begin
    FLogo := TPicture.Create;
    FLogo.OnChange := LogoChanged;
  end;

  Result := FLogo;
end;

procedure TBarcode.SetLogo(const AValue: TPicture);
begin
  GetLogo.Assign(AValue);
end;

procedure TBarcode.LogoChanged(ASender: TObject);
begin
  FLogoRgbaValid := False;
  { 로고 유무가 오류정정 수준을 바꾸므로 기하도 다시 구워야 한다. }
  InvalidateGeometry;
  Invalidate;
end;

function TBarcode.HasLogo: Boolean;
begin
  { 주의: Assigned(FLogo) 로는 판별할 수 없다 — Logo 프로퍼티를 읽기만 해도 빈 TPicture 가 생긴다. }
  Result := Assigned(FLogo) and Assigned(FLogo.Graphic) and not FLogo.Graphic.Empty;
end;

procedure TBarcode.SetLogoAutoErrorLevel(const AValue: Boolean);
begin
  if FLogoAutoErrorLevel <> AValue then
  begin
    FLogoAutoErrorLevel := AValue;
    InvalidateGeometry;
    Invalidate;
  end;
end;

procedure TBarcode.SetLogoSize(const AValue: Single);
begin
  if not SameValue(FLogoSize, AValue) then
  begin
    FLogoSize := AValue;
    Invalidate;
  end;
end;

procedure TBarcode.SetLogoPadding(const AValue: Single);
begin
  if not SameValue(FLogoPadding, AValue) then
  begin
    FLogoPadding := AValue;
    Invalidate;
  end;
end;

{ WCAG 상대 휘도 — 채널을 선형화한 뒤 사람 눈의 감도로 가중 평균한다. }
function RelativeLuminance(AColor: TColor): Single;

  function Linearize(AByte: Byte): Single;
  begin
    var LV := AByte / 255;
    if LV <= 0.03928 then
    begin
      Result := LV / 12.92;
    end
    else
    begin
      Result := Power((LV + 0.055) / 1.055, 2.4);
    end;
  end;

begin
  { TColor 는 $00BBGGRR 순이다 — R 이 최하위 바이트다. }
  var LRgb := Cardinal(ColorToRGB(AColor));
  Result := 0.2126 * Linearize(Byte(LRgb))
          + 0.7152 * Linearize(Byte(LRgb shr 8))
          + 0.0722 * Linearize(Byte(LRgb shr 16));
end;

function TBarcode.GetContrastRatio: Single;
begin
  var LBar := RelativeLuminance(FBarColor);
  var LBack := RelativeLuminance(PlainColor);

  var LHi := LBar;
  var LLo := LBack;
  if LLo > LHi then
  begin
    LHi := LBack;
    LLo := LBar;
  end;

  Result := (LHi + 0.05) / (LLo + 0.05);
end;

function TBarcode.GetContrastTooLow: Boolean;
begin
  Result := GetContrastRatio < BARCODE_MIN_CONTRAST;
end;

function TBarcode.GetLogoCoverage: Single;
begin
  Result := 0;
  if not HasLogo then
  begin
    Exit;
  end;

  { 로고와 여백은 둘 다 "심볼 한 변 대비 비율"이므로 그대로 제곱하면 면적 비율이 된다. }
  var LSide := FLogoSize + FLogoPadding * 2;
  Result := LSide * LSide;
end;

function TBarcode.GetLogoCoverageExceeded: Boolean;
begin
  Result := GetLogoCoverage > BARCODE_LOGO_SAFE_COVERAGE;
end;

{ TPicture 를 DrawPixels 가 받는 RGBA 배열로 옮긴다. 한 번 만들어 두고 로고가 바뀔 때만 다시 만든다. }
function TBarcode.GetLogoRgba: TArray<TColorArgb>;
begin
  if FLogoRgbaValid then
  begin
    Result := FLogoRgba;
    Exit;
  end;

  FLogoRgbaValid := True;
  FLogoRgba := nil;
  FLogoRgbaW := 0;
  FLogoRgbaH := 0;

  if not HasLogo then
  begin
    Result := nil;
    Exit;
  end;

  { 배경을 흰색으로 까는 까닭 — 알파가 없는 그림(BMP·JPEG)은 넷째 바이트가 0 으로 남아
    아래 RGBA 변환에서 통째로 투명해진다. }
  var LBmp := RasterizeGraphic(FLogo.Graphic, FLogo.Width, FLogo.Height, clWhite);
  if LBmp = nil then
  begin
    Result := nil;
    Exit;
  end;

  try
    FLogoRgbaW := LBmp.Width;
    FLogoRgbaH := LBmp.Height;
    if (FLogoRgbaW <= 0) or (FLogoRgbaH <= 0) then
    begin
      FLogoRgbaW := 0;
      FLogoRgbaH := 0;
      Result := nil;
      Exit;
    end;

    SetLength(FLogoRgba, FLogoRgbaW * FLogoRgbaH);
    for var Y := 0 to FLogoRgbaH - 1 do
    begin
      var LLine := PCardinal(LBmp.ScanLine[Y]);
      for var X := 0 to FLogoRgbaW - 1 do
      begin
        { 주의: 알파를 강제로 채운다. pf32bit 비트맵의 네 번째 바이트는 VCL 이 그리는 경로에서
          0 으로 남는 일이 흔한데, DrawPixels 는 그걸 "완전 투명"으로 읽어 로고가 사라진다. }
        FLogoRgba[Y * FLogoRgbaW + X] := TColorArgb((LLine^ and $00FFFFFF) or $FF000000);
        Inc(LLine);
      end;
    end;
  finally
    LBmp.Free;
  end;

  Result := FLogoRgba;
end;

{ 인코딩은 여기 한 곳에서만 일어난다. 화면·인쇄·UIA 가 각자 인코딩하면 같은 데이터로
  서로 다른 결과를 들고 있게 된다. }
function TBarcode.GetGeometry: TBarcodeGeometry;
begin
  if not FGeometryValid then
  begin
    FGeometryValid := True;

    var LOpt := BuildOptions;
    LOpt.ShowText := FShowText;

    { 주의: Composite 는 언제나 GS1 이고 괄호 표기를 Composite.GS1Syntax 가 정한다 —
      여기서 다시 세우면 두 프로퍼티가 싸워, 어느 쪽을 고쳐도 안 듣는 자리가 생긴다. }
    if FGS1 and not BarcodeIsComposite(FSymbology) then
    begin
      BarcodeSetGS1(LOpt, FGS1Syntax);
    end;

    { quiet zone 은 published 프로퍼티가 결정한다 — 두 비트가 동시에 서면 zint 가
      어느 쪽을 택할지 우리가 보증할 수 없으므로 반대 비트를 먼저 지운다. }
    LOpt.OutputOptions := LOpt.OutputOptions and
      not (BC_OUT_QUIET_ZONES or BC_OUT_NO_QUIET_ZONES);

    if FQuietZones then
    begin
      LOpt.OutputOptions := LOpt.OutputOptions or BC_OUT_QUIET_ZONES;
    end
    else
    begin
      LOpt.OutputOptions := LOpt.OutputOptions or BC_OUT_NO_QUIET_ZONES;
    end;

    { 주의: 로고를 얹으면 오류정정 여유가 필요하다. QR 기본은 약 7%뿐이라 그대로 두면
      거의 확실히 못 읽는다 — 로고가 있을 때만 최고 수준으로 올린다.
      주의: QR 에만 적용한다. Option1 의 뜻은 심볼로지마다 달라 다른 심볼에 4 를 넣으면
      전혀 다른 설정을 건드린다.
      주의: 사용자가 QR.ErrorLevel 을 기본(M)에서 바꿔 두었으면 그 값을 존중한다 —
      명시적 설정을 덮어쓰지 않는다. }
    if FLogoAutoErrorLevel and HasLogo and (FSymbology = bcsQrcode) and
       (FQR.ErrorLevel = qelMedium) then
    begin
      LOpt.Option1 := BARCODE_QR_ECC[qelHigh];
    end;

    FGeometry := TBarcodeEngine.Encode(FSymbology, FData, LOpt);

    if (not FGeometry.IsValid) and (FData <> '') then
    begin
      TLog.Instance.Warn(Format('바코드 인코딩 실패 [%s] "%s": %s',
        [BarcodeName(FSymbology), FData, FGeometry.ErrorText]), 'Barcode');
    end;

    { 크기가 바뀌면 다시 판정해야 하므로 "너무 작다" 로그 래치도 같이 푼다. }
    FTooSmallLogged := False;

    if Assigned(FOnEncoded) then
    begin
      FOnEncoded(Self);
    end;
  end;

  Result := FGeometry;
end;

function TBarcode.GetIsEncoded: Boolean;
begin
  var LGeo := GetGeometry;
  Result := LGeo.IsValid and (not LGeo.IsEmpty);
end;

procedure TBarcode.InvalidateGeometry;
begin
  FGeometryValid := False;
  Invalidate;
end;

function TBarcode.UsesStyleFont: Boolean;
begin
  { 글자마다 크기·굵기·글꼴을 따로 정하는 그림이다 — 글꼴 덮어쓰기를 받으면 모두 같아진다 }
  Result := False;
end;

procedure TBarcode.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBg);
  D2D.Clear(LBg);

  { 주의: 안티앨리어싱을 끈다. 바 경계가 회색으로 번지면 리더의 이진화가 모듈 폭을
    잘못 읽는다. 화면에서 미리 보는 모양이 인쇄 결과와 어긋나지 않게 하는 뜻도 있다. }
  var LSavedAA := D2D.AntialiasMode;
  D2D.AntialiasMode := aaAliased;
  try
    if not RenderTo(D2D, RectF(0, 0, Width, Height), True) then
    begin
      { 그릴 수 없으면 사유를 글자로 보여 준다 — 빈 사각형은 원인을 숨긴다. }
      var LMsg := ErrorText;
      if LMsg = '' then
      begin
        if FData = '' then
        begin
          LMsg := SRes(@SBarcodeNoData);
        end
        else
        if not TBarcodeEngine.IsAvailable then
        begin
          LMsg := Format(SRes(@SBarcodeEngineMissing),
            [TBarcodeEngine.UnavailableReason]);
        end;
      end;

      D2D.AntialiasMode := LSavedAA;
      D2D.SetFont(Font.Name, 8);
      D2D.DrawText(LMsg, Width / 2, Height / 2 - 8,
        TColorArgb.FromColor(Theme('text.secondary')), taCenter);
    end;
  finally
    D2D.AntialiasMode := LSavedAA;
  end;
end;

procedure TBarcode.Reencode;
begin
  InvalidateGeometry;
end;

function TBarcode.RenderTo(ACanvas: TCanvasBase; const ABounds: TRectF;
  ASnapToInteger: Boolean): Boolean;
begin
  Result := False;

  var LGeo := GetGeometry;
  if (not LGeo.IsValid) or LGeo.IsEmpty or (LGeo.Width <= 0) or (LGeo.Height <= 0) then
  begin
    Exit;
  end;

  if (ABounds.Width <= 0) or (ABounds.Height <= 0) then
  begin
    Exit;
  end;

  { 주의: 90·270 도에서는 <b>심볼의 가로가 캔버스의 세로</b>가 된다 — 배율을 재기 전에
    쓸 수 있는 폭·높이를 먼저 맞바꾼다. 그리기 직전에만 돌리면 배율이 회전 전 기준으로
    잡혀 심볼이 경계를 넘거나 지나치게 작아진다. }
  var LSwap := FAngle in [ba90, ba270];
  var LAvailW := ABounds.Width;
  var LAvailH := ABounds.Height;
  if LSwap then
  begin
    LAvailW := ABounds.Height;
    LAvailH := ABounds.Width;
  end;

  { --- 배율 ---
    X 는 모듈 폭이다. 주의: 내림(Floor)이지 반올림이 아니다 — 반올림하면 모듈마다 픽셀 수가
    달라져 폭 비율이 깨진다. 남는 자리는 여백으로 두는 쪽이 언제나 안전하다. }
  var LScaleX: Single;
  if FModuleWidth > 0 then
  begin
    LScaleX := FModuleWidth;
  end
  else
  if ASnapToInteger then
  begin
    LScaleX := Floor(LAvailW / LGeo.Width);
  end
  else
  begin
    LScaleX := LAvailW / LGeo.Width;
  end;

  { 주의: Y 는 심볼로지에 따라 다르다.
    - <b>매트릭스형</b>(QR·DataMatrix·Aztec): 모듈이 정사각이어야 한다. 세로로 늘이면
      격자가 깨진다.
    - <b>적층형</b>(PDF417·MicroPDF417·Codablock-F·Code 16K·Code 49·DataBar Stacked):
      각 행을 <b>선형 코드처럼</b> 읽으므로 행 높이가 X 와 묶여 있지 않다 — 늘여도 된다.
    - 1D(Rows = 1): 바 높이는 판독에 쓰이지 않으므로 자유롭게 늘여 컨트롤을 채운다.

    주의: <b>둘을 「Rows > 1」 하나로 묶으면 안 된다.</b> 행이 둘 이상이면 전부
    정사각으로 고정하면 <b>PDF417 이 세로로 안 늘어난다</b> — 규격상 늘여도
    되는 것이 거부된다.

    주의: 가르는 기준은 <c>BarcodeIsStacked</c> 다. <b>기하에서 행 높이를 재는 방법은
    쓰지 않는다</b> — <c>LGeo.Height</c> 에 HRT 띠·여백·테두리가 섞여 있어
    <c>Height / Rows</c> 가 1 보다 커지고, 행 수가 적은 매트릭스(DotCode 등)에서는
    그 몫이 PDF417 의 3 에 가까워져 <b>적층형으로 오분류</b>된다. }
  var LScaleY: Single;
  if (LGeo.Rows > 1) and not BarcodeIsStacked(FSymbology) then
  begin
    LScaleY := LScaleX;
    var LFitY := LAvailH / LGeo.Height;
    if ASnapToInteger then
    begin
      LFitY := Floor(LFitY);
    end;

    if LFitY < LScaleY then
    begin
      LScaleY := LFitY;
      LScaleX := LFitY;
    end;
  end
  else
  begin
    LScaleY := LAvailH / LGeo.Height;
  end;

  { 주의: 모듈 폭을 고정했으면 그 폭으로 든 바코드가 자리를 넘는지도 본다 — 넘으면 양 끝 바와 여백이 잘려 판독할 수 없는데,
    그대로 그리고 성공으로 알렸다. 너무 작은 것과 같이 그리지 않고 알린다. }
  if (FModuleWidth > 0) and (LScaleX * LGeo.Width > LAvailW + 0.5) then
  begin
    LScaleX := 0;
  end;

  if (LScaleX < 1) or (LScaleY <= 0) then
  begin
    { 한 번만 남긴다 — 리사이즈 중에는 Paint 가 초당 수십 번 돈다. }
    if not FTooSmallLogged then
    begin
      FTooSmallLogged := True;
      TLog.Instance.Warn(Format(SRes(@SBarcodeTooSmall),
        [Round(LAvailW), LGeo.Width, BarcodeName(FSymbology)]), 'Barcode');
    end;

    Exit;
  end;

  { 판독 가능성을 좌우하는 수치라 호출자가 볼 수 있게 남긴다(RenderedModuleWidth 참조). }
  FRenderedModuleWidth := LScaleX;

  { --- HRT 를 위로 옮길 때의 밀어내기 ---
    zint 은 글자 자리를 심볼 <b>아래</b>에 비워 둔다. 위로 옮기려면 그 빈 띠만큼
    심볼을 아래로 밀고 글자를 그 자리에 넣는다.
    주의: 띠 높이를 상수로 두지 않는다 — 심볼로지마다 다르고, HRT 가 없으면 0 이다.
      실제로 잉크가 끝나는 곳을 재서 구한다. }
  var LBand: Single := 0;
  if FShowText and (FText.Position = btpTop) and (Length(LGeo.Texts) > 0) then
  begin
    var LInkBottom: Single := 0;
    for var I := 0 to High(LGeo.Rects) do
    begin
      var LB := LGeo.Rects[I].Y + LGeo.Rects[I].H;
      if LB > LInkBottom then
      begin
        LInkBottom := LB;
      end;
    end;

    LBand := LGeo.Height - LInkBottom;
    if LBand < 0 then
    begin
      LBand := 0;
    end;
  end;

  { --- 배치 ---
    심볼 좌표(모듈)를 캔버스 좌표로 옮기는 계수를 먼저 잡는다. 사분면 회전이라
    사각형은 회전 뒤에도 축에 정렬되므로, 두 꼭짓점만 옮기고 정규화하면 된다.

      cx = OX + KX0 + KXX*x + KXY*y
      cy = OY + KY0 + KYX*x + KYY*y

    주의: 방향(벡터)을 옮길 때는 KX0/KY0 를 <b>더하지 않는다</b> — 상수를 같이 더하면
      길이가 아니라 위치가 되어 도형이 통째로 밀린다. }
  var LW := LGeo.Width * LScaleX;    // 심볼 좌표계에서의 폭·높이(캔버스 픽셀)
  var LH := LGeo.Height * LScaleY;

  var LKX0: Single := 0;
  var LKXX: Single := LScaleX;
  var LKXY: Single := 0;
  var LKY0: Single := 0;
  var LKYX: Single := 0;
  var LKYY: Single := LScaleY;
  var LTextAngle: Single := 0;

  case FAngle of
    ba90:
      begin
        LKX0 := LH;  LKXX := 0;        LKXY := -LScaleY;
        LKY0 := 0;   LKYX := LScaleX;  LKYY := 0;
        LTextAngle := 90;
      end;
    ba180:
      begin
        LKX0 := LW;  LKXX := -LScaleX; LKXY := 0;
        LKY0 := LH;  LKYX := 0;        LKYY := -LScaleY;
        LTextAngle := 180;
      end;
    ba270:
      begin
        LKX0 := 0;   LKXX := 0;        LKXY := LScaleY;
        LKY0 := LW;  LKYX := -LScaleX; LKYY := 0;
        LTextAngle := 270;
      end;
  end;

  { 회전 뒤 캔버스에서 차지하는 크기로 가운데 정렬한다. }
  var LCanvasW := LW;
  var LCanvasH := LH;
  if LSwap then
  begin
    LCanvasW := LH;
    LCanvasH := LW;
  end;

  var LOffsetX := ABounds.Left + (ABounds.Width - LCanvasW) / 2;
  var LOffsetY := ABounds.Top + (ABounds.Height - LCanvasH) / 2;
  if ASnapToInteger then
  begin
    LOffsetX := Floor(LOffsetX);
    LOffsetY := Floor(LOffsetY);
  end;

  LOffsetX := LOffsetX + LKX0;
  LOffsetY := LOffsetY + LKY0;

  var LBar := TColorArgb.FromColor(FBarColor);

  for var I := 0 to High(LGeo.Rects) do
  begin
    var LR := LGeo.Rects[I];
    var LY1 := LR.Y + LBand;
    var LY2 := LR.Y + LR.H + LBand;

    var LAX := LOffsetX + LKXX * LR.X + LKXY * LY1;
    var LAY := LOffsetY + LKYX * LR.X + LKYY * LY1;
    var LBX := LOffsetX + LKXX * (LR.X + LR.W) + LKXY * LY2;
    var LBY := LOffsetY + LKYX * (LR.X + LR.W) + LKYY * LY2;

    ACanvas.FillRect(RectF(
      Min(LAX, LBX), Min(LAY, LBY),
      Max(LAX, LBX), Max(LAY, LBY)), LBar);
  end;

  { MaxiCode 육각형 — 정점 6개를 직접 잇는다. zint 의 hexagon 은 <b>뾰족한 위</b>
    방향이고 Diameter 는 짧은(마주 보는 변 사이) 지름이다. 긴 지름 = 짧은 × 2/√3.

    주의: Diameter 는 <b>명목 치수</b>라 격자 간격과 정확히 같다 — 그대로 그리면 이웃과
    맞닿아 검은 덩어리로 뭉치고 리더가 육각형 경계를 못 찾는다. zint 자신의 래스터도
    변마다 약 5%씩 깎는다(raster.c 의 hx_start/hx_end, ISO/IEC 16023:2000 Annexe J.4). }
  for var I := 0 to High(LGeo.Hexagons) do
  begin
    var LHex := LGeo.Hexagons[I];
    var LCX := LOffsetX + LKXX * LHex.CX + LKXY * (LHex.CY + LBand);
    var LCY := LOffsetY + LKYX * LHex.CX + LKYY * (LHex.CY + LBand);

    { 반지름은 <b>모듈 단위</b>로 잡아 두고 정점마다 방향을 옮긴다 — 그래야 회전해도
      육각형이 같이 돌아간다. 캔버스 픽셀로 먼저 바꾸면 90도에서 눕지 않는다. }
    var LRX := LHex.Diameter / 2 * MAXICODE_HEX_INSET;              // 짧은 반지름
    var LRY := LHex.Diameter / 2 * 1.1547 * MAXICODE_HEX_INSET;     // 긴 반지름

    ACanvas.BeginPath;
    for var V := 0 to 5 do
    begin
      var LDX := MAXICODE_HEX_X[V] * LRX;
      var LDY := MAXICODE_HEX_Y[V] * LRY;
      var LPX := LCX + LKXX * LDX + LKXY * LDY;
      var LPY := LCY + LKYX * LDX + LKYY * LDY;

      if V = 0 then
      begin
        ACanvas.MoveTo(LPX, LPY);
      end
      else
      begin
        ACanvas.LineTo(LPX, LPY);
      end;
    end;

    ACanvas.ClosePath;
    ACanvas.FillPath(LBar);
  end;

  { MaxiCode 중앙 과녁 — Width 가 0 이면 채운 원, 아니면 그 두께의 링이다. }
  for var I := 0 to High(LGeo.Circles) do
  begin
    var LC := LGeo.Circles[I];
    { 원은 돌려도 원이라 중심만 옮기면 된다. }
    var LCX := LOffsetX + LKXX * LC.CX + LKXY * (LC.CY + LBand);
    var LCY := LOffsetY + LKYX * LC.CX + LKYY * (LC.CY + LBand);
    var LOuter := LC.Diameter * LScaleX / 2;

    if LC.Width > 0 then
    begin
      ACanvas.BeginPath;
      ACanvas.PathArc(LCX, LCY, LOuter, 0, 2 * Pi);
      ACanvas.ClosePath;
      ACanvas.StrokePath(LBar, LC.Width * LScaleX);
    end
    else
    begin
      ACanvas.FillCircle(LCX, LCY, LOuter, LBar);
    end;
  end;

  { 로고 — 심볼을 다 그린 뒤 그 위에 얹는다. 판독 원리와 제약은 Logo 프로퍼티 주석 참조. }
  if HasLogo then
  begin
    var LSide := LW;
    if LH < LSide then
    begin
      LSide := LH;
    end;

    var LLogoSide := LSide * FLogoSize;
    var LPad := LSide * FLogoPadding;

    { 주의: 로고는 <b>돌리지 않는다</b> — 그림이 뒤집히면 브랜드가 거꾸로 찍힌다.
      자리만 심볼 중심으로 옮긴다. }
    var LCX := LOffsetX + LKXX * (LGeo.Width / 2) + LKXY * (LGeo.Height / 2 + LBand);
    var LCY := LOffsetY + LKYX * (LGeo.Width / 2) + LKYY * (LGeo.Height / 2 + LBand);

    { 주의: 로고를 얹기 전에 밝은 여백을 먼저 깐다. 없으면 로고 가장자리가 데이터 모듈과
      맞붙고, 리더의 이진화에서 그 경계가 번지면 이웃 모듈까지 망가진다. }
    if LPad > 0 then
    begin
      ACanvas.FillRect(RectF(
        LCX - LLogoSide / 2 - LPad, LCY - LLogoSide / 2 - LPad,
        LCX + LLogoSide / 2 + LPad, LCY + LLogoSide / 2 + LPad), FLogoPadColor);
    end;

    var LRgba := GetLogoRgba;
    if Length(LRgba) > 0 then
    begin
      ACanvas.DrawPixels(RectF(
        LCX - LLogoSide / 2, LCY - LLogoSide / 2,
        LCX + LLogoSide / 2, LCY + LLogoSide / 2), LRgba, FLogoRgbaW, FLogoRgbaH, True);
    end;
  end;

  { HRT — 글꼴 크기는 <b>X 배율</b>로 정한다. Y 배율을 쓰면 1D 에서 컨트롤을 세로로
    늘일 때마다 글자가 같이 늘어난다. }
  if FShowText and (Length(LGeo.Texts) > 0) then
  begin
    for var I := 0 to High(LGeo.Texts) do
    begin
      var LT := LGeo.Texts[I];
      if LT.Text = '' then
      begin
        Continue;
      end;

      var LSize := LT.FontSize * LScaleX;
      if FText.FontSize > 0 then
      begin
        LSize := FText.FontSize;
      end;

      if LSize < 4 then
      begin
        Continue;   // 이 크기면 읽히지 않는다 — 바를 가리느니 생략한다
      end;

      var LFont := FText.FontName;
      if LFont = '' then
      begin
        LFont := BARCODE_HRT_FONT;
      end;

      ACanvas.SetFont(LFont, LSize, FText.Bold, FText.Italic);

      var LAlign := taCenter;
      case LT.Align of
        1: LAlign := taLeftJustify;
        2: LAlign := taRightJustify;
      end;

      { zint 의 Y 는 베이스라인, 캔버스의 Y 는 상단이다 — 글자 높이만큼 올린다.
        주의: 모듈 단위로 올린다. 캔버스 픽셀로 빼면 회전했을 때 <b>엉뚱한 축</b>으로
        밀려 글자가 심볼을 파고든다. }
      var LTextH := ACanvas.MeasureText(LT.Text).cy / LScaleY;

      { 위로 옮길 때는 베이스라인을 띠의 아래쪽에 둔다 — 심볼은 이미 그만큼 내려가 있다. }
      var LBaseY := LT.Y + LBand;
      if LBand > 0 then
      begin
        LBaseY := LBand;
      end;

      var LTopY := LBaseY - LTextH;

      ACanvas.DrawText(LT.Text,
        LOffsetX + LKXX * LT.X + LKXY * LTopY,
        LOffsetY + LKYX * LT.X + LKYY * LTopY,
        LBar, LAlign, LTextAngle);
    end;
  end;

  Result := True;
end;

procedure TBarcode.SetBarColor(const AValue: TColor);
begin
  if FBarColor = AValue then
  begin
    Exit;
  end;

  FBarColor := AValue;
  Invalidate;
end;

procedure TBarcode.SetData(const AValue: string);
begin
  if FData = AValue then
  begin
    Exit;
  end;

  FData := AValue;
  InvalidateGeometry;

  { 주의: 보조기술에 알릴 값(UIAValue)을 만들면 그 자리에서 인코딩이 돈다. 폼을 읽는 중에는 Data 가 Symbology 보다 먼저 와
    기본 심볼로지로 헛되이 인코딩하고 「인코딩 실패」 경고와 OnEncoded 를 남겼다 — 읽는 중이거나 창이 아직 없으면(알릴
    상대가 없다) 건너뛴다. }
  if (csLoading in ComponentState) or not HandleAllocated then
  begin
    Exit;
  end;

  var LUIANew := UIAValue;
  NotifyUIAProperty(UIA_ValueValuePropertyId, FUIAValueLast, LUIANew);
  FUIAValueLast := LUIANew;

end;

procedure TBarcode.SetModuleWidth(const AValue: Integer);
begin
  if FModuleWidth = AValue then
  begin
    Exit;
  end;

  FModuleWidth := Max(0, AValue);
  Invalidate;
end;

procedure TBarcode.SetQuietZones(const AValue: Boolean);
begin
  if FQuietZones = AValue then
  begin
    Exit;
  end;

  FQuietZones := AValue;
  InvalidateGeometry;
end;

procedure TBarcode.SetShowText(const AValue: Boolean);
begin
  if FShowText = AValue then
  begin
    Exit;
  end;

  FShowText := AValue;
  InvalidateGeometry;
end;

procedure TBarcode.SetSymbology(const AValue: TBarcodeSymbology);
begin
  if FSymbology = AValue then
  begin
    Exit;
  end;

  FSymbology := AValue;
  InvalidateGeometry;
end;

function TBarcode.PreparePrint(const APage: TPrintPageInfo): Integer;
begin
  if IsEncoded then
  begin
    Result := 1;
  end
  else
  begin
    Result := 0;
  end;
end;

procedure TBarcode.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
begin
  { 주의: 인쇄는 정수 스냅을 하지 않는다. 논리 좌표를 그대로 내고 래스터화는 프린터
    해상도에 맡기는 쪽이, 96DPI 격자에 먼저 맞춘 뒤 확대하는 것보다 정확하다. }
  RenderTo(ACanvas, APage.ContentRect, False);
end;

function TBarcode.UIARole: TUIARole;
begin
  Result := urImage;
end;

function TBarcode.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Format('%s 바코드', [BarcodeName(FSymbology)]);
  end;
end;

{ 스크린 리더에게는 바 그림이 아니라 <b>담긴 값</b>이 정보다. 실패했으면 사유를 읽어 준다. }
function TBarcode.UIAValue: string;
begin
  var LGeo := GetGeometry;
  if LGeo.IsValid then
  begin
    Result := FData;
  end
  else
  begin
    Result := LGeo.ErrorText;
  end;
end;

function TBarcode.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue];
end;

function TBarcode.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TBarcode.UIAInvoke;
begin
  // Invoke 패턴 미지원 — 무동작.
end;

function TBarcode.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TBarcode.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TBarcode.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TBarcode.UIASetValue(const AValue: string);
begin
  // 읽기 전용 — 보조기술이 바코드 데이터를 바꾸게 두지 않는다.
end;

function TBarcode.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TBarcode.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TBarcode.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TBarcode.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TBarcode.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TBarcode.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TBarcode.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TBarcode.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TBarcode.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TBarcode.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TBarcode.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
