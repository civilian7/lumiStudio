unit Vcl.Printers;

{ merged (tools\vclport\merge_units.py): Vcl.Printers, SCPrint, SCPrintD2D }
{ Delphi's Vcl.Printers for MoonCompiler (FPC): the printers Windows knows
  and a GDI print job on one of them. Printer is the process' TPrinter;
  BeginDoc / NewPage / EndDoc make the job, Canvas draws on the current page
  (device pixels of the printer), Abort drops the job.

  The printer's settings are its DEVMODE (GetPrinter / SetPrinter hand it
  over as a global memory handle, as Delphi does); Orientation and Copies
  change it. }

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.WinSpool,
  SysUtils,
  Classes,
  System.UITypes,
  Vcl.Graphics,
  System.Types,
  { TColor — 워터마크 색 }
  Vcl.Canvas,
  Winapi.ActiveX,
  Winapi.D2D1,
  Winapi.Wincodec,
  Vcl.Direct2D;
{$ENDREGION}

{ ---- Vcl.Printers ---- }


type
  TPrinterOrientation = System.UITypes.TPrinterOrientation;
const
  poPortrait = System.UITypes.poPortrait;
  poLandscape = System.UITypes.poLandscape;
  pcCopies = System.UITypes.pcCopies;
  pcOrientation = System.UITypes.pcOrientation;
  pcCollation = System.UITypes.pcCollation;
type
  TPrinterCapability = System.UITypes.TPrinterCapability;
  TPrinterCapabilities = System.UITypes.TPrinterCapabilities;
  EPrinter = class(Exception);

  TPrinter = class
  private
    FPrinters: TStringList;
    FFonts: TStringList;
    FPrinterIndex: Integer;
    FDevMode: HGLOBAL;
    FHandle: HDC;
    FCanvas: TCanvas;
    FPrinting: Boolean;
    FAborted: Boolean;
    FPageNumber: Integer;
    FTitle: string;
    FFileName: string;
    function GetPrinters: TStrings;
    function GetFonts: TStrings;
    function GetPrinterIndex: Integer;
    procedure SetPrinterIndex(AValue: Integer);
    function GetDeviceName: string;
    procedure LoadDevMode;
    function LockDevMode: PDeviceModeW;
    procedure UnlockDevMode;
    function GetHandle: HDC;
    procedure FreeHandle;
    function GetCanvas: TCanvas;
    function GetPageWidth: Integer;
    function GetPageHeight: Integer;
    function GetOrientation: TPrinterOrientation;
    procedure SetOrientation(AValue: TPrinterOrientation);
    function GetCopies: Integer;
    procedure SetCopies(AValue: Integer);
    function GetCapabilities: TPrinterCapabilities;
  public
    constructor Create;
    destructor Destroy; override;
    procedure BeginDoc;
    procedure EndDoc;
    procedure NewPage;
    procedure Abort;
    procedure Refresh;
    { the selected printer: device name, driver, port and its DEVMODE (a
      global memory handle the printer keeps owning) }
    procedure GetPrinter(ADevice, ADriver, APort: PChar; var ADeviceMode: THandle);
    { select by device name; ADeviceMode (may be 0) becomes the printer's
      settings - the printer takes it over }
    procedure SetPrinter(ADevice, ADriver, APort: PChar; ADeviceMode: THandle);
    { the driver's settings dialog for the selected printer }
    function PropertiesDlg(AOwner: HWND = 0): Boolean;
    property Aborted: Boolean read FAborted;
    property Canvas: TCanvas read GetCanvas;
    property Capabilities: TPrinterCapabilities read GetCapabilities;
    property Copies: Integer read GetCopies write SetCopies;
    { the names of the fonts the selected printer can print with (TrueType ones included), read when first asked
      for; another printer has its own list }
    property Fonts: TStrings read GetFonts;
    { print to this file instead of the device ('' the device) }
    property FileName: string read FFileName write FFileName;
    property Handle: HDC read GetHandle;
    property Orientation: TPrinterOrientation read GetOrientation write SetOrientation;
    property PageHeight: Integer read GetPageHeight;
    property PageWidth: Integer read GetPageWidth;
    property PageNumber: Integer read FPageNumber;
    property PrinterIndex: Integer read GetPrinterIndex write SetPrinterIndex;
    property Printing: Boolean read FPrinting;
    property Printers: TStrings read GetPrinters;
    property Title: string read FTitle write FTitle;
  end;

function Printer: TPrinter;
function SetPrinter(ANewPrinter: TPrinter): TPrinter;


{ ---- SCPrint ---- }


const
  /// <summary>인쇄 권한을 얻지 못했을 때 지면에 박히는 <b>고정</b> 문구.</summary>
  /// <remarks>
  ///   주의: <b>번역 사전(<c>SLang</c>)을 태우지 않는다.</b> <c>.lang</c> 에 빈 값을 넣으면
  ///   메시지가 소멸하는 함정이 있어(이 저장소 실측), 번역 파일 한 줄로 도장을 지울 수
  ///   있게 된다 — 그러면 '고정' 이 아니다. 문구를 바꿔야 하면 이 상수를 고친다.
  /// </remarks>
  PRINT_UNAUTHORIZED_MARK = '미인증 출력';

  /// <summary>A4 용지 너비(mm).</summary>
  /// <remarks>
  ///   주의: <b>이것이 기본 용지다 — 「가정」이 아니라 <u>이름 있는 기본값</u>이다.</b>
  ///   픽셀 상수(2480×3508)를 구현부에 박으면 그 숫자가 A4 라는 것도 <b>왜 그 값인지도</b>
  ///   밖에서 알 수 없다. 문서가 제 용지를 아는 경우
  ///   (<see cref="IPrintPaper"/>)에는 그쪽이 이긴다.
  /// </remarks>
  PAPER_A4_WIDTH_MM = 210.0;
  /// <summary>A4 용지 높이(mm).</summary>
  PAPER_A4_HEIGHT_MM = 297.0;

type
  /// <summary>인쇄 권한 판정 결과.</summary>
  TPrintGrant = record
    /// <summary>인쇄해도 되는가.</summary>
    Granted: Boolean;
    /// <summary>거부 사유(로그용). 허용일 때는 뜻이 없다.</summary>
    Reason: string;

    /// <summary>허용.</summary>
    /// <returns><c>Granted = True</c> 인 결과.</returns>
    class function Allow: TPrintGrant; static;
    /// <summary>거부.</summary>
    /// <param name="AReason">거부 사유 — 로그에 남는다.</param>
    /// <returns><c>Granted = False</c> 인 결과.</returns>
    class function Deny(const AReason: string): TPrintGrant; static;
  end;

  /// <summary>출력 직전에 <b>인쇄 권한</b>을 받아 오는 곳.</summary>
  /// <remarks>
  ///   주의: <b>권한 검사는 옵트인이다</b>. 앱이 구현체를 등록하거나
  ///   <see cref="TPrintJob.RequireAuthorization"/> 를 켠 경우에만 검사한다 — 아무것도
  ///   지정하지 않은 앱의 종이에는 도장이 찍히지 않는다. 등록하지 않은 것을 거부로 치면
  ///   권한 서버와 상관없는 앱(편집기 따위)의 모든 인쇄에 「미인증 출력」이 박힌다.
  ///   주의: <b>검사를 켠 뒤로는 거부가 기본이다(fail-closed).</b> 권한을 못 얻은 출력에는 고정 문구
  ///   (<see cref="PRINT_UNAUTHORIZED_MARK"/>)가 박힌다 — <b>인쇄 자체를 막지는 않는다.</b>
  ///   막아 버리면 급할 때 아무것도 못 하고, 표시해 두면 그 종이가 어떤 경로로 나왔는지
  ///   나중에도 남는다.
  ///   주의: <b>라이선스·권한 서버 설정을 이 유닛이 알지 않는다.</b> 그 조건이 갖춰졌을 때만
  ///   앱이 구현체를 <b>등록</b>하고, 아니면 등록하지 않는다. 컴포넌트에
  ///   <c>LicenseValid</c> 같은 플래그를 두면 <b>그 플래그를 켜는 것만으로 우회</b>된다.
  ///   주의: <b>싸게 만들거나 스스로 캐시하라.</b> 잡 실행기가 프로세스 단위로 한 번만 묻지만
  ///   (<see cref="TPrintJob.ResetAuthorization"/> 로 다시 묻는다), 구현체가 원격 서버를
  ///   부른다면 실패·지연을 스스로 다뤄야 한다 — 여기서 예외를 던지면 <b>거부로 처리</b>된다.
  /// </remarks>
  IPrintAuthority = interface
    ['{3F5A9C21-7E64-4B08-A1D3-6C90E2B75418}']
    /// <summary>이 출력을 해도 되는지 판정한다.</summary>
    /// <param name="ATitle">문서 제목 — 감사 기록용.</param>
    /// <returns>허용 여부와 거부 사유.</returns>
    function AcquirePrintGrant(const ATitle: string): TPrintGrant;
  end;

  /// <summary>지면 위에 비스듬히 찍는 도장 문구('초안'·'대외비'·'사본' 따위).</summary>
  /// <remarks>
  ///   주의: <b>그리는 코드는 여기 하나뿐이다.</b> 인쇄 파이프라인
  ///   (<see cref="TPrintJob.RenderPageToDC"/>)이 페이지를 그린 뒤 자동으로 부르고,
  ///   자기 경로로 굽는 내보내기도 <see cref="Draw"/> 를 그대로 부르면 된다.
  ///   파이프라인 안쪽에만 두면 <b>인쇄에는 찍히고 내보내기에는 안 찍히는</b> 비대칭이
  ///   생긴다 — 같은 모양의 결함이 실제로 있었다(노드 크기가 지면 경로에만 없었다).
  ///   주의: <b>문서가 아니라 출력에 붙는다.</b> 워터마크는 "이 종이가 어떤 성격인가"를 말하는
  ///   것이라 저장되는 내용이 아니다. 문서에 남겨야 할 표시라면 문서 객체로 넣는다.
  /// </remarks>
  TPrintWatermark = record
    /// <summary>찍을 문구. 빈 문자열이면 아무것도 그리지 않는다.</summary>
    Text: string;
    /// <summary>글자색. 기본 회색.</summary>
    Color: TColor;
    /// <summary>불투명도(0~1). 기본 0.12 — 본문을 읽는 데 방해되면 안 된다.</summary>
    Opacity: Single;
    /// <summary>기울기(도). 기본 -45(왼쪽 아래에서 오른쪽 위로).</summary>
    Angle: Single;
    /// <summary>글꼴 가족. 비우면 <c>맑은 고딕</c>.</summary>
    FontFamily: string;
    /// <summary>글자 크기(pt). <c>0</c> 이면 지면 대각선의 3/4 을 채우도록 자동으로 정한다.</summary>
    FontSize: Single;
    /// <summary>굵게. 기본 <c>True</c>.</summary>
    Bold: Boolean;

    /// <summary>기본값(회색 · 12% · -45도 · 자동 크기 · 굵게)에 문구만 얹은 워터마크.</summary>
    /// <param name="AText">찍을 문구.</param>
    /// <returns>바로 쓸 수 있는 워터마크.</returns>
    class function Make(const AText: string): TPrintWatermark; static;
    /// <summary>찍을 것이 없는가(문구가 비었거나 완전히 투명한가).</summary>
    /// <returns>그릴 필요가 없으면 <c>True</c>.</returns>
    function  IsEmpty: Boolean;
    /// <summary>지면 한가운데에 문구를 비스듬히 찍는다.</summary>
    /// <param name="ACanvas">그릴 캔버스. 이미 <c>BeginDraw</c> 된 상태여야 한다.</param>
    /// <param name="ARect">지면 사각(논리 좌표). 이 사각의 한가운데에 놓인다.</param>
    /// <remarks>
    ///   주의: <c>DrawText</c> 의 회전은 <b>(AX, AY) 를 고정점</b>으로 삼고 <c>AY</c> 는
    ///   <b>상단</b> 기준이다 — 글자 덩어리의 <b>가운데</b>가 지면 한가운데에 오게 하려면
    ///   고정점을 회전한 만큼 되돌려 잡아야 한다. 그냥 가운데를 넘기면 기울인 글자가
    ///   아래로 처진다.
    /// </remarks>
    procedure Draw(ACanvas: TCanvasBase; const ARect: TRectF);
  end;

  /// <summary>쪽을 어디에 쓰는가 — 종이, 미리보기 화면, 파일.</summary>
  TPrintPurpose = (ppPrint, ppPreview, ppExport);

  /// <summary>한 페이지를 그리는 데 필요한 정보. 좌표는 96DPI 논리 단위다.</summary>
  TPrintPageInfo = record
    /// <summary>쪽을 어디에 쓰는가. 미리보기 창과 파일 내보내기가 채우고, 그 밖에는 인쇄다.</summary>
    Purpose: TPrintPurpose;
    /// <summary>1부터 시작하는 페이지 번호.</summary>
    PageIndex: Integer;
    /// <summary>전체 페이지 수. <c>PreparePrint</c> 가 돌려준 값이 채워진다.</summary>
    PageCount: Integer;
    /// <summary>종이 전체 영역(논리 단위). 왼쪽 위가 (0,0).</summary>
    PageRect: TRectF;
    /// <summary>여백을 뺀 인쇄 영역(논리 단위). 대부분의 컨트롤은 이 안에만 그리면 된다.</summary>
    ContentRect: TRectF;
    /// <summary>대상 장치 해상도(dpi). 물리 크기를 계산할 때만 쓴다 — 좌표 변환에는 쓰지 않는다.</summary>
    PPI: Integer;
    /// <summary>문서 제목. 머리글에 쓸지는 컨트롤이 정한다.</summary>
    Title: string;
    /// <summary>실제 종이의 폭(mm). 0 이면 모른다 — 그때는 <c>PageRect</c> 가 종이다.</summary>
    /// <remarks>
    ///   주의: 프린터에서 온 지면의 <c>PageRect</c> 는 종이가 아니라 <b>인쇄 가능 영역</b>이다(하드웨어 여백만큼 작다).
    ///   용지 이름·실제 크기를 알려면 이 값을 본다.
    /// </remarks>
    PaperWidthMM: Single;
    /// <summary>실제 종이의 높이(mm). 0 이면 모른다.</summary>
    PaperHeightMM: Single;
    /// <summary>인쇄 농도(%). 0 과 100 은 그대로다. 파일로 내보낼 때는 쓰지 않는다.</summary>
    InkLevel: Integer;
    /// <summary>이 지면에 찍을 도장 문구. 잡 설정에서 그대로 실려 온다.</summary>
    /// <remarks>
    ///   주의: <b>옵션이 아니라 지면 정보에 싣는다</b> — 페이지를 그리는
    ///   <c>RenderPageToDC</c> 는 잡 설정을 받지 않는다. 지면 정보는 미리보기·인쇄가
    ///   모두 들고 다니므로 여기에 실으면 두 경로가 저절로 같아진다.
    /// </remarks>
    Watermark: TPrintWatermark;
  end;

  /// <summary>
  ///   인쇄할 수 있는 것 — 컨트롤이 구현한다.
  /// </summary>
  IPrintable = interface
    ['{6C1E3A94-5D72-4F18-9E30-7A5B2C8D4110}']
    /// <summary>
    ///   주어진 지면에 맞춰 배치를 계산하고 <b>총 페이지 수</b>를 돌려준다.
    /// </summary>
    /// <param name="APage">지면 정보(<c>PageIndex</c>·<c>PageCount</c> 는 아직 의미 없음).</param>
    /// <returns>총 페이지 수. 0 이면 인쇄할 것이 없다.</returns>
    /// <remarks>
    ///   페이지마다 다시 계산하지 않도록 결과를 컨트롤이 들고 있어도 된다 —
    ///   <c>PrintPage</c> 는 항상 이 호출 뒤에 온다.
    /// </remarks>
    function  PreparePrint(const APage: TPrintPageInfo): Integer;

    /// <summary>한 페이지를 캔버스에 그린다.</summary>
    /// <param name="ACanvas">그릴 캔버스. 이미 <c>BeginDraw</c> 된 상태다.</param>
    /// <param name="APage">그릴 페이지 정보.</param>
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
  end;

  /// <summary>
  ///   <b>제 용지를 아는</b> 문서가 함께 구현하는 선택 계약.
  /// </summary>
  /// <remarks>
  ///   주의: <see cref="IPrintable"/> 만으로는 지면 크기를 부르는 쪽이 정한다 — 그리드·
  ///   목록처럼 <b>아무 종이에나 흘러도 되는</b> 것에는 그게 맞다. 그런데 서식 문서는
  ///   반대다: 용지가 <b>문서의 속성</b>이고 mm 단위로 설계된다. 그것을 부르는 쪽이
  ///   정하게 두면 「A4 로 만든 양식을 A4 로 굽는」 것조차 우연이 된다.
  ///   주의: <b>구현은 선택이다.</b> 구현하지 않으면 A4 가 쓰인다.
  ///   주의: 프린터로 인쇄할 때(미리보기도) 종이 <b>크기</b>는 프린터에 든 것이 정하고, <b>방향</b>만
  ///   이 문서를 따른다. 지면을 <b>우리가 짓는</b> 경로(파일 내보내기)는 이 용지를 그대로 쓴다.
  /// </remarks>
  IPrintPaper = interface
    ['{2F5A7C31-9B44-4D6E-8A10-6C3D5E9F2B77}']
    /// <summary>이 문서가 원하는 용지 크기(mm).</summary>
    /// <param name="AWidthMM">용지 너비(mm).</param>
    /// <param name="AHeightMM">용지 높이(mm).</param>
    /// <returns>정해진 용지가 있으면 <c>True</c>. <c>False</c> 면 부르는 쪽이 정한다.</returns>
    function GetPaperSizeMM(out AWidthMM, AHeightMM: Single): Boolean;
  end;

  /// <summary>쪽마다 용지가 다를 수 있는 문서가 함께 구현하는 선택 계약.</summary>
  /// <remarks>
  ///   여러 서식을 묶은 문서에서 가로 쪽과 세로 쪽이 섞인다. 미리보기와 그림 내보내기는 그 쪽의 방향으로 지면을 돌린다
  ///   (<see cref="TPrintJob.PageInfoForPage"/>). 종이로 인쇄할 때는 지면을 바꾸지 않으므로 문서가 돌려 그린다.
  /// </remarks>
  IPrintPagePaper = interface
    ['{B1C7E0A4-3D58-4F2B-9A67-0E5C81D4F326}']
    /// <summary>한 쪽의 용지 크기(mm).</summary>
    /// <param name="APageNo">쪽 번호(1부터).</param>
    function GetPageSizeMM(APageNo: Integer; out AWidthMM, AHeightMM: Single): Boolean;
  end;

  /// <summary>파일로 내보낼 때만 뜻이 있는 선택.</summary>
  TPrintExportOption = (
    /// <summary>쪽을 글자·선이 아니라 <b>그림 한 장</b>으로 넣는다(PDF).</summary>
    /// <remarks>
    ///   주의: 기본은 벡터다 — 글자는 찾고 복사할 수 있고 선은 확대해도 선명하다. 그림 방식은 글자를 고를 수 없게
    ///   하려는 경우나, 벡터로 옮긴 결과가 화면과 달라 보일 때의 비상구로만 쓴다.
    /// </remarks>
    peoRasterPages
  );
  /// <summary>내보내기 선택의 집합. 비어 있으면 기본(벡터).</summary>
  TPrintExportOptions = set of TPrintExportOption;

  /// <summary>범위 안에서 어느 페이지를 낼지.</summary>
  TPrintPageSet = (
    /// <summary>모든 페이지.</summary>
    psAll,
    /// <summary>홀수 페이지만(1, 3, 5 …).</summary>
    psOdd,
    /// <summary>짝수 페이지만(2, 4, 6 …).</summary>
    psEven
  );

  /// <summary>인쇄 여백·제목 등 잡 설정.</summary>
  TPrintOptions = record
    /// <summary>사방 여백(mm). 기본 12.7mm(0.5인치).</summary>
    MarginMM: Single;
    /// <summary>문서 제목. 페이지 정보로 전달된다.</summary>
    Title: string;
    /// <summary>이번 출력의 <b>상태</b>를 나타내는 도장('초안'·'사본'·'무효').</summary>
    /// <remarks>
    ///   주의: <b>정책 도장은 여기 두지 않는다.</b> 이 값은 부르는 쪽이 매번 채워 넣는 것이라
    ///   인쇄·미리보기·내보내기 중 <b>한 군데만 빠뜨리면 거기서 도장이 사라진다</b> —
    ///   끌 수 있는 '대외비' 는 보호 장치가 아니다. 기관·프로그램이 강제하는 문구는
    ///   <see cref="TPrintJob.PolicyWatermark"/> 에 세운다.
    ///   주의: 둘 다 있으면 <b>정책이 이긴다</b> — 한 지면에 도장 둘을 겹치면 둘 다 못 읽는다.
    /// </remarks>
    Watermark: TPrintWatermark;
    /// <summary>인쇄 전에 어느 프린터로 보낼지 물을지. 기본 <c>True</c>.</summary>
    /// <remarks>
    ///   주의: <b>기본이 켜짐이다.</b> 끄면 <b>기본 프린터</b>로 곧장 나간다 — 기본이
    ///   'Microsoft Print to PDF' 인 컴퓨터에서는 '인쇄' 가 조용히 PDF 저장 대화상자로
    ///   바뀐다. 인쇄는 되돌릴 수 없는 바깥 동작이라 무엇으로 나가는지 확인할
    ///   기회가 기본이어야 한다. 배치 출력처럼 물으면 안 되는 자리에서만 끈다.
    ///   주의: <b>물어보는 자리는 <c>Print</c> 한 곳뿐이다.</b> 진입점마다(셸 메뉴·미리보기
    ///   단추·그리드 인쇄) 각자 묻게 두면 한 곳만 고쳐져 <b>어떤 길로 갔느냐에 따라</b> 묻기도
    ///   하고 안 묻기도 한다 — 실제로 셸 메뉴만 묻고 미리보기 단추는 묻지 않았다.
    /// </remarks>
    ConfirmPrinter: Boolean;
    /// <summary>인쇄할 첫 쪽(1부터). 0 이면 처음부터.</summary>
    FromPage: Integer;
    /// <summary>인쇄할 마지막 쪽. 0 이면 끝까지.</summary>
    ToPage: Integer;
    /// <summary>범위 안에서 홀수·짝수 쪽만 낼지(쪽 번호 기준). 기본은 모든 쪽. 파일 내보내기도 따른다.</summary>
    PageSet: TPrintPageSet;
    /// <summary>지금 보고 있는 쪽(1부터). 인쇄 대화상자의 「현재 페이지」 가 이 쪽이다. 0 이면 고를 수 없다.</summary>
    CurrentPage: Integer;
    /// <summary>매수. 1 이상.</summary>
    Copies: Integer;
    /// <summary>한 부씩(1·2·3, 1·2·3) 인쇄할지. False 면 쪽마다 매수만큼(1·1, 2·2, 3·3).</summary>
    Collate: Boolean;
    /// <summary>인쇄 농도(%), 50~150. 100 이 그대로이고 작으면 연하게, 크면 진하게 찍는다. 미리보기도 따른다.</summary>
    InkLevel: Integer;
    /// <summary>파일 내보내기의 선택. 기본은 빈 집합 — PDF 는 글자·선(벡터)으로 나간다.</summary>
    ExportOptions: TPrintExportOptions;
    /// <summary>쪽 번호가 <c>PageSet</c> 에 드는지. 범위(<c>FromPage</c>~<c>ToPage</c>)는 보지 않는다.</summary>
    /// <param name="APageNo">쪽 번호(1부터).</param>
    function InPageSet(APageNo: Integer): Boolean;
    /// <summary>기본값을 채운 옵션.</summary>
    class function Default: TPrintOptions; static;
  end;

  /// <summary>
  ///   인쇄 백엔드 — 문서를 통째로 인쇄하고 <b>실제로 출력한 페이지 수</b>를 돌려준다.
  /// </summary>
  /// <remarks>0 을 돌려주면 "아무것도 출력하지 않았다"는 뜻이며, 그때만 다음 백엔드로
  ///   넘어간다. 한 장이라도 나갔으면 되돌릴 수 없으므로 재시도하지 않는다.</remarks>
  TPrintBackend = function(const ADoc: IPrintable;
    const AOptions: TPrintOptions): Integer;

  /// <summary>
  ///   인쇄 잡 실행기 — 프린터로 보내거나, 한 페이지를 비트맵으로 뽑는다.
  /// </summary>
  TPrintJob = class
  strict private
    class function BuildPageInfo(APxW, APxH, APPI: Integer;
      const AOptions: TPrintOptions): TPrintPageInfo; static;
    class var FAuthority: IPrintAuthority;
    /// 주의: 프로세스 단위 캐시 — 미리보기는 배율이 바뀔 때마다 지면 정보를 다시 만든다.
    /// 캐시하지 않으면 확대할 때마다 권한 서버를 부르게 된다.
    class var FGrantChecked: Boolean;
    class var FGrantResult: Boolean;
    class var FPolicyWatermark: TPrintWatermark;
    class var FRequireAuthorization: Boolean;
    class var FVectorBackend: TPrintBackend;

    class function GetPolicyWatermark: TPrintWatermark; static;
    class procedure SetPolicyWatermark(const AValue: TPrintWatermark); static;
  public
    /// <summary>인쇄 권한을 받아 올 구현체를 등록합니다.</summary>
    /// <param name="AAuthority">구현체. <c>nil</c> 이면 등록을 해제합니다(검사가 켜져 있으면 = 거부).</param>
    /// <remarks>
    ///   주의: <b>라이선스가 유효하고 권한 서버를 쓰기로 설정된 경우에만</b> 앱이 부른다.
    ///   등록하지 않으면 <see cref="IsPrintAuthorized"/> 가 늘 <c>False</c> 다.
    ///   주의: 구현체를 넘기면 <see cref="RequireAuthorization"/> 도 켜진다 — 등록이 곧 옵트인이다.
    ///   <c>nil</c> 로 해제해도 <b>끄지는 않는다</b>: 해제는 「권한을 잃었다」이지 「검사를
    ///   그만둔다」가 아니다.
    ///   주의: 등록하면 캐시가 지워진다 — 다음 출력에서 새로 묻는다.
    /// </remarks>
    class procedure RegisterAuthority(const AAuthority: IPrintAuthority);

    /// <summary>이번 프로세스에서 인쇄 권한을 얻었는가(한 번 묻고 기억한다).</summary>
    /// <param name="ATitle">문서 제목 — 구현체에 그대로 넘긴다.</param>
    /// <returns>허용이면 <c>True</c>. 구현체가 없으면 언제나 <c>False</c>.</returns>
    /// <remarks>
    ///   주의: 구현체가 예외를 던지면 <b>거부</b>로 본다 — 권한 서버가 죽었을 때 조용히
    ///   통과시키면 그것이 곧 우회 수단이 된다.
    /// </remarks>
    class function  IsPrintAuthorized(const ATitle: string): Boolean;

    /// <summary>기억해 둔 권한 판정을 지웁니다 — 다음 출력에서 다시 묻습니다.</summary>
    /// <remarks>로그인·라이선스 갱신처럼 판정이 달라질 만한 일이 생기면 부른다.</remarks>
    class procedure ResetAuthorization;

    /// <summary>
    ///   기관·프로그램이 <b>강제하는</b> 도장 문구('대외비'·기관명 따위). 프로세스 전체에
    ///   적용되며, 인쇄·미리보기·내보내기 어느 경로에서도 빠지지 않는다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>잡 설정이 아니라 여기 둔다.</b> 옵션으로 두면 부르는 쪽이 매번 채워야 하고,
    ///   진입점 하나만 빠뜨려도 그 길로는 도장 없이 나간다 — 실제로 같은 모양의 결함이
    ///   둘 있었다(노드 크기가 지면 경로에만 없었고, 프린터 확인이 미리보기에만 없었다).
    ///   주의: <b><see cref="TPrintOptions.Watermark"/> 를 이긴다.</b> 한 지면에 도장을 둘
    ///   겹치면 둘 다 못 읽는다. 사용자가 고른 '초안' 이 밀려나면 그 사실을 로그로 남긴다.
    ///   주의: <b>내보내기도 이것을 물어야 한다</b> — 인쇄만 막고 PNG 내보내기가 뚫려 있으면
    ///   정책으로서 뜻이 없다. 자기 경로로 굽는 쪽은
    ///   <see cref="EffectiveWatermark"/> 로 지금 찍어야 할 도장을 받는다.
    ///   주의: 같은 프로세스 안의 코드는 이 값을 지울 수 있다 — 컴포넌트가 보장하는 것은
    ///   "기본 경로가 옳게 동작한다" 까지다. 진짜 강제는 이 값을 <b>어디서 읽어 세우는가</b>
    ///   (레지스트리·서명된 정책 파일)의 문제다.
    /// </remarks>
    class property PolicyWatermark: TPrintWatermark read GetPolicyWatermark
      write SetPolicyWatermark;

    /// <summary>인쇄 권한을 검사해, 얻지 못한 출력에 「미인증 출력」을 찍을지. 기본 <c>False</c>.</summary>
    /// <remarks>
    ///   주의: <b>옵트인이다.</b> 켜지 않으면 권한을 묻지 않고 도장도 찍지 않는다.
    ///   <see cref="RegisterAuthority"/> 에 구현체를 넘기면 저절로 켜진다. 구현체 없이 켜면
    ///   모든 출력이 미인증이다 — 「권한 서버를 쓰는 제품인데 아직 연결 전」을 표시할 때 쓴다.
    /// </remarks>
    class property RequireAuthorization: Boolean read FRequireAuthorization write FRequireAuthorization;

    /// <summary>이 잡에 실제로 찍힐 도장을 돌려준다(정책이 있으면 정책).</summary>
    /// <param name="AOptions">잡 설정.</param>
    /// <returns>찍을 도장. 찍을 것이 없으면 <c>IsEmpty</c> 가 True 인 값.</returns>
    /// <remarks>
    ///   주의: 자기 경로로 굽는 내보내기가 부른다 — 인쇄 파이프라인은 이미 이 규칙을 따른다.
    /// </remarks>
    class function EffectiveWatermark(const AOptions: TPrintOptions): TPrintWatermark; static;

    /// <summary>
    ///   벡터 인쇄 백엔드를 등록합니다. 등록되면 <see cref="Print"/> 가 이것을 먼저 시도합니다.
    /// </summary>
    /// <param name="ABackend">백엔드 함수. nil 이면 등록을 해제합니다.</param>
    /// <remarks>
    ///   주의: <c>Vcl.Printers</c> 가 자기 <c>initialization</c> 에서 등록한다 — 이 유닛이
    ///   <c>Vcl.Printers</c> 를 <c>uses</c> 하면 순환이 되므로 방향을 뒤집은 것이다.
    ///   등록하지 않으면 래스터 경로만 쓴다.
    /// </remarks>
    class procedure RegisterVectorBackend(ABackend: TPrintBackend);

    /// <summary>
    ///   현재 기본 프린터의 지면으로 <see cref="TPrintPageInfo"/> 를 만든다.
    /// </summary>
    /// <param name="AOptions">여백·제목.</param>
    /// <returns>페이지 정보(<c>PageIndex</c>=1, <c>PageCount</c>=0).</returns>
    /// <remarks>프린터가 없으면 A4 300dpi 를 가정한다 — 미리보기만 보려는 경우를 막지 않는다.</remarks>
    class function  PageInfoFromPrinter(const AOptions: TPrintOptions): TPrintPageInfo;

    /// <summary>주어진 <b>장치 컨텍스트</b>의 지면으로 인쇄 정보를 만듭니다.</summary>
    /// <param name="ADC">프린터 DC. 0 이면 가정 지면(A4 상당)을 씁니다.</param>
    /// <param name="AOptions">여백·제목·워터마크 설정.</param>
    /// <returns>그리는 쪽에 넘길 지면 정보.</returns>
    /// <remarks>
    ///   주의: <see cref="PageInfoFromPrinter"/> 는 <b>현재 선택된</b> 프린터를 읽는다.
    ///   PDF 로 굽는 것처럼 자기 DC 를 직접 만들어 쓰는 경로는 그 DC 의 해상도·크기를
    ///   따라야 하므로 이쪽을 쓴다.
    /// </remarks>
    class function  PageInfoFromDC(ADC: HDC; const AOptions: TPrintOptions): TPrintPageInfo;

    /// <summary><b>알고 있는 용지 크기(mm)</b>로 지면 정보를 만듭니다.</summary>
    /// <param name="AWidthMM">용지 너비(mm). 0 이하면 A4.</param>
    /// <param name="AHeightMM">용지 높이(mm). 0 이하면 A4.</param>
    /// <param name="AOptions">여백·제목·워터마크 설정.</param>
    /// <param name="APPI">환산에 쓸 해상도. 0(기본)이면 기본 인쇄 해상도를 씁니다.</param>
    /// <returns>그리는 쪽에 넘길 지면 정보.</returns>
    /// <remarks>
    ///   주의: PDF·이미지처럼 <b>지면을 우리가 짓는</b> 경로용이다. 프린터로 보낼 때는
    ///   종이를 프린터가 정하므로 <see cref="PageInfoFromPrinter"/> 를 쓴다.
    ///   주의: 크기가 0 이하이면 A4 로 되돌린다 — 잘못된 값으로 0×0 지면을 만드는 것보다 낫다.
    /// </remarks>
    class function  PageInfoFromPaperMM(AWidthMM, AHeightMM: Single;
      const AOptions: TPrintOptions; APPI: Integer = 0): TPrintPageInfo;

    /// <summary>장치 픽셀·해상도로 지면 정보를 직접 만듭니다.</summary>
    /// <param name="APxW">지면 너비(장치 픽셀).</param>
    /// <param name="APxH">지면 높이(장치 픽셀).</param>
    /// <param name="APPI">그 픽셀의 해상도(dpi).</param>
    /// <param name="AOptions">여백·제목·워터마크 설정.</param>
    /// <returns>그리는 쪽에 넘길 지면 정보.</returns>
    /// <remarks>주의: 크기·해상도가 0 이하이면 A4 기본값으로 되돌린다.</remarks>
    class function  PageInfoFromPixels(APxW, APxH, APPI: Integer;
      const AOptions: TPrintOptions): TPrintPageInfo;

    /// <summary>문서에 맞는 지면 정보를 만듭니다 — <b>문서가 제 용지를 알면 그것을 씁니다</b>.</summary>
    /// <param name="ADoc">그릴 문서.</param>
    /// <param name="AOptions">여백·제목·워터마크 설정.</param>
    /// <returns>지면 정보. 문서가 용지를 모르면 A4.</returns>
    /// <remarks>
    ///   주의: <b>지면을 우리가 짓는 경로는 전부 이것을 부른다</b>(지금은 PDF 내보내기).
    ///   진입점마다 각자 지면을 지으면 <b>같은 문서가 길에 따라 다른 크기로</b> 나온다.
    ///   주의: 문서는 <see cref="IPrintPaper"/> 를 함께 구현해 용지를 알린다. 구현하지
    ///   않으면 A4 다.
    /// </remarks>
    class function  PageInfoForDoc(const ADoc: IPrintable;
      const AOptions: TPrintOptions): TPrintPageInfo;

    /// <summary>한 쪽의 지면. 문서가 <see cref="IPrintPagePaper"/> 를 구현하면 그 쪽의 용지를 따른다.</summary>
    /// <remarks>미리보기는 프린터의 종이를 그 쪽의 방향으로 돌리고, 내보내기는 그 쪽의 크기를 그대로 쓴다.</remarks>
    class function  PageInfoForPage(const ADoc: IPrintable; const APage: TPrintPageInfo; APageNo: Integer):
      TPrintPageInfo; static;
    /// <summary>문서가 <see cref="IPrintPaper"/> 로 제 용지를 알리면 그 크기(mm).</summary>
    class function  DocPaper(const ADoc: IPrintable; out AWidthMM, AHeightMM: Single): Boolean;

    /// <summary>
    ///   인쇄할 지면 — 현재 프린터의 종이를 문서가 원하는 방향으로 둔 것이다. 프린터의 방향 설정은 그대로 남는다.
    /// </summary>
    /// <remarks>프린터가 없으면 문서의 용지, 그것도 모르면 A4.</remarks>
    class function  PageInfoForPrint(const ADoc: IPrintable;
      const AOptions: TPrintOptions): TPrintPageInfo;

    /// <summary>
    ///   한 페이지를 D2D 오프스크린에 그려 GDI DC 로 blit 한다(인쇄·미리보기 공용).
    /// </summary>
    /// <param name="ADoc">그릴 문서.</param>
    /// <param name="APage">페이지 정보.</param>
    /// <param name="ADC">대상 GDI DC(프린터 DC 또는 화면/비트맵 DC).</param>
    /// <returns>그려서 blit 했으면 True.</returns>
    class function  RenderPageToDC(const ADoc: IPrintable; const APage: TPrintPageInfo;
      ADC: HDC): Boolean; overload;

    /// <summary>
    ///   한 페이지를 <b>지정한 해상도</b>로 그려 GDI DC 로 blit 한다.
    /// </summary>
    /// <param name="ADoc">그릴 문서.</param>
    /// <param name="APage">페이지 정보.</param>
    /// <param name="ADC">대상 GDI DC.</param>
    /// <param name="ARenderPPI">렌더 해상도(DPI). <c>APage.PPI</c> 와 달라도 된다.</param>
    /// <returns>그려서 blit 했으면 True.</returns>
    /// <remarks>
    ///   주의: <b>배치는 해상도에 좌우되지 않는다</b> — 페이지네이션과 그리기는 전부
    ///   <c>PageRect</c>/<c>ContentRect</c> 의 96DPI 논리 단위로 하고, 해상도는 캔버스
    ///   확대에만 쓰인다. 그래서 미리보기를 <b>화면 해상도</b>로 그려도 종이와 배치가 같다.
    ///
    ///   미리보기가 이것을 쓰는 이유: 프린터 해상도(600dpi)로 구워 화면 크기로 줄이면
    ///   6:1 축소가 되는데, D2D 의 비트맵 보간은 <c>LINEAR</c>(2×2 탭)라 가는 획이
    ///   샘플링에서 빠져 <b>글자가 거칠어진다</b>. 화면 크기로 그리면 DirectWrite 가
    ///   그 크기에서 안티에일리어싱하므로 화면 렌더와 같은 선명도가 나온다.
    /// </remarks>
    class function  RenderPageToDC(const ADoc: IPrintable; const APage: TPrintPageInfo;
      ADC: HDC; ARenderPPI: Single): Boolean; overload;
    /// <summary>
    ///   실제로 낼 쪽 번호의 차례 — 범위·매수·한 부씩을 반영한다. 두 인쇄 경로(래스터·벡터)가 같이 쓴다.
    /// </summary>
    /// <param name="ACount">문서의 쪽 수.</param>
    /// <param name="AOptions">범위·매수·한 부씩.</param>
    /// <returns>1 부터 센 쪽 번호의 차례.</returns>
    /// <summary>
    ///   프린터의 물리 용지 정보로 지면을 고친다 — 용지 크기(mm)를 싣고, 여백을 종이 가장자리부터 다시 잡는다.
    /// </summary>
    /// <param name="AInfo">인쇄 가능 영역으로 만든 지면.</param>
    /// <param name="APhysW">종이 폭(장치 px, PHYSICALWIDTH). 0 이면 고치지 않는다.</param>
    /// <param name="APhysH">종이 높이(PHYSICALHEIGHT).</param>
    /// <param name="AOffX">인쇄 가능 영역의 왼쪽 오프셋(PHYSICALOFFSETX).</param>
    /// <param name="AOffY">위쪽 오프셋(PHYSICALOFFSETY).</param>
    /// <param name="APPIX">가로 해상도(LOGPIXELSX).</param>
    /// <param name="APPIY">세로 해상도(LOGPIXELSY).</param>
    /// <param name="AMarginMM">종이 가장자리부터의 여백(mm).</param>
    class procedure ApplyPhysicalPaper(var AInfo: TPrintPageInfo; APhysW, APhysH, AOffX, AOffY,
      APPIX, APPIY: Integer; AMarginMM: Single); static;
    class function  PageSequence(ACount: Integer; const AOptions: TPrintOptions): TArray<Integer>; static;

    /// <summary>문서를 기본 프린터로 인쇄한다.</summary>
    /// <param name="ADoc">인쇄할 문서.</param>
    /// <param name="AOptions">여백·제목.</param>
    /// <returns>인쇄한 페이지 수. 0 이면 인쇄할 것이 없었다.</returns>
    /// <exception cref="Exception">인쇄 실패는 삼키지 않고 호출자에게 전파한다.</exception>
    /// <remarks>
    ///   벡터 백엔드(<see cref="RegisterVectorBackend"/>)가 등록돼 있으면 먼저 시도하고,
    ///   그것이 <b>한 장도 못 냈을 때만</b> 래스터 경로로 내려온다.
    /// </remarks>
    class function  Print(const ADoc: IPrintable; const AOptions: TPrintOptions): Integer;

    /// <summary>래스터 경로로만 인쇄한다(벡터 백엔드를 건너뛴다).</summary>
    /// <param name="ADoc">인쇄할 문서.</param>
    /// <param name="AOptions">여백·제목.</param>
    /// <returns>인쇄한 페이지 수.</returns>
    /// <remarks>두 경로의 출력을 비교할 때 쓴다.</remarks>
    class function  PrintRaster(const ADoc: IPrintable; const AOptions: TPrintOptions): Integer;
  end;

resourcestring
  SPrintPageRenderFailedBeginDrawRejected = '인쇄 페이지 렌더 실패 — BeginDraw 거부';
  SPrintNoPermissionProviderUnverified = '인쇄 권한 구현체가 없어 미인증으로 출력합니다';
  SPrintPermissionDeniedFormat = '인쇄 권한 거부: %s';
  SPrintPermissionQueryFailedFormat = '인쇄 권한 조회 실패 — 미인증으로 처리합니다 (%s: %s)';
  SPrintPolicyWatermarkSetFormat = '정책 워터마크 설정: %s';
  SPrintPolicyWatermarkOverridesJobFormat = '정책 워터마크(%s)가 잡 워터마크(%s)를 대신합니다';


{ ---- SCPrintD2D ---- }


type
  /// <summary>
  ///   프린터 이름으로 XPS 패키지 타깃을 만드는 팩토리. 최하 지원(Windows 10)에 언제나 있다.
  /// </summary>
  /// <remarks>Windows SDK <c>DocumentTarget.h</c> 의 선언을 그대로 옮긴 것이다.</remarks>
  IPrintDocumentPackageTargetFactory = interface(IUnknown)
  ['{d2959bf7-b31b-4a3d-9600-712eb1335ba4}']
    /// <summary>인쇄 잡 하나에 대한 패키지 타깃을 만든다.</summary>
    /// <param name="printerName">프린터 이름.</param>
    /// <param name="jobName">스풀러에 표시될 잡 이름.</param>
    /// <param name="jobOutputStream">파일로 뽑을 때의 출력 스트림. 프린터로 보낼 땐 nil.</param>
    /// <param name="jobPrintTicketStream">인쇄 티켓. 기본 설정을 쓰려면 nil.</param>
    /// <param name="docPackageTarget">만들어진 타깃.</param>
    function CreateDocumentPackageTargetForPrintJob(printerName: PWideChar;
      jobName: PWideChar; const jobOutputStream: IStream;
      const jobPrintTicketStream: IStream;
      out docPackageTarget: IPrintDocumentPackageTarget): HResult; stdcall;
  end;

  /// <summary>
  ///   <c>ID2D1Factory</c> 의 D2D 1.1 확장 — <c>ID2D1Device</c> 생성만 필요해 첫 메서드까지만
  ///   선언한다.
  /// </summary>
  /// <remarks>
  ///   주의: 뒤 메서드를 생략해도 안전한 이유는 <c>CreateDevice</c> 가 vtable 의 <b>첫 확장 슬롯</b>
  ///   이기 때문이다. 뒤에 오는 메서드를 부르려면 그 앞의 것을 모두 선언해야 한다.
  /// </remarks>
  ID2D1Factory1 = interface(ID2D1Factory)
  ['{bb12d362-daee-4b9a-aa1d-14ba401cfa1f}']
    /// <summary>DXGI 디바이스로부터 D2D 디바이스를 만든다.</summary>
    function CreateDevice(const dxgiDevice: IUnknown;
      out d2dDevice: ID2D1Device): HResult; stdcall;
  end;

  /// <summary>
  ///   <c>ID2D1PrintControl</c> 기반 인쇄 실행기.
  /// </summary>
  TD2DPrinter = class
  public
    /// <summary>
    ///   이 환경에서 벡터 D2D 인쇄를 쓸 수 있는지 확인합니다.
    /// </summary>
    /// <returns>D3D11 디바이스·D2D 1.1 팩토리·패키지 타깃 팩토리가 모두 준비되면 True.</returns>
    /// <remarks>
    ///   결과를 캐시하지 않는다 — 초기화 실패는 드라이버 상태에 따라 달라질 수 있고,
    ///   확인 비용(디바이스 1회 생성)이 인쇄 자체에 비하면 무시할 만하다.
    /// </remarks>
    class function IsAvailable: Boolean;

    /// <summary>
    ///   문서를 벡터 D2D 경로로 인쇄합니다.
    /// </summary>
    /// <param name="ADoc">인쇄할 문서.</param>
    /// <param name="AOptions">여백·제목.</param>
    /// <param name="APrinterName">프린터 이름. 빈 문자열이면 현재 기본 프린터.</param>
    /// <returns>인쇄한 페이지 수. 0 이면 인쇄하지 않았다(이 경로를 쓸 수 없거나 내용이 없음).</returns>
    /// <exception cref="Exception">인쇄 중 실패는 삼키지 않고 호출자에게 전파합니다.</exception>
    class function Print(const ADoc: IPrintable; const AOptions: TPrintOptions;
      const APrinterName: string = ''): Integer;

    /// <summary>
    ///   문서를 <b>XPS 파일</b>로 내보냅니다(프린터 없이도 결과를 확인할 수 있습니다).
    /// </summary>
    /// <param name="ADoc">인쇄할 문서.</param>
    /// <param name="AOptions">여백·제목.</param>
    /// <param name="AFileName">저장할 .xps 경로.</param>
    /// <returns>기록한 페이지 수.</returns>
    class function ExportToXps(const ADoc: IPrintable; const AOptions: TPrintOptions;
      const AFileName: string): Integer;
  end;

  /// <summary>
  ///   쪽을 <b>그리기 명령의 목록</b>(<c>ID2D1CommandList</c>)으로 받아 낸다 — 화면·종이와 <b>같은 캔버스</b>
  ///   (<c>TD2DCanvas</c>)로 그리므로 글자 폭·줄바꿈·쪽 나눔이 그대로다.
  /// </summary>
  /// <remarks>
  ///   주의: 벡터 인쇄(<see cref="TD2DPrinter"/>)가 쓰는 것과 같은 길이다. 받은 목록은 <c>Stream</c> 으로 다시
  ///   흘려 다른 형식(PDF: <c>Vcl.PrintPdf</c>)으로 옮긴다.
  ///   주의: D3D11 장치가 없으면(<see cref="IsReady"/> = False) 쓸 수 없다 — 부르는 쪽이 그림 방식으로 내려간다.
  /// </remarks>
  TD2DPageRecorder = class
  private
    FCanvas: TD2DCanvas;
    FContext: ID2D1DeviceContext;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>장치와 컨텍스트가 준비됐는지.</summary>
    function IsReady: Boolean;

    /// <summary>한 쪽을 그려 닫힌 명령 목록으로 돌려준다. 도장(워터마크)까지 얹는다.</summary>
    /// <param name="ADoc">그릴 문서. <c>PreparePrint</c> 는 부르는 쪽이 이미 했어야 한다.</param>
    /// <param name="APage">쪽 정보(<c>PageIndex</c> 포함). 좌표는 96DPI 논리 단위.</param>
    /// <returns>명령 목록. 그리지 못했으면 <c>nil</c>.</returns>
    /// <remarks>주의: 바탕을 칠하지 않는다 — 종이 색은 받는 쪽이 정한다.</remarks>
    function RecordPage(const ADoc: IPrintable; const APage: TPrintPageInfo): ID2D1CommandList;

    /// <summary>명령을 받은 컨텍스트. 목록 속 붓·그림은 이 컨텍스트의 장치에 매여 있다.</summary>
    property Context: ID2D1DeviceContext read FContext;
  end;


implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Log,
  System.DialogOwner,
  Vcl.PrintDialog,
  { PrintConfirmPrinter — 인쇄 직전에 어느 프린터로 보낼지 묻는다 }
  System.Lang,
  Winapi.DXGI,
  Winapi.D3DCommon,
  Vcl.Wic,
  Vcl.Base.Forms,
  Vcl.Forms,
  System.DllLoader;
{$ENDREGION}

{ ---- SCPrint ---- }


type
  { PRINTER_INFO_4W }
  TPrinterInfo4 = record
    pPrinterName: PWideChar;
    pServerName: PWideChar;
    Attributes: DWORD;
  end;
  PPrinterInfo4 = ^TPrinterInfo4;

function GetDefaultPrinterW(pszBuffer: PWideChar; var pcchBuffer: DWORD): BOOL; stdcall;
  external 'winspool.drv' name 'GetDefaultPrinterW';

var
  ThePrinter: TPrinter;

function Printer: TPrinter;
begin
  if not Assigned(ThePrinter) then
    ThePrinter := TPrinter.Create;
  Result := ThePrinter;
end;

function SetPrinter(ANewPrinter: TPrinter): TPrinter;
begin
  Result := ThePrinter;
  ThePrinter := ANewPrinter;
end;

constructor TPrinter.Create;
begin
  inherited Create;
  FPrinterIndex := -1;
end;

destructor TPrinter.Destroy;
begin
  if FPrinting then
    Abort;
  FreeHandle;
  FCanvas.Free;
  if FDevMode <> 0 then
    GlobalFree(FDevMode);
  FFonts.Free;
  FPrinters.Free;
  inherited Destroy;
end;

procedure TPrinter.Refresh;
begin
  FreeAndNil(FFonts);
  FreeAndNil(FPrinters);
  FPrinterIndex := -1;
  FreeHandle;
  if FDevMode <> 0 then
  begin
    GlobalFree(FDevMode);
    FDevMode := 0;
  end;
end;

function TPrinter.GetPrinters: TStrings;
var
  Needed, Returned: DWORD;
begin
  if not Assigned(FPrinters) then
  begin
    FPrinters := TStringList.Create;
    Needed := 0;
    Returned := 0;
    EnumPrintersW(PRINTER_ENUM_LOCAL or PRINTER_ENUM_CONNECTIONS, nil, 4, nil, 0, @Needed, @Returned);
    if Needed > 0 then
    begin
      var Buffer: TBytes;
      SetLength(Buffer, Needed);
      if EnumPrintersW(PRINTER_ENUM_LOCAL or PRINTER_ENUM_CONNECTIONS, nil, 4, @Buffer[0], Needed, @Needed, @Returned) then
      begin
        var Info := PPrinterInfo4(@Buffer[0]);
        for var Index := 0 to Integer(Returned) - 1 do
        begin
          FPrinters.Add(Info^.pPrinterName);
          Inc(Info);
        end;
      end;
    end;
  end;
  Result := FPrinters;
end;

function AddFontName(var ALogFont: TLogFont; var AMetric: TTextMetric; AFontType: Integer;
  AFontNames: Pointer): Integer; stdcall;
begin
  TStrings(AFontNames).Add(PChar(@ALogFont.lfFaceName[0]));
  { go on with the next one }
  Result := 1;
end;

function TPrinter.GetFonts: TStrings;
begin
  if not Assigned(FFonts) then
  begin
    { first: without a printer this raises, and there is no list }
    var DeviceContext := GetHandle;
    FFonts := TStringList.Create;
    EnumFonts(DeviceContext, nil, @AddFontName, Pointer(FFonts));
  end;
  Result := FFonts;
end;

function TPrinter.GetPrinterIndex: Integer;
var
  Name: array[0..511] of WideChar;
  Size: DWORD;
begin
  if FPrinterIndex < 0 then
  begin
    Size := Length(Name);
    if GetDefaultPrinterW(@Name[0], Size) then
      FPrinterIndex := Printers.IndexOf(string(PWideChar(@Name[0])));
    if (FPrinterIndex < 0) and (Printers.Count > 0) then
      FPrinterIndex := 0;
  end;
  Result := FPrinterIndex;
end;

procedure TPrinter.SetPrinterIndex(AValue: Integer);
begin
  if FPrinting then
    raise EPrinter.Create('Printing in progress');
  if (AValue < -1) or (AValue >= Printers.Count) then
    raise EPrinter.Create('Printer index out of range');
  if AValue = -1 then
    AValue := -1;
  FPrinterIndex := AValue;
  FreeAndNil(FFonts);
  FreeHandle;
  if FDevMode <> 0 then
  begin
    GlobalFree(FDevMode);
    FDevMode := 0;
  end;
end;

function TPrinter.GetDeviceName: string;
begin
  var Index := GetPrinterIndex;
  if Index < 0 then
    raise EPrinter.Create('There is no printer');
  Result := Printers[Index];
end;

{ the printer's current settings, from the driver }
procedure TPrinter.LoadDevMode;
var
  PrinterHandle: THandle;
begin
  if FDevMode <> 0 then
    Exit;
  var Device := GetDeviceName;
  if not OpenPrinterW(PWideChar(Device), @PrinterHandle, nil) then
    RaiseLastOSError;
  try
    var Size := DocumentPropertiesW(0, PrinterHandle, PWideChar(Device), nil, nil, 0);
    if Size <= 0 then
      RaiseLastOSError;
    FDevMode := GlobalAlloc(GHND, Size);
    var Mode := PDeviceModeW(GlobalLock(FDevMode));
    try
      DocumentPropertiesW(0, PrinterHandle, PWideChar(Device), Mode, nil, DM_OUT_BUFFER);
    finally
      GlobalUnlock(FDevMode);
    end;
  finally
    ClosePrinter(PrinterHandle);
  end;
end;

function TPrinter.LockDevMode: PDeviceModeW;
begin
  LoadDevMode;
  Result := PDeviceModeW(GlobalLock(FDevMode));
end;

procedure TPrinter.UnlockDevMode;
begin
  GlobalUnlock(FDevMode);
end;

function TPrinter.GetHandle: HDC;
begin
  if FHandle = 0 then
  begin
    var Mode := LockDevMode;
    try
      FHandle := CreateDCW(nil, PWideChar(GetDeviceName), nil, Mode);
    finally
      UnlockDevMode;
    end;
    if FHandle = 0 then
      RaiseLastOSError;
    if Assigned(FCanvas) then
      FCanvas.Handle := FHandle;
  end;
  Result := FHandle;
end;

procedure TPrinter.FreeHandle;
begin
  if FHandle <> 0 then
  begin
    if Assigned(FCanvas) then
      FCanvas.Handle := 0;
    DeleteDC(FHandle);
    FHandle := 0;
  end;
end;

function TPrinter.GetCanvas: TCanvas;
begin
  if not Assigned(FCanvas) then
    FCanvas := TCanvas.Create;
  FCanvas.Handle := GetHandle;
  Result := FCanvas;
end;

procedure TPrinter.BeginDoc;
var
  DocInfo: TDocInfoW;
begin
  if FPrinting then
    raise EPrinter.Create('Printing in progress');
  FAborted := False;
  FPageNumber := 1;
  DocInfo := Default(TDocInfoW);
  DocInfo.cbSize := SizeOf(DocInfo);
  { a job with no name: some drivers and spoolers refuse or mishandle it (the SC original's bug) - as the
    Direct2D path does (PrintD2D), a name always }
  var JobName := FTitle;
  if JobName = '' then
    JobName := 'Document';
  DocInfo.lpszDocName := PWideChar(JobName);
  if FFileName <> '' then
    DocInfo.lpszOutput := PWideChar(FFileName);
  if StartDocW(GetHandle, @DocInfo) <= 0 then
    RaiseLastOSError;
  FPrinting := True;
  StartPage(FHandle);
end;

{ TCustomForm.Print's }
procedure PrintForm(const ATitle: string; const APage: TProc<HDC>);
begin
  var Before := Printer.Title;
  Printer.Title := ATitle;
  try
    Printer.BeginDoc;
    try
      APage(Printer.Handle);
    except
      Printer.Abort;
      raise;
    end;
    Printer.EndDoc;
  finally
    Printer.Title := Before;
  end;
end;

procedure TPrinter.NewPage;
begin
  if not FPrinting then
    raise EPrinter.Create('Not printing');
  EndPage(FHandle);
  StartPage(FHandle);
  Inc(FPageNumber);
  { the device context forgets the selected objects with each page }
  if Assigned(FCanvas) then
  begin
    FCanvas.Handle := 0;
    FCanvas.Handle := FHandle;
  end;
end;

procedure TPrinter.EndDoc;
begin
  if not FPrinting then
    raise EPrinter.Create('Not printing');
  EndPage(FHandle);
  if not FAborted then
    Winapi.Windows.EndDoc(FHandle);
  FPrinting := False;
  FAborted := False;
  FPageNumber := 0;
  FreeHandle;
end;

procedure TPrinter.Abort;
begin
  if not FPrinting then
    raise EPrinter.Create('Not printing');
  AbortDoc(FHandle);
  FAborted := True;
  FPrinting := False;
  FreeHandle;
end;

function TPrinter.GetPageWidth: Integer;
begin
  Result := GetDeviceCaps(GetHandle, HORZRES);
end;

function TPrinter.GetPageHeight: Integer;
begin
  Result := GetDeviceCaps(GetHandle, VERTRES);
end;

function TPrinter.GetOrientation: TPrinterOrientation;
begin
  var Mode := LockDevMode;
  try
    Result := if Mode^.dmOrientation = DMORIENT_LANDSCAPE then poLandscape else poPortrait;
  finally
    UnlockDevMode;
  end;
end;

procedure TPrinter.SetOrientation(AValue: TPrinterOrientation);
begin
  var Mode := LockDevMode;
  try
    Mode^.dmOrientation := if AValue = poLandscape then DMORIENT_LANDSCAPE else DMORIENT_PORTRAIT;
    Mode^.dmFields := Mode^.dmFields or DM_ORIENTATION;
  finally
    UnlockDevMode;
  end;
  FreeHandle;
end;

function TPrinter.GetCopies: Integer;
begin
  var Mode := LockDevMode;
  try
    Result := Mode^.dmCopies;
  finally
    UnlockDevMode;
  end;
end;

procedure TPrinter.SetCopies(AValue: Integer);
begin
  var Mode := LockDevMode;
  try
    Mode^.dmCopies := AValue;
    Mode^.dmFields := Mode^.dmFields or DM_COPIES;
  finally
    UnlockDevMode;
  end;
  FreeHandle;
end;

function TPrinter.GetCapabilities: TPrinterCapabilities;
begin
  Result := [];
  var Mode := LockDevMode;
  try
    if Mode^.dmFields and DM_COPIES <> 0 then Include(Result, pcCopies);
    if Mode^.dmFields and DM_ORIENTATION <> 0 then Include(Result, pcOrientation);
    if Mode^.dmFields and DM_COLLATE <> 0 then Include(Result, pcCollation);
  finally
    UnlockDevMode;
  end;
end;

procedure TPrinter.GetPrinter(ADevice, ADriver, APort: PChar; var ADeviceMode: THandle);
begin
  var Device := GetDeviceName;
  if Assigned(ADevice) then
    StrPLCopy(ADevice, Device, 255);
  if Assigned(ADriver) then
    ADriver^ := #0;
  if Assigned(APort) then
    APort^ := #0;
  LoadDevMode;
  ADeviceMode := FDevMode;
end;

procedure TPrinter.SetPrinter(ADevice, ADriver, APort: PChar; ADeviceMode: THandle);
begin
  var Index := Printers.IndexOf(string(ADevice));
  if Index < 0 then
  begin
    { a printer added since the list was made }
    FreeAndNil(FPrinters);
    Index := Printers.IndexOf(string(ADevice));
    if Index < 0 then
      raise EPrinter.CreateFmt('Unknown printer: %s', [string(ADevice)]);
  end;
  if HGLOBAL(ADeviceMode) = FDevMode then
  begin
    FPrinterIndex := Index;
    FreeHandle;
    Exit;
  end;
  SetPrinterIndex(Index);
  FDevMode := HGLOBAL(ADeviceMode);
end;

function TPrinter.PropertiesDlg(AOwner: HWND): Boolean;
var
  PrinterHandle: THandle;
begin
  var Device := GetDeviceName;
  if not OpenPrinterW(PWideChar(Device), @PrinterHandle, nil) then
    Exit(False);
  try
    if Assigned(Vcl.Base.Forms.Application) then
      Vcl.Base.Forms.Application.ModalStarted;
    try
      var Mode := LockDevMode;
      try
        Result := DocumentPropertiesW(OwnerForDialog(AOwner), PrinterHandle, PWideChar(Device), Mode, Mode,
          DM_IN_BUFFER or DM_OUT_BUFFER or DM_IN_PROMPT) = IDOK;
      finally
        UnlockDevMode;
      end;
    finally
      if Assigned(Vcl.Base.Forms.Application) then
        Vcl.Base.Forms.Application.ModalFinished;
    end;
  finally
    ClosePrinter(PrinterHandle);
  end;
  FreeHandle;
end;


{ ---- SCPrintD2D ---- }


const
  { 워터마크 자동 크기를 잴 때 쓰는 기준 글자 크기 — 이 크기로 한 번 재고 비례로 키운다. }
  CWatermarkRefSize = 100;

  { 기본 인쇄 해상도 — 프린터를 모를 때 지면을 이 해상도의 픽셀로 셈한다. }
  CFallbackPPI = 300;
  CLogicalPPI = 96;

  { 주의: 기본 지면은 <b>A4</b> 다 — 픽셀 수를 박지 않고 공개 상수에서 계산한다.
    (210mm / 25.4 × 300 = 2480.3, 297mm / 25.4 × 300 = 3507.9) }
  CFallbackPageWpx = Round(PAPER_A4_WIDTH_MM / 25.4 * CFallbackPPI);
  CFallbackPageHpx = Round(PAPER_A4_HEIGHT_MM / 25.4 * CFallbackPPI);

{$REGION 'TPrintOptions'}

{$REGION 'TPrintWatermark'}

class function TPrintWatermark.Make(const AText: string): TPrintWatermark;
begin
  Result := Default(TPrintWatermark);
  Result.Text := AText;
  Result.Color := TColors.Gray;
  Result.Opacity := 0.12;
  Result.Angle := -45;
  Result.FontFamily := '';
  Result.FontSize := 0;
  Result.Bold := True;
end;

function TPrintWatermark.IsEmpty: Boolean;
begin
  Result := (Trim(Text) = '') or (Opacity <= 0);
end;

procedure TPrintWatermark.Draw(ACanvas: TCanvasBase; const ARect: TRectF);
begin
  if not Assigned(ACanvas) or IsEmpty or ARect.IsEmpty then
  begin
    Exit;
  end;

  var LFamily := FontFamily;
  if LFamily = '' then
  begin
    LFamily := '맑은 고딕';
  end;

  var LSize := FontSize;
  if LSize <= 0 then
  begin
    { 주의: 기준 크기로 한 번 재서 비례로 키운다 — 지면 크기·문구 길이가 제각각이라 숫자를
      박을 수 없다. 대각선의 3/4 을 채우면 A4 세로·가로 어느 쪽에서도 여백이 남는다. }
    ACanvas.SetFont(LFamily, CWatermarkRefSize, Bold);
    var LRefW := ACanvas.MeasureText(Text).cx;
    if LRefW <= 0 then
    begin
      Exit;
    end;

    var LDiag := Sqrt(Sqr(ARect.Width) + Sqr(ARect.Height));
    LSize := CWatermarkRefSize * (LDiag * 0.75) / LRefW;
  end;

  LSize := Min(Max(LSize, 6), 400);
  ACanvas.SetFont(LFamily, LSize, Bold);

  var LExtent := ACanvas.MeasureText(Text);

  { 회전 고정점을 되잡는다 — 글자 덩어리의 가운데는 고정점에서 (0, 높이/2) 아래에 있고,
    각 θ 로 돌면 그 점이 (-h/2·sinθ, h/2·cosθ) 로 간다. 그만큼 빼면 가운데가 지면
    한가운데에 놓인다. }
  var LRad := DegToRad(Angle);
  var LHalfH := LExtent.cy * 0.5;
  var LCenter := ARect.CenterPoint;

  ACanvas.DrawText(Text, LCenter.X + LHalfH * Sin(LRad), LCenter.Y - LHalfH * Cos(LRad),
    ToArgb(Color, Min(Max(Opacity, 0), 1)), taCenter, Angle);
end;

{$ENDREGION}

class function TPrintOptions.Default: TPrintOptions;
begin
  Result.MarginMM := 12.7;   { 0.5 inch }
  Result.ConfirmPrinter := True;
  { 주의: <c>Default(TPrintWatermark)</c> 로 적을 수 없다 — 이 메서드 이름이 <c>Default</c> 라
    컴파일러가 내장 함수 대신 <b>자기 자신</b>으로 해석한다(E2034). 빈 문구로 만든다. }
  Result.Watermark := TPrintWatermark.Make('');
  Result.Title := '';
  Result.FromPage := 0;
  Result.ToPage := 0;
  Result.PageSet := psAll;
  Result.CurrentPage := 0;
  Result.Copies := 1;
  Result.Collate := True;
  Result.InkLevel := 100;
  Result.ExportOptions := [];
end;

function TPrintOptions.InPageSet(APageNo: Integer): Boolean;
begin
  case PageSet of
    psOdd: Result := Odd(APageNo);
    psEven: Result := not Odd(APageNo);
  else
    Result := True;
  end;
end;

{$ENDREGION}

{$REGION 'TPrintJob'}

class function TPrintJob.PageInfoFromDC(ADC: HDC;
  const AOptions: TPrintOptions): TPrintPageInfo;
begin
  var LPxW := CFallbackPageWpx;
  var LPxH := CFallbackPageHpx;
  var LPPI := CFallbackPPI;

  if ADC <> 0 then
  begin
    LPxW := Winapi.Windows.GetDeviceCaps(ADC, HORZRES);
    LPxH := Winapi.Windows.GetDeviceCaps(ADC, VERTRES);
    LPPI := Winapi.Windows.GetDeviceCaps(ADC, LOGPIXELSY);

    { 주의: 가로·세로 해상도가 다른 프린터가 있다 — 한 해상도(세로)로 환산하므로 가로 픽셀을 세로 해상도로 맞춘다. }
    var LPPIX := Winapi.Windows.GetDeviceCaps(ADC, LOGPIXELSX);
    if (LPPIX > 0) and (LPPI > 0) and (LPPIX <> LPPI) then
    begin
      LPxW := Round(LPxW * LPPI / LPPIX);
    end;
  end;

  Result := BuildPageInfo(LPxW, LPxH, LPPI, AOptions);

  if ADC <> 0 then
  begin
    ApplyPhysicalPaper(Result,
      Winapi.Windows.GetDeviceCaps(ADC, PHYSICALWIDTH), Winapi.Windows.GetDeviceCaps(ADC, PHYSICALHEIGHT),
      Winapi.Windows.GetDeviceCaps(ADC, PHYSICALOFFSETX), Winapi.Windows.GetDeviceCaps(ADC, PHYSICALOFFSETY),
      Winapi.Windows.GetDeviceCaps(ADC, LOGPIXELSX), LPPI, AOptions.MarginMM);
  end;
end;

class procedure TPrintJob.ApplyPhysicalPaper(var AInfo: TPrintPageInfo; APhysW, APhysH, AOffX, AOffY,
  APPIX, APPIY: Integer; AMarginMM: Single);
begin
  { 화면·메타파일처럼 종이가 없는 장치는 0 을 돌려준다 — 그때는 지면 = 종이다. }
  if (APhysW <= 0) or (APhysH <= 0) or (APPIX <= 0) or (APPIY <= 0) then
  begin
    Exit;
  end;

  AInfo.PaperWidthMM := APhysW / APPIX * 25.4;
  AInfo.PaperHeightMM := APhysH / APPIY * 25.4;

  { 주의: 여백은 <b>종이 가장자리</b>부터 잰다 — 그리는 원점은 인쇄 가능 영역의 모서리라, 지면 기준으로 여백을 빼면 실제
    종이 여백이 하드웨어 여백(대개 4mm 남짓)만큼 더 커졌다. 하드웨어 여백보다 작은 여백은 인쇄 가능 영역의 끝까지다. }
  var LMargin := Max(0, AMarginMM) / 25.4 * CLogicalPPI;
  var LOffX := AOffX * CLogicalPPI / APPIX;
  var LOffY := AOffY * CLogicalPPI / APPIY;
  var LPaperW := APhysW * CLogicalPPI / APPIX;
  var LPaperH := APhysH * CLogicalPPI / APPIY;
  LMargin := Min(LMargin, Min(LPaperW, LPaperH) / 3);

  var LPage := AInfo.PageRect;
  AInfo.ContentRect := RectF(
    Max(LPage.Left, LMargin - LOffX),
    Max(LPage.Top, LMargin - LOffY),
    Min(LPage.Right, LPaperW - LMargin - LOffX),
    Min(LPage.Bottom, LPaperH - LMargin - LOffY));
end;

class function TPrintJob.PageInfoFromPixels(APxW, APxH, APPI: Integer;
  const AOptions: TPrintOptions): TPrintPageInfo;
begin
  { BuildPageInfo 가 0 이하를 A4·기본 해상도로 되돌린다 — 판정을 한 곳에만 둔다. }
  Result := BuildPageInfo(APxW, APxH, APPI, AOptions);
end;

class function TPrintJob.PageInfoFromPaperMM(AWidthMM, AHeightMM: Single;
  const AOptions: TPrintOptions; APPI: Integer): TPrintPageInfo;
begin
  var LPPI := APPI;
  if LPPI <= 0 then
  begin
    LPPI := CFallbackPPI;
  end;

  var LW := AWidthMM;
  var LH := AHeightMM;
  if (LW <= 0) or (LH <= 0) then
  begin
    LW := PAPER_A4_WIDTH_MM;
    LH := PAPER_A4_HEIGHT_MM;
  end;

  Result := BuildPageInfo(Round(LW / 25.4 * LPPI), Round(LH / 25.4 * LPPI), LPPI, AOptions);
end;

class function TPrintJob.DocPaper(const ADoc: IPrintable; out AWidthMM, AHeightMM: Single): Boolean;
var
  LPaper: IPrintPaper;
begin
  AWidthMM := 0;
  AHeightMM := 0;
  Result := Assigned(ADoc) and Supports(ADoc, IPrintPaper, LPaper) and LPaper.GetPaperSizeMM(AWidthMM, AHeightMM) and
    (AWidthMM > 0) and (AHeightMM > 0);
end;

type
  { the printer turned the way a document wants, until TurnBack }
  TPrinterTurn = record
    Turned: Boolean;
    Before, Wanted: TPrinterOrientation;
    procedure Turn(const ADoc: IPrintable);
    procedure TurnBack;
  end;

procedure TPrinterTurn.Turn(const ADoc: IPrintable);
var
  LWidthMM, LHeightMM: Single;
begin
  Turned := False;
  if not TPrintJob.DocPaper(ADoc, LWidthMM, LHeightMM) or (Vcl.Printers.Printer.Printers.Count = 0) then
  begin
    Exit;
  end;

  try
    Wanted := if LWidthMM > LHeightMM then poLandscape else poPortrait;
    Before := Vcl.Printers.Printer.Orientation;
    if Before <> Wanted then
    begin
      Vcl.Printers.Printer.Orientation := Wanted;
      Turned := True;
    end;
  except
    { a printer that cannot be asked: the page as it is (PageInfoFromPrinter falls back the same way) }
    on EPrinter do;
  end;
end;

procedure TPrinterTurn.TurnBack;
begin
  { changed since (the printer's own dialog): the user's choice stays }
  if Turned and (Vcl.Printers.Printer.Orientation = Wanted) then
  begin
    Vcl.Printers.Printer.Orientation := Before;
  end;
  Turned := False;
end;

class function TPrintJob.PageInfoForPrint(const ADoc: IPrintable;
  const AOptions: TPrintOptions): TPrintPageInfo;
var
  LTurn: TPrinterTurn;
begin
  if Vcl.Printers.Printer.Printers.Count = 0 then
  begin
    Exit(PageInfoForDoc(ADoc, AOptions));
  end;

  LTurn.Turn(ADoc);
  try
    Result := PageInfoFromPrinter(AOptions);
  finally
    LTurn.TurnBack;
  end;
end;

class function TPrintJob.PageInfoForDoc(const ADoc: IPrintable;
  const AOptions: TPrintOptions): TPrintPageInfo;
var
  LWidthMM: Single;
  LHeightMM: Single;
begin
  { 문서가 제 용지를 알면 그것이 이긴다. 모르면 A4. }
  if DocPaper(ADoc, LWidthMM, LHeightMM) then
  begin
    Result := PageInfoFromPaperMM(LWidthMM, LHeightMM, AOptions);

    Exit;
  end;

  Result := PageInfoFromPaperMM(PAPER_A4_WIDTH_MM, PAPER_A4_HEIGHT_MM, AOptions);
end;

class function TPrintJob.PageInfoForPage(const ADoc: IPrintable; const APage: TPrintPageInfo; APageNo: Integer):
  TPrintPageInfo;
var
  LPaper: IPrintPagePaper;
  LWidthMM, LHeightMM: Single;
begin
  Result := APage;
  Result.PageIndex := APageNo;
  if not Supports(ADoc, IPrintPagePaper, LPaper) or not LPaper.GetPageSizeMM(APageNo, LWidthMM, LHeightMM) or
    (LWidthMM <= 0) or (LHeightMM <= 0) then
  begin
    Exit;
  end;

  var LMargins := RectF(APage.ContentRect.Left - APage.PageRect.Left, APage.ContentRect.Top - APage.PageRect.Top,
    APage.PageRect.Right - APage.ContentRect.Right, APage.PageRect.Bottom - APage.ContentRect.Bottom);
  if APage.Purpose = ppExport then
  begin
    Result.PageRect := RectF(0, 0, LWidthMM / 25.4 * CLogicalPPI, LHeightMM / 25.4 * CLogicalPPI);
  end
  else
  begin
    if (LWidthMM > LHeightMM) = (APage.PageRect.Width > APage.PageRect.Height) then
    begin
      Exit;
    end;
    Result.PageRect := RectF(0, 0, APage.PageRect.Height, APage.PageRect.Width);
    LMargins := RectF(LMargins.Top, LMargins.Left, LMargins.Bottom, LMargins.Right);
    LWidthMM := APage.PaperHeightMM;
    LHeightMM := APage.PaperWidthMM;
  end;

  Result.ContentRect := RectF(LMargins.Left, LMargins.Top, Result.PageRect.Right - LMargins.Right,
    Result.PageRect.Bottom - LMargins.Bottom);
  if APage.PaperWidthMM > 0 then
  begin
    Result.PaperWidthMM := LWidthMM;
    Result.PaperHeightMM := LHeightMM;
  end;
end;

class function TPrintJob.PageInfoFromPrinter(const AOptions: TPrintOptions): TPrintPageInfo;
begin
  var LPxW := CFallbackPageWpx;
  var LPxH := CFallbackPageHpx;
  var LPPI := CFallbackPPI;

  try
    if Vcl.Printers.Printer.Printers.Count > 0 then
    begin
      LPxW := Vcl.Printers.Printer.PageWidth;
      LPxH := Vcl.Printers.Printer.PageHeight;
      LPPI := Winapi.Windows.GetDeviceCaps(Vcl.Printers.Printer.Handle, LOGPIXELSY);
    end;
  except
    { 프린터 조회 실패가 미리보기를 막을 이유는 없다 — 가정 지면으로 계속한다. }
  end;

  Result := BuildPageInfo(LPxW, LPxH, LPPI, AOptions);
end;

{ 장치 픽셀·해상도에서 지면 정보를 만든다 — 프린터에서 읽든 DC 에서 읽든 <b>여기</b>서
  같은 규칙으로 계산한다(여백 환산·1/3 제한·워터마크 정책). }
class function TPrintJob.BuildPageInfo(APxW, APxH, APPI: Integer;
  const AOptions: TPrintOptions): TPrintPageInfo;
begin
  Result := Default(TPrintPageInfo);

  var LPxW := APxW;
  var LPxH := APxH;
  var LPPI := APPI;

  if (LPxW <= 0) or (LPxH <= 0) then
  begin
    LPxW := CFallbackPageWpx;
    LPxH := CFallbackPageHpx;
  end;

  if LPPI <= 0 then
  begin
    LPPI := CFallbackPPI;
  end;

  { 주의: 장치 픽셀을 96DPI 논리 단위로 환산해 넘긴다 — 컨트롤은 화면에 그릴 때와 같은
    좌표계로 그리면 되고, 확대는 캔버스(TD2DBitmapCanvas 의 Dpi)가 맡는다. }
  var LLogW := LPxW * CLogicalPPI / LPPI;
  var LLogH := LPxH * CLogicalPPI / LPPI;

  { 여백(mm) → 논리 단위. 1 inch = 25.4mm = 96 논리 px. }
  var LMargin := Max(0, AOptions.MarginMM) / 25.4 * CLogicalPPI;

  { 여백이 지면을 삼키면 아무것도 그릴 수 없다 — 지면의 1/3 로 제한한다. }
  LMargin := Min(LMargin, Min(LLogW, LLogH) / 3);

  Result.PageIndex := 1;
  Result.PageCount := 0;
  Result.PPI := LPPI;
  Result.Title := AOptions.Title;
  Result.InkLevel := AOptions.InkLevel;
  { 주의: 지면 정보에 실어 보낸다 — 그리는 쪽(RenderPageToDC)은 잡 설정을 받지 않는다.
    정책이 세워져 있으면 그것이 이긴다(EffectiveWatermark). }
  Result.Watermark := EffectiveWatermark(AOptions);
  Result.PageRect := RectF(0, 0, LLogW, LLogH);
  Result.ContentRect := RectF(LMargin, LMargin, LLogW - LMargin, LLogH - LMargin);
end;

class function TPrintJob.RenderPageToDC(const ADoc: IPrintable;
  const APage: TPrintPageInfo; ADC: HDC): Boolean;
begin
  Result := RenderPageToDC(ADoc, APage, ADC, APage.PPI);
end;

class function TPrintJob.RenderPageToDC(const ADoc: IPrintable;
  const APage: TPrintPageInfo; ADC: HDC; ARenderPPI: Single): Boolean;
begin
  Result := False;

  if not Assigned(ADoc) or (ADC = 0) or (ARenderPPI <= 0) then
  begin
    Exit;
  end;

  var LScale := ARenderPPI / CLogicalPPI;
  var LPxW := Max(1, Round(APage.PageRect.Width * LScale));
  var LPxH := Max(1, Round(APage.PageRect.Height * LScale));

  { 주의: 캔버스는 장치 픽셀 크기로 만들되 Dpi 를 함께 준다 — 그러면 그리기는 논리 좌표
    그대로이고 D2D 가 알아서 확대해 렌더한다(텍스트도 벡터 품질로 커진다). }
  var LCanvas := TD2DBitmapCanvas.Create(LPxW, LPxH, ARenderPPI);
  try
    if APage.Purpose <> ppExport then
    begin
      LCanvas.InkLevel := APage.InkLevel;
    end;

    if not LCanvas.BeginDraw then
    begin
      TLog.Instance.Warn(SRes(@SPrintPageRenderFailedBeginDrawRejected), 'PRINT');

      Exit;
    end;

    try
      { 종이는 흰색에서 시작한다. 투명으로 두면 프린터 DC 에 blit 할 때 배경이 검게 나온다. }
      LCanvas.Clear(TColorArgb.FromARGB($FF, $FF, $FF, $FF));
      ADoc.PrintPage(LCanvas, APage);

      { 주의: 문서를 그린 <b>뒤</b>에 얹는다 — 먼저 그리면 본문에 덮여 보이지 않는다.
        여백을 뺀 안쪽이 아니라 <b>지면 전체</b> 한가운데에 놓는다. }
      APage.Watermark.Draw(LCanvas, APage.PageRect);
    finally
      LCanvas.EndDraw;
    end;

    LCanvas.BlitToDC(ADC);
    Result := True;
  finally
    LCanvas.Free;
  end;
end;

{$REGION 'TPrintGrant'}

class function TPrintGrant.Allow: TPrintGrant;
begin
  Result.Granted := True;
  Result.Reason := '';
end;

class function TPrintGrant.Deny(const AReason: string): TPrintGrant;
begin
  Result.Granted := False;
  Result.Reason := AReason;
end;

{$ENDREGION}

class procedure TPrintJob.RegisterAuthority(const AAuthority: IPrintAuthority);
begin
  FAuthority := AAuthority;

  if Assigned(AAuthority) then
  begin
    FRequireAuthorization := True;
  end;

  ResetAuthorization;
end;

class procedure TPrintJob.ResetAuthorization;
begin
  FGrantChecked := False;
  FGrantResult := False;
end;

class function TPrintJob.IsPrintAuthorized(const ATitle: string): Boolean;
begin
  if FGrantChecked then
  begin
    Result := FGrantResult;

    Exit;
  end;

  FGrantChecked := True;
  FGrantResult := False;

  { 주의: 구현체가 없으면 거부다. 라이선스가 유효하고 권한 서버를 쓰기로 설정된 앱만
    등록하므로, 그 밖의 모든 경우가 여기로 떨어진다. }
  if not Assigned(FAuthority) then
  begin
    TLog.Instance.Info(SRes(@SPrintNoPermissionProviderUnverified), 'PRINT');
    Result := False;

    Exit;
  end;

  try
    var LGrant := FAuthority.AcquirePrintGrant(ATitle);
    FGrantResult := LGrant.Granted;

    if not FGrantResult then
    begin
      TLog.Instance.Warn(SRes(@SPrintPermissionDeniedFormat, [LGrant.Reason]), 'PRINT');
    end;
  except
    on E: Exception do
    begin
      { 주의: 권한 서버가 죽었을 때 통과시키지 않는다 — 그것이 곧 우회 수단이 된다.
        예외는 삼키되(인쇄 자체는 계속된다) 반드시 남긴다. }
      FGrantResult := False;
      TLog.Instance.Error(SRes(@SPrintPermissionQueryFailedFormat, [E.ClassName, E.Message]), 'PRINT');
    end;
  end;

  Result := FGrantResult;
end;

class function TPrintJob.GetPolicyWatermark: TPrintWatermark;
begin
  Result := FPolicyWatermark;
end;

class procedure TPrintJob.SetPolicyWatermark(const AValue: TPrintWatermark);
begin
  FPolicyWatermark := AValue;

  if not FPolicyWatermark.IsEmpty then
  begin
    TLog.Instance.Info(SRes(@SPrintPolicyWatermarkSetFormat, [FPolicyWatermark.Text]), 'PRINT');
  end;
end;

class function TPrintJob.EffectiveWatermark(const AOptions: TPrintOptions): TPrintWatermark;
begin
  { 주의: 순서는 <b>미인증 > 정책 > 상태</b>다. 권한 없이 나가는 종이는 다른 무엇보다 먼저
    표시돼야 하므로, 기관 정책이 세워져 있어도 이것이 이긴다.
    주의: 검사는 옵트인이다(RequireAuthorization) — 켜지 않은 앱에는 묻지도 찍지도 않는다. }
  if FRequireAuthorization and not IsPrintAuthorized(AOptions.Title) then
  begin
    Result := TPrintWatermark.Make(PRINT_UNAUTHORIZED_MARK);
    { 기관 도장보다 눈에 띄어야 한다 — 못 보고 넘기면 표시한 뜻이 없다. }
    Result.Opacity := 0.18;

    Exit;
  end;

  if FPolicyWatermark.IsEmpty then
  begin
    Result := AOptions.Watermark;

    Exit;
  end;

  { 주의: 정책이 이긴다 — 겹쳐 찍으면 둘 다 못 읽는다. 사용자가 고른 도장이 밀려난 것은
    조용히 넘기지 않는다(왜 '초안' 이 안 찍혔는지 추적할 수 있어야 한다). }
  if not AOptions.Watermark.IsEmpty then
  begin
    TLog.Instance.Warn(SRes(@SPrintPolicyWatermarkOverridesJobFormat, [FPolicyWatermark.Text, AOptions.Watermark.Text]), 'PRINT');
  end;

  Result := FPolicyWatermark;
end;

class procedure TPrintJob.RegisterVectorBackend(ABackend: TPrintBackend);
begin
  FVectorBackend := ABackend;
end;

class function TPrintJob.PageSequence(ACount: Integer; const AOptions: TPrintOptions): TArray<Integer>;
begin
  Result := nil;

  var LFrom := Max(1, AOptions.FromPage);
  var LTo := ACount;
  if (AOptions.ToPage > 0) and (AOptions.ToPage < LTo) then
  begin
    LTo := AOptions.ToPage;
  end;

  if LFrom > LTo then
  begin
    Exit;
  end;

  var LPages: TArray<Integer> := nil;
  for var P := LFrom to LTo do
  begin
    if AOptions.InPageSet(P) then
    begin
      LPages := LPages + [P];
    end;
  end;

  var LCopies := Max(1, AOptions.Copies);
  if AOptions.Collate then
  begin
    for var C := 1 to LCopies do
    begin
      Result := Result + LPages;
    end;
  end
  else
  begin
    for var P in LPages do
    begin
      for var C := 1 to LCopies do
      begin
        Result := Result + [P];
      end;
    end;
  end;
end;

class function TPrintJob.Print(const ADoc: IPrintable; const AOptions: TPrintOptions): Integer;
var
  LTurn: TPrinterTurn;
begin
  Result := 0;
  var LOptions := AOptions;

  { the document's direction for the whole job, the dialog included; the printer's own setting comes back after }
  LTurn.Turn(ADoc);
  try
    { 주의: 그리기보다 <b>먼저</b> 묻는다 — 취소할 사람에게 인쇄를 시키지 않는다. 훅이 프린터를 바꿀 수 있으므로 지면
      정보(PageInfoFromPrinter)는 그 뒤에 다시 읽는다. 대화상자의 「끝」 칸을 채우려고 지금 프린터로 쪽 수만 미리 센다.
      주의: 대화상자에서 고른 범위·매수·한 부씩을 옵션으로 옮긴다 — 옮기지 않으면 「2~3쪽, 5부」 를 골라도 전체가 1부 나갔다. }
    if LOptions.ConfirmPrinter then
    begin
      var LMaxPage := 0;
      if Assigned(ADoc) then
      begin
        LMaxPage := Max(0, ADoc.PreparePrint(PageInfoFromPrinter(LOptions)));
      end;

      var LChoice: TPrintResult;
      var LPrinterBefore := Vcl.Printers.Printer.PrinterIndex;
      { the page looked at may be beyond the last one on this printer's paper }
      var LCurrentPage := if LOptions.CurrentPage <= LMaxPage then LOptions.CurrentPage else 0;
      if not PrintConfirmPrinter(LMaxPage, LChoice, LOptions.InkLevel, LCurrentPage, LOptions.PageSet) then
      begin
        Exit;
      end;

      { another printer has its own settings }
      if Vcl.Printers.Printer.PrinterIndex <> LPrinterBefore then
      begin
        LTurn.Turn(ADoc);
      end;

      LOptions.Copies := Max(1, LChoice.Copies);
      LOptions.Collate := LChoice.Collate;
      LOptions.InkLevel := LChoice.InkLevel;
      LOptions.PageSet := LChoice.PageSet;
      if LChoice.Range in [prPageRange, prCurrentPage] then
      begin
        LOptions.FromPage := LChoice.PageFrom;
        LOptions.ToPage := LChoice.PageTo;
      end;
    end;

    if Assigned(FVectorBackend) then
    begin
      { 주의: 한 장이라도 나갔으면 되돌릴 수 없다 — 0(아무것도 못 냄)일 때만 래스터로 내려간다.
        백엔드가 예외를 던지면 그대로 전파한다(조용히 두 번 인쇄하는 것보다 낫다). }
      Result := FVectorBackend(ADoc, LOptions);
      if Result > 0 then
      begin
        Exit;
      end;
    end;

    Result := PrintRaster(ADoc, LOptions);
  finally
    LTurn.TurnBack;
  end;
end;

class function TPrintJob.PrintRaster(const ADoc: IPrintable;
  const AOptions: TPrintOptions): Integer;
begin
  Result := 0;

  if not Assigned(ADoc) then
  begin
    Exit;
  end;

  var LPage := PageInfoFromPrinter(AOptions);
  var LCount := ADoc.PreparePrint(LPage);
  if LCount <= 0 then
  begin
    Exit;
  end;

  LPage.PageCount := LCount;

  var LSequence := PageSequence(LCount, AOptions);
  if Length(LSequence) = 0 then
  begin
    Exit;
  end;

  { the job's name in the spooler: the document's title (before: Printer.Title was never set here) }
  Vcl.Printers.Printer.Title := AOptions.Title;
  Vcl.Printers.Printer.BeginDoc;
  try
    for var I := 0 to High(LSequence) do
    begin
      if I > 0 then
      begin
        Vcl.Printers.Printer.NewPage;
      end;

      LPage.PageIndex := LSequence[I];
      RenderPageToDC(ADoc, LPage, Vcl.Printers.Printer.Canvas.Handle);
    end;

    Vcl.Printers.Printer.EndDoc;
    Result := Length(LSequence);
  except
    { 인쇄 실패 — 작업을 중단하고 그대로 전파한다(예외를 삼키지 않는다). }
    Vcl.Printers.Printer.Abort;
    raise;
  end;
end;

{$ENDREGION}


{ ---- Vcl.Printers ---- }


// 주의: <b>Winapi.D3D11 을 uses 하지 않는다</b> — 대신 여기서 쓰는 것만 직접 선언한다.
//
// 그 유닛의 C++ 헤더가 RAD Studio 12.3 에서 <b>단독으로도 깨져 있다</b>(오류 20건).
// Embarcadero 가 자기네 SDK 헤더 D3D11.h 3행에 `#define D3D11_NO_HELPERS` 를 박아 놓고도
// Winapi.D3D11.hpp 는 그 헬퍼 타입(CD3D11_DEFAULT)을 계속 참조하고, D3D11CreateDevice 를
// SDK 와 다른 타입으로 다시 선언하며, 매크로인 MAKE_HRESULT 를 함수로 선언한다.
// 우리 쪽에서 include 순서나 매크로로 우회할 수 없다.
//
// 그런데 이 유닛이 그 하나 때문에 <b>FBControls 패키지 전체의 C++ 헤더를 못 쓰게</b> 만들었다 —
// 패키지 헤더는 링크되는 유닛을 전부 모으므로 implementation uses 여도 빠지지 않는다.
//
// 여기서 필요한 것은 디바이스 인터페이스 둘과 생성 함수 하나뿐이고, 두 인터페이스는
// <b>메서드를 하나도 부르지 않는다</b>(QueryInterface 로 IDXGIDevice 를 얻는 데만 쓴다).
// 그래서 본문 없는 인터페이스로 충분하다. GUID·시그니처는 RTL 의 Winapi.D3D11.pas 원문과 같다.
//
// 주의: 선언을 <b>implementation 절</b>에 둔다 — interface 절에 두면 그대로 .hpp 로 나가
//   같은 문제를 우리 손으로 다시 만든다.
type
  ID3D11Device = interface(IUnknown)
    ['{DB6F6DDB-AC77-4E88-8253-819DF9BBF140}']
  end;

  ID3D11DeviceContext = interface(IUnknown)
    ['{C0BFA96C-E089-44FB-8EAF-26F8796190DA}']
  end;

const
  D3D11_SDK_VERSION = 7;
  D3D11_CREATE_DEVICE_BGRA_SUPPORT = $20;

function D3D11CreateDevice(pAdapter: IDXGIAdapter; DriverType: D3D_DRIVER_TYPE;
  Software: HMODULE; Flags: UINT; const pFeatureLevels: PD3D_FEATURE_LEVEL;
  FeatureLevels: UINT; SDKVersion: UINT; out ppDevice: ID3D11Device;
  out pFeatureLevel: D3D_FEATURE_LEVEL;
  out ppImmediateContext: ID3D11DeviceContext): HRESULT; stdcall;
{ 주의: delayed 는 플랫폼 전용 지시어라 컴파일러가 W1002 를 낸다 — 이 유닛은 Windows
  DLL 래퍼이므로 <b>의도한 것</b>이고 고칠 것이 없다. DLL 이 없어도 앱이 뜨게 하려고
  일부러 지연 로드를 쓴다.
  주의: 유닛 전체가 아니라 <b>이 선언 구간만</b> 끈다 — 여기서 나는 다른 플랫폼 경고까지
  덮으면 그것을 놓친다. 끄지 않으면 이 한 가지가 저장소 전체 경고의 대부분이 되어
  나머지를 가린다. }
{$WARN SYMBOL_PLATFORM OFF}
  external 'd3d11.dll' delayed;
{$WARN SYMBOL_PLATFORM ON}

const
  { Windows SDK DocumentTarget.h — PrintDocumentPackageTargetFactory 코클래스. }
  CLSID_PrintDocumentPackageTargetFactory: TGUID = '{348ef17d-6c81-4982-92b4-ee188a43867a}';

  { 지원하지 않는 D2D 명령을 래스터로 떨어뜨릴 때의 해상도. 150 이 D2D 기본값이고,
    벡터로 번역되지 않는 것(그림자 이펙트 등)에만 적용된다. }
  CRasterDPI = 300.0;

  { Windows SDK d2d1_1.h — D2D1_COLOR_SPACE 는 Vcl.Direct2D 에 값이 없어 여기서 정의한다. }
  D2D1_COLOR_SPACE_SRGB = D2D1_COLOR_SPACE(1);

{ 파일 기반 IStream — XPS 파일 내보내기용. }
function SHCreateStreamOnFileW(pszFile: PWideChar; grfMode: DWORD;
  out ppstm: IStream): HRESULT; stdcall; external 'shlwapi.dll' name 'SHCreateStreamOnFileW';

{ 인쇄용 WIC 팩토리 — ID2D1PrintControl 이 폰트·이미지 인코딩에 쓴다. 프로세스 공용
  팩토리(TWic)를 쓴다 — 따로 들고 있으면 종료 순서 함정(Vcl.Wic 의 ReleaseFactoryAtExit)을
  제각각 다시 밟는다. }
function PrintWicFactory: IWICImagingFactory;
begin
  Result := TWic.Factory;
  if Result = nil then
  begin
    { S_FALSE(이미 초기화)·RPC_E_CHANGED_MODE(다른 모델) 모두 진행 가능 — 결과를 보지 않는다.
      주의: TWic 은 실패를 기억하므로 초기화 뒤 한 번 풀고 다시 묻는다. }
    CoInitializeEx(nil, COINIT_APARTMENTTHREADED);
    TWic.Release;
    Result := TWic.Factory;
  end;
end;

type
  /// <summary>
  ///   <c>ID2D1DeviceContext</c> 를 표면으로 삼는 캔버스. 명령을 커맨드 리스트에 담기 위한
  ///   것이라 표면을 <b>스스로 만들지 않고</b> 바깥에서 받은 것을 붙이기만 한다.
  /// </summary>
  TD2DPrintCanvas = class(TD2DCanvas)
  private
    FContext: ID2D1DeviceContext;
  protected
    /// <summary>바깥에서 받은 디바이스 컨텍스트를 그대로 연결한다.</summary>
    procedure CreateTargetResources; override;
  public
    /// <summary>인쇄용 캔버스를 만든다.</summary>
    /// <param name="AContext">그리기를 받을 디바이스 컨텍스트.</param>
    constructor Create(const AContext: ID2D1DeviceContext); reintroduce;

    /// <summary>표면이 이미 준비돼 있으므로 곧바로 프레임을 연다.</summary>
    function  BeginDraw: Boolean; override;
  end;

{$REGION 'TD2DPrintCanvas'}

constructor TD2DPrintCanvas.Create(const AContext: ID2D1DeviceContext);
begin
  inherited Create;

  FContext := AContext;
end;

procedure TD2DPrintCanvas.CreateTargetResources;
begin
  if FContext <> nil then
  begin
    AttachTarget(FContext);
  end;
end;

function TD2DPrintCanvas.BeginDraw: Boolean;
begin
  if CurrentTarget = nil then
  begin
    RecreateRenderTarget;
  end;

  Bound := CurrentTarget <> nil;
  Result := inherited BeginDraw;
end;

{$ENDREGION}

{$REGION 'D2D 디바이스 준비'}

{ D3D11 → DXGI → D2D 디바이스 사슬. 하드웨어가 없거나 BGRA 를 못 하면 WARP(소프트웨어)로
  한 번 더 시도한다 — 원격 데스크톱·가상 머신에서 흔한 경우다. 실패하면 nil. }
function CreateD2DPrintDevice: ID2D1Device;

  function TryCreate(ADriver: D3D_DRIVER_TYPE): ID3D11Device;
  begin
    Result := nil;

    var LLevel: D3D_FEATURE_LEVEL;
    var LImmediate: ID3D11DeviceContext;
    var LDevice: ID3D11Device;

    { 주의: BGRA_SUPPORT 가 없으면 D2D 가 이 디바이스를 거부한다 — D2D 는 BGRA 표면만 쓴다. }
    if Succeeded(D3D11CreateDevice(nil, ADriver, 0, D3D11_CREATE_DEVICE_BGRA_SUPPORT,
      nil, 0, D3D11_SDK_VERSION, LDevice, LLevel, LImmediate)) then
    begin
      Result := LDevice;
    end;
  end;

begin
  Result := nil;

  var LD3D := TryCreate(D3D_DRIVER_TYPE_HARDWARE);
  if LD3D = nil then
  begin
    LD3D := TryCreate(D3D_DRIVER_TYPE_WARP);
  end;

  if LD3D = nil then
  begin
    TLog.Instance.Warn('D3D11 디바이스 생성 실패 — 벡터 인쇄를 쓸 수 없다', 'PRINT');

    Exit;
  end;

  var LDxgi: IDXGIDevice;
  if not Supports(LD3D, IDXGIDevice, LDxgi) then
  begin
    TLog.Instance.Warn('IDXGIDevice 질의 실패 — 벡터 인쇄를 쓸 수 없다', 'PRINT');

    Exit;
  end;

  { 화면 캔버스가 쓰는 팩토리와 같은 것을 쓴다 — D2D 1.1 이면 QI 로 확장이 나온다. }
  var LFactory1: ID2D1Factory1;
  if not Supports(TD2DCanvas.D2DFactory, ID2D1Factory1, LFactory1) then
  begin
    TLog.Instance.Warn('ID2D1Factory1 질의 실패 — D2D 1.1 미지원 환경', 'PRINT');

    Exit;
  end;

  if not Succeeded(LFactory1.CreateDevice(LDxgi, Result)) then
  begin
    TLog.Instance.Warn('ID2D1Device 생성 실패 — 벡터 인쇄를 쓸 수 없다', 'PRINT');
    Result := nil;
  end;
end;

{ 인쇄 대상(패키지 타깃)을 만든다. AFileName 이 비어 있으면 프린터로, 아니면 XPS 파일로. }
function CreatePackageTarget(const APrinterName, AJobName, AFileName: string;
  out ATarget: IPrintDocumentPackageTarget): Boolean;
begin
  Result := False;
  ATarget := nil;

  var LFactory: IPrintDocumentPackageTargetFactory;
  if not Succeeded(CoCreateInstance(CLSID_PrintDocumentPackageTargetFactory, nil,
    CLSCTX_INPROC_SERVER, IPrintDocumentPackageTargetFactory, LFactory)) then
  begin
    { 주의: <b>OS 버전 탓으로 단정하지 않는다.</b> 최하 지원이 Windows 10 이라 이 COM 클래스는
      <u>언제나 등록돼 있다</u> — 여기까지 왔다면 까닭은 다른 데 있다(세션 0 서비스,
      WDDM 없는 원격 세션, 스풀러 정지 등). 메시지에 OS 버전을 적으면 읽는 사람을
      엉뚱한 곳으로 보낸다. }
    TLog.Instance.Warn('IPrintDocumentPackageTargetFactory 를 만들지 못했습니다 — 벡터(XPS) 인쇄를 건너뜁니다.', 'PRINT');

    Exit;
  end;

  var LOutStream: IStream := nil;
  if AFileName <> '' then
  begin
    if not Succeeded(SHCreateStreamOnFileW(PWideChar(AFileName),
      STGM_CREATE or STGM_WRITE or STGM_SHARE_EXCLUSIVE, LOutStream)) then
    begin
      TLog.Instance.Error(Format('XPS 출력 파일을 열 수 없다: %s', [AFileName]), 'PRINT');

      Exit;
    end;
  end;

  Result := Succeeded(LFactory.CreateDocumentPackageTargetForPrintJob(
    PWideChar(APrinterName), PWideChar(AJobName), LOutStream, nil, ATarget))
    and (ATarget <> nil);

  if not Result then
  begin
    TLog.Instance.Error(Format('인쇄 패키지 타깃 생성 실패 (프린터: %s)', [APrinterName]), 'PRINT');
  end;
end;

{$ENDREGION}

{$REGION 'TD2DPrinter'}

class function TD2DPrinter.IsAvailable: Boolean;
begin
  Result := False;

  if CreateD2DPrintDevice = nil then
  begin
    Exit;
  end;

  var LFactory: IPrintDocumentPackageTargetFactory;
  Result := Succeeded(CoCreateInstance(CLSID_PrintDocumentPackageTargetFactory, nil,
    CLSCTX_INPROC_SERVER, IPrintDocumentPackageTargetFactory, LFactory));
end;

{ Print/ExportToXps 공통 본체 — 타깃을 어떻게 만드느냐만 다르다. }
function RunPrintJob(const ADoc: IPrintable; const AOptions: TPrintOptions;
  const APrinterName, AFileName: string): Integer;
begin
  Result := 0;

  if not Assigned(ADoc) then
  begin
    Exit;
  end;

  var LDevice := CreateD2DPrintDevice;
  if LDevice = nil then
  begin
    Exit;
  end;

  var LJobName := AOptions.Title;
  if LJobName = '' then
  begin
    LJobName := 'Document';
  end;

  var LTarget: IPrintDocumentPackageTarget;
  if not CreatePackageTarget(APrinterName, LJobName, AFileName, LTarget) then
  begin
    Exit;
  end;

  var LProps: D2D1_PRINT_CONTROL_PROPERTIES;
  LProps.fontSubset := D2D1_PRINT_FONT_SUBSET_MODE_DEFAULT;
  LProps.rasterDPI := CRasterDPI;
  LProps.colorSpace := D2D1_COLOR_SPACE_SRGB;

  var LPrintControl: ID2D1PrintControl;
  if not Succeeded(LDevice.CreatePrintControl(PrintWicFactory, LTarget,
    @LProps, LPrintControl)) then
  begin
    TLog.Instance.Error('ID2D1PrintControl 생성 실패', 'PRINT');

    Exit;
  end;

  var LContext: ID2D1DeviceContext;
  if not Succeeded(LDevice.CreateDeviceContext(D2D1_DEVICE_CONTEXT_OPTIONS_NONE, LContext)) then
  begin
    TLog.Instance.Error('인쇄용 ID2D1DeviceContext 생성 실패', 'PRINT');

    Exit;
  end;

  { 주의: DPI 를 96 으로 고정한다 — 그러면 그리기 좌표가 그대로 DIP 이고, AddPage 에 넘기는
    페이지 크기와 단위가 일치한다. IPrintable 이 96DPI 논리 단위를 쓰기로 한 것이
    여기서 그대로 맞아떨어진다. }
  LContext.SetDpi(CLogicalPPI, CLogicalPPI);

  var LPage := TPrintJob.PageInfoFromPrinter(AOptions);
  var LCount := ADoc.PreparePrint(LPage);
  if LCount <= 0 then
  begin
    LPrintControl.Close;

    Exit;
  end;

  LPage.PageCount := LCount;

  // 범위·매수·한 부씩을 반영한 쪽 차례 — 래스터 경로와 같은 규칙(TPrintJob.PageSequence).
  var LSequence := TPrintJob.PageSequence(LCount, AOptions);

  var LCanvas := TD2DPrintCanvas.Create(LContext);
  try
    LCanvas.InkLevel := LPage.InkLevel;
    for var LSeq := 0 to High(LSequence) do
    begin
      var I := LSequence[LSeq];
      var LCommands: ID2D1CommandList;
      if not Succeeded(LContext.CreateCommandList(LCommands)) then
      begin
        TLog.Instance.Error(Format('%d 페이지 커맨드 리스트 생성 실패', [I]), 'PRINT');

        Break;
      end;

      LContext.SetTarget(LCommands);

      if LCanvas.BeginDraw then
      begin
        try
          { 종이는 흰색에서 시작한다 — 배경을 칠하지 않으면 뷰어마다 다르게 보인다. }
          LCanvas.Clear(TColorArgb.FromARGB($FF, $FF, $FF, $FF));

          LPage.PageIndex := I;
          ADoc.PrintPage(LCanvas, LPage);

          { 주의: 래스터 경로(Vcl.Printers)와 같이 문서 <b>뒤</b>에 워터마크를 얹는다 — 빠뜨리면 미리보기에 보이는 「미인증」·정책
            도장이 종이에는 찍히지 않아 출력 통제가 벡터 경로로 새어 나갔다. }
          LPage.Watermark.Draw(LCanvas, LPage.PageRect);
        finally
          LCanvas.EndDraw;
        end;
      end;

      { 주의: 타깃을 먼저 떼야 커맨드 리스트를 닫을 수 있다 — 컨텍스트가 붙잡고 있는 동안
        Close 는 실패한다. }
      LContext.SetTarget(nil);
      LCommands.Close;

      var LSize: D2D_SIZE_F;
      LSize.width := LPage.PageRect.Width;
      LSize.height := LPage.PageRect.Height;

      if not Succeeded(LPrintControl.AddPage(LCommands, LSize, nil)) then
      begin
        TLog.Instance.Error(Format('%d 페이지 추가 실패', [I]), 'PRINT');

        Break;
      end;

      Inc(Result);
    end;
  finally
    LCanvas.Free;
  end;

  if not Succeeded(LPrintControl.Close) then
  begin
    TLog.Instance.Error('인쇄 패키지 마무리(Close) 실패 — 출력이 불완전할 수 있다', 'PRINT');
  end;
end;

class function TD2DPrinter.Print(const ADoc: IPrintable;
  const AOptions: TPrintOptions; const APrinterName: string): Integer;
begin
  var LName := APrinterName;
  if LName = '' then
  begin
    try
      if Vcl.Printers.Printer.Printers.Count > 0 then
      begin
        LName := Vcl.Printers.Printer.Printers[Vcl.Printers.Printer.PrinterIndex];
      end;
    except
      { 프린터 목록 조회 실패 — 이름 없이 진행하면 아래에서 타깃 생성이 실패하고
        호출측이 래스터 경로로 되돌아갈 수 있다. }
    end;
  end;

  if LName = '' then
  begin
    TLog.Instance.Warn('기본 프린터를 찾을 수 없다 — 벡터 인쇄를 건너뛴다', 'PRINT');

    Exit(0);
  end;

  Result := RunPrintJob(ADoc, AOptions, LName, '');
end;

class function TD2DPrinter.ExportToXps(const ADoc: IPrintable;
  const AOptions: TPrintOptions; const AFileName: string): Integer;
begin
  { 파일로 뽑을 때도 프린터 이름은 필요하다 — 드라이버가 인쇄 티켓의 기본값을 준다.
    이름을 못 얻으면 빈 문자열로 두고 타깃 생성에 맡긴다. }
  var LName := '';
  try
    if Vcl.Printers.Printer.Printers.Count > 0 then
    begin
      LName := Vcl.Printers.Printer.Printers[Vcl.Printers.Printer.PrinterIndex];
    end;
  except
    { 위와 같은 이유로 무시한다. }
  end;

  Result := RunPrintJob(ADoc, AOptions, LName, AFileName);
end;

{$ENDREGION}

{$REGION 'TD2DPageRecorder'}

constructor TD2DPageRecorder.Create;
begin
  inherited Create;

  var LDevice := CreateD2DPrintDevice;
  if LDevice = nil then
  begin
    Exit;
  end;

  if not Succeeded(LDevice.CreateDeviceContext(D2D1_DEVICE_CONTEXT_OPTIONS_NONE, FContext)) then
  begin
    FContext := nil;

    Exit;
  end;

  { 주의: DPI 를 96 으로 고정한다 — 그리기 좌표가 그대로 IPrintable 의 논리 단위다(RunPrintJob 과 같다). }
  FContext.SetDpi(CLogicalPPI, CLogicalPPI);
  FCanvas := TD2DPrintCanvas.Create(FContext);
end;

destructor TD2DPageRecorder.Destroy;
begin
  FCanvas.Free;
  FContext := nil;

  inherited;
end;

function TD2DPageRecorder.IsReady: Boolean;
begin
  Result := (FContext <> nil) and (FCanvas <> nil);
end;

function TD2DPageRecorder.RecordPage(const ADoc: IPrintable; const APage: TPrintPageInfo): ID2D1CommandList;
begin
  Result := nil;

  if not IsReady or not Assigned(ADoc) then
  begin
    Exit;
  end;

  var LCommands: ID2D1CommandList;
  if not Succeeded(FContext.CreateCommandList(LCommands)) then
  begin
    Exit;
  end;

  FContext.SetTarget(LCommands);
  var LDrawn := False;
  try
    if FCanvas.BeginDraw then
    begin
      try
        ADoc.PrintPage(FCanvas, APage);

        { 주의: 문서 <b>뒤</b>에 얹는다 — 인쇄·미리보기와 같은 차례다. 빠뜨리면 도장이 이 길로만 사라진다. }
        APage.Watermark.Draw(FCanvas, APage.PageRect);
        LDrawn := True;
      finally
        FCanvas.EndDraw;
      end;
    end;
  finally
    { 주의: 타깃을 먼저 떼야 목록을 닫을 수 있다. }
    FContext.SetTarget(nil);
  end;

  if LDrawn and Succeeded(LCommands.Close) then
  begin
    Result := LCommands;
  end;
end;

{$ENDREGION}

{ TPrintJob 에 등록할 백엔드 진입점 — 시그니처를 맞추기 위한 얇은 껍데기다. }
function VectorPrintBackend(const ADoc: IPrintable;
  const AOptions: TPrintOptions): Integer;
begin
  Result := TD2DPrinter.Print(ADoc, AOptions);
end;


var
  PrintersResStrings: array[0..5] of TResStringItem;

initialization
  PrintersResStrings[0].Res := @SPrintPageRenderFailedBeginDrawRejected; PrintersResStrings[0].Name := 'SPrintPageRenderFailedBeginDrawRejected';
  PrintersResStrings[1].Res := @SPrintNoPermissionProviderUnverified; PrintersResStrings[1].Name := 'SPrintNoPermissionProviderUnverified';
  PrintersResStrings[2].Res := @SPrintPermissionDeniedFormat; PrintersResStrings[2].Name := 'SPrintPermissionDeniedFormat';
  PrintersResStrings[3].Res := @SPrintPermissionQueryFailedFormat; PrintersResStrings[3].Name := 'SPrintPermissionQueryFailedFormat';
  PrintersResStrings[4].Res := @SPrintPolicyWatermarkSetFormat; PrintersResStrings[4].Name := 'SPrintPolicyWatermarkSetFormat';
  PrintersResStrings[5].Res := @SPrintPolicyWatermarkOverridesJobFormat; PrintersResStrings[5].Name := 'SPrintPolicyWatermarkOverridesJobFormat';
  RegisterLangStrings('Vcl.Printers', PrintersResStrings);
  { Vcl.Printers }

  // 이 모듈(BPL)의 지연 임포트도 DLL 폴백을 받게 한다 — 훅 자리는 모듈마다 따로다(System.DllLoader.InstallFallbackAt).
  TDllLoader.InstallFallbackAt(pfnDliFailureHook);
  { 주의: 방향을 뒤집어 등록한다 — Vcl.Printers 가 이 유닛을 uses 하면 순환이 된다.
    이 유닛이 링크되기만 하면 라이브러리 전체의 인쇄가 벡터 우선이 된다. }
  TPrintJob.RegisterVectorBackend(VectorPrintBackend);
  FormPrintHook := PrintForm;


finalization
  { Vcl.Printers }

  TDllLoader.UninstallFallbackAt(pfnDliFailureHook);
  TPrintJob.RegisterVectorBackend(nil);
  FormPrintHook := nil;

  { Vcl.Printers }

  FreeAndNil(ThePrinter);
  UnregisterLangStrings(PrintersResStrings);

end.
