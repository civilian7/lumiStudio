/// <summary>
///   D2D 이미지 표시 컨트롤. WIC(Vcl.Image)로 디코드(PNG/JPG/GIF/BMP/TIFF, 코덱이 있으면 WebP/AVIF/JXL/HEIF)해
///   ID2D1Bitmap 으로 렌더한다. 표시 모드(Stretch/Proportional/Center/Zoom) · 마우스휠 확대/축소 ·
///   스크롤(팬) · 클립보드 복사/붙여넣기 · 인터넷 로드 · 다른 포맷 저장을 지원한다.
/// </summary>
/// <remarks>
///   과거엔 내부에 VCL TImage 를 두는 편법이었으나 ID2D1Bitmap 정식 렌더로 교체.
///   원본 바이트(Data)를 보존하므로 DB 바인딩(TDbImage)·원본 저장이 그대로 동작한다.
/// </remarks>
unit Vcl.ImageBox;

interface

{$REGION 'uses'}
uses
  Vcl.EditTarget,
  Vcl.ActionTargets,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.D2D1,
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

const
  /// <summary>Zoom 모드의 최소 배율(5%).</summary>
  SC_IMAGE_ZOOM_MIN = 0.05;

  /// <summary>Zoom 모드의 최대 배율(4000%).</summary>
  SC_IMAGE_ZOOM_MAX = 40.0;

type
  /// <summary>줌 오버레이 바에서 눌린 부분.</summary>
  TImageZoomPart = (
    izpNone,
    izpZoomOut,
    izpTrack,
    izpZoomIn,
    izpFit,
    izpActualSize,
    izpWindow
  );

  /// <summary>이미지 표시 방식.</summary>
  TImageDisplayMode = (
    idmStretch,        // 컨트롤 전체에 늘려 채움(비율 무시)
    idmProportional,   // 비율 유지하며 맞춤(레터박스)
    idmCenter,         // 원본 크기로 중앙 배치
    idmZoom            // Zoom/Offset(팬) 자유 배율
  );

  /// <summary>
  ///   바이트/파일/URL 에서 이미지를 로드해 D2D 로 표시하는 컨트롤.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TImageBox = class(TBorderedControl, IAccessibleControl, IViewTarget, IEditTarget, IExportTarget, IContentTarget)
  private
    FBgra: TBytes;             // 디코드된 BGRA(straight alpha) — 저장·클립보드 원본. 렌더 시 premultiply 사본 사용
    FBitmap: ID2D1Bitmap;      // 현재 D2D 비트맵(디바이스 종속 — device-loss 시 재생성)
    FData: TBytes;             // 원본 인코딩 바이트(DB·원본 저장용)
    FDisplayMode: TImageDisplayMode;
    FImgH: Integer;
    FImgW: Integer;
    FInfoText: string;
    FLastDeviceGen: Cardinal;
    FOffset: TPoint;           // Zoom 모드 팬 오프셋
    FOpensWindow: Boolean;
    FPressedBar: Boolean;      // 마지막 누름이 줌바 위였다 — 그 더블클릭은 그림의 것이 아니다
    FPanOrigin: TPoint;
    FPanStart: TPoint;
    FPanning: Boolean;
    FQuality: TBitmapQuality;
    FReadOnly: Boolean;
    FShowInfo: Boolean;
    FShowFocusRing: Boolean;
    FShowZoomBar: Boolean;
    FStartMode: TImageDisplayMode;   // 사용자가 확대를 시작하기 전의 표시 방식(FZoomStarted 일 때)
    FWindow: TComponent;       // OpenInWindow 로 띄운 창
    FWindowCaption: string;
    FZoom: Double;
    FZoomOutToFit: Boolean;
    FZoomStarted: Boolean;     // idmZoom 이 코드가 아니라 확대 조작으로 시작됐다
    FZoomBarHot: TImageZoomPart;
    FZoomDragging: Boolean;

    procedure AdoptImage(ASource: TImageBox);
    procedure ApplyEditedPixels(const APixels: TBytes; AWidth, AHeight: Integer);
    procedure DecodeData;
    procedure DrawZoomBar;
    procedure EnsureBitmap;
    procedure ReadImageData(AStream: TStream);
    procedure SetData(const AValue: TBytes);
    procedure WriteImageData(AStream: TStream);
    procedure SetDisplayMode(AValue: TImageDisplayMode);
    procedure SetQuality(AValue: TBitmapQuality);
    procedure SetShowInfo(AValue: Boolean);
    procedure SetShowFocusRing(AValue: Boolean);
    procedure SetOpensWindow(AValue: Boolean);
    procedure SetShowZoomBar(AValue: Boolean);
    procedure SetZoom(AValue: Double);
    procedure SetZoomCentered(AValue: Double);
    function  FitRect: TRect;
    function  FitZoom: Double;
    function  GetShownZoom: Double;
    procedure StartZoom;
    procedure ZoomAround(AZoom: Double; const APoint: TPoint);
    procedure ZoomBy(AFactor: Double; const APoint: TPoint);
    function  ViewCenter: TPoint;
    function  ZoomBarButtonRect(APart: TImageZoomPart): TRect;
    function  ZoomBarPartAt(AX, AY: Integer): TImageZoomPart;
    function  ZoomBarRect: TRect;
    function  ZoomBarVisible: Boolean;
    function  ZoomFromTrackX(AX: Integer): Double;
    function  ZoomTrackRect: TRect;
    function  IsZoomStored: Boolean;
  protected
    /// <summary>그림이 실제로 그려지는 자리(클라이언트 좌표). 그림이 없으면 빈 사각형.</summary>
    /// <remarks>
    ///   주의: <b>파생이 화면 좌표와 그림 좌표를 오갈 때 쓰는 유일한 기준이다.</b> 표시 모드마다
    ///   (<c>idmStretch</c>·<c>idmCenter</c>·<c>idmZoom</c>·<c>idmProportional</c>) 셈이 다르고
    ///   <c>idmZoom</c> 은 <b>팬 오프셋</b>까지 들어가므로, 바깥에서 다시 셀 수 있는 값이 아니다.
    ///   <para>주의: <b>protected 로 연다</b>. 자를 자리를 끌어서 고르는 파생 컨트롤이 이것을
    ///   못 쓰면 <c>idmProportional</c> 의 셈을 <b>베껴 적게</b> 되고 — 그러면 정보바 높이 같은
    ///   내부 값이 바뀌는 날 <b>선택 사각형만 조용히 어긋난다</b>.</para>
    ///   <para>주의: <c>virtual</c> 인 까닭: 자리를 <b>좁히는</b> 파생(도구 줄을 얹는 등)이 여기
    ///   하나만 재정의하면 그리기·히트테스트·선택이 <b>모두</b> 따라온다.</para>
    /// </remarks>
    function  ImageRect: TRect; virtual;
    /// <summary>하단 정보바의 높이(device px). <c>ShowInfo</c> 가 꺼져 있으면 0.</summary>
    /// <remarks>주의: <see cref="ImageRect"/> 와 같은 까닭으로 열려 있다 — 파생이 아래쪽에 무엇을
    ///   얹을 때 그 자리를 알아야 한다.</remarks>
    function  InfoBarHeight: Integer; virtual;
    /// <summary>그림 위에 덧그릴 자리 — <b>같은 프레임 안에서</b> 부른다(테두리·포커스 링 아래).</summary>
    /// <param name="AD2D">지금 열려 있는 캔버스. 여기서 <c>BeginDraw</c>/<c>EndDraw</c> 를 부르지 않는다.</param>
    /// <remarks>
    ///   주의: <b><c>OnAfterPaint</c> 로 덧그리면 깜빡인다.</b> 그 훅은 <c>Paint</c> 가 <c>EndDraw</c> 로
    ///   <b>이미 화면에 내보낸 뒤</b> 프레임을 한 번 더 연다 — 창 렌더타깃에서는 한 번 그릴 때마다
    ///   「덧그림 없는 그림」이 먼저 보였다가 덧그림이 얹힌다. 끌면서 계속 다시 그리는 자리(자르기
    ///   상자)에서는 그것이 심한 깜빡임이 된다.
    ///   <para>기본 구현은 아무것도 하지 않는다.</para>
    /// </remarks>
    procedure PaintOverlay(AD2D: TD2DCanvas); virtual;
    procedure DblClick; override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    /// <summary>+/- 로 확대·축소, 화살표로 팬, Ctrl+0 으로 원본 크기.</summary>
    /// <remarks>
    ///   주의: <b>팬은 idmZoom 에서만 뜻이 있다</b> — 다른 표시 모드는 오프셋을 쓰지 않으므로
    ///   화살표를 먹지 않고 폼에 넘긴다(안 그러면 탭 이동이 막힌 것처럼 느껴진다).
    /// </remarks>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    function  WantKeyDlgCode: Word; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>모든 로드(불러오기/지우기/붙여넣기)가 거치는 지점. 파생(TDbImage)이 재정의해 DB 반영.</summary>
    procedure SetImageData(const ABytes: TBytes); virtual;

    /// <summary>
    ///   <c>.dfm</c> 에 이미지 바이트를 <b>실어 나르기</b> 위한 의사 프로퍼티
    ///   <c>Data</c> 를 정의합니다.
    /// </summary>
    /// <remarks>
    ///   <para>주의: <c>TBytes</c> 는 RTTI 로 스트리밍되지 않는다 — VCL <c>TPicture</c> 가
    ///   그렇듯 <c>DefineProperties</c> 로 직접 읽고 쓴다.</para>
    ///   <para>주의: <b>새 코드에서는 쓰지 마십시오</b> — 아이콘은 SVG 레지스트리, 사진은
    ///   파일·URL·DB 가 정식 경로다. 이것은 <c>.dfm</c> 에 <c>Picture.Data</c> 가 든
    ///   <b>옛 폼을 그대로 옮기기 위한</b> 자리다.</para>
    ///   <para>주의: VCL 의 <c>Picture.Data</c> 와 <b>형식이 다르다</b> — 그쪽은
    ///   <c>#7'TBitmap'</c> + 길이 + BMP 였고, 여기는 <b>인코딩 바이트 그대로</b>다
    ///   (BMP·PNG·JPEG 무엇이든 <c>DetectFileType</c> 이 알아본다).</para>
    /// </remarks>
    procedure DefineProperties(AFiler: TFiler); override;
    procedure ThemeChanged; override;
  public
    constructor Create(AOwner: TComponent); override;

    // IAccessibleControl — 이미지 표시 컨트롤(역할만, 패턴 없음).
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

    /// <summary>파일 열기 대화상자로 이미지를 불러옵니다. 로드 시 True.</summary>
    function  Execute: Boolean;
    /// <summary>표시 이미지를 지웁니다.</summary>
    procedure Clear;
    /// <summary>파일에서 불러옵니다.</summary>
    procedure LoadFromFile(const AFileName: string);
    /// <summary>스트림(현재 위치~끝)에서 불러옵니다.</summary>
    procedure LoadFromStream(const AStream: TStream);
    /// <summary>
    ///   URL(http/https)에서 이미지를 받아 불러옵니다. 동기(블로킹) 호출이므로 응답이 올 때까지
    ///   현재 스레드가 멈춥니다 — UI 스레드에서 대용량 이미지·느린 네트워크에 사용할 때 주의하세요.
    /// </summary>
    /// <remarks>받기는 System.UrlFetch 에 등록된 함수가 한다: 프로그램의 uses 에 Net.UrlFetch(nethttp) 를 넣는다.
    ///   없으면 그 사실을 Warn 으로 남기고 False.</remarks>
    /// <param name="AUrl">이미지 URL(http/https)</param>
    /// <param name="ATimeoutMs">연결/전송/수신 타임아웃(밀리초). 기본 10000</param>
    /// <returns>수신·로드 성공 시 True. 실패(받을 수단 없음/예외/비2xx/빈 바디) 시 Warn 로깅 후 False</returns>
    function  LoadFromURL(const AUrl: string; ATimeoutMs: Integer = 10000): Boolean;
    /// <summary>원본 바이트를 그대로 파일에 저장(형식 유지). 빈 데이터면 무동작.</summary>
    procedure SaveToFile(const AFileName: string);
    /// <summary>원본 바이트를 그대로 스트림에 씁니다.</summary>
    procedure SaveToStream(const AStream: TStream);
    /// <summary>확장자 형식으로 재인코딩해 저장(PNG/JPG/BMP/TIFF/GIF, 코덱이 있으면 HEIF 등). WIC 인코더 사용.</summary>
    /// <returns>성공 시 True.</returns>
    function  ExportToFile(const AFileName: string; AQuality: Integer = 90): Boolean;

    /// <summary>현재 이미지를 클립보드에 복사(DIB).</summary>
    procedure CopyToClipboard;
    /// <summary>클립보드의 이미지를 붙여넣기(있으면). ReadOnly 면 무동작.</summary>
    procedure PasteFromClipboard;
    // IEditTarget — 그림 복사·붙여넣기.
    /// <summary>잘라낼 수 있으면 True.</summary>
    function  CanCut: Boolean;
    /// <summary>복사할 수 있으면 True.</summary>
    function  CanCopy: Boolean;
    { CanPaste 는 위에 이미 있다(클립보드에 그림이 있는가) — 그것이 계약을 채운다. }
    /// <summary>지울 수 있으면 True.</summary>
    function  CanDelete: Boolean;
    /// <summary>전체 선택할 수 있으면 True.</summary>
    function  CanSelectAll: Boolean;
    /// <summary>잘라낸다.</summary>
    procedure EditCut;
    /// <summary>복사한다.</summary>
    procedure EditCopy;
    /// <summary>붙여넣는다.</summary>
    procedure EditPaste;
    /// <summary>지운다.</summary>
    procedure EditDelete;
    /// <summary>전체를 선택한다.</summary>
    procedure EditSelectAll;
    /// <summary>이 형식으로 내보낼 수 있는가(IExportTarget).</summary>
    function  CanExport(AFormat: TExportFormat): Boolean;
    /// <summary>파일로 내보낸다(IExportTarget).</summary>
    procedure ExportFile(AFormat: TExportFormat; const AFileName: string);
    /// <summary>클립보드에 붙여넣을 이미지가 있는지.</summary>
    function  CanPaste: Boolean;
    /// <summary>표시 이미지가 있는지.</summary>
    function  HasImage: Boolean;
    /// <summary>처음 보이던 상태로 되돌립니다: 확대 조작으로 바뀐 표시 방식을 되돌리고, 배율 1.0 에 가운데로.</summary>
    procedure ResetView;
    /// <summary>한 단계(1.25배) 확대합니다. 맞춤으로 보이고 있으면 지금 보이는 크기에서 이어집니다.</summary>
    procedure ZoomIn;
    /// <summary>한 단계 축소합니다. <see cref="ZoomOutToFit"/> 이면 맞춤에서 멈춥니다.</summary>
    procedure ZoomOut;
    /// <summary>컨트롤에 맞춥니다(DisplayMode = idmProportional).</summary>
    procedure Fit;
    /// <summary>원본 크기(1:1)로 보입니다. 보던 자리의 가운데가 유지됩니다.</summary>
    procedure ActualSize;
    /// <summary>
    ///   지금 그림을 따로 뜨는 큰 창에서 보입니다. 확대·끌기를 할 수 있고 Esc 로 닫습니다.
    ///   그림이 없으면 아무 일도 하지 않습니다. 이미 떠 있으면 그 창에 지금 그림을 보이고 앞으로 가져옵니다.
    /// </summary>
    /// <remarks>창은 이 컨트롤이 놓인 폼의 것이라 폼과 함께 사라집니다.</remarks>
    procedure OpenInWindow;
    /// <summary>지금 화면에 보이는 배율. 표시 방식과 관계없이 그림의 가로 기준입니다. 그림이 없으면 0.</summary>
    property ShownZoom: Double read GetShownZoom;
    /// <summary>보기 명령을 할 수 있는가(IViewTarget).</summary>
    function  CanView(ACommand: TViewCommand): Boolean;
    /// <summary>보기 명령을 수행한다(IViewTarget).</summary>
    procedure ExecuteView(ACommand: TViewCommand);

    /// <summary>
    ///   이미지를 시계 방향으로 90도 회전합니다. 가로·세로가 바뀝니다.
    /// </summary>
    /// <remarks>편집 결과는 원본 바이트(<c>Data</c>)에도 반영되므로 <c>SaveToFile</c> 이 편집본을 씁니다.</remarks>
    procedure RotateRight;

    /// <summary>이미지를 반시계 방향으로 90도 회전합니다. 가로·세로가 바뀝니다.</summary>
    procedure RotateLeft;

    /// <summary>이미지를 좌우로 뒤집습니다.</summary>
    procedure FlipHorizontal;

    /// <summary>이미지를 위아래로 뒤집습니다.</summary>
    procedure FlipVertical;
    /// <summary>내용 명령을 할 수 있는가(IContentTarget).</summary>
    function  CanContent(ACommand: TContentCommand): Boolean;
    /// <summary>내용 명령을 수행한다(IContentTarget).</summary>
    procedure ExecuteContent(ACommand: TContentCommand);

    /// <summary>
    ///   이미지를 <paramref name="ARect"/> 영역(<b>이미지 픽셀 좌표</b>)으로 잘라냅니다.
    ///   영역은 이미지 범위로 잘려 들어가며, 결과가 비면 아무 것도 하지 않습니다.
    /// </summary>
    /// <param name="ARect">자를 영역. 화면 좌표가 아니라 원본 픽셀 좌표입니다.</param>
    procedure Crop(const ARect: TRect);

    /// <summary>표시할 이미지 바이트(원본 인코딩).</summary>
    property Data: TBytes read FData write SetData;
    /// <summary>정보 텍스트(형식·해상도·크기).</summary>
    property InfoText: string read FInfoText;
    /// <summary>디코드된 원본 폭/높이.</summary>
    property ImageWidth: Integer read FImgW;
    /// <summary>담긴 그림의 원본 높이(px). 그림이 없으면 0.</summary>
    property ImageHeight: Integer read FImgH;
  published
    /// <summary>표시 방식. 기본 idmProportional.</summary>
    property DisplayMode: TImageDisplayMode read FDisplayMode write SetDisplayMode default idmProportional;
    /// <summary>확대 배율(idmZoom 모드). 기본 1.0.</summary>
    property Zoom: Double read FZoom write SetZoom stored IsZoomStored;
    /// <summary>하단 정보바 표시 여부. 기본 True.</summary>
    property ShowInfo: Boolean read FShowInfo write SetShowInfo default True;

    /// <summary>포커스를 받았을 때 테두리 링을 그릴지. 기본 켜짐.</summary>
    /// <remarks>
    ///   주의: <b>읽기만 하는 화면에서는 끈다.</b> 악보·도면처럼 그림 자체가 내용인 자리에서는
    ///    파란 테두리가 <b>그림의 일부처럼</b> 보인다 — 오선 둘레에 생기면 특히 그렇다.
    ///   주의: 값을 넣는 칸(탭으로 옮겨 다니는 폼)에서는 켜 둔다. 링이 없으면 지금 어디에
    ///    있는지 알 수 없어 탭을 켠 뜻이 없다.
    /// </remarks>
    property ShowFocusRing: Boolean read FShowFocusRing write SetShowFocusRing default True;

    /// <summary>그림을 늘리거나 줄여 그릴 때의 보간 품질. 기본 <c>bqLinear</c>(현행 동작).</summary>
    /// <remarks>
    ///   주의: <b>축소할 때만 눈에 띄게 좋아진다.</b> 원본보다 작게 표시하는 자리(썸네일·미리보기·
    ///   문서 페이지)에서 <c>bqAnisotropic</c> 이나 <c>bqHighCubic</c> 이 값을 한다. 확대는
    ///   어느 모드든 뭉개질 뿐이라 이득이 작다.
    ///
    ///   주의: <b>공짜가 아니다</b> — <c>bqHighCubic</c> 은 밉맵을 만들므로 첫 그리기가 비싸다.
    ///   자주 다시 그리는 자리(애니메이션·팬·연속 줌)에는 켜지 않는 편이 낫다.
    ///
    ///   D2D 1.1 을 못 쓰는 환경에서는 조용히 선형으로 그린다.
    /// </remarks>
    property Quality: TBitmapQuality read FQuality write SetQuality default bqLinear;

    /// <summary>아래쪽에 줌 오버레이 바(축소·슬라이더·확대·맞춤·1:1)를 띄울지 여부. 그림이 있을 때만 나옵니다.</summary>
    property ShowZoomBar: Boolean read FShowZoomBar write SetShowZoomBar default False;
    /// <summary>맞춤보다 작게 줄이면 맞춤으로 돌아갈지. 기본 False.</summary>
    property ZoomOutToFit: Boolean read FZoomOutToFit write FZoomOutToFit default False;
    /// <summary>새 창에서 크게 볼 수 있게 할지: 줌바에 단추가 생기고, ReadOnly 면 더블클릭으로도 열립니다. 기본 False.</summary>
    property OpensWindow: Boolean read FOpensWindow write SetOpensWindow default False;
    /// <summary>OpenInWindow 로 뜨는 창의 제목. 비어 있으면 그림의 형식과 크기.</summary>
    property WindowCaption: string read FWindowCaption write FWindowCaption;
    /// <summary>True 면 대화형 불러오기(더블클릭/붙여넣기) 차단. 기본 False.</summary>
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;
  end;


type
  /// <summary>오버레이 이미지 소스 종류.</summary>
  TOverlayKind = (
    okFile,
    okData
  );

  /// <summary>
  ///   오버레이에 표시할 이미지 소스 레코드.
  ///   Kind 에 따라 Path(okFile) 또는 Key(okData) 를 사용한다.
  /// </summary>
  TOverlaySource = record
    Kind: TOverlayKind;
    /// <summary>okFile 아이템의 이미지 파일 전체 경로.</summary>
    Path: string;
    /// <summary>okData 아이템의 데이터 식별 키.</summary>
    Key: string;
  end;

  /// <summary>okData 아이템의 이미지 바이트를 요청하는 이벤트 핸들러 타입.</summary>
  TOverlayFetchEvent = procedure(ASender: TObject; const AKey: string; out AData: TBytes) of object;

  /// <summary>
  ///   썸네일 뷰어(TThumbView) 등에서 더블클릭 시 표시하는 풀화면 내장 이미지뷰어 오버레이.
  ///   최상위 폼에 alClient 로 붙어 창 전체를 덮는다.
  ///   닫기 버튼(X · 우상단), 이전(◀ · 좌중앙), 다음(▶ · 우중앙) 오버레이 버튼과
  ///   방향키(←→)·Home/End·ESC 로 탐색하고 닫을 수 있다.
  ///   닫기/ESC/배경 클릭 시 자동 해제(Release). 팔레트 등록 불필요 — 런타임 헬퍼.
  /// </summary>
  TImageOverlay = class(TCustomControl)
  private
    FBitmap: ID2D1Bitmap;
    FBitmapH: Integer;
    FBitmapW: Integer;
    FBgraBuf: TBytes;
    FDisplayRect: TRect;
    FFetchOwner: TComponent;   // FOnFetch 핸들러 소유 컴포넌트 — free-notification 으로 댕글링 방지
    FHoverBtn: Integer;
    FIndex: Integer;
    FLastDeviceGen: Cardinal;
    FNeedDecode: Boolean;
    FOffset: TPoint;
    FOnFetch: TOverlayFetchEvent;
    FPanOrigin: TPoint;
    FPanStart: TPoint;
    FPanning: Boolean;
    FSources: TArray<TOverlaySource>;
    FZoom: Double;
    FZoomEnabled: Boolean;

    function  BtnMargin: Integer;
    function  BtnRadius: Integer;
    procedure CMRelease(var AMsg: TMessage); message CM_RELEASE;
    function  CloseCenter: TPoint;
    procedure ClearBitmap;
    procedure CloseOverlay;
    procedure DecodeCurrent;
    function  HitButton(AX, AY: Integer): Integer;
    function  ImageDisplayRect: TRect;
    function  NextCenter: TPoint;
    procedure PaintButton(ACX, ACY, ARadius, ABtnIndex: Integer);
    function  PrevCenter: TPoint;
    procedure RecenterImage;
  protected
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure Paint; override;
    procedure Resize; override;
    function  WantKeyDlgCode: Word; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   내장 이미지뷰어 오버레이를 최상위 폼 전체에 표시합니다.
    ///   ASources 가 비어 있거나 최상위 TWinForm 을 찾을 수 없으면 아무 동작도 하지 않습니다.
    ///   닫기 버튼/ESC/배경 클릭 시 자동으로 해제됩니다.
    /// </summary>
    /// <param name="AOwnerForm">기준 컨트롤. 부모 체인을 올라가 최상위 TWinForm 을 탐색합니다.</param>
    /// <param name="ASources">표시할 이미지 소스 배열.</param>
    /// <param name="AStartIndex">처음 표시할 인덱스(범위 초과 시 0 으로 보정).</param>
    /// <param name="AOnFetch">okData 아이템의 이미지 바이트 요청 콜백. nil 허용.</param>
    /// <param name="AZoomEnabled">True 이면 휠 확대/축소·드래그 팬을 허용합니다. 기본 False(fit 고정).</param>
    class procedure Show(AOwnerForm: TWinControl;
      const ASources: TArray<TOverlaySource>;
      AStartIndex: Integer;
      AOnFetch: TOverlayFetchEvent;
      AZoomEnabled: Boolean = False);

    /// <summary>
    ///   지정 인덱스로 이동합니다. 인덱스가 범위를 벗어나면 순환(wrap)합니다.
    /// </summary>
    /// <param name="AIndex">이동 대상 인덱스.</param>
    procedure NavigateTo(AIndex: Integer);

  public
    function AutomationKind: TAutomationKind; override;
  end;


resourcestring
  SImageBoxReencodeFailedFormat = '편집 결과 재인코딩 실패 — 저장용 원본 바이트를 비웁니다 (%s: %s)';
  SImageBoxFilter = '이미지 파일|*.png;*.jpg;*.jpeg;*.gif;*.bmp;*.webp;*.avif;*.tif;*.tiff;*.svg|모든 파일|*.*';
  SImageBoxUrlLoadEmptyBodyFormat = 'URL 이미지 로드 실패: %s (응답 본문이 비어 있음)';
  SImageBoxUrlLoadFailedFormat = 'URL 이미지 로드 실패: %s (%s: %s)';
  SImageBoxClipboardCopyFailedFormat = '클립보드 복사 실패 (%s: %s)';
  SImageBoxClipboardPasteFailedFormat = '클립보드 붙여넣기 실패 (%s: %s)';

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Math,
  Vcl.WinForms,
  Vcl.Forms,
  Vcl.Clipbrd,
  Vcl.Dialogs,
  Vcl.Image,
  Vcl.Image.Types,
  System.UrlFetch,
  System.Log,
  Vcl.Style,
  System.Utils;

{ straight alpha → premultiplied 인플레이스 변환 (D2D1_ALPHA_MODE_PREMULTIPLIED 요건).
  A=255 픽셀은 건너뜀. }
procedure PremultiplyBgra(var ABgra: TBytes; APixelCount: Integer);
begin
  for var I := 0 to APixelCount - 1 do
  begin
    var LBase := I * 4;
    var LA := ABgra[LBase + 3];
    if LA < 255 then
    begin
      ABgra[LBase + 0] := Byte(Integer(ABgra[LBase + 0]) * LA div 255);
      ABgra[LBase + 1] := Byte(Integer(ABgra[LBase + 1]) * LA div 255);
      ABgra[LBase + 2] := Byte(Integer(ABgra[LBase + 2]) * LA div 255);
    end;
  end;
end;

{ FBGraphics 코어(IImage)로 이미지를 디코드해 BGRA8 버퍼로 추출. AFitW/H>0 이면 맞춤 리사이즈.
  APremultiply=True 면 D2D 렌더용 premultiplied, False 면 straight alpha 원본 그대로 반환.
  이미지 데이터는 Vcl.Image.TImageData. }
function ExtractBgra(const AImg: IImage; AFitW, AFitH: Integer; out ABgra: TBytes;
  out AW, AH: Integer; APremultiply: Boolean = True): Boolean;
begin
  Result := False;
  AW := 0;
  AH := 0;
  if (AImg = nil) or AImg.IsEmpty then
  begin
    Exit;
  end;

  if (AFitW > 0) and (AFitH > 0) then
  begin
    AImg.Resize(AFitW, AFitH);
  end;

  AImg.ConvertTo(pfBGRA8);
  var LLock := AImg.Lock;
  try
    AW := LLock.Width;
    AH := LLock.Height;
    SetLength(ABgra, AW * AH * 4);
    for var Y := 0 to AH - 1 do
    begin
      Move((LLock.Pixels + NativeInt(Y) * NativeInt(LLock.Stride))^, ABgra[Y * AW * 4], AW * 4);
    end;
  finally
    AImg.Unlock;
  end;

  if APremultiply then
  begin
    PremultiplyBgra(ABgra, AW * AH);
  end;

  Result := AW > 0;
end;
{$ENDREGION}

const
  INFO_HEIGHT = 22;   // 96DPI 정보바 높이

  { 줌 오버레이 바 — 전부 96DPI 논리값. 사용 시점에 CurrentPPI 로 스케일한다. }
  ZOOMBAR_H       = 28;
  ZOOMBAR_TRACK   = 122;  // 트랙 폭(양옆 여백 빼고)
  ZOOMBAR_TRACK_MIN = 40; // 이보다 좁아지면 트랙 없이 단추만
  ZOOMBAR_MARGIN  = 10;   // 정보바(또는 아래 테두리) 로부터의 간격
  ZOOMBAR_BTN     = 26;   // 버튼 하나의 폭
  ZOOMBAR_PAD     = 4;
  ZOOMBAR_THUMB   = 10;

  ZOOM_STEP       = 1.25; // 단추·키·명령 한 번
  ZOOM_WHEEL_STEP = 1.15;

type
  { OpenInWindow 의 창: 그림 하나, Esc 로 닫힘 }
  TImageWindow = class(TForm)
  private
    FBox: TImageBox;
    procedure CloseOnEscape(Sender: TObject; var AKey: Word; AShift: TShiftState);
    procedure FreeOnClose(Sender: TObject; var AAction: TCloseAction);
    procedure PlaceFor(ASource: TImageBox);
  public
    constructor CreateNew(AOwner: TComponent; Dummy: Integer = 0); override;
  end;

{ TImageBox }

{$REGION 'TImageBox'}
function TImageBox.IsZoomStored: Boolean;
begin
  Result := Abs(FZoom - 1) > 1E-9;
end;

constructor TImageBox.Create(AOwner: TComponent);
begin
  inherited;
  ControlStyle := ControlStyle + [csOpaque];
  { 주의: <b>조작할 수 있으니 탭으로 닿아야 한다</b> — 줌바 슬라이더·± 버튼·팬 끌기·
    더블클릭 불러오기가 마우스 전용이면 안 된다. 같은 유닛의 TImageOverlay 와 같은
    규약(TabStop := True + KeyDown)이다. }
  TabStop := True;
  FDisplayMode := idmProportional;
  FZoom := 1.0;
  FShowInfo := True;
  FShowFocusRing := True;
  FQuality := bqLinear;   { 현행 동작이 기본 — 고품질은 호출측이 명시적으로 켠다 }
  Width := 200;
  Height := 160;
end;

function TImageBox.InfoBarHeight: Integer;
begin
  if FShowInfo then
  begin
    Result := MulDiv(INFO_HEIGHT, CurrentPPI, 96);
  end
  else
  begin
    Result := 0;
  end;
end;

procedure TImageBox.DecodeData;
begin
  FBgra := nil;
  FImgW := 0;
  FImgH := 0;
  FBitmap := nil;
  FInfoText := '';

  if Length(FData) = 0 then
  begin
    Exit;
  end;

  try
    // straight alpha 로 보관 — ExportToFile/CopyToClipboard 가 원본 픽셀을 그대로 쓴다
    if ExtractBgra(Vcl.Image.TImageData.FromBytes(FData), 0, 0, FBgra, FImgW, FImgH, False) then
    begin
      FInfoText := Format('%s  %dx%d  %s',
        [DetectFileType(FData), FImgW, FImgH, FormatHumanBytes(Length(FData))]);
    end
    else
    begin
      FInfoText := FormatHumanBytes(Length(FData)) + '  ' + SLang('imagebox.decode.failed');
    end;
  except
    on E: Exception do
    begin
      FInfoText := FormatHumanBytes(Length(FData)) + '  ' + SLang('imagebox.decode.failed');
    end;
  end;
end;

procedure TImageBox.EnsureBitmap;
begin
  if (FImgW <= 0) or (FImgH <= 0) or (Length(FBgra) = 0) then
  begin
    FBitmap := nil;
    Exit;
  end;

  { device-loss: RenderTarget in-place 재생성 시 DeviceGeneration 이 바뀐다 → 비트맵 재생성 }
  if (FBitmap = nil) or (D2D.DeviceGeneration <> FLastDeviceGen) then
  begin
    { FBgra 는 straight alpha 원본 — D2D 는 premultiplied 를 요구하므로 렌더용
      사본만 premultiply 한다(디코드/디바이스 로스 시에만 수행되어 비용 미미). }
    var LPremul := Copy(FBgra);
    PremultiplyBgra(LPremul, FImgW * FImgH);
    FBitmap := D2D.CreateBitmapFromBuffer(PCardinal(LPremul), FImgW, FImgH);
    FLastDeviceGen := D2D.DeviceGeneration;
  end;
end;

function TImageBox.ImageRect: TRect;
begin
  Result := Default(TRect);
  if (FImgW <= 0) or (FImgH <= 0) then
  begin
    Exit;
  end;

  var LViewH := ClientHeight - InfoBarHeight;
  var LViewW := ClientWidth;
  if (LViewW <= 0) or (LViewH <= 0) then
  begin
    Exit;
  end;

  case FDisplayMode of
    idmStretch:
      begin
        Result := Rect(0, 0, LViewW, LViewH);
      end;

    idmCenter:
      begin
        var LX := (LViewW - FImgW) div 2;
        var LY := (LViewH - FImgH) div 2;
        Result := Rect(LX, LY, LX + FImgW, LY + FImgH);
      end;

    idmZoom:
      begin
        var LW := Max(1, Round(FImgW * FZoom));
        var LH := Max(1, Round(FImgH * FZoom));
        Result := Rect(FOffset.X, FOffset.Y, FOffset.X + LW, FOffset.Y + LH);
      end;

    else  // idmProportional
      begin
        Result := FitRect;
      end;
  end;
end;

{ 비율을 지켜 컨트롤에 맞춘 자리 }
function TImageBox.FitRect: TRect;
begin
  Result := Default(TRect);
  var LScale := FitZoom;
  if LScale <= 0 then
  begin
    Exit;
  end;

  var LW := Max(1, Round(FImgW * LScale));
  var LH := Max(1, Round(FImgH * LScale));
  var LX := (ClientWidth - LW) div 2;
  var LY := (ClientHeight - InfoBarHeight - LH) div 2;
  Result := Rect(LX, LY, LX + LW, LY + LH);
end;

{ 맞춤의 배율. 그림이나 자리가 없으면 0 }
function TImageBox.FitZoom: Double;
begin
  var LViewH := ClientHeight - InfoBarHeight;
  if (FImgW <= 0) or (FImgH <= 0) or (ClientWidth <= 0) or (LViewH <= 0) then
  begin
    Exit(0);
  end;

  Result := Min(ClientWidth / FImgW, LViewH / FImgH);
end;

function TImageBox.GetShownZoom: Double;
begin
  case FDisplayMode of
    idmZoom:
      begin
        Result := if HasImage then FZoom else 0;
      end;

    idmCenter:
      begin
        Result := if HasImage then 1 else 0;
      end;

    idmStretch:
      begin
        Result := if HasImage then ClientWidth / FImgW else 0;
      end;

    else
      begin
        Result := FitZoom;
      end;
  end;
end;

function TImageBox.ViewCenter: TPoint;
begin
  Result := Point(ClientWidth div 2, (ClientHeight - InfoBarHeight) div 2);
end;

{ 확대 조작의 시작: 지금 보이는 크기와 자리를 그대로 자유 배율로 옮긴다. 늘려 채운 그림은 가로세로 배율이
  달라 이어받을 하나의 배율이 없으므로 맞춤에서 시작한다. }
procedure TImageBox.StartZoom;
begin
  if (FDisplayMode = idmZoom) or not HasImage or (FitZoom <= 0) then
  begin
    Exit;
  end;

  if FDisplayMode = idmCenter then
  begin
    FZoom := 1;
    FOffset := ImageRect.TopLeft;
  end
  else
  begin
    FZoom := FitZoom;
    FOffset := FitRect.TopLeft;
  end;

  FStartMode := FDisplayMode;
  FZoomStarted := True;
  FDisplayMode := idmZoom;
end;

{ 화면의 한 점을 제자리에 두고 배율을 바꾼다. }
procedure TImageBox.ZoomAround(AZoom: Double; const APoint: TPoint);
begin
  if not HasImage then
  begin
    Exit;
  end;

  StartZoom;
  if FDisplayMode <> idmZoom then
  begin
    Exit;
  end;

  { 아주 큰 그림은 맞춤이 이미 최소 배율보다 작다 — 거기서 튀지 않게 맞춤까지는 허용한다. }
  var LLowest := SC_IMAGE_ZOOM_MIN;
  if FitZoom > 0 then
  begin
    LLowest := Min(LLowest, FitZoom);
  end;

  AZoom := EnsureRange(AZoom, LLowest, SC_IMAGE_ZOOM_MAX);
  FOffset.X := Round(APoint.X - (APoint.X - FOffset.X) * (AZoom / FZoom));
  FOffset.Y := Round(APoint.Y - (APoint.Y - FOffset.Y) * (AZoom / FZoom));
  FZoom := AZoom;
  Invalidate;
end;

procedure TImageBox.ZoomBy(AFactor: Double; const APoint: TPoint);
begin
  if not HasImage then
  begin
    Exit;
  end;

  var LWanted := ShownZoom * AFactor;
  if FZoomOutToFit and (AFactor < 1) and (LWanted <= FitZoom * 1.001) then
  begin
    Fit;
    Exit;
  end;

  if FDisplayMode = idmStretch then
  begin
    LWanted := FitZoom * AFactor;
  end;

  ZoomAround(LWanted, APoint);
end;

procedure TImageBox.ZoomIn;
begin
  ZoomBy(ZOOM_STEP, ViewCenter);
end;

procedure TImageBox.ZoomOut;
begin
  ZoomBy(1 / ZOOM_STEP, ViewCenter);
end;

procedure TImageBox.Fit;
begin
  FZoomStarted := False;
  DisplayMode := idmProportional;
end;

procedure TImageBox.ActualSize;
begin
  ZoomAround(1, ViewCenter);
end;

function TImageBox.ZoomBarVisible: Boolean;
begin
  { 어느 표시 방식에서든 확대를 시작할 수 있다. 이미지가 없으면 조작할 대상이 없다. }
  Result := FShowZoomBar and HasImage;
end;

function TImageBox.ZoomBarRect: TRect;
begin
  Result := Default(TRect);
  if not ZoomBarVisible then
  begin
    Exit;
  end;

  var LH := MulDiv(ZOOMBAR_H, CurrentPPI, 96);
  var LM := MulDiv(ZOOMBAR_MARGIN, CurrentPPI, 96);

  { 좁은 컨트롤에서는 트랙이 줄고, 너무 짧아지면 단추만 남는다. }
  var LButtons := MulDiv(ZOOMBAR_BTN, CurrentPPI, 96) * (if FOpensWindow then 5 else 4);
  var LPads := MulDiv(ZOOMBAR_PAD, CurrentPPI, 96) * 2;
  var LTrack := Min(MulDiv(ZOOMBAR_TRACK, CurrentPPI, 96), ClientWidth - LM * 2 - LButtons - LPads);
  var LW := LButtons;
  if LTrack >= MulDiv(ZOOMBAR_TRACK_MIN, CurrentPPI, 96) then
  begin
    LW := LButtons + LPads + LTrack;
  end;

  { 정보바 위에 얹는다 — 정보바를 가리면 배율 텍스트가 겹쳐 읽히지 않는다. }
  var LBottom := ClientHeight - InfoBarHeight - LM;
  var LLeft := (ClientWidth - LW) div 2;

  Result := Rect(LLeft, LBottom - LH, LLeft + LW, LBottom);
end;

function TImageBox.ZoomTrackRect: TRect;
begin
  Result := Default(TRect);
  var LBar := ZoomBarRect;
  if LBar.IsEmpty then
  begin
    Exit;
  end;

  var LBtn := MulDiv(ZOOMBAR_BTN, CurrentPPI, 96);
  var LPad := MulDiv(ZOOMBAR_PAD, CurrentPPI, 96);

  { 트랙은 [-] 와 [+] 사이 — 단추만 남은 바에서는 비어 있다. }
  Result := Rect(LBar.Left + LBtn + LPad, LBar.Top + LPad,
    ZoomBarButtonRect(izpZoomIn).Left - LPad, LBar.Bottom - LPad);
  if Result.Right <= Result.Left then
  begin
    Result := Default(TRect);
  end;
end;

{ [-] [트랙] [+] [맞춤] [1:1] [새 창] — 새 창은 OpensWindow 일 때만 }
function TImageBox.ZoomBarButtonRect(APart: TImageZoomPart): TRect;
begin
  Result := Default(TRect);
  var LBar := ZoomBarRect;
  if LBar.IsEmpty then
  begin
    Exit;
  end;

  var LBtn := MulDiv(ZOOMBAR_BTN, CurrentPPI, 96);
  if APart = izpZoomOut then
  begin
    Exit(Rect(LBar.Left, LBar.Top, LBar.Left + LBtn, LBar.Bottom));
  end;

  if (APart in [izpNone, izpTrack]) or ((APart = izpWindow) and not FOpensWindow) then
  begin
    Exit;
  end;

  { 오른쪽 끝에서 몇 번째 }
  var LFromRight := Ord(if FOpensWindow then izpWindow else izpActualSize) - Ord(APart);
  var LRight := LBar.Right - LFromRight * LBtn;
  Result := Rect(LRight - LBtn, LBar.Top, LRight, LBar.Bottom);
end;

{ 배율 슬라이더는 <b>로그 눈금</b>이다. 0.05~40 을 선형으로 놓으면 1.0(100%)이 왼쪽 끝
  2.4% 지점에 붙어 실사용 구간이 거의 전부 왼쪽 몇 픽셀에 몰린다. }
function TImageBox.ZoomFromTrackX(AX: Integer): Double;
begin
  var LTrack := ZoomTrackRect;
  if LTrack.Width <= 0 then
  begin
    Exit(FZoom);
  end;

  var LT := EnsureRange((AX - LTrack.Left) / LTrack.Width, 0.0, 1.0);
  Result := SC_IMAGE_ZOOM_MIN * Power(SC_IMAGE_ZOOM_MAX / SC_IMAGE_ZOOM_MIN, LT);
end;

function TImageBox.ZoomBarPartAt(AX, AY: Integer): TImageZoomPart;
begin
  Result := izpNone;
  var LBar := ZoomBarRect;
  if LBar.IsEmpty or not PtInRect(LBar, Point(AX, AY)) then
  begin
    Exit;
  end;

  for var LPart in [izpZoomOut, izpZoomIn, izpFit, izpActualSize, izpWindow] do
  begin
    if PtInRect(ZoomBarButtonRect(LPart), Point(AX, AY)) then
    begin
      Exit(LPart);
    end;
  end;

  Result := izpTrack;
end;

{ 바로 배율을 바꿀 때는 <b>뷰 중심</b>을 기준으로 확대/축소한다. 휠은 커서 위치를 기준으로
  하지만 바에는 커서가 이미지 위에 없으므로, 중심을 잡지 않으면 화면이 튄다. }
procedure TImageBox.SetZoomCentered(AValue: Double);
begin
  if FZoomOutToFit and (AValue <= FitZoom * 1.001) then
  begin
    Fit;
    Exit;
  end;

  ZoomAround(AValue, ViewCenter);
end;

procedure TImageBox.SetOpensWindow(AValue: Boolean);
begin
  if FOpensWindow <> AValue then
  begin
    FOpensWindow := AValue;
    Invalidate;
  end;
end;

procedure TImageBox.SetShowZoomBar(AValue: Boolean);
begin
  if FShowZoomBar = AValue then
  begin
    Exit;
  end;

  FShowZoomBar := AValue;
  Invalidate;
end;

procedure TImageBox.DrawZoomBar;
begin
  var LBar := ZoomBarRect;
  if LBar.IsEmpty then
  begin
    Exit;
  end;

  { 줌 슬라이더 어휘 — SCQueryBuilder/SCErdViewer 의 줌 슬라이더와 동일 개념 재사용:
    필 배경/테두리=::box, 버튼(+/-/1:1)=::button, 트랙=::separator, 썸=::scrollbar. }
  var LBoxStyle := ResolvedPartStyle('box', ssNormal);
  var LButtonStyle := ResolvedPartStyle('button', ssNormal);
  var LSepStyle := ResolvedPartStyle('separator', ssNormal);
  var LScrollStyle := ResolvedPartStyle('scrollbar', ssNormal);

  var LR := LBar.Height div 2;
  var LFg: TColor;
  SCResolveColor(LButtonStyle.Fg, Theme('text'), LFg);

  { 이미지 위에 얹히므로 불투명 알약으로 깐다 — 반투명이면 밝은 사진 위에서 안 보인다. }
  var LBoxBg: TColor;
  SCResolveColor(LBoxStyle.Bg, Theme('surface'), LBoxBg);
  D2D.FillRoundRect(LBar, LR, LBoxBg, 0.94);

  var LBoxBorder: TColor;
  SCResolveColor(LBoxStyle.BorderColor, Theme('border'), LBoxBorder);
  D2D.DrawRoundRectOutline(LBar, LR, LBoxBorder, 1.0, 1.0);

  var LCY := LBar.Top + LBar.Height div 2;
  var LSign := MulDiv(5, CurrentPPI, 96);

  { [-] 축소 }
  var LOutCX := ZoomBarButtonRect(izpZoomOut).CenterPoint.X;
  D2D.DrawLine(LOutCX - LSign, LCY, LOutCX + LSign, LCY, LFg, 1.0, SC_STROKE_THIN);

  { [+] 확대 }
  var LInCX := ZoomBarButtonRect(izpZoomIn).CenterPoint.X;
  D2D.DrawPlus(LInCX, LCY, LSign * 2, LFg, 1.0, SC_STROKE_THIN);

  { [1:1] 원본 크기 }
  D2D.SetFont(Font.Name, Font.Size);
  D2D.DrawTextRect(ZoomBarButtonRect(izpActualSize), '1:1', taCenter, LFg, 0.9, 0, False);

  { [맞춤] 네 귀퉁이 }
  var LFitCX := ZoomBarButtonRect(izpFit).CenterPoint.X;
  var LArm := MulDiv(3, CurrentPPI, 96);
  for var LSideX in [-1, 1] do
  begin
    for var LSideY in [-1, 1] do
    begin
      var LCornerX := LFitCX + LSideX * LSign;
      var LCornerY := LCY + LSideY * LSign;
      D2D.DrawLine(LCornerX, LCornerY, LCornerX - LSideX * LArm, LCornerY, LFg, 1.0, SC_STROKE_THIN);
      D2D.DrawLine(LCornerX, LCornerY, LCornerX, LCornerY - LSideY * LArm, LFg, 1.0, SC_STROKE_THIN);
    end;
  end;

  { [새 창] 열린 네모에서 오른쪽 위로 나가는 화살표 }
  if FOpensWindow then
  begin
    var LCX := ZoomBarButtonRect(izpWindow).CenterPoint.X;
    D2D.DrawLine(LCX - 1, LCY - LSign + 1, LCX - LSign, LCY - LSign + 1, LFg, 1.0, SC_STROKE_THIN);
    D2D.DrawLine(LCX - LSign, LCY - LSign + 1, LCX - LSign, LCY + LSign, LFg, 1.0, SC_STROKE_THIN);
    D2D.DrawLine(LCX - LSign, LCY + LSign, LCX + LSign - 1, LCY + LSign, LFg, 1.0, SC_STROKE_THIN);
    D2D.DrawLine(LCX + LSign - 1, LCY + LSign, LCX + LSign - 1, LCY + 1, LFg, 1.0, SC_STROKE_THIN);
    D2D.DrawLine(LCX, LCY, LCX + LSign, LCY - LSign, LFg, 1.0, SC_STROKE_THIN);
    D2D.DrawLine(LCX + LSign, LCY - LSign, LCX + LSign - LArm, LCY - LSign, LFg, 1.0, SC_STROKE_THIN);
    D2D.DrawLine(LCX + LSign, LCY - LSign, LCX + LSign, LCY - LSign + LArm, LFg, 1.0, SC_STROKE_THIN);
  end;

  { 트랙 + 썸 }
  var LTrack := ZoomTrackRect;
  if LTrack.IsEmpty then
  begin
    Exit;
  end;

  var LMidY := LTrack.Top + LTrack.Height div 2;
  var LLineH := Max(2, MulDiv(2, CurrentPPI, 96));

  var LTrackColor: TColor;
  SCResolveColor(LSepStyle.BorderColor, Theme('border'), LTrackColor);
  D2D.FillRoundRect(Rect(LTrack.Left, LMidY - LLineH div 2, LTrack.Right, LMidY + LLineH div 2),
    LLineH div 2, LTrackColor);

  { 배율 → 트랙 위치. ZoomFromTrackX 의 역함수다 — 한쪽만 고치면 썸이 실제 배율과 어긋난다. }
  var LT := Ln(Max(ShownZoom, SC_IMAGE_ZOOM_MIN) / SC_IMAGE_ZOOM_MIN) / Ln(SC_IMAGE_ZOOM_MAX / SC_IMAGE_ZOOM_MIN);
  LT := EnsureRange(LT, 0.0, 1.0);

  var LThumbR := MulDiv(ZOOMBAR_THUMB, CurrentPPI, 96) div 2;
  var LThumbX := LTrack.Left + Round(LT * LTrack.Width);

  var LThumbRect := Rect(LThumbX - LThumbR, LMidY - LThumbR, LThumbX + LThumbR, LMidY + LThumbR);
  var LThumbFill: TColor;
  SCResolveColor(LScrollStyle.Fg, Theme('accent'), LThumbFill);
  D2D.FillCircle(LThumbX, LMidY, LThumbR, LThumbFill);
  D2D.DrawEllipse(LThumbRect, LTrackColor, 1.0, 1.0);
end;

procedure TImageBox.PaintOverlay(AD2D: TD2DCanvas);
begin
  { 기본은 덧그릴 것이 없다 — 파생이 재정의한다. }
end;

procedure TImageBox.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LStyle := ResolvedStyle(ssNormal);
  var LBg: TColor;
  SCResolveColor(LStyle.Bg, Theme('bg'), LBg);
  D2D.FillRect(ClientRect, LBg);

  EnsureBitmap;
  if FBitmap <> nil then
  begin
    D2D.DrawBitmap(FBitmap, ImageRect, 1.0, FQuality);
  end;

  if FShowInfo then
  begin
    { 하단 정보 스트립 — ContentPanel/MonthCalendar 의 ::footer 와 같은 개념 재사용 }
    var LFooterStyle := ResolvedPartStyle('footer', ssNormal);
    var LInfoRect := Rect(0, ClientHeight - InfoBarHeight, ClientWidth, ClientHeight);
    var LFooterBg: TColor;
    SCResolveColor(LFooterStyle.Bg, Theme('surface'), LFooterBg);
    D2D.FillRect(LInfoRect, LFooterBg);
    if FInfoText <> '' then
    begin
      D2D.SetFont(Font.Name, Font.Size);
      var LFooterFg: TColor;
      SCResolveColor(LFooterStyle.Fg, Theme('text.secondary'), LFooterFg);
      D2D.DrawTextRect(LInfoRect, FInfoText, taCenter, LFooterFg, 0.8, 0, False);
    end;
  end;
  if ZoomBarVisible then
  begin
    DrawZoomBar;
  end;

  PaintOverlay(D2D);

  DrawBorder;
  DrawBorderEdges;

  { 포커스 링 — 탭으로 닿게 해 놓고 표시가 없으면 어디에 있는지 알 수 없어
    탭을 켠 뜻이 없다. }
  if FShowFocusRing and Focused and Enabled then
  begin
    D2D.DrawRect(ClientRect, Theme('border.focus'), 1.0, Sc(1.5));
  end;
end;

procedure TImageBox.ReadImageData(AStream: TStream);
begin
  var LBytes: TBytes;
  SetLength(LBytes, AStream.Size - AStream.Position);
  if Length(LBytes) > 0 then
  begin
    AStream.ReadBuffer(LBytes[0], Length(LBytes));
  end;

  SetData(LBytes);
end;

procedure TImageBox.WriteImageData(AStream: TStream);
begin
  if Length(FData) > 0 then
  begin
    AStream.WriteBuffer(FData[0], Length(FData));
  end;
end;

procedure TImageBox.DefineProperties(AFiler: TFiler);
begin
  inherited;

  // 값이 있을 때만 쓴다 — 빈 이미지에 비어 있는 Data 블록을 남기지 않는다.
  // 주의: 주석 안에 중괄호를 넣지 말 것 — { } 주석이 거기서 닫혀 버린다.
  AFiler.DefineBinaryProperty('Data', ReadImageData, WriteImageData,
    Length(FData) > 0);
end;

procedure TImageBox.SetData(const AValue: TBytes);
begin
  FData := AValue;
  DecodeData;
  ResetView;
  Invalidate;
end;

procedure TImageBox.SetImageData(const ABytes: TBytes);
begin
  SetData(ABytes);
end;

procedure TImageBox.SetDisplayMode(AValue: TImageDisplayMode);
begin
  if FDisplayMode <> AValue then
  begin
    FDisplayMode := AValue;
    FZoomStarted := False;
    ResetView;
    Invalidate;
  end;
end;

procedure TImageBox.SetQuality(AValue: TBitmapQuality);
begin
  if FQuality <> AValue then
  begin
    FQuality := AValue;
    Invalidate;
  end;
end;

procedure TImageBox.SetShowInfo(AValue: Boolean);
begin
  if FShowInfo <> AValue then
  begin
    FShowInfo := AValue;
    Invalidate;
  end;
end;

procedure TImageBox.SetShowFocusRing(AValue: Boolean);
begin
  if FShowFocusRing <> AValue then
  begin
    FShowFocusRing := AValue;
    Invalidate;
  end;
end;

procedure TImageBox.SetZoom(AValue: Double);
begin
  AValue := EnsureRange(AValue, SC_IMAGE_ZOOM_MIN, SC_IMAGE_ZOOM_MAX);
  if not SameValue(FZoom, AValue) then
  begin
    FZoom := AValue;
    if FDisplayMode = idmZoom then
    begin
      Invalidate;
    end;
  end;
end;

{$POINTERMATH ON}   // 주의: 아래 편집 루틴은 PCardinal 을 인덱스로 다룬다(기본은 꺼져 있다)

{ 편집 결과를 반영하는 공통 경로.

  주의: <b>FData 도 함께 다시 인코딩</b>한다. FBgra 만 바꾸면 화면과 ExportToFile 은 편집본을,
    SaveToFile/SaveToStream 은 <b>편집 전 원본</b>을 쓰게 되어 "저장했더니 회전이 사라졌다"가
    된다(SaveToStream 은 FData 를 그대로 흘려보낸다). }
procedure TImageBox.ApplyEditedPixels(const APixels: TBytes; AWidth, AHeight: Integer);
begin
  if (AWidth <= 0) or (AHeight <= 0) or (Length(APixels) < AWidth * AHeight * 4) then
  begin
    Exit;
  end;

  FBgra := APixels;
  FImgW := AWidth;
  FImgH := AHeight;
  FBitmap := nil;   // 크기가 바뀌었으므로 다음 EnsureBitmap 에서 재생성

  { 편집본을 PNG 로 다시 인코딩해 원본 바이트를 교체한다. 실패하면 최소한 옛 바이트가
    남지 않도록 비운다 — 낡은 바이트를 저장하는 것보다 저장이 안 되는 편이 낫다. }
  var LStream := TMemoryStream.Create;
  try
    try
      var LImg := Vcl.Image.TImageData.FromPixels(@FBgra[0], FImgW, FImgH, FImgW * 4, pfBGRA8);
      LImg.SaveToStream(LStream, ifPNG);

      LStream.Position := 0;
      SetLength(FData, LStream.Size);
      if LStream.Size > 0 then
      begin
        LStream.ReadBuffer(FData[0], LStream.Size);
      end;
    except
      on E: Exception do
      begin
        TLog.Instance.Warn(
          SRes(@SImageBoxReencodeFailedFormat, [E.ClassName, E.Message]), 'ImageBox');
        FData := nil;
      end;
    end;
  finally
    LStream.Free;
  end;

  FInfoText := Format('%d x %d', [FImgW, FImgH]);
  ResetView;
  Invalidate;
end;

procedure TImageBox.RotateRight;
begin
  if not HasImage then
  begin
    Exit;
  end;

  var LW := FImgW;
  var LH := FImgH;
  var LDst: TBytes;
  SetLength(LDst, LW * LH * 4);

  var LSrc := PCardinal(FBgra);
  var LOut := PCardinal(LDst);

  { 시계 방향 90도 — 원본 (x, y) → 결과 (LH-1-y, x). 결과 폭은 LH 다. }
  for var Y := 0 to LH - 1 do
  begin
    for var X := 0 to LW - 1 do
    begin
      var LDstX := LH - 1 - Y;
      var LDstY := X;
      LOut[LDstY * LH + LDstX] := LSrc[Y * LW + X];
    end;
  end;

  ApplyEditedPixels(LDst, LH, LW);
end;

procedure TImageBox.RotateLeft;
begin
  if not HasImage then
  begin
    Exit;
  end;

  var LW := FImgW;
  var LH := FImgH;
  var LDst: TBytes;
  SetLength(LDst, LW * LH * 4);

  var LSrc := PCardinal(FBgra);
  var LOut := PCardinal(LDst);

  { 반시계 90도 — 원본 (x, y) → 결과 (y, LW-1-x). }
  for var Y := 0 to LH - 1 do
  begin
    for var X := 0 to LW - 1 do
    begin
      var LDstX := Y;
      var LDstY := LW - 1 - X;
      LOut[LDstY * LH + LDstX] := LSrc[Y * LW + X];
    end;
  end;

  ApplyEditedPixels(LDst, LH, LW);
end;

procedure TImageBox.FlipHorizontal;
begin
  if not HasImage then
  begin
    Exit;
  end;

  var LDst: TBytes;
  SetLength(LDst, FImgW * FImgH * 4);

  var LSrc := PCardinal(FBgra);
  var LOut := PCardinal(LDst);

  for var Y := 0 to FImgH - 1 do
  begin
    for var X := 0 to FImgW - 1 do
    begin
      LOut[Y * FImgW + (FImgW - 1 - X)] := LSrc[Y * FImgW + X];
    end;
  end;

  ApplyEditedPixels(LDst, FImgW, FImgH);
end;

procedure TImageBox.FlipVertical;
begin
  if not HasImage then
  begin
    Exit;
  end;

  var LDst: TBytes;
  SetLength(LDst, FImgW * FImgH * 4);

  var LSrc := PCardinal(FBgra);
  var LOut := PCardinal(LDst);

  { 행 단위로 통째로 옮긴다 — 픽셀 루프보다 빠르고 의도도 분명하다. }
  for var Y := 0 to FImgH - 1 do
  begin
    Move(LSrc[Y * FImgW], LOut[(FImgH - 1 - Y) * FImgW], FImgW * 4);
  end;

  ApplyEditedPixels(LDst, FImgW, FImgH);
end;

procedure TImageBox.Crop(const ARect: TRect);
begin
  if not HasImage then
  begin
    Exit;
  end;

  { 범위를 벗어난 영역은 잘라 들어간다 — 밖을 읽으면 접근 위반이다. }
  var LLeft := EnsureRange(ARect.Left, 0, FImgW);
  var LTop := EnsureRange(ARect.Top, 0, FImgH);
  var LRight := EnsureRange(ARect.Right, 0, FImgW);
  var LBottom := EnsureRange(ARect.Bottom, 0, FImgH);

  var LW := LRight - LLeft;
  var LH := LBottom - LTop;

  if (LW <= 0) or (LH <= 0) then
  begin
    Exit;
  end;

  var LDst: TBytes;
  SetLength(LDst, LW * LH * 4);

  var LSrc := PCardinal(FBgra);
  var LOut := PCardinal(LDst);

  for var Y := 0 to LH - 1 do
  begin
    Move(LSrc[(LTop + Y) * FImgW + LLeft], LOut[Y * LW], LW * 4);
  end;

  ApplyEditedPixels(LDst, LW, LH);
end;

{$POINTERMATH OFF}

procedure TImageBox.ResetView;
begin
  if FZoomStarted then
  begin
    FZoomStarted := False;
    FDisplayMode := FStartMode;
  end;

  Invalidate;
  FZoom := 1.0;
  { Zoom 모드 초기 오프셋 = 중앙 }
  if (FImgW > 0) and (FImgH > 0) then
  begin
    var LViewH := ClientHeight - InfoBarHeight;
    FOffset := Point((ClientWidth - FImgW) div 2, (LViewH - FImgH) div 2);
  end
  else
  begin
    FOffset := Point(0, 0);
  end;
end;

function TImageBox.HasImage: Boolean;
begin
  Result := (FImgW > 0) and (FImgH > 0);
end;

procedure TImageBox.Clear;
begin
  SetImageData(nil);
end;

procedure TImageBox.DblClick;
begin
  inherited;
  { 줌바 단추를 빨리 누른 것이다 — 불러오기 창을 띄우지 않는다. }
  if FPressedBar then
  begin
    Exit;
  end;

  if not FReadOnly then
  begin
    Execute;
  end
  else
  if FOpensWindow then
  begin
    OpenInWindow;
  end;
end;

function TImageBox.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  if HasImage then
  begin
    { 휠 확대/축소 — 커서 아래 지점을 고정 유지 }
    ZoomBy(if AWheelDelta > 0 then ZOOM_WHEEL_STEP else 1 / ZOOM_WHEEL_STEP, ScreenToClient(AMousePos));
    Result := True;
  end
  else
  begin
    Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);
  end;
end;

procedure TImageBox.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if AButton <> mbLeft then
  begin
    Exit;
  end;

  { 주의: 줌바 판정이 먼저다. 팬이 먼저 걸리면 바를 누른 순간 이미지가 끌려간다. }
  var LPart := ZoomBarPartAt(AX, AY);
  FPressedBar := LPart <> izpNone;
  if LPart <> izpNone then
  begin
    case LPart of
      izpZoomOut:
        begin
          ZoomOut;
        end;

      izpZoomIn:
        begin
          ZoomIn;
        end;

      izpFit:
        begin
          Fit;
        end;

      izpActualSize:
        begin
          ActualSize;
        end;

      izpWindow:
        begin
          OpenInWindow;
        end;

      izpTrack:
        begin
          FZoomDragging := True;
          SetZoomCentered(ZoomFromTrackX(AX));
        end;
    end;

    Exit;
  end;

  if (FDisplayMode = idmZoom) and HasImage then
  begin
    FPanning := True;
    FPanStart := Point(AX, AY);
    FPanOrigin := FOffset;
  end;
end;

procedure TImageBox.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FZoomDragging then
  begin
    SetZoomCentered(ZoomFromTrackX(AX));
    Exit;
  end;

  if FPanning then
  begin
    FOffset := Point(FPanOrigin.X + (AX - FPanStart.X), FPanOrigin.Y + (AY - FPanStart.Y));
    Invalidate;
    Exit;
  end;

  var LHot := ZoomBarPartAt(AX, AY);
  if LHot <> FZoomBarHot then
  begin
    FZoomBarHot := LHot;
    Invalidate;
  end;
end;

procedure TImageBox.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  FPanning := False;
  FZoomDragging := False;
end;

function TImageBox.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode;

  { 팬을 쓰지 않는 표시 모드에서는 화살표를 가져가지 않는다 — 가져가 놓고 아무 일도
    하지 않으면 그 컨트롤에서 탭 이동이 막힌 것처럼 느껴진다. }
  if FDisplayMode = idmZoom then
  begin
    Result := Result or DLGC_WANTARROWS;
  end;
end;

procedure TImageBox.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if not Enabled or (FImgW = 0) then
  begin
    Exit;
  end;

  { 줌 — 마우스 ± 버튼과 <b>같은 배율(1.25)·같은 경로</b>를 탄다. }
  case AKey of
    VK_ADD, VK_OEM_PLUS:
      begin
        ZoomIn;
        AKey := 0;

        Exit;
      end;
    VK_SUBTRACT, VK_OEM_MINUS:
      begin
        ZoomOut;
        AKey := 0;

        Exit;
      end;
    Ord('0'), VK_NUMPAD0:
      begin
        if ssCtrl in AShift then
        begin
          ActualSize;
          AKey := 0;
        end;

        Exit;
      end;
  end;

  if FDisplayMode <> idmZoom then
  begin
    Exit;
  end;

  { 팬 — 한 번에 컨트롤의 1/10 씩. Ctrl 을 잡으면 1px 씩 미세 조정. }
  var LStep := System.Math.Max(1, Width div 10);
  if ssCtrl in AShift then
  begin
    LStep := 1;
  end;

  var LDX := 0;
  var LDY := 0;
  case AKey of
    VK_LEFT:
      begin
        LDX := LStep;
      end;
    VK_RIGHT:
      begin
        LDX := -LStep;
      end;
    VK_UP:
      begin
        LDY := LStep;
      end;
    VK_DOWN:
      begin
        LDY := -LStep;
      end;
  else
    Exit;
  end;

  FOffset := Point(FOffset.X + LDX, FOffset.Y + LDY);
  Invalidate;
  AKey := 0;
end;

function TImageBox.Execute: Boolean;
begin
  Result := False;
  var LDialog := TOpenDialog.Create(nil);
  try
    LDialog.Filter := SRes(@SImageBoxFilter);
    LDialog.Options := LDialog.Options + [ofFileMustExist];
    if LDialog.Execute then
    begin
      LoadFromFile(LDialog.FileName);
      Result := True;
    end;
  finally
    LDialog.Free;
  end;
end;

procedure TImageBox.LoadFromFile(const AFileName: string);
begin
  var LStream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    LoadFromStream(LStream);
  finally
    LStream.Free;
  end;
end;

procedure TImageBox.LoadFromStream(const AStream: TStream);
begin
  var LBytes: TBytes;
  SetLength(LBytes, AStream.Size - AStream.Position);
  if Length(LBytes) > 0 then
  begin
    AStream.ReadBuffer(LBytes[0], Length(LBytes));
  end;

  SetImageData(LBytes);
end;

function TImageBox.LoadFromURL(const AUrl: string; ATimeoutMs: Integer): Boolean;
begin
  Result := False;
  try
    { 네트워크 층을 모른다: 등록된 받기 함수(Net.UrlFetch)가 받는다. 비2xx 는 그 함수가 예외로 알린다. }
    var LBytes := TUrlFetch.Get(AUrl, ATimeoutMs);
    if Length(LBytes) = 0 then
    begin
      TLog.Instance.Warn(SRes(@SImageBoxUrlLoadEmptyBodyFormat, [AUrl]), 'ImageBox');
      Exit;
    end;

    SetImageData(LBytes);
    Result := True;
  except
    on E: Exception do
    begin
      // 실패를 반환값으로 통보하므로 예외는 로깅 후 흡수(호출자는 False 로 판별)
      TLog.Instance.Warn(SRes(@SImageBoxUrlLoadFailedFormat, [AUrl, E.ClassName, E.Message]), 'ImageBox');
    end;
  end;
end;

procedure TImageBox.SaveToFile(const AFileName: string);
begin
  if Length(FData) = 0 then
  begin
    Exit;
  end;

  var LStream := TFileStream.Create(AFileName, fmCreate);
  try
    SaveToStream(LStream);
  finally
    LStream.Free;
  end;
end;

procedure TImageBox.SaveToStream(const AStream: TStream);
begin
  if Length(FData) > 0 then
  begin
    AStream.WriteBuffer(FData[0], Length(FData));
  end;
end;

function TImageBox.ExportToFile(const AFileName: string; AQuality: Integer): Boolean;
begin
  Result := False;
  if not HasImage then
  begin
    Exit;
  end;

  { FBGraphics 코어: BGRA 버퍼 → IImage → 확장자 형식(ifAuto)으로 인코딩 }
  try
    var LImg := Vcl.Image.TImageData.FromPixels(@FBgra[0], FImgW, FImgH, FImgW * 4, pfBGRA8);
    LImg.SaveToFile(AFileName, ifAuto, AQuality);
    Result := True;
  except
    on E: Exception do
    begin
      Result := False;
    end;
  end;
end;

procedure TImageBox.CopyToClipboard;
begin
  if not HasImage then
  begin
    Exit;
  end;

  var LBmp := TBitmap.Create;
  try
    LBmp.PixelFormat := pf32bit;
    LBmp.SetSize(FImgW, FImgH);
    LBmp.AlphaFormat := afIgnored;
    for var Y := 0 to FImgH - 1 do
    begin
      Move(FBgra[Y * FImgW * 4], PCardinal(LBmp.ScanLine[Y])^, FImgW * 4);
    end;

    try
      Clipboard.Assign(LBmp);
    except
      on E: Exception do
      begin
        // 클립보드는 타 프로세스가 점유 중일 수 있음 — 실패는 로깅 후 조용히 리턴
        TLog.Instance.Warn(SRes(@SImageBoxClipboardCopyFailedFormat, [E.ClassName, E.Message]), 'ImageBox');
      end;
    end;
  finally
    LBmp.Free;
  end;
end;

function TImageBox.CanPaste: Boolean;
begin
  Result := Clipboard.HasFormat(CF_BITMAP) or Clipboard.HasFormat(CF_DIB);
end;

procedure TImageBox.PasteFromClipboard;
begin
  if FReadOnly or not CanPaste then
  begin
    Exit;
  end;

  var LBmp := TBitmap.Create;
  var LStream := TMemoryStream.Create;
  try
    try
      LBmp.Assign(Clipboard);
    except
      on E: Exception do
      begin
        // 클립보드 형식 변환 실패/타 프로세스 점유 — 로깅 후 조용히 리턴
        TLog.Instance.Warn(SRes(@SImageBoxClipboardPasteFailedFormat, [E.ClassName, E.Message]), 'ImageBox');
        Exit;
      end;
    end;
    { PNG 로 인코딩해 원본 바이트(FData)로 보관 → DB·저장 일관성 }
    LBmp.SaveToStream(LStream);   // BMP; 원본형식이 없으므로 BMP 바이트로 보관
    LStream.Position := 0;
    var LBytes: TBytes;
    SetLength(LBytes, LStream.Size);
    if LStream.Size > 0 then
    begin
      LStream.ReadBuffer(LBytes[0], LStream.Size);
    end;

    SetImageData(LBytes);
  finally
    LStream.Free;
    LBmp.Free;
  end;
end;

procedure TImageBox.ThemeChanged;
begin
  inherited;
  Invalidate;
end;

function TImageBox.UIARole: TUIARole;
begin
  Result := urImage;
end;

function TImageBox.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TImageBox.UIAValue: string;
begin
  Result := '';
end;

function TImageBox.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TImageBox.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TImageBox.UIAInvoke;
begin
  // Invoke 패턴 미지원(no-op).
end;

function TImageBox.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TImageBox.UIAToggle;
begin
  // Toggle 패턴 미지원(no-op).
end;

function TImageBox.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TImageBox.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원(no-op).
end;

function TImageBox.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TImageBox.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TImageBox.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TImageBox.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TImageBox.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TImageBox.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TImageBox.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TImageBox.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TImageBox.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TImageBox.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TImageBox.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}


{$REGION 'TImageOverlay'}

// 이미지를 박스에 aspect-fit 크기로 맞춘다. 업스케일 금지(원본보다 크게 안 함).
procedure ComputeOverlayFit(ASrcW, ASrcH, ABoxW, ABoxH: Integer; out AW, AH: Integer);
begin
  if (ASrcW <= 0) or (ASrcH <= 0) then
  begin
    AW := ABoxW;
    AH := ABoxH;
    Exit;
  end;

  var LScale := Min(ABoxW / ASrcW, ABoxH / ASrcH);
  if LScale > 1.0 then
  begin
    LScale := 1.0;  // 업스케일 금지
  end;

  AW := Max(1, Round(ASrcW * LScale));
  AH := Max(1, Round(ASrcH * LScale));
end;

constructor TImageOverlay.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FHoverBtn := -1;
  FIndex := 0;
  FNeedDecode := True;
  FDisplayRect := Default(TRect);
  FZoom := 1.0;
  TabStop := True;
end;

destructor TImageOverlay.Destroy;
begin
  if Assigned(FFetchOwner) then
  begin
    FFetchOwner.RemoveFreeNotification(Self);
    FFetchOwner := nil;
  end;

  ClearBitmap;
  inherited Destroy;
end;

procedure TImageOverlay.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  // FOnFetch 핸들러를 소유한 컴포넌트가 먼저 해제되는 경우 — 댕글링 메서드
  // 포인터 호출(UAF)을 막기 위해 콜백을 끊고 오버레이도 닫는다.
  if (AOperation = opRemove) and (AComponent = FFetchOwner) then
  begin
    FFetchOwner := nil;
    FOnFetch := nil;
    CloseOverlay;
  end;
end;

function TImageOverlay.BtnMargin: Integer;
begin
  Result := MulDiv(16, CurrentPPI, 96);
end;

function TImageOverlay.BtnRadius: Integer;
begin
  Result := MulDiv(20, CurrentPPI, 96);
end;

function TImageOverlay.CloseCenter: TPoint;
begin
  var LR := BtnRadius;
  var LM := BtnMargin;
  Result := Point(ClientWidth - LM - LR, LM + LR);
end;

function TImageOverlay.PrevCenter: TPoint;
begin
  var LR := BtnRadius;
  var LM := BtnMargin;
  Result := Point(LM + LR, ClientHeight div 2);
end;

function TImageOverlay.NextCenter: TPoint;
begin
  var LR := BtnRadius;
  var LM := BtnMargin;
  Result := Point(ClientWidth - LM - LR, ClientHeight div 2);
end;

procedure TImageOverlay.ClearBitmap;
begin
  FBitmap := nil;
  FBgraBuf := nil;
  FBitmapW := 0;
  FBitmapH := 0;
end;

// 현재 줌/오프셋을 반영한 이미지 표시 사각형(클라이언트 좌표).
function TImageOverlay.ImageDisplayRect: TRect;
begin
  if (FBitmapW <= 0) or (FBitmapH <= 0) then
  begin
    Result := Default(TRect);
    Exit;
  end;

  var LW := Max(1, Round(FBitmapW * FZoom));
  var LH := Max(1, Round(FBitmapH * FZoom));
  Result := Rect(FOffset.X, FOffset.Y, FOffset.X + LW, FOffset.Y + LH);
end;

// 현재 줌 기준으로 이미지를 클라이언트 중앙에 배치한다.
procedure TImageOverlay.RecenterImage;
begin
  var LW := Max(1, Round(FBitmapW * FZoom));
  var LH := Max(1, Round(FBitmapH * FZoom));
  FOffset := Point((ClientWidth - LW) div 2, (ClientHeight - LH) div 2);
end;

function TImageOverlay.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);
  if Result then
  begin
    Exit;
  end;

  if (not FZoomEnabled) or (FBitmap = nil) then
  begin
    Exit;
  end;

  var LPt := ScreenToClient(AMousePos);
  var LOld := FZoom;
  var LFactor := 1.2;
  if AWheelDelta < 0 then
  begin
    LFactor := 1.0 / 1.2;
  end;

  var LNew := EnsureRange(LOld * LFactor, 1.0, 8.0);
  if SameValue(LNew, LOld) then
  begin
    Exit;
  end;

  { 커서 아래 지점을 고정한 채 확대/축소(uniform scale about cursor) }
  FOffset.X := Round(LPt.X - (LPt.X - FOffset.X) * (LNew / LOld));
  FOffset.Y := Round(LPt.Y - (LPt.Y - FOffset.Y) * (LNew / LOld));
  FZoom := LNew;

  if FZoom <= 1.0 then
  begin
    RecenterImage;
  end;

  Invalidate;
  Result := True;
end;

procedure TImageOverlay.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FPanning then
  begin
    FPanning := False;
  end;
end;

procedure TImageOverlay.CloseOverlay;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  // 자기 자신 비동기 해제 — CM_RELEASE 를 직접 핸들(CMRelease)해 Free.
  // (CM_RELEASE 는 TWinForm 만 기본 처리하므로 컨트롤은 자체 핸들러가 필요하다.)
  if HandleAllocated then
  begin
    PostMessage(Handle, CM_RELEASE, 0, 0);
  end
  else
  begin
    Free;
  end;
end;

procedure TImageOverlay.CMRelease(var AMsg: TMessage);
begin
  Free;
end;

procedure TImageOverlay.DecodeCurrent;
begin
  FBgraBuf := nil;
  FBitmapW := 0;
  FBitmapH := 0;

  if Length(FSources) = 0 then
  begin
    Exit;
  end;

  var LSource := FSources[FIndex];
  var LImg: IImage := nil;
  try
    if LSource.Kind = okFile then
    begin
      LImg := Vcl.Image.TImageData.FromFile(LSource.Path);
    end
    else
    begin
      var LFetchData: TBytes := nil;
      if Assigned(FOnFetch) then
      begin
        FOnFetch(Self, LSource.Key, LFetchData);
      end;

      if Length(LFetchData) = 0 then
      begin
        Exit;
      end;

      LImg := Vcl.Image.TImageData.FromBytes(LFetchData);
    end;

    if (LImg = nil) or LImg.IsEmpty then
    begin
      Exit;
    end;

    var LFitW: Integer;
    var LFitH: Integer;
    ComputeOverlayFit(LImg.Width, LImg.Height, ClientWidth, ClientHeight, LFitW, LFitH);
    ExtractBgra(LImg, LFitW, LFitH, FBgraBuf, FBitmapW, FBitmapH);   // premultiply 포함
  except
    on E: Exception do
    begin
      FBgraBuf := nil;
      FBitmapW := 0;
      FBitmapH := 0;
    end;
  end;
end;

function TImageOverlay.HitButton(AX, AY: Integer): Integer;
var
  LR: Integer;
  LC: TPoint;
  LDX: Integer;
  LDY: Integer;
begin
  Result := -1;
  LR := BtnRadius;

  // 닫기(0) — 우상단
  LC := CloseCenter;
  LDX := AX - LC.X;
  LDY := AY - LC.Y;
  if LDX * LDX + LDY * LDY <= LR * LR then
  begin
    Result := 0;
    Exit;
  end;

  // 이전/다음: 항목 2개 이상일 때만 히트 검사
  if Length(FSources) <= 1 then
  begin
    Exit;
  end;

  // 이전(1) — 좌중앙
  LC := PrevCenter;
  LDX := AX - LC.X;
  LDY := AY - LC.Y;
  if LDX * LDX + LDY * LDY <= LR * LR then
  begin
    Result := 1;
    Exit;
  end;

  // 다음(2) — 우중앙
  LC := NextCenter;
  LDX := AX - LC.X;
  LDY := AY - LC.Y;
  if LDX * LDX + LDY * LDY <= LR * LR then
  begin
    Result := 2;
    Exit;
  end;
end;

procedure TImageOverlay.PaintButton(ACX, ACY, ARadius, ABtnIndex: Integer);
begin
  var LHover := (ABtnIndex = FHoverBtn);
  var LBgAlpha: Single;
  if LHover then
  begin
    LBgAlpha := 0.45;
  end
  else
  begin
    LBgAlpha := 0.28;
  end;

  // 원형 반투명 배경 — 이미지가 비치도록 옅게
  D2D.FillCircle(ACX, ACY, ARadius, $000000, LBgAlpha);

  // 호버 시 accent 테두리 — ::button 파트 재사용(미지정 시 기존 리터럴 = 회귀 0)
  if LHover then
  begin
    var LHoverBorder: TColor;
    SCResolveColor(ResolvedPartStyle('button', ssHover).BorderColor, Theme('accent'), LHoverBorder);
    D2D.DrawEllipse(
      Rect(ACX - ARadius, ACY - ARadius, ACX + ARadius, ACY + ARadius),
      LHoverBorder, 0.9, Single(Max(1, MulDiv(1, CurrentPPI, 96))));
  end;

  var LGS := MulDiv(8, CurrentPPI, 96);
  var LLW := Single(Max(1, MulDiv(2, CurrentPPI, 96)));

  // 글리프
  if ABtnIndex = 0 then
  begin
    // 닫기: X 두 대각선
    D2D.DrawLine(ACX - LGS, ACY - LGS, ACX + LGS, ACY + LGS, $FFFFFF, 0.95, LLW);
    D2D.DrawLine(ACX + LGS, ACY - LGS, ACX - LGS, ACY + LGS, $FFFFFF, 0.95, LLW);
  end
  else
  if ABtnIndex = 1 then
  begin
    // 이전: ◀ 왼쪽 삼각형
    D2D.DrawArrow(ACX, ACY, adLeft, $FFFFFF, LGS);
  end
  else
  begin
    // 다음: ▶ 오른쪽 삼각형
    D2D.DrawArrow(ACX, ACY, adRight, $FFFFFF, LGS);
  end;
end;

procedure TImageOverlay.Paint;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  // 인덱스 변경 또는 크기 변경 시 재디코드 — 반드시 BeginDraw 이전에 수행.
  // 디코드는 파일 IO·사용자 콜백(FOnFetch)을 실행하므로 BeginDraw~EndDraw 사이에서
  // 호출하면 재진입(중첩 paint·메시지 처리)으로 D2D 프레임이 오염될 수 있다.
  if FNeedDecode then
  begin
    // 플래그를 먼저 내려 콜백에서 발생하는 중첩 Paint 의 재귀 디코드를 차단
    FNeedDecode := False;
    ClearBitmap;
    FDisplayRect := Default(TRect);
    DecodeCurrent;
  end;

  if not BeginD2DPaint then
  begin
    Exit;
  end;

  try
    // 디바이스 로스(렌더타깃 재생성) 감지 → 비트맵 무효화.
    // RenderTarget in-place 재생성으로 D2D 포인터는 불변 → DeviceGeneration 으로 감지.
    if D2D.DeviceGeneration <> FLastDeviceGen then
    begin
      FBitmap := nil;
      FLastDeviceGen := D2D.DeviceGeneration;
    end;

    // D2D 비트맵 생성 — BGRA 있고 비트맵 없을 때(디바이스 로스 복구 포함)
    if (FBitmap = nil) and (Length(FBgraBuf) > 0) then
    begin
      FBitmap := D2D.CreateBitmapFromBuffer(PCardinal(@FBgraBuf[0]), FBitmapW, FBitmapH);
    end;

    // 어두운 배경
    D2D.FillRect(ClientRect, $000000, 1.0);

    // 이미지 배치 — 줌≤1(또는 줌 비활성)은 중앙, 줌인 상태는 FOffset/FZoom 반영
    if FBitmap <> nil then
    begin
      if FZoom <= 1.0 then
      begin
        RecenterImage;
      end;

      FDisplayRect := ImageDisplayRect;
      D2D.DrawBitmap(FBitmap, FDisplayRect);
    end;

    // 하단 캡션 바 — 파일명 + 인덱스
    if Length(FSources) > 0 then
    begin
      var LCapH := MulDiv(28, CurrentPPI, 96);
      var LCapRect := Rect(0, ClientHeight - LCapH, ClientWidth, ClientHeight);
      var LSource := FSources[FIndex];
      var LCapText: string;
      if LSource.Kind = okFile then
      begin
        LCapText := System.SysUtils.ExtractFileName(LSource.Path);
      end
      else
      begin
        LCapText := LSource.Key;
      end;
      LCapText := Format('%s  [%d / %d]', [LCapText, FIndex + 1, Length(FSources)]);

      D2D.FillRect(LCapRect, $000000, 0.55);
      D2D.DrawTextRect(LCapRect, LCapText, taCenter, $FFFFFF, 0.85);
    end;

    // 오버레이 버튼
    var LR := BtnRadius;
    PaintButton(CloseCenter.X, CloseCenter.Y, LR, 0);

    if Length(FSources) > 1 then
    begin
      PaintButton(PrevCenter.X, PrevCenter.Y, LR, 1);
      PaintButton(NextCenter.X, NextCenter.Y, LR, 2);
    end;
  finally
    D2D.EndDraw;
  end;
end;

procedure TImageOverlay.Resize;
begin
  inherited;
  // 크기 변경 시 fit 크기가 달라지므로 재디코드 + 줌 리셋
  FZoom := 1.0;
  FPanning := False;
  ClearBitmap;
  FDisplayRect := Default(TRect);
  FNeedDecode := True;
end;

procedure TImageOverlay.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  case AKey of
    VK_ESCAPE:
    begin
      AKey := 0;
      CloseOverlay;
    end;
    VK_LEFT:
    begin
      AKey := 0;
      NavigateTo(FIndex - 1);
    end;
    VK_RIGHT:
    begin
      AKey := 0;
      NavigateTo(FIndex + 1);
    end;
    VK_HOME:
    begin
      AKey := 0;
      NavigateTo(0);
    end;
    VK_END:
    begin
      AKey := 0;
      NavigateTo(High(FSources));
    end;
  end;
end;

procedure TImageOverlay.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  var LBtn := HitButton(AX, AY);

  if LBtn = 0 then
  begin
    CloseOverlay;
  end
  else
  if LBtn = 1 then
  begin
    NavigateTo(FIndex - 1);
  end
  else
  if LBtn = 2 then
  begin
    NavigateTo(FIndex + 1);
  end
  else
  if FZoomEnabled and (FZoom > 1.0) and PtInRect(ImageDisplayRect, Point(AX, AY)) then
  begin
    // 확대 상태에서 이미지 위 드래그 → 팬 시작
    FPanning := True;
    FPanStart := Point(AX, AY);
    FPanOrigin := FOffset;
  end
  else
  if not PtInRect(FDisplayRect, Point(AX, AY)) then
  begin
    // 배경(이미지 밖) 클릭 — 닫기
    CloseOverlay;
  end;
end;

procedure TImageOverlay.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FPanning then
  begin
    FOffset.X := FPanOrigin.X + (AX - FPanStart.X);
    FOffset.Y := FPanOrigin.Y + (AY - FPanStart.Y);
    Invalidate;
    Exit;
  end;

  var LBtn := HitButton(AX, AY);
  if LBtn <> FHoverBtn then
  begin
    FHoverBtn := LBtn;
    Invalidate;
  end;
end;

function TImageOverlay.WantKeyDlgCode: Word;
begin
  Result := DLGC_WANTARROWS;
end;

procedure TImageOverlay.NavigateTo(AIndex: Integer);
begin
  var LN := Length(FSources);
  if LN = 0 then
  begin
    Exit;
  end;

  FIndex := ((AIndex mod LN) + LN) mod LN;
  FZoom := 1.0;          // 새 이미지는 fit 으로 리셋
  FPanning := False;
  ClearBitmap;
  FDisplayRect := Default(TRect);
  FNeedDecode := True;
  Invalidate;
end;

class procedure TImageOverlay.Show(AOwnerForm: TWinControl;
  const ASources: TArray<TOverlaySource>;
  AStartIndex: Integer;
  AOnFetch: TOverlayFetchEvent;
  AZoomEnabled: Boolean);
begin
  if Length(ASources) = 0 then
  begin
    Exit;
  end;

  // 최상위 TWinForm 탐색 — 부모 체인을 올라간다
  var LForm: TWinForm := nil;
  var LCtrl: TWinControl := AOwnerForm;
  while Assigned(LCtrl) do
  begin
    if LCtrl is TWinForm then
    begin
      LForm := TWinForm(LCtrl);
    end;

    LCtrl := LCtrl.Parent;
  end;

  if not Assigned(LForm) then
  begin
    Exit;
  end;

  var LOverlay := TImageOverlay.Create(LForm);
  LOverlay.FSources := ASources;
  LOverlay.FOnFetch := AOnFetch;

  // 콜백 소유 컴포넌트를 free-notification 으로 추적 — 소유자가 오버레이보다 먼저
  // 해제되면 Notification(opRemove)에서 FOnFetch 를 끊어 댕글링 호출을 방지한다.
  if Assigned(AOnFetch) and (TObject(TMethod(AOnFetch).Data) is TComponent) then
  begin
    LOverlay.FFetchOwner := TComponent(TMethod(AOnFetch).Data);
    LOverlay.FFetchOwner.FreeNotification(LOverlay);
  end;

  LOverlay.FIndex := Max(0, Min(AStartIndex, High(ASources)));
  LOverlay.FZoomEnabled := AZoomEnabled;
  LOverlay.FNeedDecode := True;
  LOverlay.Parent := LForm;
  LOverlay.Align := alClient;
  LOverlay.BringToFront;
  if LOverlay.CanFocus then
  begin
    LOverlay.SetFocus;
  end;
end;

{$ENDREGION}


{$REGION 'TImageBox (새 창에서 보기)'}
constructor TImageWindow.CreateNew(AOwner: TComponent; Dummy: Integer);
begin
  inherited;
  KeyPreview := True;
  OnKeyDown := CloseOnEscape;
  OnClose := FreeOnClose;

  FBox := TImageBox.Create(Self);
  FBox.Parent := Self;
  FBox.Align := alClient;
  FBox.ReadOnly := True;
  FBox.ShowInfo := False;
  FBox.ShowFocusRing := False;
  FBox.ShowZoomBar := True;
  FBox.ZoomOutToFit := True;
end;

procedure TImageWindow.CloseOnEscape(Sender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if (AKey = VK_ESCAPE) and (AShift = []) then
  begin
    AKey := 0;
    Close;
  end;
end;

procedure TImageWindow.FreeOnClose(Sender: TObject; var AAction: TCloseAction);
begin
  AAction := caFree;
end;

{ 원본 크기까지, 그 폼이 있는 모니터의 85% 안에서. 작은 그림도 단추가 들어갈 만큼은 잡는다. }
procedure TImageWindow.PlaceFor(ASource: TImageBox);
begin
  var LForm := GetParentForm(ASource);
  var LWork := if Assigned(LForm) and LForm.HandleAllocated
    then Screen.MonitorFromWindow(LForm.Handle).WorkareaRect else Screen.WorkAreaRect;
  var LFrameW := Width - ClientWidth;
  var LFrameH := Height - ClientHeight;
  var LMostW := MulDiv(LWork.Width, 85, 100);
  var LMostH := MulDiv(LWork.Height, 85, 100);

  var LScale := Min(1, Min((LMostW - LFrameW) / ASource.ImageWidth, (LMostH - LFrameH) / ASource.ImageHeight));
  var LW := EnsureRange(Round(ASource.ImageWidth * LScale) + LFrameW, Min(Sc(480), LMostW), LMostW);
  var LH := EnsureRange(Round(ASource.ImageHeight * LScale) + LFrameH, Min(Sc(360), LMostH), LMostH);

  Position := poDesigned;
  SetBounds(LWork.Left + (LWork.Width - LW) div 2, LWork.Top + (LWork.Height - LH) div 2, LW, LH);
end;

{ 다른 상자가 이미 푼 그림을 그대로 쓴다. 편집은 언제나 새 배열을 만들므로 함께 써도 된다. }
procedure TImageBox.AdoptImage(ASource: TImageBox);
begin
  FData := ASource.FData;
  FBgra := ASource.FBgra;
  FImgW := ASource.FImgW;
  FImgH := ASource.FImgH;
  FInfoText := ASource.FInfoText;
  FBitmap := nil;
  ResetView;
end;

procedure TImageBox.OpenInWindow;
begin
  if not HasImage or (csDesigning in ComponentState) then
  begin
    Exit;
  end;

  var LWindow := TImageWindow(FWindow);
  if LWindow = nil then
  begin
    var LForm := GetParentForm(Self);
    LWindow := TImageWindow.CreateNew(if Assigned(LForm) then TComponent(LForm) else TComponent(Application));
    FWindow := LWindow;
    LWindow.FreeNotification(Self);
    if Assigned(LForm) then
    begin
      LWindow.PopupMode := pmExplicit;
      LWindow.PopupParent := LForm;
    end;

    LWindow.PlaceFor(Self);
  end;

  LWindow.FBox.AdoptImage(Self);
  LWindow.FBox.Quality := FQuality;
  LWindow.Caption := if FWindowCaption <> '' then FWindowCaption else FInfoText;
  LWindow.Show;
  LWindow.BringToFront;
  LWindow.ActiveControl := LWindow.FBox;
end;

procedure TImageBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if (AOperation = opRemove) and (AComponent = FWindow) then
  begin
    FWindow := nil;
  end;
end;
{$ENDREGION}

{$REGION 'TImageBox (IViewTarget)'}
function TImageBox.CanView(ACommand: TViewCommand): Boolean;
begin
  Result := HasImage and (ACommand in [vwZoomIn, vwZoomOut, vwZoomReset, vwZoomFit]);
end;

procedure TImageBox.ExecuteView(ACommand: TViewCommand);
begin
  case ACommand of
    vwZoomIn:
      ZoomIn;
    vwZoomOut:
      ZoomOut;
    vwZoomReset:
      ActualSize;
    vwZoomFit:
      Fit;
  end;
end;
{$ENDREGION}

{$REGION 'TImageBox (복사·붙여넣기·내보내기)'}
function TImageBox.CanCut: Boolean;
begin
  Result := False;
end;

function TImageBox.CanCopy: Boolean;
begin
  Result := HasImage;
end;

function TImageBox.CanDelete: Boolean;
begin
  Result := False;
end;

function TImageBox.CanSelectAll: Boolean;
begin
  Result := False;
end;

procedure TImageBox.EditCut;
begin
end;

procedure TImageBox.EditCopy;
begin
  CopyToClipboard;
end;

procedure TImageBox.EditPaste;
begin
  PasteFromClipboard;
end;

procedure TImageBox.EditDelete;
begin
end;

procedure TImageBox.EditSelectAll;
begin
end;

function TImageBox.CanExport(AFormat: TExportFormat): Boolean;
begin
  Result := HasImage and (AFormat = exPng);
end;

procedure TImageBox.ExportFile(AFormat: TExportFormat; const AFileName: string);
begin
  if AFormat = exPng then
  begin
    ExportToFile(AFileName);
  end;
end;
{$ENDREGION}

{$REGION 'TImageBox (IContentTarget)'}
function TImageBox.CanContent(ACommand: TContentCommand): Boolean;
begin
  Result := HasImage and (ACommand in [ccClear, ccRotateLeft, ccRotateRight, ccFlipHorizontal, ccFlipVertical]);
end;

procedure TImageBox.ExecuteContent(ACommand: TContentCommand);
begin
  case ACommand of
    ccClear:
      Clear;
    ccRotateLeft:
      RotateLeft;
    ccRotateRight:
      RotateRight;
    ccFlipHorizontal:
      FlipHorizontal;
    ccFlipVertical:
      FlipVertical;
  end;
end;
{$ENDREGION}

function TImageOverlay.AutomationKind: TAutomationKind;
begin
  Result := akDecoration;
end;

var
  ImageBoxResStrings: array[0..5] of TResStringItem;

initialization
  ImageBoxResStrings[0].Res := @SImageBoxReencodeFailedFormat; ImageBoxResStrings[0].Name := 'SImageBoxReencodeFailedFormat';
  ImageBoxResStrings[1].Res := @SImageBoxFilter; ImageBoxResStrings[1].Name := 'SImageBoxFilter';
  ImageBoxResStrings[2].Res := @SImageBoxUrlLoadEmptyBodyFormat; ImageBoxResStrings[2].Name := 'SImageBoxUrlLoadEmptyBodyFormat';
  ImageBoxResStrings[3].Res := @SImageBoxUrlLoadFailedFormat; ImageBoxResStrings[3].Name := 'SImageBoxUrlLoadFailedFormat';
  ImageBoxResStrings[4].Res := @SImageBoxClipboardCopyFailedFormat; ImageBoxResStrings[4].Name := 'SImageBoxClipboardCopyFailedFormat';
  ImageBoxResStrings[5].Res := @SImageBoxClipboardPasteFailedFormat; ImageBoxResStrings[5].Name := 'SImageBoxClipboardPasteFailedFormat';
  SCRegisterResStrings('Vcl.ImageBox', ImageBoxResStrings);

finalization
  SCUnregisterResStrings(ImageBoxResStrings);

end.
