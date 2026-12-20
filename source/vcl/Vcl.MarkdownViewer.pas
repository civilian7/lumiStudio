unit Vcl.MarkdownViewer;

{******************************************************************************
  TMarkdownViewer — 마크다운 <b>렌더 전용</b> 뷰어.
  내부에 TWebView 를 호스팅해 markdown-it 기반 웹 번들(Vcl.MarkdownViewer.res 의
  MDVIEW_BUNDLE)을 띄운다. 호스트 ↔ JS 는 한 줄 JSON — System.Json 으로 만들고 읽는다.

  주의: <b>편집 API 가 없는 것이 이 컨트롤의 정의다.</b> ApplyFormat·Undo·TableCommand·
    InsertImage 는 물론 <b>ReadOnly 조차 없다</b> — 끌 수 있는 자물쇠는 언젠가 꺼진다.
    문서를 호스트로 되돌려 주는 통로가 없으므로 「미리보기가 문서를 고친다」가 구조적으로
    불가능하다. 편집이 필요하면 TMarkdownEditor 가 따로 있다(그쪽은 그대로 둔다).

  주의: <b>호스트는 페이지에게 묻지 않는다.</b> ExecuteScriptSync 를 쓰지 않는다 — 동기 왕복이
    하나라도 있으면 페이지가 죽었을 때 호스트가 <b>거기서 멈춘다</b>(「미리보기가 죽으면 앱을
    닫을 수 없다」). 인쇄·내보내기도 「요청을 던지고 결과를 이벤트로 받는」 모양이라야 한다.
******************************************************************************}

interface

{$REGION 'uses'}
uses
  System.SysUtils,   { TBytes — 페이지가 보낸 그림 }
  System.Classes,
  System.Types,   { TPoint — 링크 머묾의 화면 좌표 }
  System.UITypes,
  Vcl.WinControls,   { alClient }
  System.Async,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Edge;
{$ENDREGION}

type
  /// <summary>목차 한 줄 — 페이지가 그린 뒤 돌려주는 제목 하나.</summary>
  TMdHeading = record
    /// <summary>제목 수준 1~6.</summary>
    Level: Integer;
    /// <summary>제목 글자(마크업이 벗겨진 평문).</summary>
    Text: string;
    /// <summary>원문 줄 번호(0부터). 소스 편집기로 되돌아갈 때 쓴다.</summary>
    Line: Integer;
    /// <summary>문서 안 앵커 아이디.</summary>
    Id: string;
  end;

  /// <summary>본문 끌어오기 한 자리 — <c>![[문서]]</c> 가 가리키는 글.</summary>
  /// <remarks>
  ///   주의: <b>페이지는 파일을 읽을 수 없다.</b> 이 번들은 바깥으로 나가지 않기로 한 물건이라
  ///   (설계 §2), 끌어오려면 <b>호스트가 읽어 건네야</b> 한다. 무엇을 읽을지 고르는 것도
  ///   호스트다 — 경로 해석이 두 곳에 있으면 언젠가 갈린다.
  ///   주의: <see cref="Target"/> 은 원문에 <b>적힌 그대로</b>여야 한다. 페이지는 경로를 모르고
  ///   제가 파싱한 그 글자로 꾸러미를 뒤진다.
  /// </remarks>
  TMdEmbed = record
    /// <summary>원문에 적힌 그대로의 대상(<c>회의록</c> · <c>회의록#다음 안건</c>).</summary>
    Target: string;
    /// <summary>그 자리에 펼칠 마크다운.</summary>
    Markdown: string;
  end;

  TMdEmbeds = TArray<TMdEmbed>;

  /// <summary>코드 한 덩이 안의 <b>같은 색 구간</b> 하나.</summary>
  TMdCodeRun = record
    /// <summary>구간의 글자 수(UTF-16 단위 — 델파이 <c>string</c> 과 자바스크립트가 같게 센다).</summary>
    Len: Integer;
    /// <summary>색 갈래 — <c>keyword</c>·<c>string</c>·<c>number</c>·<c>comment</c>·<c>name</c>·
    ///   <c>attr</c> 중 하나. 비면 칠하지 않는다(본문 색).</summary>
    /// <remarks>주의: 갈래의 색은 <c>Syntax*Color</c> 여섯이 정한다 — 이름이 그 여섯과 짝이다.</remarks>
    Kind: string;
  end;

  /// <summary>호스트가 이미 칠해 둔 코드 블록 하나 — 페이지가 highlight.js 대신 이것으로 그린다.</summary>
  /// <remarks>
  ///   주의: <b>왜 호스트가 칠하나</b>: 소스 화면과 미리보기가 <b>토큰까지 같아야</b> 한다.
  ///   두 엔진(편집기 강조 정의 · highlight.js)은 같은 코드를 다르게 자르므로 색을
  ///   맞춰도 칠해지는 낱말이 갈린다. 한 엔진의 결과를 두 화면이 함께 쓰는 수밖에 없다.
  ///   주의: <see cref="Code"/> 는 페이지가 짝을 찾는 <b>열쇠</b>다 — markdown-it 이 그 블록에 대해
  ///   만드는 내용(줄 사이 <c>#10</c>, 끝에 <c>#10</c> 하나)과 <b>한 글자도</b> 같아야 한다.
  /// </remarks>
  TMdCodeBlock = record
    Code: string;
    Runs: TArray<TMdCodeRun>;
  end;

  TMdCodeBlocks = TArray<TMdCodeBlock>;

  /// <summary>본문의 링크를 눌렀다. <b>페이지는 스스로 열지 않는다</b> — 호스트가 정한다.</summary>
  /// <param name="AHref">누른 주소. 위키링크는 <c>sc-wiki:</c> 로 시작한다.</param>
  /// <param name="AKind"><c>external</c> · <c>file</c> · <c>wiki</c> 중 하나.</param>
  /// <param name="ACtrl">누를 때 <c>Ctrl</c> 을 함께 짚고 있었는가.</param>
  /// <remarks>주의: <c>anchor</c>(<c>#제목</c>)는 여기까지 오지 않는다 — <b>페이지가 스스로</b>
  ///   그 자리로 굴린다. 어느 요소인지 아는 것은 페이지뿐이라 호스트를 돌 까닭이 없다.</remarks>
  TMdLinkEvent = procedure(ASender: TObject; const AHref, AKind: string; ACtrl: Boolean) of object;

  /// <summary>문서 링크(위키·파일) 위에 마우스가 잠시 머물렀다 — 그 문서의 앞부분을 띄울 자리.</summary>
  /// <param name="AHref">링크의 href. <b>빈 문자열이면 링크에서 벗어났다</b>(띄운 것을 거둔다).</param>
  /// <param name="AKind"><c>file</c> · <c>wiki</c>. 벗어났으면 빈 문자열.</param>
  /// <param name="AScreenPos">마우스 자리(화면 좌표).</param>
  /// <remarks>주의: 바깥 주소·앵커에서는 오지 않는다 — 앱이 미리 보여 줄 문서가 아니다.</remarks>
  TMdLinkHoverEvent = procedure(ASender: TObject; const AHref, AKind: string; const AScreenPos: TPoint) of object;
  /// <summary>찾기 결과가 갱신됐다.</summary>
  /// <param name="AMatchCount">문서 전체의 일치 개수.</param>
  /// <param name="ACurrentIndex">지금 강조된 것이 몇 번째인가 — <b>1부터</b>. 0 이면 없다.</param>
  TMdFindResultEvent = procedure(ASender: TObject; AMatchCount, ACurrentIndex: Integer) of object;

  /// <summary>사용자에게 한 줄로 알려야 할 일이 생겼다(그대로 보여 줄 한글 한 줄).</summary>
  TMdNoticeEvent = procedure(ASender: TObject; const AText: string) of object;

  /// <summary>페이지가 구운 <b>그림</b>을 클립보드에 넣어 달라 — 괘선 표의 「이미지로 복사」.</summary>
  /// <remarks>주의: 클립보드에 손대는 것은 <b>호스트</b>다. 페이지는 바이트만 건넨다.</remarks>
  TMdImageEvent = procedure(ASender: TObject; const APng: TBytes) of object;

  /// <summary>내보낼 HTML 의 갈래.</summary>
  /// <remarks>주의: <c>mdefNaver</c> 는 스마트에디터가 <c>&lt;style&gt;</c> 을 버리기 때문에 모양을
  ///   전부 <c>style="…"</c> 로 녹여 넣은 판이다. 그 규칙은 페이지의 <c>exportHtml.ts</c> 에 있다.
  ///   <para>주의: <c>mdefDoc</c> 은 <b>문서 편집기로 옮길 판</b>이다(아래한글·워드). <c>mdefFile</c> 과
  ///   같은 HTML 인데 <b>다이어그램(<c>&lt;svg&gt;</c>)을 그림으로 구워</b> <c>&lt;img
  ///   src="data:image/png;base64,…"&gt;</c> 로 바꿔 둔다 — 문서 편집기에는 SVG 를 넣을 길이 없어
  ///   그냥 두면 <b>그 자리가 빈칸으로 남기</b> 때문이다.</para>
  ///   <para>주의: <c>mdefFile</c> 은 일부러 굽지 <b>않는다</b> — 그쪽은 브라우저가 열 <c>.html</c> 이라
  ///   벡터로 두는 편이 낫다(확대해도 또렷하고 파일이 작다).</para>
  ///   <para>주의: 굽는 것은 <b>페이지</b>다. 호스트의 래스터라이저는 SVG 의 <c>&lt;text&gt;</c> 를
  ///   그리지 못해 <b>라벨이 전부 빠진다</b>. 그린 놈이 굽는 것이 맞다.</para></remarks>
  TMdExportFormat = (
    mdefFile,
    mdefNaver,
    mdefDoc
  );

  /// <summary><see cref="TMarkdownViewer.OnExportHtml"/> — 청한 HTML 이 왔다.</summary>
  /// <param name="AFormat">청했던 갈래.</param>
  /// <param name="AHtml">문서 전체 HTML(파일 판은 <c>&lt;!doctype&gt;</c> 부터).</param>
  /// <param name="AImageCount">네이버 판에서 <b>자리표로 바꾼</b> 그림 수. 파일 판은 0.</param>
  TMdExportEvent = procedure(ASender: TObject; AFormat: TMdExportFormat;
    const AHtml: string; AImageCount: Integer) of object;

  /// <summary>인쇄·PDF 굽기가 끝났다.</summary>
  /// <remarks>주의: <b>대화상자를 띄운 인쇄에는 오지 않는다</b> — 사용자가 언제 닫을지 모른다.</remarks>
  TMdPrintDoneEvent = procedure(ASender: TObject; ASuccess: Boolean) of object;

  /// <summary>미리보기의 순서도 「편집」 단추를 눌렀다.</summary>
  /// <param name="ALine">그 블록의 여는 울타리 줄(원문, 0부터).</param>
  /// <param name="ASource">그 블록의 원문. 받는 쪽은 <b>그 줄에서 읽은 글과 견주어</b> 화면이
  ///   뒤처진 사이에 엉뚱한 블록을 여는 것을 막는다.</param>
  TMdEditBlockEvent = procedure(ASender: TObject; ALine: Integer; const ASource: string) of object;

  /// <summary>미리보기 화면에 보이는 <b>최상위 블록</b> 하나의 자리.</summary>
  /// <remarks>주의: 줄은 페이지의 <c>data-line</c> 이다 — 페이지가 <b>앞머리를 떼고</b> 센 값이라, 앞머리가 있는
  ///   문서에서는 원문 줄과 그 줄 수만큼 어긋난다. 짝짓는 쪽이 맞춘다.</remarks>
  TMdBlockPosition = record
    /// <summary>블록의 시작 줄(0부터).</summary>
    Line: Integer;
    /// <summary>블록이 먹는 마지막 줄의 <b>다음</b> 줄.</summary>
    LineEnd: Integer;
    /// <summary>윗변 — 이 컨트롤의 클라이언트 px. 화면 위로 걸치면 음수다.</summary>
    Top: Integer;
    /// <summary>아랫변 — 이 컨트롤의 클라이언트 px. 화면 아래로 걸치면 높이를 넘는다.</summary>
    Bottom: Integer;
  end;

  TMdBlockPositions = TArray<TMdBlockPosition>;

  /// <summary><see cref="TMarkdownViewer.OnBlockPositions"/> — 보이는 블록들의 자리가 바뀌었다.</summary>
  /// <param name="ABlocks">위에서부터 차례로. 보이는 블록이 없으면 빈 배열.</param>
  TMdBlockPositionsEvent = procedure(ASender: TObject; const ABlocks: TMdBlockPositions) of object;

  /// <summary>웹뷰 위에 <b>오류 안내</b>를 얹는 판.</summary>
  /// <remarks>
  ///   첫 칠 가림은 웹뷰가 스스로 한다(<c>TWebView</c> 는 첫 문서가 그려진 뒤에야 드러난다) —
  ///   이 판은 번들 로드·ready 실패를 알리는 일만 맡는다. <b>웹뷰를 감추지는 않는다</b>:
  ///   VCL 은 <c>Visible = False</c> 인 컨트롤의 창을 만들지 않아 WebView2 가 태어나지 못한다.
  /// </remarks>
  TMarkdownViewerCover = class(TCustomControl)
  private
    FTitle: string;
    FDetail: string;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    /// <summary>덮개에 적을 큰 글.</summary>
    /// <remarks>주의: <b>이 자리가 곧 오류 화면이다.</b> 실패했을 때 덮개를 걷으면 그 밑에서
    ///   나오는 것은 <b>크로미움의 오류 페이지</b>다 — 사용자가 볼 것이 아니고, 우리
    ///   내부 주소(<c>scres://…</c>)를 그대로 드러낸다.</remarks>
    property Title: string read FTitle write FTitle;
    /// <summary>제목 아래에 작게 적을 까닭. 사람이 옮겨 적어 알려 줄 수 있는 한 줄.</summary>
    property Detail: string read FDetail write FDetail;
  end;

  /// <summary>마크다운 렌더 전용 뷰어.</summary>
  /// <remarks>주의: 편집 API 가 없다 — 유닛 머리말 참조.</remarks>
  TMarkdownViewer = class(TCustomControl)
  private
    FAliveToken: IAliveToken;
    /// <summary>개발용 번들 폴더. 비면 패키지 리소스를 쓴다.</summary>
    FBundleDir: string;
    /// <summary>호스트가 칠한 코드 블록 — <see cref="SetCodeBlocks"/> 가 채운다.</summary>
    FCodeBlocks: TMdCodeBlocks;
    /// <summary><see cref="SetCodeBlocks"/> 를 한 번이라도 불렀는가 — 그때부터 페이지는
    ///   코드 강조를 <b>호스트에만</b> 맡긴다.</summary>
    FHostCodeHighlight: Boolean;
    /// <summary>본문 끌어오기 꾸러미 — <see cref="SetEmbeds"/> 가 채운다.</summary>
    FEmbeds: TMdEmbeds;
    /// <summary>본문 위에 얹을 HTML — <see cref="SetHeaderHtml"/> 가 채운다.</summary>
    FHeaderHtml: string;
    FHeadings: TArray<TMdHeading>;
    FInitialized: Boolean;
    FMarkdown: string;
    FNoRuntime: Boolean;
    FReady: Boolean;
    /// <summary>렌더 요청 번호 — 늦게 온 응답을 버리는 근거(설계 §2 규칙 ②).</summary>
    FRevision: Integer;
    FWebView: TWebView;

    { ── 보기 설정. 페이지가 서기 전에도 정해질 수 있어 <b>필드가 진실원본</b>이다.
         ready 가 오면 그 값들을 한꺼번에 다시 민다(<see cref="PushState"/>). ── }
    FActiveHeadingLevel: Integer;
    FActiveHeadingOrdinal: Integer;
    FActiveHeadingText: string;
    FActivePlaceRatio: Double;
    /// <summary>웹뷰 위를 가리는 판 — 첫 <c>ready</c> 까지만 보인다.</summary>
    FCover: TMarkdownViewerCover;
    /// <summary>덮개의 <b>세대</b> — 늦게 도착한 시간 상한이 남의 세대를 걷지 않게 한다.</summary>
    FCoverSeq: Integer;
    FBlockEditButtons: Boolean;
    FBodyFontName: string;
    FBodyFontSize: Integer;
    FDocumentBaseUrl: string;
    FDocumentFolder: string;
    FHasSelection: Boolean;
    FOutlineVisible: Boolean;
    FPageWidthMm: Integer;
    FShowBorder: Boolean;
    /// <summary>인쇄·PDF 설정 — 용지·여백·배경·머리글. 부르는 쪽이 채운다.</summary>
    FPrintSettings: TWebViewPrintSettings;
    FReportBlockPositions: Boolean;
    // 마크다운 표기 색 — 갈래 이름과 색이 같은 차례(SetMarkupColors).
    FMarkupColors: TArray<TColor>;
    FMarkupKinds: TArray<string>;
    FSyntaxAttributeColor: TColor;
    FSyntaxCommentColor: TColor;
    FSyntaxKeywordColor: TColor;
    FSyntaxNameColor: TColor;
    FSyntaxNumberColor: TColor;
    FSyntaxStringColor: TColor;
    FZoomPercent: Integer;

    FOnBlockPositions: TMdBlockPositionsEvent;
    FOnContextMenu: TNotifyEvent;
    FOnCopyImage: TMdImageEvent;
    FOnCopyText: TMdNoticeEvent;
    FOnDocumentLoaded: TNotifyEvent;
    FOnEditBlock: TMdEditBlockEvent;
    FOnExportHtml: TMdExportEvent;
    FOnFindResult: TMdFindResultEvent;
    FOnLinkClick: TMdLinkEvent;
    FOnLinkHover: TMdLinkHoverEvent;
    FOnNotice: TMdNoticeEvent;
    FOnOutlineClosed: TNotifyEvent;
    FOnPrintDone: TMdPrintDoneEvent;
    FOnReady: TNotifyEvent;
    function  GetAcceptHostFileDrop: Boolean;
    function  GetOnAcceleratorKey: TWebViewAccelKeyEvent;
    function  GetOnExternalFileDrop: TWebViewFilesEvent;
    procedure HandleNavigationCompleted(ASender: TObject; ASuccess: Boolean; AStatusCode: Integer);
    procedure HandlePrintDone(ASender: TObject; ASuccess: Boolean);
    procedure HandleProcessFailed(ASender: TObject; AKind: Integer);
    procedure HandleWebMessage(ASender: TObject; const AJson: string);
    procedure LoadBundle;
    procedure PostAssetsBase;
    procedure PostBlockEdit;
    procedure PostBlockReport;
    procedure PostOutlineVisible;
    procedure PostRender;
    /// <summary>ready 가 시간 안에 오지 않으면 오류 화면을 세우는 감시를 건다.</summary>
    procedure ArmReadyWatchdog;
    /// <summary>덮개를 <b>오류 화면</b>으로 세운다 — 걷지 않고 까닭을 적는다.</summary>
    /// <param name="ATitle">한 줄짜리 큰 글. 무엇이 일어났는지.</param>
    /// <param name="ADetail">작게 적을 까닭. 비워도 된다.</param>
    procedure ShowCoverError(const ATitle, ADetail: string);
    /// <summary>오류 화면을 걷고 감시를 취소한다.</summary>
    procedure HideCover;
    procedure PostTypography;
    /// <summary>페이지가 막 섰다 — 들고 있던 상태를 <b>전부</b> 다시 민다.</summary>
    /// <remarks>주의: 메시지를 큐에 쌓아 두지 않는 까닭이 이것이다. 쌓아 두면 그 사이에 바뀐 값이
    ///   <b>옛 값에 덮인다</b> — 여기서 지금 값만 한 번 보내면 그럴 일이 없다.</remarks>
    procedure PushState;
    procedure SetAcceptHostFileDrop(AValue: Boolean);
    procedure SetBlockEditButtons(AValue: Boolean);
    procedure SetBodyFontName(const AValue: string);
    procedure SetBodyFontSize(AValue: Integer);
    procedure SetBundleDir(const AValue: string);
    procedure SetDocumentBaseUrl(const AValue: string);
    procedure SetDocumentFolder(const AValue: string);
    procedure SetMarkdown(const AValue: string);
    procedure SetOnAcceleratorKey(AValue: TWebViewAccelKeyEvent);
    procedure SetOnExternalFileDrop(AValue: TWebViewFilesEvent);
    procedure SetOutlineVisible(AValue: Boolean);
    procedure SetPageWidthMm(AValue: Integer);
    procedure SetReportBlockPositions(AValue: Boolean);
    procedure SetShowBorder(AValue: Boolean);
    { 여섯 색은 하는 일이 같다 — 값을 두고 페이지에 타이포그래피를 다시 보낸다.
      주의: 프로퍼티 세터는 <b>전용 메서드</b>라야 하므로(공용 하나를 가리킬 수 없다) 여섯을 두되
        본체는 <c>SetSyntaxColor</c> 한 곳으로 모은다. }
    procedure SetSyntaxAttributeColor(AValue: TColor);
    procedure SetSyntaxColor(var AField: TColor; AValue: TColor);
    procedure SetSyntaxCommentColor(AValue: TColor);
    procedure SetSyntaxKeywordColor(AValue: TColor);
    procedure SetSyntaxNameColor(AValue: TColor);
    procedure SetSyntaxNumberColor(AValue: TColor);
    procedure SetSyntaxStringColor(AValue: TColor);
    procedure SetZoomPercent(AValue: Integer);
  protected
    procedure CreateWnd; override;
    /// <summary>페이지가 문서를 다 그렸다 — <see cref="Headings"/> 가 채워진 뒤 불린다.</summary>
    procedure DoDocumentLoaded; virtual;
    procedure DoLinkClick(const AHref, AKind: string; ACtrl: Boolean); virtual;
    /// <summary>링크 위에 머묾·벗어남 — <see cref="OnLinkHover"/> 를 낸다.</summary>
    procedure DoLinkHover(const AHref, AKind: string; const AScreenPos: TPoint); virtual;
    /// <summary>사용자에게 알릴 한 줄 — 들을 이가 없으면 로그로 떨어진다.</summary>
    procedure DoNotice(const AText: string); virtual;
    procedure DoReady; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>지금 보이는 자리로 <b>소스 편집기</b>를 옮길 때 쓸 값들을 갱신해 둔다.</summary>
    /// <remarks>주의: 페이지가 스크롤할 때마다 보내 온다 — 물어볼 필요가 없다(설계 §2 규칙 ①).</remarks>
    property ActiveHeadingLevel: Integer read FActiveHeadingLevel;
    /// <summary>미리보기 윗변을 지난 마지막 제목이 같은 단계·같은 글의 제목 중 몇 번째인가(1부터). 윗변을 지난 제목이 없으면 0.</summary>
    property ActiveHeadingOrdinal: Integer read FActiveHeadingOrdinal;
    /// <summary>미리보기 윗변을 지난 마지막 제목의 글에서 앞뒤 공백을 뺀 값. 윗변을 지난 제목이 없으면 빈 문자열.</summary>
    property ActiveHeadingText: string read FActiveHeadingText;
    /// <summary>지금 화면 맨 위가 문서 전체의 몇 번째 자리인가(0~1).</summary>
    property ActivePlaceRatio: Double read FActivePlaceRatio;

    /// <summary>본문 끌어오기 꾸러미를 넣는다 — <c>![[문서]]</c> 가 펼칠 글들.</summary>
    /// <param name="AValue">대상 → 마크다운. 비우면 끌어오지 않는다(그때는 링크로 남는다).</param>
    /// <remarks>
    ///   주의: <b><see cref="Markdown"/> 보다 <u>먼저</u> 넣는다.</b> 본문을 넣는 순간 렌더가
    ///   나가므로, 뒤에 넣으면 <b>그 판은 끌어오기 없이</b> 그려지고 다음 렌더에서야 붙는다 —
    ///   타자 중에는 그 한 박자가 깜빡임으로 보인다.
    ///   주의: <b>여기서 렌더를 쏘지 않는다</b>: 본문과 꾸러미는 <b>한 번에</b> 나가야 하고
    ///   (설계 §2 규칙 ②), 둘이 각자 렌더를 쏘면 같은 판을 두 번 그린다.
    /// </remarks>
    procedure SetEmbeds(const AValue: TMdEmbeds);

    /// <summary>코드 블록의 색을 <b>호스트가 칠한 것</b>으로 넣는다.</summary>
    /// <param name="AValue">블록마다 내용과 색 구간. 비어 있어도 된다.</param>
    /// <remarks>
    ///   주의: <b>한 번 부르면 그 뒤로 페이지는 highlight.js 를 쓰지 않는다.</b> 꾸러미에 없는 블록은
    ///   <b>칠하지 않는다</b> — 호스트가 칠하지 않은 블록을 페이지가 제멋대로 칠하면 두 화면이
    ///   다시 갈린다. 부르지 않는 앱은 highlight.js 로 칠해진다.
    ///   주의: <see cref="SetEmbeds"/> 와 같이 <see cref="Markdown"/> 보다 <b>먼저</b> 넣고, 여기서는
    ///   렌더를 쏘지 않는다. 본문은 그대로인데 색만 바뀌었으면 <see cref="Rerender"/> 를 부른다.
    /// </remarks>
    procedure SetCodeBlocks(const AValue: TMdCodeBlocks);
    /// <summary>본문 <b>위에</b> 얹을 HTML 을 넣는다 — 앱이 앞머리로 만든 속성 표 따위.</summary>
    /// <param name="AHtml">HTML 조각. 비우면 아무것도 얹지 않는다.</param>
    /// <remarks>
    ///   주의: 페이지는 앞머리를 떼고 그리므로(<c>frontMatter.ts</c>) 그 자리를 채울 길은 이것뿐이다. 페이지는 YAML 을
    ///   풀지 않는다 — 앱의 속성 탭과 같은 파서가 만든 것을 받아야 두 화면이 같은 값을 보인다.
    ///   주의: <b>본문과 같은 정화기를 지난다</b> — 스크립트·이벤트 속성은 버려진다.
    ///   주의: <see cref="SetEmbeds"/> 와 같이 <see cref="Markdown"/> 보다 <b>먼저</b> 넣고, 여기서는 렌더를 쏘지 않는다.
    /// </remarks>
    procedure SetHeaderHtml(const AHtml: string);
    /// <summary>본문이 그대로여도 다시 그린다 — 꾸러미(끌어오기·코드 색)만 바뀌었을 때.</summary>
    /// <remarks>주의: <see cref="Markdown"/> 의 세터는 같은 값을 걸러 내므로 그 길로는 다시 그려지지 않는다.</remarks>
    procedure Rerender;

    /// <summary>본문에서 글자를 찾아 강조한다.</summary>
    /// <returns>보냈으면 True. 페이지가 아직 준비되지 않았으면 False.</returns>
    /// <remarks>주의: 결과는 <see cref="OnFindResult"/> 로 <b>돌아온다</b> — 여기서 기다리지 않는다.</remarks>
    function  Find(const AText: string; ABackward, AMatchCase: Boolean): Boolean;
    /// <summary>찾기 강조를 지운다.</summary>
    procedure FindClear;
    /// <summary>고른 글을 클립보드에 넣어 달라고 페이지에 청한다.</summary>
    /// <returns>청했으면 True.</returns>
    /// <remarks>주의: 실제로 클립보드에 넣는 것은 <see cref="OnCopyText"/> 를 받은 <b>호스트</b>다 —
    ///   페이지에는 클립보드 권한이 없다.</remarks>
    function  CopyToClipboard: Boolean;
    /// <summary>지금 그려져 있는 화면을 HTML 로 구워 달라고 페이지에 청한다.</summary>
    /// <returns>청했으면 True. 페이지가 아직 준비되지 않았으면 False.</returns>
    /// <remarks>주의: <b>결과는 <see cref="OnExportHtml"/> 로 <u>나중에</u> 온다</b> — 여기서
    ///   기다리지 않는다(설계 §2 규칙 ①). 부르는 쪽은 「만드는 중」을 먼저 알리고, 파일을 쓰는
    ///   일은 그 이벤트 안에서 한다.
    ///   주의: <b>원문이 아니라 <u>그려진 것</u>을 판다</b> — mermaid·Graphviz 의 그림과 KaTeX 의
    ///   수식은 DOM 후처리로만 생겨서, 원문을 다시 파싱하면 <b>전부 코드 블록으로 돌아간다</b>.</remarks>
    function  ExportHtml(AFormat: TMdExportFormat): Boolean;
    /// <summary>지금 보이는 화면을 인쇄한다 — 페이지가 <c>window.print()</c> 를 부른다.</summary>
    /// <returns>보냈으면 True. 페이지가 아직 준비되지 않았으면 False.</returns>
    /// <remarks>주의: <b>True 는 「보냈다」이지 「대화상자가 떴다」가 아니다</b> — 창을 띄우는 것은
    ///   브라우저이고 그 결과는 우리에게 돌아오지 않는다(설계 §2 규칙 ①).</remarks>
    function  Print(AShowDialog: Boolean = True): Boolean;
    /// <summary>지금 보이는 화면을 PDF 파일로 굽는다.</summary>
    /// <remarks>주의: <b>최대 30초 블록된다</b>(<c>TWebView.PrintToPdf</c>) — 그동안 창이 멈춘다.
    ///   이것이 이 컨트롤에 남은 <b>유일한 동기 왕복</b>이고, 설계의 6단계에서 비동기로 바꾼다.
    ///   그 전까지는 부르는 쪽이 「저장하는 중」을 먼저 알려야 한다.</remarks>
    function  PrintToPdf(const AFileName: string): Boolean;
    /// <summary>본문 전체를 고른다.</summary>
    procedure SelectAll;
    /// <summary>제목과 비율로 그 자리에 맞춘다 — 소스에서 미리보기로 넘어올 때.</summary>
    /// <remarks>주의: 제목이 있으면 그것이 이기고, 없으면 비율로 간다. 제목 쪽이 정확하지만
    ///   제목이 없는 문서·자리도 있다.</remarks>
    procedure ScrollToPlace(const AHeadingText: string; AHeadingLevel, AHeadingOrdinal: Integer;
      ARatio: Double);
    /// <summary>원문 줄 번호로 옮긴다 — <c>data-line</c> 이 붙은 블록 중 가장 가까운 것으로.</summary>
    procedure ScrollToLine(ALine: Integer);

    /// <summary>번들을 다시 읽어 페이지를 처음부터 띄운다.</summary>
    /// <remarks>주의: <see cref="Markdown"/> 은 건드리지 않는다 — <c>ready</c> 가 다시 오면
    ///   그 값이 자동으로 다시 그려진다.</remarks>
    procedure Reload;

    /// <summary>개발용 번들 폴더(<c>index.html</c> 이 든 곳). 비면 패키지 리소스를 쓴다.</summary>
    /// <remarks>주의: 못 찾으면 <b>조용히 리소스로 떨어지지 않고</b> 로그를 남긴다 — 오타를 냈을 때
    ///   「왜 옛 번들이 뜨는지」 알 길이 없어진다.</remarks>
    property BundleDir: string read FBundleDir write SetBundleDir;
    /// <summary>마지막으로 그린 문서의 목차. <see cref="OnDocumentLoaded"/> 뒤에 유효하다.</summary>
    property Headings: TArray<TMdHeading> read FHeadings;
    /// <summary>그릴 마크다운 원문.</summary>
    /// <remarks>
    ///   주의: <b>되돌려 받는 통로가 없다</b> — 읽으면 <b>마지막으로 넣은 값</b>이 그대로 나온다.
    ///   페이지가 무엇을 어떻게 그렸는지는 이 값에 <b>영향을 주지 않는다</b>. 그것이 이
    ///   컨트롤의 안전성의 근거다: 화면이 문서를 고칠 수 있는 경로가 존재하지 않는다.
    /// </remarks>
    property Markdown: string read FMarkdown write SetMarkdown;
    /// <summary>WebView2 런타임이 없어 페이지를 띄우지 못했는가.</summary>
    /// <remarks>주의: 이것이 True 면 <see cref="Ready"/> 는 영영 False 다. 호스트는 그 상태에서도
    ///   <b>하려던 일을 계속해야 한다</b> — 런타임이 없다고 문서를 못 열면 안 된다.</remarks>
    property RuntimeMissing: Boolean read FNoRuntime;
    /// <summary>페이지가 <c>ready</c> 를 보냈는가.</summary>
    property Ready: Boolean read FReady;

    /// <summary>바깥에서 끌어다 놓은 파일을 받을지. 받으면 <see cref="OnExternalFileDrop"/>.</summary>
    property AcceptHostFileDrop: Boolean read GetAcceptHostFileDrop write SetAcceptHostFileDrop;
    /// <summary>순서도 그림 위에 「편집」 단추를 달지. 누르면 <see cref="OnEditBlock"/>.</summary>
    /// <remarks>주의: 기본 꺼짐 — 단추가 하는 일(창을 열어 원문을 고친다)은 앱이 정하는 것이라,
    ///   켜지 않은 앱에는 누를 것이 없는 단추가 생기지 않게 한다.</remarks>
    property BlockEditButtons: Boolean read FBlockEditButtons write SetBlockEditButtons default False;
    /// <summary>본문 글꼴 이름. 비면 페이지의 기본값.</summary>
    property BodyFontName: string read FBodyFontName write SetBodyFontName;
    /// <summary>본문 글자 크기(px). 0 이면 페이지의 기본값.</summary>
    property BodyFontSize: Integer read FBodyFontSize write SetBodyFontSize;
    /// <summary>웹에서 온 문서의 기준 주소 — 상대 경로 그림이 그 서버를 가리킨다.</summary>
    /// <remarks>주의: 이것이 서 있으면 <see cref="DocumentFolder"/> 는 <b>뜻이 없다</b>. 문서가
    ///   원격에 있다는 뜻이고, 두 기준이 동시에 뜻을 갖는 문서는 없다.</remarks>
    property DocumentBaseUrl: string read FDocumentBaseUrl write SetDocumentBaseUrl;
    /// <summary>문서가 놓인 폴더 — 상대 경로 그림을 가상 호스트에 매핑해 보여 준다.</summary>
    property DocumentFolder: string read FDocumentFolder write SetDocumentFolder;
    /// <summary>지금 고른 글이 있는가.</summary>
    property HasSelection: Boolean read FHasSelection;
    /// <summary>목차 판을 보일지.</summary>
    property OutlineVisible: Boolean read FOutlineVisible write SetOutlineVisible;
    /// <summary>글이 앉을 단의 너비(mm). <c>0</c>(기본)이면 창 너비를 그대로 쓴다.</summary>
    /// <remarks>
    ///   주의: <b>용지 너비가 아니라 글이 앉는 너비</b>다 — A4 세로는 210mm 이고 좌우 여백을
    ///   20mm 씩 두면 <b>170</b>이다. 종이에 나올 줄 길이를 화면에서 미리 보려는 값이므로,
    ///   여백 설정이 따로 있는 앱은 그 값에서 <b>빼서</b> 넘긴다.
    ///   <para>주의: 창이 그보다 좁으면 창 너비가 이긴다 — 좁은 창에서 글이 잘리지 않는다.</para>
    /// </remarks>
    property PageWidthMm: Integer read FPageWidthMm write SetPageWidthMm;
    /// <summary>보이는 최상위 블록의 자리를 <see cref="OnBlockPositions"/> 로 받을지. <b>기본 False</b>.</summary>
    /// <remarks>
    ///   주의: 켜 두면 페이지가 스크롤·크기 변경·렌더 완료 때마다(한 프레임에 하나로 묶어, 같으면 거르고) 보낸다.
    ///   <b>꺼져 있으면 페이지가 재지도 보내지도 않는다</b> — 쓰지 않는 앱에는 비용이 없다.
    ///   <para>주의: 나란히 보기에서 원문 블록과 미리보기 블록을 잇는 띠를 그리려고 둔 것이다.</para>
    /// </remarks>
    property ReportBlockPositions: Boolean read FReportBlockPositions write SetReportBlockPositions default False;
    /// <summary>
    ///   마크다운 표기의 색을 한꺼번에 정한다 — 소스 편집기와 같은 색으로 미리보기를 칠하려는 것이다.
    /// </summary>
    /// <param name="AKinds">갈래 이름. <c>h1</c>~<c>h6</c> · <c>bold</c> · <c>italic</c> · <c>strike</c> ·
    ///   <c>link</c> · <c>quote</c> · <c>inlineCodeBg</c> · <c>codeBlockBg</c>(뒤의 둘은 바탕색).</param>
    /// <param name="AColors">같은 차례의 색. <c>clNone</c>·<c>TColors.SysNone</c> 이면 그 갈래는 페이지 기본값을 쓴다.</param>
    /// <remarks>주의: 한 번에 받는 것은 웹뷰로 메시지를 한 번만 보내려는 것이다. 모르는 갈래 이름은 페이지가 무시한다.</remarks>
    procedure SetMarkupColors(const AKinds: TArray<string>; const AColors: TArray<TColor>);
    /// <summary>코드 블록의 속성 이름·변수에 입힐 색. <c>TColors.SysNone</c> 이면 페이지의 기본값.</summary>
    property SyntaxAttributeColor: TColor read FSyntaxAttributeColor write SetSyntaxAttributeColor;
    /// <summary>코드 블록의 주석에 입힐 색. <c>TColors.SysNone</c> 이면 페이지의 기본값.</summary>
    property SyntaxCommentColor: TColor read FSyntaxCommentColor write SetSyntaxCommentColor;
    /// <summary>코드 블록의 예약어·자료형에 입힐 색. <c>TColors.SysNone</c> 이면 페이지의 기본값.</summary>
    property SyntaxKeywordColor: TColor read FSyntaxKeywordColor write SetSyntaxKeywordColor;
    /// <summary>코드 블록의 함수·클래스 이름에 입힐 색. <c>TColors.SysNone</c> 이면 페이지의 기본값.</summary>
    property SyntaxNameColor: TColor read FSyntaxNameColor write SetSyntaxNameColor;
    /// <summary>코드 블록의 숫자 리터럴·연산자에 입힐 색. <c>TColors.SysNone</c> 이면 페이지의 기본값.</summary>
    property SyntaxNumberColor: TColor read FSyntaxNumberColor write SetSyntaxNumberColor;
    /// <summary>코드 블록의 문자열·정규식에 입힐 색. <c>TColors.SysNone</c> 이면 페이지의 기본값.</summary>
    property SyntaxStringColor: TColor read FSyntaxStringColor write SetSyntaxStringColor;
    /// <summary>확대 비율(%). 100 이 기본.</summary>
    property ZoomPercent: Integer read FZoomPercent write SetZoomPercent;

    /// <summary>웹뷰가 가로챈 글쇠 — 호스트가 되찾을 것을 고른다.</summary>
    property OnAcceleratorKey: TWebViewAccelKeyEvent read GetOnAcceleratorKey write SetOnAcceleratorKey;
    /// <summary>보이는 최상위 블록들의 자리가 바뀌었다 — <see cref="ReportBlockPositions"/> 를 켠 동안만 온다.</summary>
    property OnBlockPositions: TMdBlockPositionsEvent read FOnBlockPositions write FOnBlockPositions;
    /// <summary>본문에서 오른쪽 단추를 눌렀다 — 메뉴는 <b>호스트</b>가 띄운다.</summary>
    property OnContextMenu: TNotifyEvent read FOnContextMenu write FOnContextMenu;
    /// <summary>페이지가 구운 그림을 클립보드에 넣어 달라.</summary>
    property OnCopyImage: TMdImageEvent read FOnCopyImage write FOnCopyImage;
    /// <summary>고른 글을 클립보드에 넣어 달라.</summary>
    property OnCopyText: TMdNoticeEvent read FOnCopyText write FOnCopyText;
    /// <summary>현재 문서의 렌더 응답을 받아 <see cref="Headings"/> 를 갱신했다.</summary>
    /// <remarks>주의: 렌더 실패 응답에도 온다. 실패 내용은 <see cref="OnNotice"/> 로 알린다.</remarks>
    property OnDocumentLoaded: TNotifyEvent read FOnDocumentLoaded write FOnDocumentLoaded;
    /// <summary>순서도의 「편집」 단추를 눌렀다 — <see cref="BlockEditButtons"/> 를 켠 앱만 받는다.</summary>
    property OnEditBlock: TMdEditBlockEvent read FOnEditBlock write FOnEditBlock;
    /// <summary>둘레에 테두리를 그릴지. <b>기본 False</b>.</summary>
    /// <remarks>
    ///   주의: <b>지우는 것이 아니라 끄고 켜는 것</b>이다 — 자리에 따라
    ///   필요할 수 있으므로 스위치로 둔다.
    ///   주의: <b>기본이 False 인 까닭</b>: 이 컨트롤은 문서 하나를 통째로 맡는 <b>크롬 없는</b>
    ///   화면이고, 나란히 놓이는 원문 편집기도 같은 까닭으로 테두리가 없다. 한쪽만 그리면
    ///   화면을 오갈 때 선이 <b>생겼다 사라진다</b>.
    ///   주의: 네이티브 웹뷰가 서면 그 자식 창이 덮어 보이지 않지만, <b>서기 전과 크기가 바뀌는</b>
    ///   <b>동안</b>에는 드러난다 — 그 깜빡임이 눈에 걸린다.
    /// </remarks>
    property ShowBorder: Boolean read FShowBorder write SetShowBorder default False;

    /// <summary>인쇄·PDF 설정 — 용지·여백·배경·머리글·쪽번호.</summary>
    /// <remarks>주의: <b>쪽번호를 내는 길은 <c>HeaderAndFooter</c> 뿐이다</b> — 크로미움은
    ///   <c>@page</c> 의 여백 상자를 지원하지 않아 CSS 로는 찍을 수 없다.</remarks>
    property PrintSettings: TWebViewPrintSettings read FPrintSettings write FPrintSettings;

    /// <summary>청한 HTML 이 왔다 — <see cref="ExportHtml"/> 의 답.</summary>
    property OnExportHtml: TMdExportEvent read FOnExportHtml write FOnExportHtml;
    /// <summary>바깥에서 끌어다 놓은 파일 — <b>여는</b> 일이지 끼워 넣는 일이 아니다.</summary>
    property OnExternalFileDrop: TWebViewFilesEvent read GetOnExternalFileDrop write SetOnExternalFileDrop;
    /// <summary><see cref="Find"/> 의 답으로 일치 개수와 지금 강조된 일치 항목의 순번을 받는다. 순번은 1부터, 없으면 0.</summary>
    property OnFindResult: TMdFindResultEvent read FOnFindResult write FOnFindResult;
    /// <summary>누른 링크의 주소·갈래·<c>Ctrl</c> 상태를 호스트에 넘긴다. 문서 안 앵커는 페이지가 직접 그 자리로 굴린다.</summary>
    property OnLinkClick: TMdLinkEvent read FOnLinkClick write FOnLinkClick;
    /// <summary>문서 링크 위에 마우스가 머물렀다/벗어났다 — 옵시디언의 「페이지 미리보기」 자리.</summary>
    property OnLinkHover: TMdLinkHoverEvent read FOnLinkHover write FOnLinkHover;
    /// <summary>렌더 실패 같은 일을 사용자에게 알릴 한 줄을 받는다. 핸들러가 없으면 로그에 남긴다.</summary>
    property OnNotice: TMdNoticeEvent read FOnNotice write FOnNotice;
    /// <summary>사용자가 목차 판을 닫았다.</summary>
    property OnOutlineClosed: TNotifyEvent read FOnOutlineClosed write FOnOutlineClosed;
    /// <summary>인쇄·PDF 굽기가 끝났다 — <see cref="Print"/> · <see cref="PrintToPdf"/> 의 답.</summary>
    property OnPrintDone: TMdPrintDoneEvent read FOnPrintDone write FOnPrintDone;
    /// <summary>페이지가 준비됐다고 알려 와 뷰어 설정과 본문 렌더 요청을 보냈다.</summary>
    property OnReady: TNotifyEvent read FOnReady write FOnReady;

  public
    function AutomationKind: TAutomationKind; override;
  end;

/// <summary>페이지 번들(아카이브)의 바이트. 실리지 않았으면 빈 배열.</summary>
/// <remarks>
///   주의: <b>번들에는 미리보기 말고 다른 페이지도 들어 있다</b>(수식 편집기 등). 그것을
///   <b>다른 웹뷰</b>에 띄우려면 그 웹뷰에도 같은 아카이브를 실어야 한다 — 아카이브는
///   웹뷰마다 따로 붙는다. 이 함수와 <see cref="SCMdViewPageUrl"/> 이 그 길이다.
///   <para>주의: 호스트가 리소스 이름·주소 규칙을 <b>베껴 적지 않게</b> 하려고 연다. 베껴 적으면
///   번들 구조를 바꿀 때 조용히 어긋난다.</para>
/// </remarks>
function SCMdViewBundleBytes: TBytes;

/// <summary>번들 안의 페이지 하나를 여는 주소.</summary>
/// <param name="APageFile">번들 뿌리 기준 파일 이름(예: <c>math.html</c>).</param>
function SCMdViewPageUrl(const APageFile: string): string;

resourcestring
  SMarkdownViewerBundleReadFailedFormat = '마크다운 번들을 읽지 못했습니다: %s';
  SMarkdownViewerNoWebView2Runtime = '마크다운 뷰어: WebView2 런타임이 없어 미리보기를 띄우지 못한다';
  SMarkdownViewerPageReady = '마크다운 뷰어: 페이지 ready';
  SMarkdownViewerBundleProbeSucceeded = '마크다운 뷰어: 번들 탐색 성공';
  SMarkdownViewerBundleProbeFailedFormat = '마크다운 뷰어: 번들 탐색에 실패했다(HTTP %d)';
  SMarkdownViewerMessageParseFailedIgnored = '마크다운 뷰어: 메시지 파싱 실패(잘못된 JSON) — 무시한다';
  SMarkdownViewerDrawImageFailedFormat = '마크다운 뷰어: 그림을 그리지 못했다 — %s (기준 폴더 «%s»)';
  SMarkdownViewerPageRenderFailedFormat = '마크다운 뷰어: 페이지가 그리다 실패했다: %s';
  SMarkdownViewerDocumentRenderFailed = '이 문서를 그리지 못했습니다';
  SMarkdownViewerRenderDoneFormat = '마크다운 뷰어: 그리기 끝(rev %d · 제목 %d · 원문 %d 자)';
  SMarkdownViewerImageBase64DecodeFailedFormat = '마크다운 뷰어: 그림 base64 를 풀지 못했다: %s: %s';
  SMarkdownViewerMessageHandlerExceptionFormat = '마크다운 뷰어: 메시지 처리 중 예외 — 통로를 지킨다 (%s: %s)';
  SMarkdownViewerBundleLoadBytesFormat = '마크다운 뷰어: 번들 %d 바이트를 웹뷰에 싣는다';
  SMarkdownViewerBundleResourceReadFailedFormat = '마크다운 뷰어: 번들 리소스를 읽지 못했다: %s: %s';
  SMarkdownViewerEngineReadFailed = '미리보기 엔진을 읽지 못했습니다';
  SMarkdownViewerReinstallHint = '설치가 온전하지 않을 수 있습니다. 프로그램을 다시 설치해 보십시오.';
  SMarkdownViewerImageBaseFormat = '마크다운 뷰어: 그림 기준 — 폴더 «%s» 주소 «%s»';
  SMarkdownViewerPreviewLaunchFailed = '미리보기를 띄우지 못했습니다';
  SMarkdownViewerEngineCrashedReopenHint = '미리보기 엔진이 멈췄습니다. 문서를 다시 열어 주십시오.';
  SMarkdownViewerReloadingAfterCrash = '미리보기가 멈춰 다시 불러옵니다.';
  SMarkdownViewerRenderFailedNoticeFormat = '미리보기를 그리지 못했습니다: %s';
  SMarkdownViewerBundleDirIndexNotFoundFormat = '마크다운 뷰어: BundleDir 에서 index.html 을 찾지 못해 패키지 리소스로 대체한다: %s';
  SMarkdownViewerReadyTimeoutFormat = '마크다운 뷰어: %d ms 안에 ready 가 오지 않았다 — 번들 로드나 페이지 스크립트가 실패했을 수 있다';
  SMarkdownViewerEngineTimeoutDetail = '화면 엔진이 제때 응답하지 않았습니다. 문서를 닫았다 다시 열어 보십시오. 되풀이되면 로그를 함께 알려 주십시오.';

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.NetEncoding,   { System.Internal.Base64 — 페이지가 보낸 그림 }
  System.Math,      { Max — 오류 화면의 자리 계산 }
  Winapi.Windows,   { RT_RCDATA · GetRValue }
  Vcl.Color,
  System.Json,
  System.JsonHelpers,
  System.Log,
  Vcl.Themes,
  System.Lang;
{$ENDREGION}

// 주의: 경로 없이 이름만 적는다 — build-packages 가 src 의 .res 를 DCU 폴더로 복사하므로 DCU 만 링크하는
//   앱도 찾는다. `..\res\` 처럼 소스 기준 상대경로를 적으면 앱마다 라이브러리 소스 트리를 -R 로 넣어야 했다.
{$R res\Vcl.MarkdownViewer.res}

const
  { 주의: <b>스킴이 https 가 아닌 것이 핵심이다.</b> https 로 서빙하면 가로채기 전에 호스트 이름
    해석을 먼저 기다려 <b>2초</b>를 문다(편집기 실측: https://local 2119ms · scres://local 199ms).
    값은 네이티브의 LOCAL_URL_PREFIX(dll\webview\src\WebViewContext.h)와 <b>짝</b>이다 —
    한쪽만 고치면 ERR_NAME_NOT_RESOLVED 로 페이지가 한 번도 뜨지 못한다.
    주의: 경로의 첫 조각은 <b>드라이브 문자 자리</b>다(LocalUrlToFilePath 가 「접두」/「드라이브」/「경로」
    로 푼다 — 주의: 중괄호 주석 안에서는 닫는 중괄호를 쓸 수 없어 홑낫표로 적는다).
    아카이브 조회는 그 접두를 떼고 상대경로로 맞추므로 어떤 글자를 써도 닿는다. }
  MDVIEW_ARCHIVE_URL = 'scres://local/z/index.html';

  { 개발용 폴더 번들을 매핑할 가상 호스트.
    주의: <c>.localhost</c> 여야 한다 — <c>.local</c> 은 mDNS, 단일 라벨은 LLMNR/NetBIOS 로 가서
    응답이 없는 2초 타임아웃을 다 채운 뒤에야 가로채기가 이긴다(편집기 실측: 2021ms 대 96ms).
    페이지는 멀쩡히 뜨므로 「원래 느린 것」으로 보여 원인을 찾기 어렵다. }
  MDVIEW_HOST = 'mdview.localhost';
  MDVIEW_URL = 'https://mdview.localhost/index.html';
  { 번들의 테마 변수를 웹뷰가 첫 칠 전에 심는 --sc-* 로 잇는다(TWebView.PageThemeCss). }
  MDVIEW_PAGE_THEME_CSS = '''
    :root{--md-bg:var(--sc-bg);--md-text:var(--sc-text);--md-border:var(--sc-border);--md-accent:var(--sc-accent);}
    ''';

  { 문서가 놓인 폴더를 붙이는 가상 호스트 — 본문의 <b>상대 경로 그림</b>을 보여 주려고 쓴다.
    주의: 번들 호스트와 <b>반드시 달라야 한다</b>: 같은 호스트에 두 폴더를 매핑할 수 없고, 섞으면
      문서 폴더의 파일이 번들 경로를 가릴 수도 있다.
    주의: <c>index.html</c> 의 CSP <c>img-src</c> 에 같은 이름이 적혀 있다 — 둘을 <b>함께</b>
      고쳐야 한다. 한쪽만 고치면 그림만 조용히 차단된다. }
  MDVIEW_ASSETS_HOST = 'mdassets.localhost';
  MDVIEW_ASSETS_BASE = 'https://mdassets.localhost/';

  MDVIEW_RESOURCE = 'MDVIEW_BUNDLE';

  { 주의: 덮개를 걷는 시간 상한. 편집기와 같은 값을 쓴다 — 두 벌로 두면 한쪽만 고쳐진다. }
  MDVIEW_COVER_TIMEOUT_MS = 8000;

{ 번들 아카이브의 뿌리 주소 — <c>MDVIEW_ARCHIVE_URL</c> 에서 파일 이름만 뗀 것이다.
  주의: 두 값을 따로 적지 않는다: 한쪽만 고치면 미리보기는 뜨는데 다른 페이지만 404 가 된다. }
function ArchiveRoot: string;
begin
  Result := MDVIEW_ARCHIVE_URL.Substring(0, MDVIEW_ARCHIVE_URL.LastIndexOf('/') + 1);
end;

function SCMdViewPageUrl(const APageFile: string): string;
begin
  Result := ArchiveRoot + APageFile;
end;

function SCMdViewBundleBytes: TBytes;
begin
  Result := nil;

  try
    var LStream := TResourceStream.Create(HInstance, MDVIEW_RESOURCE, RT_RCDATA);
    try
      SetLength(Result, LStream.Size);

      if LStream.Size > 0 then
      begin
        LStream.ReadBuffer(Result[0], LStream.Size);
      end;
    finally
      LStream.Free;
    end;
  except
    on E: Exception do
    begin
      { 리소스가 없으면 그 기능만 없는 것처럼 물러난다 — 부르는 쪽이 빈 배열을 보고 판단한다. }
      TLog.Instance.Warn(SRes(@SMarkdownViewerBundleReadFailedFormat, [E.Message]),
        'MarkdownViewer');

      Result := nil;
    end;
  end;
end;

{ 델파이 색을 CSS 색으로. <c>TColors.SysNone</c>(= clNone)이면 빈 문자열을 내어 페이지가
  <b>제 기본값</b>을 쓰게 한다 — 검정으로 떨어뜨리면 어두운 테마에서 글자가 사라진다. }
function ColorToHexColor(AColor: TColor): string;
begin
  if AColor = TColors.SysNone then
  begin
    Exit('');
  end;

  var LRGB := ColorToRGB(AColor);

  Result := Format('#%.2x%.2x%.2x', [GetRValue(LRGB), GetGValue(LRGB), GetBValue(LRGB)]);
end;

{ 한 줄 JSON 을 페이지로 보내고 <b>객체를 해제한다</b> — 모든 송신이 이 자리를 지난다.

  주의: <b>준비 전이면 버린다.</b> 큐에 쌓아 두지 않는 까닭: 준비되면 호스트가 상태(자산 기준·
    글꼴·목차·본문)를 <c>PushState</c> 로 <b>처음부터 다시</b> 보내므로, 쌓아 둔 것은 그때
    이미 낡은 값이다. 쌓아 두면 그 낡은 값이 새 값을 <b>덮는다</b>.

  주의: <b>메서드가 아니라 유닛 함수</b>인 까닭: 인자 형이 <c>TJsonObject</c> 라 메서드로 두면
    <c>System.Json</c> 을 <b>interface</b> uses 에 올려야 한다. 그러면 이 유닛을 쓰는 모든 곳이
    그것을 함께 들이고, <c>System.Value</c> 와 같이 쓰는 유닛에서 <c>IValue</c> 가 가려진다
    (C:\works\CLAUDE.md 의 실측). 구현부에만 두는 편이 값이 싸다. }
procedure PostJson(AWebView: TWebView; AMsg: TJsonObject; AReady: Boolean);
begin
  try
    if AReady and Assigned(AWebView) then
    begin
      AWebView.PostWebMessage(AMsg.ToJSON);
    end;
  finally
    AMsg.Free;
  end;
end;

{$REGION 'TMarkdownViewerCover'}

procedure TMarkdownViewerCover.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.Clear(Theme('bg'));

  if FTitle = '' then
  begin
    Exit;
  end;

  { 좁은 판에서도 읽히게 좌우를 넉넉히 비운다. }
  var LPad := MulDiv(32, CurrentPPI, 96);
  var LWidth := Max(MulDiv(160, CurrentPPI, 96), ClientWidth - LPad * 2);
  var LLeft := (ClientWidth - LWidth) div 2;

  D2D.SetFont('', 12, False, False);

  var LTitleH := Round(D2D.TextHeightForWidth(FTitle, LWidth) + D2D.TextHeight('가') * 0.4);

  D2D.SetFont('', 9, False, False);

  var LDetailH := 0;

  if FDetail <> '' then
  begin
    LDetailH := Round(D2D.TextHeightForWidth(FDetail, LWidth) + D2D.TextHeight('가') * 0.6);
  end;

  { 가운데에 놓는다 — 위에 붙이면 넓은 창에서 외따로 떠 보인다. }
  var LTop := Max(LPad, (ClientHeight - LTitleH - LDetailH) div 2);

  D2D.SetFont('', 12, False, False);
  D2D.DrawTextRect(Rect(LLeft, LTop, LLeft + LWidth, LTop + LTitleH), FTitle,
    taCenter, Theme('text'), 1.0, 0, False);

  if FDetail <> '' then
  begin
    D2D.SetFont('', 9, False, False);
    D2D.DrawTextRect(Rect(LLeft, LTop + LTitleH, LLeft + LWidth, LTop + LTitleH + LDetailH),
      FDetail, taCenter, Theme('text.secondary'), 1.0, 0, False);
  end;
end;

{$ENDREGION}

{$REGION 'TMarkdownViewer'}

constructor TMarkdownViewer.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FAliveToken := TAsync.NewAliveToken;

  { 주의: 인쇄 기본값 — 배경 켬·여백 「정하지 않음」. 까닭은 그 레코드의 설명에. }
  FPrintSettings := TWebViewPrintSettings.Default;

  { 주의: 색 여섯의 기본은 <c>SysNone</c> 이다 — 「정하지 않음」이라는 뜻이고, 그때 페이지가
    <b>제 기본값</b>을 쓴다. 검정으로 두면 어두운 테마에서 코드가 사라진다. }
  FSyntaxAttributeColor := TColors.SysNone;
  FSyntaxCommentColor := TColors.SysNone;
  FSyntaxKeywordColor := TColors.SysNone;
  FSyntaxNameColor := TColors.SysNone;
  FSyntaxNumberColor := TColors.SysNone;
  FSyntaxStringColor := TColors.SysNone;
  FZoomPercent := 100;

  FWebView := TWebView.Create(Self);
  FWebView.Parent := Self;
  FWebView.Align := alClient;

  { 번들 기본값(글자 #1a1a1a 등)은 밝은 테마에 고정돼 있어 --md-* 를 --sc-* 로 잇는다.
    --sc-* 는 웹뷰의 문서 생성 스크립트가 넣는다(setTheme 은 더 이상 색을 보내지 않는다). }
  FWebView.PageThemeCss := MDVIEW_PAGE_THEME_CSS;

  FWebView.ShowBorder := FShowBorder;

  { 주의: <b>링크 위의 상태 띠를 끈다.</b> 크로미움은 링크에 마우스를 올리면 왼쪽 아래에 그
    주소를 띄우는데, 우리 페이지의 주소는 <c>scres://local/z/index.html#…</c> 다 —
    사용자에게 <b>뜻이 없고</b> 내부 구조를 드러낸다.
    주의: 브라우저에서는 「어디로 가는지 미리 보여 주는」 쓸모가 있지만, 여기서는 <b>링크를
      우리가 가로채</b> 호스트가 열지 웹뷰가 항해하지 않는다 — 그 주소는 갈 곳이 아니다. }
  FWebView.SetSetting(wvsStatusBar, False);
  FWebView.OnNavigationCompleted := HandleNavigationCompleted;
  FWebView.OnWebMessage := HandleWebMessage;
  FWebView.OnPrintDone := HandlePrintDone;
  FWebView.OnProcessFailed := HandleProcessFailed;
end;

destructor TMarkdownViewer.Destroy;
begin
  { 주의: <b>가장 먼저 내린다.</b> 늦게 도착하는 비동기 콜백이 이 값만 보고 물러난다.
    주의: <b>여기서 페이지를 기다리지 않는다.</b> 동기 스크립트 호출을 소멸 경로에 두는 순간
    「닫히지 않는다」가 되돌아온다 — 이 컨트롤이 존재하는 이유가 바로 그것이다. }
  FAliveToken.Alive := False;

  { 주의: 소유자 체인이 FWebView 를 대신 해제하기 전에 콜백부터 끊는다 — 파괴 도중 자식이
    신호를 한 번 더 쏘는 사고를 막는다(전역 CLAUDE.md 의 이벤트 함정). }
  if Assigned(FWebView) then
  begin
    FWebView.OnNavigationCompleted := nil;
    FWebView.OnWebMessage := nil;
    FWebView.OnPrintDone := nil;
    FWebView.OnProcessFailed := nil;
  end;

  inherited;
end;

procedure TMarkdownViewer.CreateWnd;
begin
  inherited;

  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  // 부모가 바뀌어도 웹뷰가 페이지를 들고 있다가 다시 붙으므로 다시 싣지 않는다 — 싣으면 두 번 로드된다.
  if FInitialized then
  begin
    Exit;
  end;

  FInitialized := True;

  { 주의: IsRuntimeInstalled 는 lumiwebview.dll 이 없어도 예외 없이 False 를 돌려준다 —
    따로 try..except 로 감쌀 필요가 없다. }
  if not TWebView.IsRuntimeInstalled then
  begin
    FNoRuntime := True;

    TLog.Instance.Warn(SRes(@SMarkdownViewerNoWebView2Runtime), 'MarkdownViewer');

    Exit;
  end;

  LoadBundle;
end;

procedure TMarkdownViewer.DoDocumentLoaded;
begin
  if Assigned(FOnDocumentLoaded) then
  begin
    FOnDocumentLoaded(Self);
  end;
end;

procedure TMarkdownViewer.DoLinkClick(const AHref, AKind: string; ACtrl: Boolean);
begin
  if Assigned(FOnLinkClick) then
  begin
    FOnLinkClick(Self, AHref, AKind, ACtrl);
  end;
end;

procedure TMarkdownViewer.DoLinkHover(const AHref, AKind: string; const AScreenPos: TPoint);
begin
  if Assigned(FOnLinkHover) then
  begin
    FOnLinkHover(Self, AHref, AKind, AScreenPos);
  end;
end;

procedure TMarkdownViewer.DoNotice(const AText: string);
begin
  if Assigned(FOnNotice) then
  begin
    FOnNotice(Self, AText);

    Exit;
  end;

  { 알릴 곳이 없어도 <b>어딘가에는 남긴다</b> — 조용히 사라지면 무엇이 일어났는지 알 길이 없다. }
  TLog.Instance.Info(AText, 'MarkdownViewer');
end;

procedure TMarkdownViewer.DoReady;
begin
  { 주의: <b>성공도 남긴다.</b> 실패만 찍어 두면 「실패 기록이 없다」가 <b>잘 됐다</b>인지
    <b>여기까지 오지도 못했다</b>인지 가르지 못한다(미리보기가 빈 채인데 로그도
    비어 있는 경우). 한 줄이 그 갈림을 없앤다. }
  TLog.Instance.Debug(SRes(@SMarkdownViewerPageReady), 'MarkdownViewer');

  if Assigned(FOnReady) then
  begin
    FOnReady(Self);
  end;
end;

procedure TMarkdownViewer.HandleNavigationCompleted(ASender: TObject; ASuccess: Boolean;
  AStatusCode: Integer);
begin
  if ASuccess then
  begin
    TLog.Instance.Debug(SRes(@SMarkdownViewerBundleProbeSucceeded), 'MarkdownViewer');

    Exit;
  end;

  { 주의: 탐색이 실패하면 <c>ready</c> 가 영영 오지 않는다 — 그 사실을 남긴다. 화면에는 빈 판이
    보일 뿐이라 로그가 없으면 「왜 아무것도 안 나오는지」를 알 길이 없다. }
  TLog.Instance.Error(SRes(@SMarkdownViewerBundleProbeFailedFormat, [AStatusCode]), 'MarkdownViewer');
end;

procedure TMarkdownViewer.HandleWebMessage(ASender: TObject; const AJson: string);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  var LObj := TJsonHelper.TryParseObj(AJson);

  if not Assigned(LObj) then
  begin
    TLog.Instance.Warn(SRes(@SMarkdownViewerMessageParseFailedIgnored), 'MarkdownViewer');

    Exit;
  end;

  { 주의: <b>앱이 던진 예외가 여기서 밖으로 나가면 안 된다.</b> 이 메서드는 <b>WebView2 의
    콜백 스택 위</b>에서 돈다 — 그 위로 예외를 올리면 크로미움의 메시지 통로가 그 자리에서
    끊기고, 그러면 페이지는 멀쩡히 그리는데 <b>호스트가 아무것도 듣지 못한다</b>. 화면에는
    「미리보기가 멈췄다」로 보이고 로그에는 한 줄도 남지 않는다.
    주의: <b>우리 코드만의 문제가 아니다</b>: <c>openLink</c>·<c>dropFiles</c>·<c>rendered</c> 는
      전부 <b>앱의 이벤트 핸들러</b>를 부른다. 그쪽에서 무엇이 터질지 이 컨트롤은 모른다.
    주의: 삼키지 않는다 — 로그에 남긴다. 여기서 다시 던지면 통로가 끊기므로 <b>여기서 멈춘다</b>. }
  try
   try
    var LType := LObj.Str('type');

    if LType = 'ready' then
    begin
      FReady := True;

      { 페이지가 새로 섰다 — 들고 있던 것을 <b>전부</b> 다시 민다. }
      PushState;
      DoReady;

      Exit;
    end;

    { 주의: <b>그리지 못한 그림은 로그로 남긴다.</b> 화면에는 깨진 아이콘 하나뿐이라 주소가
      틀린 것인지·파일이 없는 것인지·기준 폴더가 안 잡힌 것인지 <b>가릴 길이 없다</b>.
      여기 남은 주소 한 줄이면 곧바로 갈린다. }
    if LType = 'imageFailed' then
    begin
      TLog.Instance.Warn(SRes(@SMarkdownViewerDrawImageFailedFormat, [LObj.Str('src'), FDocumentFolder]), 'MarkdownViewer');

      Exit;
    end;

    if LType = 'rendered' then
    begin
      { 주의: <b>늦게 온 응답은 버린다</b>(설계 §2 규칙 ②). 렌더는 비동기(mermaid 청크)라
        옛 판이 새 판보다 늦게 끝날 수 있고, 그대로 받으면 <b>목차가 한 박자 옛 문서를
        가리킨다</b>. 페이지 쪽에도 같은 규칙이 있지만 <b>양쪽에 둔다</b> — 한쪽만 두면
        반대 방향 경합이 남는다. }
      if LObj.Int('revision', -1) <> FRevision then
      begin
        Exit;
      end;

      { 주의: <b>실패한 까닭을 버리지 않는다.</b> 페이지는 렌더가 터지면 <c>rendered</c> 에
        <c>error</c> 를 실어 보낸다(그쪽 <c>catch</c> 가 「조용히 죽지 않는다」고 적어 두었다).
        <b>여기서 읽지 않으면</b> 호스트는 「잘 그렸다」로 넘어가고, 화면은 비어 있고, 로그에도
        한 줄이 없어 <b>무엇이 잘못됐는지 알 길이 없다</b>.
        주의: 페이지가 절반, 호스트가 절반인 배선은 한쪽만 이어 두면 <b>이은 쪽의 수고가 통째로
          사라진다</b> — 테마 배선 다섯 가닥과 같은 모양이다. }
      var LError := LObj.Str('error');

      if LError <> '' then
      begin
        TLog.Instance.Error(SRes(@SMarkdownViewerPageRenderFailedFormat, [LError]),
          'MarkdownViewer');

        DoNotice(SRes(@SMarkdownViewerRenderFailedNoticeFormat, [LError]));

        { 화면에도 남긴다 — 상태줄 한 줄은 지나가고, 사용자는 <b>빈 판</b>을 보게 된다. }
        ShowCoverError(SRes(@SMarkdownViewerDocumentRenderFailed), LError);
      end;

      var LList := LObj.PathArr('headings');

      { 주의: <b>성공도 적는다</b>. <c>error</c> 가 있을 때만 적으면, 「미리보기가 안 보인다」의
        절반인 <b>그리기가 아예 끝나지 않은</b> 경우에 로그에는 <c>ready</c> 까지만 남아
        <b>페이지가 죽은 것인지 보낼 글이 없던 것인지</b> 가릴 수 없다. 제목 0 · 글자 0 도 뜻이 있는 값이다. }
      var LHeadCount := 0;

      if Assigned(LList) then
      begin
        LHeadCount := LList.Count;
      end;

      TLog.Instance.Debug(SRes(@SMarkdownViewerRenderDoneFormat, [FRevision, LHeadCount, Length(FMarkdown)]), 'MarkdownViewer');

      if Assigned(LList) then
      begin
        SetLength(FHeadings, LList.Count);

        for var I := 0 to LList.Count - 1 do
        begin
          var LItem := LList.O[I];

          FHeadings[I].Level := LItem.Int('level', 1);
          FHeadings[I].Text := LItem.Str('text');
          FHeadings[I].Line := LItem.Int('line', 0);
          FHeadings[I].Id := LItem.Str('id');
        end;
      end
      else
      begin
        SetLength(FHeadings, 0);
      end;

      DoDocumentLoaded;

      Exit;
    end;

    if LType = 'openLink' then
    begin
      DoLinkClick(LObj.Str('href'), LObj.Str('kind'),
        LObj.Bool('ctrl', False));

      Exit;
    end;

    if LType = 'linkHover' then
    begin
      // 주의: 페이지는 웹뷰 안의 장치 픽셀로 보낸다 — 웹뷰가 이 컨트롤의 클라이언트를 채우므로 그대로 옮긴다.
      var LAt := ClientToScreen(Point(LObj.Int('x', 0), LObj.Int('y', 0)));
      DoLinkHover(LObj.Str('href'), LObj.Str('kind'), LAt);

      Exit;
    end;

    if LType = 'viewPlace' then
    begin
      { 지금 보이는 자리. 미리보기 → 소스로 넘어갈 때 이 값으로 맞춘다. }
      FActivePlaceRatio := LObj.Float('ratio', 0);
      FActiveHeadingText := LObj.Str('headingText');
      FActiveHeadingLevel := LObj.Int('headingLevel', 0);
      FActiveHeadingOrdinal := LObj.Int('headingOrdinal', 0);
      FHasSelection := LObj.Bool('hasSelection', False);

      Exit;
    end;

    if LType = 'findResult' then
    begin
      if Assigned(FOnFindResult) then
      begin
        FOnFindResult(Self, LObj.Int('matchCount', 0),
          LObj.Int('currentIndex', 0));
      end;

      Exit;
    end;

    if LType = 'contextMenu' then
    begin
      FHasSelection := LObj.Bool('hasSelection', False);

      if Assigned(FOnContextMenu) then
      begin
        FOnContextMenu(Self);
      end;

      Exit;
    end;

    if LType = 'copyText' then
    begin
      { 주의: 클립보드에 넣는 것은 <b>호스트</b>다 — 페이지에는 그 권한이 없다. }
      if Assigned(FOnCopyText) then
      begin
        FOnCopyText(Self, LObj.Str('text'));
      end;

      Exit;
    end;

    if LType = 'copyImage' then
    begin
      if Assigned(FOnCopyImage) then
      begin
        var LPng := LObj.Str('png');

        try
          FOnCopyImage(Self, TNetEncoding.Base64.DecodeStringToBytes(LPng));
        except
          on E: Exception do
          begin
            { 주의: 삼키지 않고 남긴다 — 그림이 조용히 안 붙으면 「복사가 안 된다」로만 겪힌다. }
            TLog.Instance.Warn(SRes(@SMarkdownViewerImageBase64DecodeFailedFormat, [E.ClassName, E.Message]), 'MarkdownViewer');
          end;
        end;
      end;

      Exit;
    end;

    if LType = 'exportedHtml' then
    begin
      if Assigned(FOnExportHtml) then
      begin
        var LFormat := mdefFile;
        var LFlavor := LObj.Str('flavor');

        if LFlavor = 'naver' then
        begin
          LFormat := mdefNaver;
        end
        else
        if LFlavor = 'doc' then
        begin
          LFormat := mdefDoc;
        end;

        FOnExportHtml(Self, LFormat, LObj.Str('html'),
          LObj.Int('imageCount', 0));
      end;

      Exit;
    end;

    if LType = 'outlineClosed' then
    begin
      { 사용자가 판을 닫았다 — 우리 값도 따라 내려야 다음 토글이 맞는다. }
      FOutlineVisible := False;

      if Assigned(FOnOutlineClosed) then
      begin
        FOnOutlineClosed(Self);
      end;

      Exit;
    end;

    if LType = 'blockPositions' then
    begin
      { 주의: 꺼진 뒤에 늦게 도착한 것은 버린다 — 끈 앱이 받을 까닭이 없다. }
      if not FReportBlockPositions or not Assigned(FOnBlockPositions) then
      begin
        Exit;
      end;

      var LBlocks: TMdBlockPositions := nil;
      var LList := LObj.PathArr('blocks');

      if Assigned(LList) then
      begin
        SetLength(LBlocks, LList.Count);

        { 주의: 페이지는 <b>웹뷰 안</b>의 좌표를 준다 — 테두리를 켜면 웹뷰가 그만큼 안쪽에 서므로 이 컨트롤의 좌표로 옮긴다. }
        for var I := 0 to LList.Count - 1 do
        begin
          var LItem := LList.A[I];

          LBlocks[I].Line := LItem.I[0];
          LBlocks[I].LineEnd := LItem.I[1];
          LBlocks[I].Top := LItem.I[2] + FWebView.Top;
          LBlocks[I].Bottom := LItem.I[3] + FWebView.Top;
        end;
      end;

      FOnBlockPositions(Self, LBlocks);

      Exit;
    end;

    if LType = 'editBlock' then
    begin
      if Assigned(FOnEditBlock) then
      begin
        FOnEditBlock(Self, LObj.Int('line', -1), LObj.Str('source'));
      end;

      Exit;
    end;

    if LType = 'notice' then
    begin
      DoNotice(LObj.Str('text'));

      Exit;
    end;

    { 주의: 모르는 갈래는 <b>조용히 버린다</b> — 페이지가 호스트보다 앞서 나갈 수 있고(개발 중
      번들을 갈아 끼울 때), 그때마다 경고를 쏟으면 로그가 못 쓰게 된다. }
   except
     on E: Exception do
     begin
       TLog.Instance.Error(SRes(@SMarkdownViewerMessageHandlerExceptionFormat, [E.ClassName, E.Message]), 'MarkdownViewer');
     end;
   end;
  finally
    LObj.Free;
  end;
end;

procedure TMarkdownViewer.LoadBundle;
begin
  // 다시 싣는 것이니 지난번 오류 화면은 걷는다 — 남으면 새 페이지를 가린다.
  HideCover;
  ArmReadyWatchdog;

  { 새 탐색이니 페이지의 ready 핸드셰이크를 다시 기다린다. FMarkdown 은 건드리지 않는다 —
    ready 가 오면 HandleWebMessage 가 그 값을 다시 밀어 넣는다. }
  FReady := False;
  SetLength(FHeadings, 0);

  var LUrl := MDVIEW_ARCHIVE_URL;

  if FBundleDir <> '' then
  begin
    var LIndexPath := TPath.Combine(FBundleDir, 'index.html');

    if TFile.Exists(LIndexPath) then
    begin
      FWebView.AddVirtualHost(MDVIEW_HOST, FBundleDir);
      LUrl := MDVIEW_URL;
    end
    else
    begin
      { 주의: 조용히 리소스로 떨어지지 않는다 — 오타를 냈을 때 「왜 옛 번들이 뜨는지」 알 길이 없다. }
      TLog.Instance.Warn(SRes(@SMarkdownViewerBundleDirIndexNotFoundFormat, [LIndexPath]), 'MarkdownViewer');
    end;
  end;

  if LUrl = MDVIEW_ARCHIVE_URL then
  begin
    try
      var LStream := TResourceStream.Create(HInstance, MDVIEW_RESOURCE, RT_RCDATA);
      try
        var LBytes: TBytes;
        SetLength(LBytes, LStream.Size);

        if LStream.Size > 0 then
        begin
          LStream.ReadBuffer(LBytes[0], LStream.Size);
        end;

        { 주의: <b>번들이 실제로 실렸는지를 남긴다.</b> 여기서 크기가 0 이면 리소스가 안 박힌
          것이고, 크기는 멀쩡한데 뒤이어 「탐색 성공」이 없으면 <b>네이티브가 아카이브를
          못 푼 것</b>이다 — 그쪽은 실패해도 조용히 버리므로(ZipArchive.OpenMemory 가
          false 면 m_archive 를 reset 한다) 이 두 줄 사이가 유일한 갈림이다.
          주의: 뷰어가 <b>탭마다</b> 만들어지므로 이 줄의 <b>개수</b>가 곧 웹뷰 수다 — 뒤쪽
            탭부터 실패하는 모양이면 자원 고갈이 드러난다. }
        TLog.Instance.Debug(SRes(@SMarkdownViewerBundleLoadBytesFormat, [LStream.Size]), 'MarkdownViewer');

        { DLL 이 버퍼를 내부 복사하므로 곧바로 해제해도 된다(Vcl.Edge.SetArchiveMemory 설명). }
        FWebView.SetArchiveMemory(LBytes);
      finally
        LStream.Free;
      end;
    except
      on E: Exception do
      begin
        TLog.Instance.Error(SRes(@SMarkdownViewerBundleResourceReadFailedFormat, [E.ClassName, E.Message]), 'MarkdownViewer');

        { 주의: 여기서 그냥 나가면 <b>덮개만 남은 빈 판</b>이 되고, 8초 뒤 상한이 걷으면 그 밑에서
          크로미움 오류 페이지가 나온다. 우리 화면으로 말한다. }
        ShowCoverError(SRes(@SMarkdownViewerEngineReadFailed),
          SRes(@SMarkdownViewerReinstallHint));

        Exit;
      end;
    end;
  end;

  FWebView.Navigate(LUrl);
end;
function TMarkdownViewer.CopyToClipboard: Boolean;
begin
  Result := FReady;

  if not Result then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'copySelection';
  PostJson(FWebView, LMsg, FReady);
end;

function TMarkdownViewer.ExportHtml(AFormat: TMdExportFormat): Boolean;
begin
  Result := FReady;

  if not Result then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'exportHtml';

  case AFormat of
    mdefNaver:
    begin
      LMsg.S['flavor'] := 'naver';
    end;

    mdefDoc:
    begin
      LMsg.S['flavor'] := 'doc';
    end;
  else
    LMsg.S['flavor'] := 'file';
  end;

  PostJson(FWebView, LMsg, FReady);
end;

function TMarkdownViewer.Find(const AText: string; ABackward, AMatchCase: Boolean): Boolean;
begin
  Result := FReady;

  if not Result then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'find';
  LMsg.S['text'] := AText;
  LMsg.B['matchCase'] := AMatchCase;

  { -1 = 이전 · 1 = 다음. 글자가 바뀌었을 때는 호스트가 같은 글자로 다시 부르므로
    페이지가 「제자리에서 다시 세기」를 스스로 판단한다. }
  if ABackward then
  begin
    LMsg.I['step'] := -1;
  end
  else
  begin
    LMsg.I['step'] := 1;
  end;

  PostJson(FWebView, LMsg, FReady);
end;

procedure TMarkdownViewer.FindClear;
begin
  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'findClear';
  PostJson(FWebView, LMsg, FReady);
end;

function TMarkdownViewer.GetAcceptHostFileDrop: Boolean;
begin
  Result := FWebView.AllowExternalDrop;
end;

function TMarkdownViewer.GetOnAcceleratorKey: TWebViewAccelKeyEvent;
begin
  Result := FWebView.OnAcceleratorKey;
end;

function TMarkdownViewer.GetOnExternalFileDrop: TWebViewFilesEvent;
begin
  Result := FWebView.OnExternalFileDrop;
end;

{ 문서 폴더를 가상 호스트에 매핑하고 그 기준을 페이지에 알린다.
  주의: <b>웹에서 온 문서가 우선</b>이다 — DocumentBaseUrl 이 서 있으면 문서 자체가 원격에 있고,
    그때 상대 경로는 그 서버를 가리킨다. 로컬 폴더 매핑을 함께 걸 이유가 없다. }
procedure TMarkdownViewer.PostAssetsBase;
begin
  var LBase := FDocumentBaseUrl;

  if (LBase = '') and (FDocumentFolder <> '') then
  begin
    { 주의: 같은 호스트 이름으로 다시 부르면 매핑이 «교체»된다 — 문서를 바꿀 때마다 불러도 된다. }
    FWebView.AddVirtualHost(MDVIEW_ASSETS_HOST, FDocumentFolder);
    LBase := MDVIEW_ASSETS_BASE;
  end;

  { 그림이 안 보일 때 <b>가장 먼저 봐야 할 두 값</b>이다 — 기준이 비어 있으면 상대 경로
    그림은 번들 쪽을 가리켜 전부 깨진다. }
  TLog.Instance.Debug(SRes(@SMarkdownViewerImageBaseFormat, [FDocumentFolder, LBase]), 'MarkdownViewer');

  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'setAssetsBase';
  LMsg.S['base'] := LBase;
  PostJson(FWebView, LMsg, FReady);
end;

procedure TMarkdownViewer.PostBlockEdit;
begin
  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'setBlockEdit';
  LMsg.B['enabled'] := FBlockEditButtons;
  PostJson(FWebView, LMsg, FReady);
end;

procedure TMarkdownViewer.PostBlockReport;
begin
  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'setBlockReport';
  LMsg.B['enabled'] := FReportBlockPositions;
  PostJson(FWebView, LMsg, FReady);
end;

procedure TMarkdownViewer.PostOutlineVisible;
begin
  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'setOutline';
  LMsg.B['visible'] := FOutlineVisible;
  PostJson(FWebView, LMsg, FReady);
end;

procedure TMarkdownViewer.ArmReadyWatchdog;
begin
  if (csDesigning in ComponentState) or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  Inc(FCoverSeq);

  var LSeq := FCoverSeq;
  var LToken := FAliveToken;

  { 주의: <b>시간 상한을 둔다.</b> <c>ready</c> 가 끝내 오지 않으면(번들 로드 실패·페이지 스크립트
    오류) 빈 판만 보이는 앱이 된다 — 그것이 결함을 가리는 가장 나쁜 모양이다. }
  TAsync.Delay(MDVIEW_COVER_TIMEOUT_MS,
    procedure
    begin
      { 주의: Self 를 만지기 전에 생존부터 본다 — 이 예약은 취소할 수 없다. }
      if not LToken.Alive then
      begin
        Exit;
      end;

      { 그 사이 ready 가 왔거나 다시 로드했으면 이 예약은 남의 세대 것이다. }
      if LSeq <> FCoverSeq then
      begin
        Exit;
      end;

      TLog.Instance.Warn(SRes(@SMarkdownViewerReadyTimeoutFormat, [MDVIEW_COVER_TIMEOUT_MS]),
        'MarkdownViewer');

      { 주의: 걷지 않고 우리 화면으로 말한다 — 웹뷰를 드러내면 크로미움 오류 페이지가 우리 내부
        주소(scres://…)를 그대로 보여 준다. }
      ShowCoverError(SRes(@SMarkdownViewerPreviewLaunchFailed),
        SRes(@SMarkdownViewerEngineTimeoutDetail));
    end);
end;

procedure TMarkdownViewer.ShowCoverError(const ATitle, ADetail: string);
begin
  if (csDesigning in ComponentState) or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  if not Assigned(FCover) then
  begin
    var LCover := TMarkdownViewerCover.Create(Self);

    // Parent 를 가장 먼저 — 그 뒤 설정들이 창 핸들을 요구한다.
    LCover.Parent := Self;
    LCover.Align := alClient;

    FCover := LCover;
  end;

  // 세대를 올려 둔다 — 대기 중인 감시가 이 화면을 되풀이해 세우지 않게.
  Inc(FCoverSeq);

  FCover.Title := ATitle;
  FCover.Detail := ADetail;
  FCover.Visible := True;

  // VCL 이 모든 창 컨트롤에 WS_CLIPSIBLINGS 를 주므로 위로 올려 두면 웹뷰가 이 자리를 침범하지 못한다.
  FCover.BringToFront;
  FCover.Invalidate;
end;

procedure TMarkdownViewer.HideCover;
begin
  // 먼저 세대를 올린다 — 예약해 둔 감시가 자기 세대가 아님을 보고 물러난다.
  Inc(FCoverSeq);

  if Assigned(FCover) then
  begin
    FCover.Visible := False;
  end;
end;

procedure TMarkdownViewer.PostTypography;
begin
  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'setTypography';
  LMsg.S['bodyFont'] := FBodyFontName;
  LMsg.I['bodySize'] := FBodyFontSize;
  LMsg.I['pageWidthMm'] := FPageWidthMm;

  { 주의: <c>zoomPercent</c> 를 싣지 않는다 — 확대는 <b>웹뷰의 네이티브 ZoomFactor</b> 가 한다
    (<c>SetZoomPercent</c> 참조). 페이지에는 이 값을 <b>읽는 규칙이 없다</b>. }

  var LSyntax := LMsg.O['syntax'];
  LSyntax.S['keyword'] := ColorToHexColor(FSyntaxKeywordColor);
  LSyntax.S['string'] := ColorToHexColor(FSyntaxStringColor);
  LSyntax.S['number'] := ColorToHexColor(FSyntaxNumberColor);
  LSyntax.S['comment'] := ColorToHexColor(FSyntaxCommentColor);
  LSyntax.S['name'] := ColorToHexColor(FSyntaxNameColor);
  LSyntax.S['attribute'] := ColorToHexColor(FSyntaxAttributeColor);

  // 주의: 색 없음은 싣지 않는다 — 빠진 갈래는 페이지가 변수를 지워 style.css 의 기본값이 이긴다.
  var LMarkup := LMsg.O['markup'];

  for var I := 0 to System.Math.Min(High(FMarkupKinds), High(FMarkupColors)) do
  begin
    if (FMarkupColors[I] <> clNone) and (FMarkupColors[I] <> TColors.SysNone) then
    begin
      LMarkup.S[FMarkupKinds[I]] := ColorToHexColor(FMarkupColors[I]);
    end;
  end;

  PostJson(FWebView, LMsg, FReady);
end;

procedure TMarkdownViewer.SetMarkupColors(const AKinds: TArray<string>; const AColors: TArray<TColor>);
begin
  FMarkupKinds := Copy(AKinds);
  FMarkupColors := Copy(AColors);
  PostTypography;
end;

procedure TMarkdownViewer.ScrollToLine(ALine: Integer);
begin
  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'scrollToLine';
  LMsg.I['line'] := ALine;
  PostJson(FWebView, LMsg, FReady);
end;

procedure TMarkdownViewer.ScrollToPlace(const AHeadingText: string;
  AHeadingLevel, AHeadingOrdinal: Integer; ARatio: Double);
begin
  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'scrollToPlace';
  LMsg.S['headingText'] := AHeadingText;
  LMsg.I['headingLevel'] := AHeadingLevel;
  LMsg.I['headingOrdinal'] := AHeadingOrdinal;
  LMsg.F['ratio'] := ARatio;
  PostJson(FWebView, LMsg, FReady);
end;

procedure TMarkdownViewer.SelectAll;
begin
  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'selectAll';
  PostJson(FWebView, LMsg, FReady);
end;

procedure TMarkdownViewer.SetAcceptHostFileDrop(AValue: Boolean);
begin
  FWebView.AllowExternalDrop := AValue;
end;

procedure TMarkdownViewer.SetReportBlockPositions(AValue: Boolean);
begin
  if FReportBlockPositions = AValue then
  begin
    Exit;
  end;

  FReportBlockPositions := AValue;
  { 주의: 페이지가 아직 서지 않았으면 보내지 않는다(PostJson) — ready 때 PushState 가 이 값을 다시 민다. }
  PostBlockReport;
end;

procedure TMarkdownViewer.SetBlockEditButtons(AValue: Boolean);
begin
  if FBlockEditButtons = AValue then
  begin
    Exit;
  end;

  FBlockEditButtons := AValue;
  PostBlockEdit;
  { 주의: 이미 그려진 문서에는 단추가 없다 — 다시 그려야 붙는다. }
  PostRender;
end;

procedure TMarkdownViewer.SetBodyFontName(const AValue: string);
begin
  if FBodyFontName = AValue then
  begin
    Exit;
  end;

  FBodyFontName := AValue;
  PostTypography;
end;

procedure TMarkdownViewer.SetBodyFontSize(AValue: Integer);
begin
  if FBodyFontSize = AValue then
  begin
    Exit;
  end;

  FBodyFontSize := AValue;
  PostTypography;
end;

procedure TMarkdownViewer.SetPageWidthMm(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FPageWidthMm = AValue then
  begin
    Exit;
  end;

  FPageWidthMm := AValue;
  PostTypography;
end;

procedure TMarkdownViewer.SetDocumentBaseUrl(const AValue: string);
begin
  if FDocumentBaseUrl = AValue then
  begin
    Exit;
  end;

  FDocumentBaseUrl := AValue;
  PostAssetsBase;
end;

procedure TMarkdownViewer.SetDocumentFolder(const AValue: string);
begin
  if FDocumentFolder = AValue then
  begin
    Exit;
  end;

  FDocumentFolder := AValue;
  PostAssetsBase;
end;

procedure TMarkdownViewer.SetOnAcceleratorKey(AValue: TWebViewAccelKeyEvent);
begin
  FWebView.OnAcceleratorKey := AValue;
end;

procedure TMarkdownViewer.SetOnExternalFileDrop(AValue: TWebViewFilesEvent);
begin
  FWebView.OnExternalFileDrop := AValue;
end;

procedure TMarkdownViewer.SetOutlineVisible(AValue: Boolean);
begin
  if FOutlineVisible = AValue then
  begin
    Exit;
  end;

  FOutlineVisible := AValue;
  PostOutlineVisible;
end;

procedure TMarkdownViewer.SetSyntaxAttributeColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxAttributeColor, AValue);
end;

procedure TMarkdownViewer.SetSyntaxColor(var AField: TColor; AValue: TColor);
begin
  if AField = AValue then
  begin
    Exit;
  end;

  AField := AValue;
  PostTypography;
end;

procedure TMarkdownViewer.SetSyntaxCommentColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxCommentColor, AValue);
end;

procedure TMarkdownViewer.SetSyntaxKeywordColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxKeywordColor, AValue);
end;

procedure TMarkdownViewer.SetSyntaxNameColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxNameColor, AValue);
end;

procedure TMarkdownViewer.SetSyntaxNumberColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxNumberColor, AValue);
end;

procedure TMarkdownViewer.SetSyntaxStringColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxStringColor, AValue);
end;

procedure TMarkdownViewer.SetZoomPercent(AValue: Integer);
begin
  { 주의: 0 이나 음수는 받지 않는다 — 0 을 그대로 ZoomFactor 로 넘기면 화면이 사라진다. }
  if AValue < 10 then
  begin
    AValue := 10;
  end;

  if FZoomPercent = AValue then
  begin
    Exit;
  end;

  FZoomPercent := AValue;

  { 주의: <b>웹뷰의 네이티브 확대를 쓴다.</b> 이 값을 <c>setTypography</c> 로 페이지에 보내도
    <b>페이지에 읽는 규칙이 없어</b> 확대가 듣지 않는다.
    주의: CSS 로 흉내 내지 않는 까닭: <c>em</c> 기반 여백은 글자 크기를 키우면 따라오지만
    <b>그림은 제 크기로 남는다</b>. 네이티브 확대는 그림·표 선 두께까지 함께 키운다. }
  if Assigned(FWebView) then
  begin
    FWebView.ZoomFactor := FZoomPercent / 100;
  end;
end;

function TMarkdownViewer.Print(AShowDialog: Boolean): Boolean;
begin
  Result := False;

  if not FReady then
  begin
    Exit;
  end;

  { 주의: <b>네이티브 인쇄를 먼저 쓴다.</b> 페이지의 <c>window.print()</c> 와 같은 미리보기가 뜨지만
    이쪽은 <b>설정을 줄 수 있고 결과도 돌아온다</b>(대화상자 없는 인쇄). }
  Result := FWebView.Print(FPrintSettings, AShowDialog);

  if Result then
  begin
    Exit;
  end;

  { 주의: <b>물러설 길을 둔다.</b> <c>WebView_Print</c> 는 <c>ICoreWebView2_16</c> 이 있어야 하고,
    오래된 WebView2 런타임에는 없다. 그때는 페이지에 시켜서라도 <b>인쇄는 되게</b> 한다 —
    설정은 못 주지만 아무 일도 일어나지 않는 것보다 낫다. }
  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'print';
  PostJson(FWebView, LMsg, FReady);
  Result := True;
end;

function TMarkdownViewer.PrintToPdf(const AFileName: string): Boolean;
begin
  Result := FReady and FWebView.PrintToPdfAsync(AFileName, FPrintSettings);
end;

procedure TMarkdownViewer.HandleProcessFailed(ASender: TObject; AKind: Integer);
begin
  { 주의: <b>죽은 채로 두지 않는다.</b> 프로세스가 죽으면 네이티브 창이 사라지고 그 자리에
    <c>TWebView</c> 자리표가 드러난다 — 쓰는 사람에게는 「미리보기가 안 된다」로만 보인다.
    주의: <b>큰 문서에서 잘 난다</b>: 렌더러가 메모리를 다 쓰면 그 프로세스만 죽는다.
    주의: <b>페이지가 죽었으므로 우리가 아는 것도 함께 버린다</b> — <c>Ready</c> 를 내려야 그 뒤에
      오는 명령들이 <b>아무도 듣지 않는 자리</b>로 나가지 않는다. }
  FReady := False;

  { 주의: <b>브라우저 프로세스(0)가 죽은 것은 이 자리에서 되살릴 수 없다</b> — 환경을 통째로 다시
    만들어야 한다. 그때는 알리기만 하고 물러난다(다시 살리려면 컨트롤을 다시 만들어야 한다). }
  if AKind = 0 then
  begin
    DoNotice(SRes(@SMarkdownViewerEngineCrashedReopenHint));

    Exit;
  end;

  { 주의: 렌더러가 죽은 것은 <b>되살릴 수 있다</b>. 다시 읽으면 <c>ready</c> 가 오고, 그때
    <c>PushState</c> 가 들고 있던 본문을 다시 민다 — 사용자가 할 일이 없다. }
  DoNotice(SRes(@SMarkdownViewerReloadingAfterCrash));
  Reload;
end;

procedure TMarkdownViewer.HandlePrintDone(ASender: TObject; ASuccess: Boolean);
begin
  if Assigned(FOnPrintDone) then
  begin
    FOnPrintDone(Self, ASuccess);
  end;
end;

procedure TMarkdownViewer.SetShowBorder(AValue: Boolean);
begin
  if FShowBorder = AValue then
  begin
    Exit;
  end;

  FShowBorder := AValue;

  if Assigned(FWebView) then
  begin
    FWebView.ShowBorder := AValue;
  end;
end;

procedure TMarkdownViewer.SetHeaderHtml(const AHtml: string);
begin
  FHeaderHtml := AHtml;
end;

procedure TMarkdownViewer.SetEmbeds(const AValue: TMdEmbeds);
begin
  FEmbeds := AValue;
end;

procedure TMarkdownViewer.SetCodeBlocks(const AValue: TMdCodeBlocks);
begin
  FCodeBlocks := AValue;
  FHostCodeHighlight := True;
end;

procedure TMarkdownViewer.Rerender;
begin
  PostRender;
end;

procedure TMarkdownViewer.PushState;
begin
  { 주의: 차례가 있다: 자산 기준 → 타이포그래피 → 목차 → <b>본문</b>. 본문이 마지막이라야
    그릴 때 이미 글꼴·그림 기준이 서 있다 — 먼저 그리면 한 번 그린 뒤 다시 그리게 된다.
    색은 보내지 않는다 — 웹뷰가 문서 생성 시점에 --sc-* 변수로 심고 테마 전환도 스스로 따른다. }
  PostAssetsBase;
  PostTypography;
  PostOutlineVisible;
  { 주의: 단추 켜기는 <b>그리기보다 먼저</b>다 — 페이지는 그리는 그 판에만 단추를 붙인다. }
  PostBlockEdit;
  PostBlockReport;
  PostRender;

  // ready 가 왔으니 감시를 취소한다.
  HideCover;
end;

procedure TMarkdownViewer.PostRender;
begin
  if not FReady then
  begin
    Exit;
  end;

  Inc(FRevision);

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'render';
    LMsg.S['markdown'] := FMarkdown;
    LMsg.I['revision'] := FRevision;

    // 주의: 비어 있으면 넣지 않는다 — 대부분의 앱·문서에는 없고, 타자마다 나가는 메시지다.
    if FHeaderHtml <> '' then
    begin
      LMsg.S['headerHtml'] := FHeaderHtml;
    end;

    { 주의: <b>끌어온 글을 <u>같은 메시지에</u> 싣는다.</b> 따로 보내면 본문과 끌어온 글의 판이
      어긋나 — 늦게 닿은 꾸러미로 옛 본문이 그려진다. 한 판은 한 번에 간다.
      주의: 비어 있으면 아예 넣지 않는다: 대부분의 문서에는 임베드가 없고, 빈 객체라도 매 렌더마다
        JSON 에 실리면 타자마다 나가는 메시지가 그만큼 커진다. }
    if Length(FEmbeds) > 0 then
    begin
      var LBag := LMsg.O['embeds'];

      for var LOne in FEmbeds do
      begin
        LBag.S[LOne.Target] := LOne.Markdown;
      end;
    end;

    { 주의: 코드 색도 <b>같은 메시지에</b> 싣는다 — 끌어오기와 같은 까닭(판이 어긋나지 않게).
      주의: 호스트가 맡기로 했으면 <b>빈 배열이라도</b> 싣는다 — 「없음」이 곧 「칠하지 말라」다.
        배열이 아예 없으면 페이지는 highlight.js 로 칠한다.
      주의: 구간은 <c>[글자 수, 갈래]</c> 짝의 배열로 줄인다 — 타자마다 나가는 메시지다. }
    if FHostCodeHighlight then
    begin
      var LBlocks := LMsg.A['codeBlocks'];

      for var LBlock in FCodeBlocks do
      begin
        var LJsonBlock := LBlocks.AddObject;

        LJsonBlock.S['code'] := LBlock.Code;

        var LRuns := LJsonBlock.A['runs'];

        for var LRun in LBlock.Runs do
        begin
          var LPair := LRuns.AddArray;

          LPair.Add(LRun.Len);
          LPair.Add(LRun.Kind);
        end;
      end;
    end;

    { 주의: <b>보내고 잊는다.</b> 응답을 기다리지 않으므로 페이지가 죽어도 여기서 멈추지 않는다 —
      결과는 <c>rendered</c> 로 돌아온다(설계 §2 규칙 ①). }
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

procedure TMarkdownViewer.Reload;
begin
  if FNoRuntime or not FInitialized then
  begin
    Exit;
  end;

  LoadBundle;
end;

procedure TMarkdownViewer.SetBundleDir(const AValue: string);
begin
  if FBundleDir = AValue then
  begin
    Exit;
  end;

  FBundleDir := AValue;

  { 아직 웹뷰가 서기 전이면 값만 둔다 — CreateWnd 가 이 값으로 처음 로드한다. }
  if FInitialized and not FNoRuntime then
  begin
    LoadBundle;
  end;
end;

procedure TMarkdownViewer.SetMarkdown(const AValue: string);
begin
  if FMarkdown = AValue then
  begin
    Exit;
  end;

  FMarkdown := AValue;

  { 아직 준비 전이면 보내지 않는다 — <c>ready</c> 가 오면 이 값을 그때 민다. }
  PostRender;
end;

{$ENDREGION}

{$REGION 'resource strings'}

{ not in a package (the IDE and the programs that use it link it in), so it registers its own strings
  instead of vclx's Vcl.Consts.Controls.Widgets }
var
  GResStrings: array[0..23] of TResStringItem;

procedure RegisterResStrings;
begin
  GResStrings[0].Res := @SMarkdownViewerBundleReadFailedFormat; GResStrings[0].Name := 'SMarkdownViewerBundleReadFailedFormat';
  GResStrings[1].Res := @SMarkdownViewerNoWebView2Runtime; GResStrings[1].Name := 'SMarkdownViewerNoWebView2Runtime';
  GResStrings[2].Res := @SMarkdownViewerPageReady; GResStrings[2].Name := 'SMarkdownViewerPageReady';
  GResStrings[3].Res := @SMarkdownViewerBundleProbeSucceeded; GResStrings[3].Name := 'SMarkdownViewerBundleProbeSucceeded';
  GResStrings[4].Res := @SMarkdownViewerBundleProbeFailedFormat; GResStrings[4].Name := 'SMarkdownViewerBundleProbeFailedFormat';
  GResStrings[5].Res := @SMarkdownViewerMessageParseFailedIgnored; GResStrings[5].Name := 'SMarkdownViewerMessageParseFailedIgnored';
  GResStrings[6].Res := @SMarkdownViewerDrawImageFailedFormat; GResStrings[6].Name := 'SMarkdownViewerDrawImageFailedFormat';
  GResStrings[7].Res := @SMarkdownViewerPageRenderFailedFormat; GResStrings[7].Name := 'SMarkdownViewerPageRenderFailedFormat';
  GResStrings[8].Res := @SMarkdownViewerDocumentRenderFailed; GResStrings[8].Name := 'SMarkdownViewerDocumentRenderFailed';
  GResStrings[9].Res := @SMarkdownViewerRenderDoneFormat; GResStrings[9].Name := 'SMarkdownViewerRenderDoneFormat';
  GResStrings[10].Res := @SMarkdownViewerImageBase64DecodeFailedFormat; GResStrings[10].Name := 'SMarkdownViewerImageBase64DecodeFailedFormat';
  GResStrings[11].Res := @SMarkdownViewerMessageHandlerExceptionFormat; GResStrings[11].Name := 'SMarkdownViewerMessageHandlerExceptionFormat';
  GResStrings[12].Res := @SMarkdownViewerBundleLoadBytesFormat; GResStrings[12].Name := 'SMarkdownViewerBundleLoadBytesFormat';
  GResStrings[13].Res := @SMarkdownViewerBundleResourceReadFailedFormat; GResStrings[13].Name := 'SMarkdownViewerBundleResourceReadFailedFormat';
  GResStrings[14].Res := @SMarkdownViewerEngineReadFailed; GResStrings[14].Name := 'SMarkdownViewerEngineReadFailed';
  GResStrings[15].Res := @SMarkdownViewerReinstallHint; GResStrings[15].Name := 'SMarkdownViewerReinstallHint';
  GResStrings[16].Res := @SMarkdownViewerImageBaseFormat; GResStrings[16].Name := 'SMarkdownViewerImageBaseFormat';
  GResStrings[17].Res := @SMarkdownViewerPreviewLaunchFailed; GResStrings[17].Name := 'SMarkdownViewerPreviewLaunchFailed';
  GResStrings[18].Res := @SMarkdownViewerEngineCrashedReopenHint; GResStrings[18].Name := 'SMarkdownViewerEngineCrashedReopenHint';
  GResStrings[19].Res := @SMarkdownViewerReloadingAfterCrash; GResStrings[19].Name := 'SMarkdownViewerReloadingAfterCrash';
  GResStrings[20].Res := @SMarkdownViewerRenderFailedNoticeFormat; GResStrings[20].Name := 'SMarkdownViewerRenderFailedNoticeFormat';
  GResStrings[21].Res := @SMarkdownViewerBundleDirIndexNotFoundFormat; GResStrings[21].Name := 'SMarkdownViewerBundleDirIndexNotFoundFormat';
  GResStrings[22].Res := @SMarkdownViewerReadyTimeoutFormat; GResStrings[22].Name := 'SMarkdownViewerReadyTimeoutFormat';
  GResStrings[23].Res := @SMarkdownViewerEngineTimeoutDetail; GResStrings[23].Name := 'SMarkdownViewerEngineTimeoutDetail';
  SCRegisterResStrings('Vcl.MarkdownViewer', GResStrings);
end;

{$ENDREGION}

function TMarkdownViewer.AutomationKind: TAutomationKind;
begin
  Result := akDocument;
end;

initialization
  RegisterResStrings;

finalization
  SCUnregisterResStrings(GResStrings);

end.
