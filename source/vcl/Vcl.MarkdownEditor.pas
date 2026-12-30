unit Vcl.MarkdownEditor;

{******************************************************************************
  TMarkdownEditor — 편집 중 마크업이 보이지 않는 마크다운 WYSIWYG 편집기.
  내부에 TWebView 를 호스팅해 TipTap(ProseMirror) 기반 웹 번들(Vcl.MarkdownEditor.res 의
  MDEDITOR_BUNDLE)을 띄운다. 델파이 ↔ JS 는 한 줄 JSON(design §8) — System.Json 으로 만들고 읽는다.
******************************************************************************}

interface

{$REGION 'uses'}
uses
  Vcl.EditTarget,
  Vcl.ActionTargets,
  System.SysUtils,   { TBytes — TMarkdownImageEvent 의 PNG 바이트 }
  System.Classes,
  System.UITypes,
  System.Async,
  Vcl.Controls,
  Vcl.Direct2D,
  { 주의: <b>서식 갈래는 여기가 아니라 저기 있다</b>. 이 유닛에는 웹 번들이 통째로
    박혀 있어서(리소스 지시어로 2.1MB), 그 열거형 하나 때문에 이 유닛을 <c>uses</c> 하면
    <b>번들까지 링크</b>된다 — 위지윅 편집기를 한 번도 만들지 않는 프로그램도 그렇다.
    <c>Vcl.MarkdownTypes</c> 에는 리소스도 의존도 없다. }
  Vcl.MarkdownTypes,
  Vcl.Edge;
{$ENDREGION}

type
  /// <summary>내보낼 HTML 의 갈래.</summary>
  /// <remarks>
  ///   주의: <c>mefNaver</c> 는 <b>인라인 style</b> 판이다 — 네이버 스마트에디터를 비롯한 웹
  ///   편집기 대부분이 붙여넣은 HTML 에서 <c>&lt;style&gt;</c>·외부 CSS·<c>class</c> 를 전부
  ///   버리기 때문이다. 그래서 살아남는 <c>style</c> 속성에 모양을 녹여 넣는다.
  ///   주의: <c>mefFile</c> 은 혼자 열리는 문서 하나(<c>&lt;style&gt;</c> 포함).
  /// </remarks>
  TMarkdownExportFormat = (
    mefFile,
    mefNaver
  );

  /// <summary><see cref="TMarkdownEditor.OnExportHtml"/> — 요청한 HTML 이 왔다.</summary>
  /// <param name="ASender">이 컴포넌트 자신.</param>
  /// <param name="AFormat">요청했던 갈래.</param>
  /// <param name="AHtml">본문 HTML.</param>
  /// <param name="AImageCount"><c>mefNaver</c> 에서 <b>빼낸</b> 그림 수(파일 판은 0).</param>
  TMarkdownExportEvent = procedure(ASender: TObject; AFormat: TMarkdownExportFormat;
    const AHtml: string; AImageCount: Integer) of object;

  /// <summary>표 조작 명령(<see cref="TMarkdownEditor.TableCommand"/>).</summary>
  /// <remarks>
  ///   주의: <b><c>mdtMakeEditable</c> 이 이 컴포넌트의 표 정책을 지탱한다.</b> 문서를 열면 표는
  ///   <b>원문을 그대로 붙잡은 읽기 전용 노드</b>로 들어온다 — 손대지 않은 표가 저장에서 한
  ///   글자도 달라지지 않게 하기 위해서다. 이 명령은 <b>지금 커서가 가리키는 표 하나만</b>
  ///   편집 가능한 구조로 바꾸고, 그때부터 그 표만 다시 적힌다. 나머지 표는 그대로 나간다.
  ///   <para>주의: <c>mdtInsert</c> 를 뺀 나머지는 커서가 <b>편집 가능한 표 안</b>에 있어야 뜻이
  ///   있다(<see cref="TMarkdownEditor.IsInTable"/>). 그 밖에서 부르면 아무 일도 하지
  ///   않는다.</para>
  /// </remarks>
  TMarkdownTableCommand = (
    mdtInsert,
    mdtMakeEditable,
    mdtRowBefore,
    mdtRowAfter,
    mdtRowDelete,
    mdtColumnBefore,
    mdtColumnAfter,
    mdtColumnDelete,
    mdtDeleteTable,
    /// <summary>편집 중인 표를 <b>지금 내용 그대로</b> 읽기 전용으로 되돌린다 — <c>mdtMakeEditable</c> 의 짝.</summary>
    /// <remarks>
    ///   주의: 이것이 없으면 편집으로 바꾼 표는 계속 그 상태로 남아 문서의 다른 표와 생김새가
    ///   달라지고, 되돌릴 방법이 없다.
    ///   주의: <b>저장 결과는 달라지지 않는다</b> — 어느 쪽이든 같은 마크다운으로 나간다. 이것은
    ///   「무엇으로 저장되는가」가 아니라 「지금 무엇을 만지고 있는가」를 되돌리는 명령이다.
    ///   주의: 새 값은 <b>끝에</b> 더한다 — 중간에 넣으면 서수가 밀려 저장된 값의 뜻이 달라진다.
    /// </remarks>
    mdtEndEdit,
    /// <summary>커서가 든 <b>열 전체</b>를 왼쪽 정렬로.</summary>
    /// <remarks>
    ///   주의: <b>정렬은 칸이 아니라 <u>열</u>의 성질이다</b> — 마크다운 표는 구분선 한 줄
    ///   (<c>| :--- | :---: |</c>)에 열마다 하나씩만 적을 수 있고, 칸마다 다르게 적을 자리가
    ///   없다. 그래서 이 명령은 커서가 든 열의 <b>모든 칸</b>을 함께 바꾼다.
    ///   <para>주의: <c>mdtAlignNone</c> 은 「왼쪽」이 아니라 <b>「정하지 않음」</b>이다 — 구분선이
    ///   <c>---</c> 그대로 나가므로, 손대지 않은 열의 원문이 보존된다.</para>
    /// </remarks>
    mdtAlignLeft,
    /// <summary>커서가 든 열 전체를 가운데 정렬로.</summary>
    mdtAlignCenter,
    /// <summary>커서가 든 열 전체를 오른쪽 정렬로.</summary>
    mdtAlignRight,
    /// <summary>커서가 든 열의 정렬을 지운다(「정하지 않음」).</summary>
    mdtAlignNone
  );

  /// <summary><see cref="TMarkdownTableCommand"/> → 프로토콜의 <c>command</c> 문자열.</summary>
  TMarkdownTableCommandHelper = record helper for TMarkdownTableCommand
    /// <summary>페이지 프로토콜의 <c>command</c> 문자열(예: <c>addRowAfter</c>)을 돌려준다.</summary>
    function ToString: string;
  end;

  /// <summary>편집 영역에 떨어진 파일 하나를 어떻게 다룰지.</summary>
  /// <remarks>주의: <b>이 갈림을 정하는 곳은 페이지 한 곳</b>이다(<c>web\mdeditor\src\main.ts</c> 의
  ///   <c>dropKindOf</c>). 이 컴포넌트도 호스트 앱도 확장자를 다시 판정하지 않는다 — 두 벌로
  ///   만들면 반드시 어긋난다.</remarks>
  TMarkdownDropKind = (
    mdkImage,
    mdkOther
  );

  /// <summary>끌어다 놓은 파일 하나.</summary>
  TMarkdownDropItem = record
    /// <summary>이 파일을 어떻게 다룰지(<see cref="TMarkdownDropKind"/>).</summary>
    Kind: TMarkdownDropKind;
    /// <summary>원본 파일 이름. <b>경로는 없다</b> — 브라우저가 주지 않는다.</summary>
    Name: string;
    /// <summary>원본 바이트 수. <see cref="Data"/> 가 비었을 때 그 이유를 설명하는 데 쓴다.</summary>
    Size: Int64;
    /// <summary>원본 바이트. <see cref="Kind"/> 가 <c>mdkImage</c> 이고 크기 상한 안일 때만
    ///   채워진다 — 그 밖에는 길이 0 이다.</summary>
    Data: TArray<Byte>;
  end;

  /// <summary>편집 영역에 파일이 떨어졌다.</summary>
  /// <param name="ASender">신호를 낸 편집기.</param>
  /// <param name="AItems">떨어진 파일들. 순서는 사용자가 끈 순서다.</param>
  TMarkdownDropEvent = procedure(ASender: TObject; const AItems: TArray<TMarkdownDropItem>) of object;

  /// <summary>찾기 결과가 갱신됐다.</summary>
  /// <param name="ASender">신호를 낸 편집기.</param>
  /// <param name="AMatchCount">문서 전체의 일치 개수.</param>
  /// <param name="ACurrentIndex">지금 강조된 것이 몇 번째인가 — <b>1부터</b>. 0 이면 없다.</param>
  /// <remarks>주의: 찾기·바꾸기를 부른 직후뿐 아니라 <b>사용자가 글자를 칠 때마다</b> 발생할 수
  ///   있다(타이핑으로 일치 개수가 달라지기 때문). 다만 <b>값이 바뀔 때만</b> 온다.</remarks>
  TMarkdownFindResultEvent = procedure(ASender: TObject; AMatchCount, ACurrentIndex: Integer) of object;

  /// <summary>사용자에게 한 줄로 알려야 할 일이 생겼다.</summary>
  /// <param name="ASender">신호를 낸 편집기.</param>
  /// <param name="AText">그대로 보여 줄 한 줄(한글). 비어 있지 않다.</param>
  /// <remarks>주의: <b>마크다운으로 적을 자리가 없어 접힌 편집</b>을 알린다 — 지금은 표 칸 안의
  ///   여러 문단이 저장할 때 한 줄로 접히는 경우다. 말없이 접으면 「저장하면 되돌아온다」가
  ///   되어 사용자가 고장으로 읽는다.
  ///   <para>주의: <b>같은 글은 되풀이해 오지 않는다</b> — 페이지가 글이 달라질 때만 보낸다.</para>
  ///   <para>주의: 처리하지 않아도 저장 자체는 정상이다.</para></remarks>
  TMarkdownNoticeEvent = procedure(ASender: TObject; const AText: string) of object;

  /// <summary>페이지가 구운 <b>그림</b>을 클립보드에 넣어 달라 — 괘선 표의 「이미지로 복사」.</summary>
  /// <param name="ASender">신호를 낸 편집기.</param>
  /// <param name="APng">PNG 바이트. 비어 있으면 굽기에 실패한 것이므로 아무 일도 하지 않는다.</param>
  /// <remarks>
  ///   <para>주의: <b>클립보드에 손대는 것은 호스트다</b> — <see cref="OnCopyText"/> 와 같은
  ///   까닭이다(브라우저의 클립보드 API 는 권한·포커스에 걸린다). 페이지는 그리기만 한다.</para>
  ///   <para>주의: <b>괘선 표를 글자로 붙이면 어긋난다</b>. 고정폭 글꼴과 「한글 = 두 칸」을
  ///   전제로 맞춘 것이라 받는 쪽 글꼴이 다르면 통째로 틀어지므로, 보이는 그대로 옮기려면
  ///   그림이어야 한다.</para>
  ///   <para>주의: 걸지 않으면 그 단추는 아무 일도 하지 않는다.</para>
  /// </remarks>
  TMarkdownImageEvent = procedure(ASender: TObject; const APng: TBytes) of object;

  /// <summary>사용자가 미리보기의 링크를 눌렀다 — 바깥 브라우저로 열기 직전.</summary>
  /// <param name="ASender">신호를 낸 편집기.</param>
  /// <param name="AUrl">문서에 적혀 있던 주소. 편집기가 이미 <b>여는 것이 안전한 꼴</b>인지
  ///   걸러낸 뒤이며(http·https·mailto 만 지난다), 여기서 바꿔도 된다.</param>
  /// <param name="AHandled">True 로 두면 편집기가 <b>아무것도 하지 않는다</b> — 소비자가
  ///   직접 처리했다는 뜻이다. 기본 False 라 그대로 두면 시스템 기본 브라우저로 열린다.</param>
  /// <remarks>주의: <b>이 창은 그 주소로 가지 않는다</b> — 편집기가 웹 페이지로 바뀌는 것은
  ///   설계상 금지다. 여는 것은 언제나 <b>바깥</b> 브라우저다.</remarks>
  TMarkdownOpenLinkEvent = procedure(ASender: TObject; var AUrl: string;
    var AHandled: Boolean) of object;

  /// <summary>편집 중 마크업이 보이지 않는 마크다운 WYSIWYG 편집기.</summary>
  /// <remarks>
  ///   내부에서 <see cref="TWebView"/> 로 TipTap(ProseMirror) 기반 페이지를 띄운다
  ///   (<c>Vcl.MarkdownEditor.res</c> 의 <c>MDEDITOR_BUNDLE</c>).
  ///   <para>주의: <b>왕복에서 표기가 정규화된다.</b> 내용은 같아도 파일이 달라질 수 있다 —
  ///   <c>_기울임_</c>→<c>*기울임*</c>, <c>+ 목록</c>→<c>- 목록</c>, setext 제목→<c>#</c>,
  ///   참조 링크 정의 소멸 등(전체 표는 <c>web\mdeditor\README.md</c>). <b>원문을 그대로
  ///   보존해야 하는 문서에는 쓰지 않는다</b> — 그때는 <c>TCodeEditor</c> + 미리보기
  ///   조합을 쓴다.</para>
  ///   <para>주의: <b>참조 스타일 이미지</b>(<c>![a][1]</c> + <c>[1]: url</c>)는 정의 블록이
  ///   저장 후 사라진다 — 이미지 자체 텍스트(<c>![a][1]</c>)는 남지만 다시 열면 정의 없는
  ///   참조가 되어 이미지가 깨진다.</para>
  ///   <para>주의: <b>표 편집은 하이브리드다.</b> 문서를 열면 표는 <b>전부</b> 원문을 그대로
  ///   붙잡은 읽기 전용 노드로 들어온다 — 그래야 손대지 않은 표가 저장에서 한 글자도
  ///   달라지지 않는다. <see cref="TableCommand"/> 의 <c>mdtMakeEditable</c> 을 부르면
  ///   <b>그 표 하나만</b> 편집 가능한 구조로 바뀌고, 그때부터 그 표만 다시 적힌다.
  ///   <b>열 너비는 저장되지 않는다</b>(마크다운 문법에 적을 자리가 없다) — 마우스로 끌어
  ///   맞춘 폭은 문서를 다시 열면 내용에 맞춰 다시 잡힌다.</para>
  ///   <para>주의: <b>링크는 클릭해도 열리지 않는다</b>(설계 §11). <c>openOnClick</c> 을 끈 것만으론
  ///   부족했다 — 읽기전용이 아닐 때는 그 설정이 무력화돼, 실제로 막는 것은 페이지가 캡처
  ///   단계에서 앵커 클릭 자체를 가로채는 <c>preventDefault</c> 다(<c>main.ts</c>). 붙여넣은
  ///   링크를 눌렀다고 편집기가 웹 페이지로 바뀌는 일은 없다.</para>
  ///   <para>주의: <b>인라인 HTML 은 렌더되지 않는다</b>(페이지가 <c>html:false</c> 로 연다) —
  ///   신뢰할 수 없는 문서(외부에서 들어온 필드)를 열 수 있어 일부러 껐다. <c>&lt;b&gt;</c>·
  ///   <c>&lt;u&gt;</c> 같은 태그가 글자 그대로 화면에 보인다.</para>
  ///   <para>주의: 링크 URL 입력은 페이지가 <c>window.prompt</c> 로 받는다 — 호스트가 스크립트
  ///   대화상자를 막아 두면 조용히 아무 일도 일어나지 않는다.</para>
  ///   <para>주의: <b>사용자가 F5·Ctrl+R 로 페이지를 새로고침할 수 있다</b> — WebView2 의
  ///   가속키를 끄는 설정이 없다(<c>TWebView.SetSetting</c> 계열은 <c>contextMenus</c>·
  ///   <c>devTools</c>·<c>scriptDialogs</c>·<c>zoomControl</c>·<c>statusBar</c>·
  ///   <c>defaultBackgroundColor</c> 여섯 개만 노출하고 가속키 항목이 없다). 새로고침으로
  ///   페이지가 다시 뜨면 <c>ready</c> 가 다시 오고 그 자리에서 <c>HandleWebMessage</c>
  ///   가 무조건 현재 <see cref="Markdown"/> 을 다시 밀어 넣는다 — <b>다만 새로고침
  ///   직전 최대 ~200ms 동안의 타이핑은 페이지의 디바운스 타이머와 함께 죽으므로
  ///   되밀린 값에 반영되지 않는다.</b> "내용이 전혀 안 사라진다"는 뜻이 아니다.</para>
  ///   <para>주의: <b>페이지가 준비될 때까지는 테마색 판이 웹뷰를 가린다</b> — Windows 가
  ///   다크 모드면 WebView2 가 그것을 물려받아 <b>우리 문서가 올라오기 전의 빈 문서를
  ///   검게 칠하기</b> 때문이다(1.6초). 웹뷰 자체는 계속 보이는 상태로 두고 위만
  ///   가린다 — 감추면 창이 만들어지지 않아 페이지가 아예 로드되지 않는다. <c>ready</c>
  ///   가 오지 않아도 8초 뒤에는 무조건 걷고 경고를 남긴다.</para>
  ///   <para>주의: <b>스크린샷 붙여넣기·그림 끌어다 놓기는 「알려 주기」까지만 한다</b> —
  ///   파일을 만드는 것은 앱이다. 클립보드에 그림이 있는 붙여넣기는
  ///   <see cref="OnImagePasteRequest"/> 로, 떨어진 파일은 <see cref="OnDropFiles"/> 로
  ///   알려 오고, 앱이 파일을 떨군 뒤 <see cref="InsertImage"/> 로 본문에 넣는다.
  ///   <b>둘 다 앱이 처리하지 않으면 아무 일도 일어나지 않는다</b>(페이지는 브라우저 기본
  ///   동작을 이미 막았다 — 그러지 않으면 그림이 거대한 <c>data:</c> URL 로 파일에 박힌다).</para>
  ///   <para>주의: <see cref="TWebView.IsRuntimeInstalled"/> 가 False 면(WebView2 런타임
  ///   미설치) 편집할 수 없다 — 설치 안내만 D2D 로 그리고 <c>Enabled</c> 가 False 로
  ///   내려간다. 평문 편집기로 떨어지는 대체 경로는 없다.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TMarkdownEditor = class(TCustomControl, IEditTarget, IUndoTarget, IFindTarget, IFormatTarget)
  private
    FAliveToken: IAliveToken;
    FBundleDir: string;
    FCanRedo: Boolean;
    FCanUndo: Boolean;
    { 동기 왕복 한 번의 결과를 받아 두는 자리. FClipboardReceived 가 「선택이 있어서 실제로
      받았다」를 가른다 — 빈 문자열은 「빈 선택」과 구별되지 않는다. }
    FClipboardReceived: Boolean;
    FClipboardText: string;
    FDocToken: Integer;
    FDocumentBaseUrl: string;
    FDocumentFolder: string;
    FFindCurrentIndex: Integer;
    FFindMatchCase: Boolean;
    FFindMatchCount: Integer;
    { 마지막으로 찾은 말 — FindNext/FindPrev 가 이것을 다시 보낸다. 주의: 문서를 갈아 끼워도
      비우지 않는다: 「찾던 말」은 문서의 성질이 아니라 사용자의 의도다. }
    FFindText: string;
    FInClipboardRequest: Boolean;
    FInFlush: Boolean;
    FInitialized: Boolean;
    FInTable: Boolean;
    FLastSourceUri: string;
    FCaretColumn: Integer;
    FCaretLine: Integer;
    FHasSelection: Boolean;
    FLegacyBundleWarned: Boolean;
    FLoading: Boolean;
    FAllowExternalDrop: Boolean;
    FOutlineVisible: Boolean;
    FMarkdown: string;
    FModified: Boolean;
    FNoRuntime: Boolean;
    FOnRawTable: Boolean;
    FReadOnly: Boolean;
    FReady: Boolean;
    { 코드 블록 구문 색 여섯 — TColors.SysNone 이면 보내지 않는다(페이지의 기본값이 산다).
      자세한 것은 published 의 <c>SyntaxKeywordColor</c> 설명. }
    FSyntaxAttributeColor: TColor;
    FSyntaxCommentColor: TColor;
    FBodyFontName: string;
    FBodyFontSize: Integer;
    FSyntaxKeywordColor: TColor;
    FSyntaxNameColor: TColor;
    FSyntaxNumberColor: TColor;
    FSyntaxStringColor: TColor;
    { 화면 배율(%). 100 이 기본이고 웹뷰의 ZoomFactor 로 넘어간다. }
    { 지금 화면에 보이는 자리 — 페이지가 viewPlace 로 알려 준다. 소스 화면으로 돌아갈 때 쓴다. }
    FActiveHeadingText: string;
    FActiveHeadingLevel: Integer;
    FActiveHeadingOrdinal: Integer;
    FActivePlaceRatio: Double;
    FZoomPercent: Integer;
    FWebView: TWebView;

    FOnAcceleratorKey: TWebViewAccelKeyEvent;
    FOnChange: TNotifyEvent;
    FOnContextMenu: TNotifyEvent;
    FOnCopyImage: TMarkdownImageEvent;
    FOnCopyText: TMarkdownNoticeEvent;
    FOnDocumentLoaded: TNotifyEvent;
    FOnDropFiles: TMarkdownDropEvent;
    FOnExportHtml: TMarkdownExportEvent;
    FOnRequestPaste: TNotifyEvent;
    FOnFindResult: TMarkdownFindResultEvent;
    FOnImagePasteRequest: TNotifyEvent;
    FOnNotice: TMarkdownNoticeEvent;
    FOnOpenLink: TMarkdownOpenLinkEvent;
    FOnOutlineClosed: TNotifyEvent;
    FOnReady: TNotifyEvent;

    /// <summary>내부 <see cref="TWebView.OnAcceleratorKey"/> 를 그대로 재공개한다 —
    ///   <c>ASender</c> 만 내부 웹뷰가 아니라 <c>Self</c> 로 바꿔 준다(앱은 안쪽에 웹뷰가
    ///   있다는 사실을 몰라야 한다).</summary>
    procedure HandleAcceleratorKey(ASender: TObject; AKey: Word; AShift: TShiftState;
      var AForwardToHost: Boolean);
    /// <summary>탐색 실패를 로그로 남기고, 번들 밖 URL 로 끝났으면 되돌린다(설계 §11).</summary>
    procedure HandleNavigationCompleted(ASender: TObject; ASuccess: Boolean; AStatusCode: Integer);
    /// <summary>소스 URL 을 <see cref="FLastSourceUri"/> 에 기억하고, 번들 밖이면 되돌린다.</summary>
    /// <remarks>주의: <see cref="FReady"/> 는 여기서 건드리지 않는다 — 같은 URL 재탐색(새로고침)이나
    ///   fragment 이동에서는 이 이벤트가 아예 오지 않거나(새로고침, WebView2 규정) JS 상태가
    ///   그대로 살아 있는 채로 온다(fragment 이동). 그런데도 여기서 <c>FReady := False</c> 를
    ///   세우면 fragment 이동에서 다시는 True 로 못 돌아와 편집기가 영구히 무응답이 된다
    ///   (실측하지 않은 회귀였다 — 재리뷰가 잡았다). 재탐색 처리는 <c>HandleWebMessage</c>
    ///   의 <c>ready</c> 분기가 전담한다.</remarks>
    procedure HandleSourceChanged(ASender: TObject; const AUri: string);
    /// <summary>페이지가 <c>ready</c>·<c>changed</c>·<c>clipboardText</c>·<c>editState</c>
    ///   로 보낸 메시지를 받는다.</summary>
    /// <remarks>
    ///   주의: <c>ready</c> 는 조건 없이 <see cref="Markdown"/> 을 다시 밀어 넣는다 —
    ///   왜 새로 떴는지(최초 로드·§11 되돌리기·BundleDir 교체·사용자의 새로고침) 가리지
    ///   않는 것이 핵심이다. 진입로별로 "이번엔 밀어야 하나"를 따로 판단하던 이전 설계가
    ///   진입로 하나(같은 URL 새로고침)를 빠뜨려 원래 결함을 재현했었다.
    ///   <para>주의: <c>changed</c> 는 <c>docToken</c> 이 <c>FDocToken</c> 과 <b>다르면</b>
    ///   버린다 — <see cref="FlushPendingChanges"/> 가 여는 동기 대기 창(메시지 펌프가
    ///   도는 동안) 안에서 호스트가 재진입해 다른 문서로 전환했을 때, 뒤늦게 도착하는
    ///   「이미 떠난 문서」의 <c>changed</c> 가 방금 불러온 새 문서의 <see cref="Markdown"/>
    ///   을 덮어쓰는 것을 막는다. 버려지는 내용은 사후 진단을 위해 두 토큰 값·길이와
    ///   함께 로그로 남긴다(그 이상 구할 방법은 없다 — <see cref="FlushPendingChanges"/>
    ///   XML doc 참조).</para>
    ///   <para>주의: <c>docToken</c> 필드 자체가 <b>없으면</b>(이 표식을 모르는 낡은 번들)
    ///   불일치로 보지 않고 <b>받아들인다</b> — 그러지 않으면 낡은 <c>BundleDir</c> 를
    ///   가리키는 것만으로 모든 타이핑이 조용히 사라지는 블랙홀이 된다. 대신 매번
    ///   경고 로그를 남긴다.</para>
    /// </remarks>
    procedure HandleWebMessage(ASender: TObject; const AJson: string);
    /// <summary>구문 색이 <b>하나라도</b> 지정돼 있는가 — 하나도 없으면 페이지에 보내지 않는다.</summary>
    function  HasSyntaxColors: Boolean;
    /// <summary>구문 색 하나를 바꾸고, 준비돼 있으면 페이지에 다시 밀어 넣는다.</summary>
    procedure SetSyntaxColor(var AField: TColor; AValue: TColor);
    procedure SetSyntaxAttributeColor(AValue: TColor);
    procedure SetSyntaxCommentColor(AValue: TColor);
    procedure SetBodyFontName(const AValue: string);
    procedure SetBodyFontSize(AValue: Integer);
    procedure SetSyntaxKeywordColor(AValue: TColor);
    procedure SetSyntaxNameColor(AValue: TColor);
    procedure SetSyntaxNumberColor(AValue: TColor);
    procedure SetSyntaxStringColor(AValue: TColor);
    procedure SetZoomPercent(AValue: Integer);
    /// <summary>URL 이 <c>mdedit.local</c> 번들 안인지(빈 문자열·about:blank 는 초기 상태로 허용).</summary>
    function  IsAllowedUri(const AUri: string): Boolean;
    /// <summary>페이지에서 온 메시지가 <b>지금 실린 문서</b> 것인지 <c>docToken</c> 으로 가른다.</summary>
    /// <param name="AHasToken">메시지에 <c>docToken</c> 필드가 있었는지.</param>
    /// <param name="AToken">그 값(없었으면 무시된다).</param>
    /// <param name="AWhat">로그에 남길 메시지 설명(예: <c>changed(본문 길이=12)</c>).</param>
    /// <remarks>주의: 필드 자체가 <b>없으면</b> 낡은 번들로 보고 <b>받아들인다</b> —
    ///   <see cref="HandleWebMessage"/> 의 설명 참조. <c>TJsonObject</c> 를 인자로 받지 않고
    ///   값으로 푸는 것은 <c>System.Json</c> 을 <c>interface</c> 의 <c>uses</c> 로 끌어올리지
    ///   않기 위해서다.</remarks>
    function  IsCurrentDoc(AHasToken: Boolean; AToken: Integer; const AWhat: string): Boolean;
    /// <summary>BundleDir 우선, 없으면 리소스 zip 을 서빙하고 같은 URL 로 탐색한다(설계 §7).</summary>
    procedure LoadBundle;
    /// <summary><c>editCommand</c> 하나를 페이지로 보낸다(<c>undo</c>·<c>redo</c>·<c>selectAll</c>).</summary>
    procedure PostEditCommand(const ACommand: string);
    /// <summary><c>find</c> 하나를 페이지로 보낸다 — 찾은 말·대소문자 구분을 함께 기억한다.</summary>
    function  PostFind(const AText: string; ABackward, AMatchCase: Boolean): Boolean;
    /// <summary><c>replace</c> 하나를 페이지로 보낸다. <see cref="ReplaceCurrent"/>·
    ///   <see cref="ReplaceAll"/> 의 공통 구현.</summary>
    function  PostReplace(const AText, AReplaceWith: string; AAll, AMatchCase: Boolean): Boolean;
    /// <summary><c>setAssetsBase</c> 하나를 페이지로 보낸다(본문은 다시 보내지 않는다).</summary>
    procedure PushAssetsBase;
    /// <summary><c>setMarkdown</c> 을 페이지로 보낸다. 현재 <see cref="FReadOnly"/> 와 새
    ///   <see cref="FDocToken"/> 을 함께 싣는다.</summary>
    procedure PushMarkdown(const AValue: string);
    /// <summary>현재 <see cref="FReadOnly"/> 를 <c>setReadOnly</c> 하나로 보낸다(문서는 다시 보내지 않는다).</summary>
    procedure PushReadOnly;
    /// <summary>글꼴·구문 색을 <c>setTheme</c> 로 보낸다(바탕·글자 색은 웹뷰가 --sc-* 로 심는다). 준비 전이면 아무 일도 하지 않는다.</summary>
    procedure PushTheme;
    /// <summary><see cref="LoadBundle"/> 을 한 틱 미뤄 다시 부른다(네이티브 콜백 재진입 회피).</summary>
    procedure RedirectToBundle;
    /// <summary>선택 영역의 마크다운을 <b>동기 왕복</b>으로 받아 Windows 클립보드에 넣는다.
    ///   <see cref="CopyToClipboard"/>·<see cref="CutToClipboard"/> 의 공통 구현.</summary>
    /// <param name="ACut">True 면 페이지가 보낸 뒤 그 선택을 지운다(잘라내기).</param>
    function  RequestClipboardText(ACut: Boolean): Boolean;
    procedure SetBundleDir(const AValue: string);
    /// <summary>문서가 놓인 폴더를 가상 호스트에 매핑하고 기억한다(빈 값이면 매핑하지 않는다).</summary>
    /// <summary>지금 유효한 자산 기준 URL — <see cref="DocumentBaseUrl"/> 이 있으면 그것,
    ///   없고 폴더가 있으면 가상 호스트, 둘 다 없으면 빈 문자열.</summary>
    function  EffectiveAssetsBase: string;
    procedure SetDocumentBaseUrl(const AValue: string);
    procedure SetDocumentFolder(const AValue: string);
    procedure SetMarkdown(const AValue: string);
    procedure SetModified(AValue: Boolean);
    /// <summary>지금 목차 설정을 페이지에 보낸다(준비 전이면 아무 일도 하지 않는다).</summary>
    procedure PostOutlineVisible;
    procedure SetOutlineVisible(AValue: Boolean);
    procedure SetReadOnly(AValue: Boolean);
    function  GetAllowExternalDrop: Boolean;
    procedure SetAllowExternalDrop(AValue: Boolean);
    function  GetAcceptHostFileDrop: Boolean;
    procedure SetAcceptHostFileDrop(AValue: Boolean);
    function  GetOnExternalFileDrop: TWebViewFilesEvent;
    procedure SetOnExternalFileDrop(AValue: TWebViewFilesEvent);
  protected
    /// <summary>런타임 설치 여부를 한 번 점검하고, 있으면 번들을 띄운다.</summary>
    /// <remarks>
    ///   주의: 설치 확인은 <b>여기(핸들 생성 시점)에서 딱 한 번</b> 한다 — 디자인타임에는
    ///   하지 않는다(<c>TWebView</c> 자신도 같은 이유로 <c>CreateWnd</c> 에서 가드한다).
    /// </remarks>
    procedure CreateWnd; override;
    /// <summary><see cref="OnAcceleratorKey"/> 이벤트 디스패처.</summary>
    procedure DoAcceleratorKey(AKey: Word; AShift: TShiftState; var AForwardToHost: Boolean); virtual;
    /// <summary><see cref="OnChange"/> 이벤트 디스패처.</summary>
    procedure DoChange; virtual;
    /// <summary><see cref="OnDropFiles"/> 이벤트 디스패처.</summary>
    procedure DoDropFiles(const AItems: TArray<TMarkdownDropItem>); virtual;
    /// <summary>포커스를 받으면 곧바로 안쪽 웹뷰로 넘긴다.</summary>
    /// <remarks>
    ///   주의: <b>이것이 없으면 <c>SetFocus</c> 를 불러도 글자를 칠 수 없다.</b> 이 컨트롤은
    ///   웹뷰를 자식으로 안고 있는 껍데기라, 포커스가 껍데기에 머무르면 키 입력이 페이지에
    ///   닿지 않는다 — 증상은 「앱을 띄우고 바로 타이핑하면 아무것도 안 써진다」이고,
    ///   빌드로도 리뷰로도 드러나지 않는다(첫 키가 메뉴바로 간다).
    ///   <para><see cref="TWebView.DoEnter"/> 가 그다음을 맡아 페이지 안쪽 요소까지
    ///   넣어 준다. 아직 <c>ready</c> 전이면 그쪽이 조용히 물러나므로, 호스트는 보통
    ///   <see cref="OnReady"/> 에서 <c>SetFocus</c> 를 부른다.</para>
    /// </remarks>
    procedure DoEnter; override;
    /// <summary><see cref="OnContextMenu"/> 이벤트 디스패처.</summary>
    procedure DoContextMenu; virtual;
    /// <summary><see cref="OnExportHtml"/> 이벤트 디스패처.</summary>
    procedure DoExportHtml(AFormat: TMarkdownExportFormat; const AHtml: string;
      AImageCount: Integer); virtual;
    /// <summary><see cref="OnCopyText"/> 이벤트 디스패처.</summary>
    procedure DoCopyText(const AText: string); virtual;
    /// <summary><see cref="OnCopyImage"/> 이벤트 디스패처.</summary>
    procedure DoCopyImage(const APng: TBytes); virtual;
    /// <summary><see cref="OnDocumentLoaded"/> 이벤트 디스패처.</summary>
    procedure DoDocumentLoaded; virtual;
    /// <summary><see cref="OnRequestPaste"/> 이벤트 디스패처.</summary>
    procedure DoRequestPaste; virtual;
    /// <summary><see cref="OnFindResult"/> 이벤트 디스패처.</summary>
    procedure DoFindResult(AMatchCount, ACurrentIndex: Integer); virtual;
    /// <summary><see cref="OnImagePasteRequest"/> 이벤트 디스패처.</summary>
    procedure DoImagePasteRequest; virtual;
    /// <summary><see cref="OnNotice"/> 이벤트 디스패처.</summary>
    procedure DoNotice(const AText: string); virtual;
    /// <summary><see cref="OnOpenLink"/> 이벤트 디스패처 — 아무도 처리하지 않으면
    ///   시스템 기본 브라우저로 연다.</summary>
    procedure DoOpenLink(const AUrl: string); virtual;
    /// <summary><see cref="OnOutlineClosed"/> 이벤트 디스패처.</summary>
    procedure DoOutlineClosed; virtual;
    /// <summary><see cref="OnReady"/> 이벤트 디스패처.</summary>
    procedure DoReady; virtual;
    /// <summary>런타임 미설치 안내를 D2D 로 그린다. 편집기가 정상이면 자식 웹뷰가
    ///   전체를 덮으므로 여기서 그릴 것이 없다.</summary>
    procedure Paint; override;
  public
    /// <summary>내부 <see cref="TWebView"/> 를 만들어 자식으로 붙이고 콜백을 건다.</summary>
    constructor Create(AOwner: TComponent); override;
    /// <summary>내부 웹뷰로 가는 콜백을 먼저 끊은 뒤 해제한다.</summary>
    destructor Destroy; override;

    /// <summary>미리보기를 <b>호스트가 알려 준 자리</b>로 옮깁니다.</summary>
    /// <param name="AHeadingText">캐럿 바로 위 제목의 글자. 비면 <paramref name="ARatio"/> 만 쓴다.</param>
    /// <param name="AHeadingLevel">그 제목의 단계(1~6).</param>
    /// <param name="AHeadingOrdinal">같은 (단계, 글자)의 제목이 여럿일 때 몇 번째인가(0부터).</param>
    /// <param name="ARatio">문서에서의 대략 위치(0~1) — 제목을 못 찾았을 때 쓴다.</param>
    /// <remarks>
    ///   주의: <b>줄 번호를 넘기지 않는다</b> — 줄을 문서 안 위치로 바꾸려면 호스트와 페이지가
    ///   <b>블록 나누는 규칙이 같다</b>고 가정해야 하고, 그 가정은 한쪽 규칙이 달라지는 날
    ///   <b>아무 오류도 없이 엉뚱한 자리로</b> 뛴다. 제목은 <b>글자로</b> 맞추므로 그런 가정을
    ///   하지 않는다 — 못 찾으면 못 찾은 것을 알고 비례 위치로 떨어진다.
    ///   <para>주의: <b>문서가 실린 뒤에 부른다</b>(<see cref="OnDocumentLoaded"/>) — 준비 전에
    ///   부르면 <b>조용히 버려진다</b>. 대기열을 두지 않는 것은 뒤늦게 실행되는 이동이
    ///   「언제 적 위치인지」 알 수 없기 때문이다.</para>
    ///   <para>주의: 포커스는 가져오지 않는다 — 자리만 옮긴다.</para>
    /// </remarks>
    procedure ScrollToPlace(const AHeadingText: string;
      AHeadingLevel, AHeadingOrdinal: Integer; ARatio: Double);
    /// <summary>지정한 서식(굵게·기울임·제목·목록·링크·코드·인용)을 현재 커서/선택 영역에
    ///   적용합니다.</summary>
    /// <param name="AFormat">적용할 서식.</param>
    /// <remarks>준비 전이거나 <see cref="ReadOnly"/> 중이면 아무 일도 하지 않습니다 — 페이지도
    ///   같은 조건을 한 번 더 확인합니다(레이스에 대비한 이중 방어).</remarks>
    procedure ApplyFormat(AFormat: TMarkdownFormat);
    /// <summary>선택한 부분을 <b>마크다운 원문</b>으로 Windows 클립보드에 넣습니다.</summary>
    /// <returns>실제로 클립보드에 넣었으면 True. 선택이 비었거나, 준비 전이거나, 동기 왕복이
    ///   실패했거나(낡은 번들 등), 이미 다른 동기 왕복이 진행 중이면 False.</returns>
    /// <remarks>
    ///   주의: <b>클립보드를 다루는 것은 호스트(이 컴포넌트)다 — 페이지가 아니다.</b> 페이지는
    ///   선택 영역을 마크다운으로 직렬화해 돌려줄 뿐이고, Windows 클립보드에 넣는 것은 여기서
    ///   한다. <b>브라우저 클립보드 권한 문제를 이 경로에서 찾지 말 것</b> — 애초에 그 API 를
    ///   쓰지 않는다. 그렇게 만든 이유: <c>document.execCommand('paste')</c> 는 Chromium 이
    ///   웹 콘텐츠에 아예 막았고, <c>navigator.clipboard</c> 계열은 <b>문서가 포커스를 가져야</b>
    ///   동작하는데(아니면 <c>NotAllowedError: Document is not focused</c>) 이 메서드가 불리는
    ///   자리는 <b>앱의 메뉴</b>라 그 순간 포커스는 페이지에 없다.
    ///   <para>주의: <b>클립보드에 들어가는 것은 마크다운 원문이다</b>(<c>**굵게**</c> 처럼
    ///   기호가 그대로 보이는 텍스트) — 서식 있는 텍스트나 HTML 이 아니다. 이 컴포넌트가
    ///   편집하는 것이 마크다운이고, 다른 앱으로 옮길 때 쓸모 있는 형태도 그것이다.</para>
    ///   <para>주의: <b>편집기 <u>안에서</u> 서식째 옮길 때는 <c>Ctrl+C</c>/<c>Ctrl+V</c> 를
    ///   쓴다.</b> 그 키는 페이지(브라우저)가 직접 처리하므로 이 왕복을 타지 않고 ProseMirror
    ///   의 서식 있는 클립보드 데이터를 그대로 주고받는다. 이 메서드로 복사한 것을
    ///   <see cref="PasteFromClipboard"/> 로 다시 넣으면 <b>마크다운 기호가 글자 그대로</b>
    ///   들어간다(그쪽 설명 참조).</para>
    ///   <para>주의: <b>동기 왕복이다</b> — <see cref="FlushPendingChanges"/> 와 같은
    ///   <c>ExecuteScriptSync</c> 경로를 쓰므로 <b>대기 중 메시지 펌프가 돈다</b>. 그 함정
    ///   (대기 중 폼이 해제될 수 있는 자리에서는 부르지 말 것)이 여기에도 그대로 적용된다 —
    ///   <see cref="FlushPendingChanges"/> 의 「그래도 남는 위험」 참조.</para>
    ///   <para><see cref="ReadOnly"/> 중에도 동작합니다 — 복사는 문서를 바꾸지 않습니다.</para>
    /// </remarks>
    function  CopyToClipboard: Boolean;
    /// <summary>선택한 부분을 <b>마크다운 원문</b>으로 클립보드에 넣고 문서에서 지웁니다.</summary>
    /// <returns>실제로 클립보드에 넣었으면 True(그때만 지워집니다). <see cref="ReadOnly"/>
    ///   중이면 아무 일도 하지 않고 False.</returns>
    /// <remarks>
    ///   클립보드에 들어가는 것·누가 클립보드를 다루는지는 <see cref="CopyToClipboard"/> 와
    ///   같습니다.
    ///   <para>주의: <b>지우는 것은 페이지 쪽 편집이라 <see cref="Modified"/> 는 곧바로 서지 않는다</b>
    ///   — 보통의 편집과 똑같이 ~200ms 디바운스된 <c>changed</c> 가 뒤따라 오면서 반영된다
    ///   (<see cref="OnChange"/> 도 그때 발생). 이 메서드가 돌아온 직후에 문서를 저장하면 그
    ///   삭제가 빠질 수 있다 — 그런 자리에서는 <see cref="FlushPendingChanges"/> 를 먼저 부를 것.</para>
    ///   <para>주의: 페이지는 <b>보내고 나서</b> 지운다 — 직렬화·전송이 실패하면 선택은 그대로
    ///   남는다. 그 반대 순서였다면 "클립보드에도 없고 문서에도 없는" 상태가 생긴다.
    ///   다만 <b>지운 뒤에 클립보드 쓰기가 실패</b>하거나(다른 앱이 클립보드를 잠근 경우),
    ///   <c>ExecuteScriptSync</c> 의 잔여 경합(<see cref="FlushPendingChanges"/> 참조)으로
    ///   응답이 이 호출보다 늦게 도착하면 <b>지워졌는데 False 가 나올 수</b> 있다 — 그때도
    ///   사용자는 실행취소(<see cref="Undo"/>·<c>Ctrl+Z</c>)로 되돌릴 수 있다.</para>
    /// </remarks>
    function  CutToClipboard: Boolean;
    /// <summary>본문에서 글자를 찾아 <b>강조</b>하고 그 자리로 선택 영역을 옮깁니다.</summary>
    /// <param name="AText">찾을 글자. 빈 문자열이면 <see cref="FindClear"/> 와 같습니다.</param>
    /// <param name="ABackward">True 면 뒤쪽(위)으로 찾습니다.</param>
    /// <param name="AMatchCase">True 면 대소문자를 구분합니다.</param>
    /// <returns>페이지로 보냈으면 True. <see cref="Ready"/> 전이거나 웹뷰가 없으면 False.</returns>
    /// <remarks>
    ///   주의: <b>「찾았는가」를 돌려주지 않습니다 — 이것은 비동기입니다.</b> True 는 「요청을
    ///   보냈다」까지이고, 몇 개를 찾았는지는 페이지가 <see cref="OnFindResult"/> 로 알려
    ///   옵니다(그때 <see cref="FindMatchCount"/>·<see cref="FindCurrentIndex"/> 도
    ///   갱신됩니다). 이 반환값으로 「없습니다」를 알리면 <b>언제나 틀립니다</b>.
    ///   <para>주의: <b>같은 <paramref name="AText"/> 로 다시 부르면 「다음/이전」이 됩니다</b> —
    ///   그것이 <see cref="FindNext"/>·<see cref="FindPrev"/> 의 구현입니다. 글자나
    ///   <paramref name="AMatchCase"/> 가 <b>달라지면</b> 새 검색으로 보고 그 순간의 커서
    ///   자리를 기준 삼아 그 뒤 첫 일치를 고릅니다 — 그래서 찾을 내용을 한 글자씩 치는
    ///   동안 커서가 문서 안을 제멋대로 튀지 않습니다.</para>
    ///   <para>주의: <b>문서를 전혀 바꾸지 않습니다</b> — 강조는 ProseMirror decoration 이라
    ///   본문에도 실행취소 이력에도 남지 않고, 따라서 <see cref="Modified"/> 가 서지
    ///   않습니다. 「찾기만 했는데 수정됨이 되는」 일은 구조적으로 없습니다. 다만
    ///   <b>선택 영역(커서)은 옮깁니다</b> — 찾은 자리를 보여 주고, 이어서
    ///   <see cref="ReplaceCurrent"/> 가 무엇을 바꿀지 눈에 보이게 하기 위해서입니다.</para>
    ///   <para>주의: <see cref="ReadOnly"/> 중에도 동작합니다 — 문서를 바꾸지 않기 때문입니다.</para>
    ///   <para>주의: <b>표(<c>rawTable</c>)와 그림(<c>rawImage</c>) 안의 글자는 찾히지 않습니다</b> —
    ///   그 둘은 원문을 속성에 통째로 들고 있는 원자 노드라 본문 텍스트가 아닙니다.</para>
    /// </remarks>
    function  Find(const AText: string; ABackward, AMatchCase: Boolean): Boolean;
    /// <summary>찾기 강조를 지웁니다. 문서는 건드리지 않습니다.</summary>
    /// <returns>페이지로 보냈으면 True.</returns>
    /// <remarks>주의: 찾기 막대를 닫을 때 반드시 부르십시오 — 부르지 않으면 강조가 남아, 사용자는
    ///   그것을 문서에 칠해진 무엇으로 읽습니다.</remarks>
    function  FindClear: Boolean;
    /// <summary>마지막으로 찾던 말로 <b>다음</b> 것을 찾습니다.</summary>
    /// <returns>보냈으면 True. 아직 한 번도 찾은 적이 없으면(찾던 말이 없으면) False.</returns>
    /// <remarks>주의: 찾던 말은 <b>문서를 갈아 끼워도 남습니다</b> — 사용자의 의도이지 문서의
    ///   성질이 아니기 때문입니다. 다만 페이지 쪽 기준점은 새 문서에서 커서 자리로 다시
    ///   잡히므로, 새 문서에서는 커서 뒤 첫 일치부터 시작합니다.</remarks>
    function  FindNext: Boolean;
    /// <summary>마지막으로 찾던 말로 <b>이전</b> 것을 찾습니다.</summary>
    /// <returns><see cref="FindNext"/> 와 같은 계약입니다.</returns>
    function  FindPrev: Boolean;
    /// <summary>대기 중인 사용자 편집을 지금 즉시 거둬들입니다.</summary>
    /// <returns>
    ///   <b>「이 편집기에 남아 있는 편집이 없다」면 True</b> — 거둬들였거나, 애초에 거둘 것이
    ///   없었거나 둘 중 하나다. 대기 중이던 편집이 있었으면 반환 시점에 이미
    ///   <see cref="Markdown"/>·<see cref="OnChange"/> 에 반영돼 있다.
    ///   <b>True/False 로 「거둘 것이 있었는지」를 판별할 수 없다</b> — 그것이 필요하면
    ///   호출 전후로 <see cref="Markdown"/>·<see cref="Modified"/> 를 직접 비교할 것.
    ///   <para>주의: <b>페이지가 아직 <u>없는</u> 것은 실패가 아니다</b>. <see cref="Ready"/> 가
    ///   아니거나 웹뷰가 없거나 해제 중이면 <b>페이지에서 돌던 자바스크립트 자체가 없었으므로</b>
    ///   거둘 편집도 있을 수 없다 — 그래서 <b>True</b> 다. False 로 답하면 그 값을 「대기 중인
    ///   편집을 못 거뒀다」로 읽은 호스트가 <b>닫기를 영영 거절</b>한다: 미리보기를 한 번도
    ///   열지 않은 탭이 하나라도 있으면 앱이 종료되지 않는다.</para>
    ///   <para>주의: <b>False 면 문서를 전환하지 말 것.</b> False 는 <b>지금은 거둘 수 없다</b>는
    ///   뜻이다 — <b>①재진입</b>(바깥 호출이 이미 최신 값을 거두는 중)이거나 <b>②페이지가
    ///   응답하지 못했다</b>(스크립트 실패 — 낡은 번들이라 <c>window.__mdEditorFlush</c> 가
    ///   없는 경우 등. <u>대기 중인 편집이 페이지에 그대로 살아 있다</u>). 호출자는 이 둘을
    ///   구별할 수 없고, ②에서 그대로 <c>Markdown :=</c> 새 문서로 넘어가면
    ///   <c>setMarkdown</c> 이 그 대기 타이머를 취소해(<c>main.ts</c> 의
    ///   <c>sendChanged.cancel()</c>) <b>살아 있던 편집을 파괴한다</b>.
    ///   그래서 안전한 규칙은 하나다: <b>False 면 전환을 중단하고, 사용자에게 알리거나
    ///   나중에 다시 시도한다.</b> ①이었다면 전환을 미룬 대가는 한 번의 헛걸음뿐이지만,
    ///   ②에서 밀어붙인 대가는 <b>돌이킬 수 없는 편집 소실</b>이다.</para>
    /// </returns>
    /// <remarks>
    ///   주의: <b>왜 필요한가</b>: 페이지는 <c>changed</c> 를 ~200ms 디바운스해서 보낸다
    ///   (<c>web\mdeditor\src\protocol.ts</c> 의 <c>debounce</c>). 그 200ms 안에 호스트가
    ///   <see cref="Markdown"/> 을 새 문서로 갈아 끼우면 <c>setMarkdown</c> 이 대기 중이던
    ///   그 타이머를 취소시켜(<c>main.ts</c> 의 <c>sendChanged.cancel()</c>) <b>마지막
    ///   타이핑이 호스트에 영영 도달하지 못한다</b> — 이전 편집기는 <c>OnChange</c> 가
    ///   동기라 이 창이 없었다. <b>문서를 다른 것으로 바꾸기 직전에 반드시</b> 이 메서드를
    ///   먼저 불러 그 창을 없앤다.
    ///   <para>주의: <b>호출 순서 계약(전부 지킬 것 — 지키지 않으면 이 메서드를 불러도
    ///   편집이 사라진다)</b>:
    ///   <list type="number">
    ///   <item><see cref="OnChange"/> 가 <b>연결된 상태</b>에서 부를 것 — 거둬들인 편집은
    ///     <c>OnChange</c> 로만 통지된다. <c>OnChange := nil</c> 로 끊어 둔 구간 <b>안</b>에서
    ///     부르면 값은 <see cref="Markdown"/> 에 들어가지만 앱은 통보받지 못하고, 곧이어
    ///     구간이 대입하는 다른 값에 조용히 덮인다.</item>
    ///   <item>이 호출이 끝난 <b>직후에</b> <see cref="Markdown"/> := 새 문서를 대입할 것.
    ///     순서를 <c>Markdown :=</c> 다음으로 미루면 의미가 없다.</item>
    ///   <item><see cref="OnChange"/> 핸들러 <b>안에서 부르지 말 것</b> — 재진입은 안전하게
    ///     무시되지만(아래), 그 안에서 부른다는 것 자체가 순서가 뒤바뀌었다는 신호다.</item>
    ///   <item>문서를 실제로 전환하는 <b>드문 순간에만</b> 부를 것 — 매번 최소 한 번의
    ///     동기 스크립트 왕복 비용이 든다. 키 입력·선택 변경·페인트 경로에서 부르지 말 것.</item>
    ///   </list></para>
    ///   <para>주의: <b>재진입은 안전하게 무시된다</b> — flush 가 이미 진행 중이면(펌프가 도는
    ///   동안 다른 코드가 다시 부르거나, 방금 거둔 <c>changed</c> 의 <c>OnChange</c> 안에서
    ///   다시 부르는 경우 모두) 아무 일도 하지 않고 False 를 반환한다. 바깥 호출이 이미
    ///   최신 값을 손에 넣는 중이므로 안전하다.</para>
    ///   <para>주의: <b>구현</b>: 페이지의 <c>window.__mdEditorFlush()</c>(<c>web\mdeditor\src\
    ///   main.ts</c>)를 <see cref="TWebView.ExecuteScriptSync"/> 로 직접 호출한다. 그
    ///   함수는 대기 중인 디바운스가 <b>실제로 걸려 있을 때만</b>(<c>pending()</c>) 그것을
    ///   취소하고 현재 마크다운을 <b>지금 이 자리에서</b> 보통의 <c>changed</c> 채널
    ///   (<see cref="TWebView.OnWebMessage"/>)로 동기적으로 내보낸다 — 대기 중이 아니면
    ///   아무것도 보내지 않는다. <b>이 조건이 없으면</b> 매번 문서를 왕복 재직렬화해
    ///   되쓰는 셈이 되어(강조 기호·목록 기호 등 표기가 바뀐다 — <c>web\mdeditor\
    ///   README.md</c> 의 「그 밖의 정규화」 표 참조) <b>사용자가 손도 안 댄 문서까지
    ///   「수정됨」으로 만든다</b>(이 컴포넌트가 실제로 겪은 회귀). <see cref="TWebView"/>
    ///   는 이 동기 호출이 도는 동안 도착하는 메시지를 큐에 모아 뒀다가 호출이 끝나는
    ///   순간(가장 바깥 호출의 꼬리, <c>FSyncScriptDepth</c> 설명 참조) 정상 경로로
    ///   처리하므로, 대기 중이던 편집이 있었다면 이 메서드가 돌아올 때는
    ///   <see cref="Markdown"/> 과 <see cref="OnChange"/> 가 이미 최신이다. <b>타이머가
    ///   저절로 터지길 기다리지 않는다</b> — <c>Promise</c>+<c>setTimeout</c> 로 디바운스가
    ///   끝나길 잠들어 기다리면 대기 시간이 실제로 배리어가 된다는 보장이 없다. 응답 자체는 본문을 싣지 않는 작은 확인 문자열(<c>'true'</c>)이라
    ///   <see cref="TWebView.ExecuteScriptSync"/> 의 4096자 버퍼 한계와 무관하다(본문은
    ///   길이 제한 없는 <c>OnWebMessage</c> 채널을 그대로 탄다). 주의: 반환값을 정할 때
    ///   <c>ExecuteScriptSync</c> 자체의 <c>Boolean</c> 만 보면 안 된다 — 스크립트가
    ///   예외를 던지면 WebView2 가 문자열 <c>"null"</c>(4자)을 주는데 그것도 길이 &gt; 0
    ///   이라 <c>True</c> 로 잡힌다. 그래서 돌아온 문자열이 정확히 <c>'true'</c> 인지도
    ///   함께 확인한다(낡은 번들이라 <c>window.__mdEditorFlush</c> 자체가 없을 때 이
    ///   경로로 실패가 드러난다).</para>
    ///   <para>주의: <b>재진입 오염 방지(docToken)</b> — <c>ExecuteScriptSync</c> 는 대기
    ///   중 <b>메시지 펌프를 돈다</b>(<c>WebViewContext::ExecuteScriptSync</c> 가
    ///   <c>PumpWaitForEvent</c> 로 그 스레드의 모든 메시지를 꺼내 디스패치한다 — 소스로
    ///   확인했고, 돌지 않게 할 방법은 그 네이티브 구현에 없다). 그 짧은 틈에 다른
    ///   메시지가 앱 코드를 태워 <b>호스트가 다른 문서로 전환</b>할 수 있다 — 그러면
    ///   이 호출이 원래 기다리던 「옛 문서」의 <c>changed</c> 가 새 문서를 밀어 넣은
    ///   뒤에 도착해 그 내용을 덮어쓸 수 있다. 그래서 페이지의 <c>setMarkdown</c> 마다
    ///   내부 문서 표식(<c>docToken</c>)을 새로 발급해 함께 보내고, 페이지는 그 값을
    ///   「지금 실린 문서」표식으로 들고 있다가 모든 <c>changed</c> 에 그대로 실어
    ///   돌려준다 — 자기 표식과 다른 <c>changed</c> 는 버린다. 그 결과 재진입으로
    ///   문서가 전환돼도 「옛 문서의 <b>내용</b>이 새 문서에 기록되는」<b>오염</b>은
    ///   구조적으로 막힌다.</para>
    ///   <para>주의: <b>그런데 버려지는 것은 「낡은 내용」이 아니라 문서 A 에 대한 <u>진짜
    ///   미저장 편집</u>이다</b> — 오염을 막은 대가로 그 편집은 <b>어디로도 가지 않고
    ///   사라진다</b>. 이 표식은 컴포넌트 내부에서만 도는 불투명한 일련번호라, 버릴 때
    ///   호스트에 "이 내용은 원래 문서 A 것이었다"고 알려 줘도 앱은 그 A 가 지금 자신이
    ///   추적하는 어떤 논리적 문서에 대응하는지 알 방법이 없다 — <b>그래서 이 소실을
    ///   막는 실질적 방법은 딱 하나, 위 호출 순서 계약(문서를 바꾸기 직전에 반드시
    ///   먼저 호출)뿐이다.</b> 계약대로 부르면 노출 창은 이 한 번의 동기 호출이 도는
    ///   시간으로 좁혀진다(≈ 한 번의 스크립트 왕복). 그리고 <b>WebView2 는 스크립트
    ///   완료 이벤트와 웹 메시지 이벤트의 상대 순서를 문서로 보장하지 않는다</b> — 웹
    ///   메시지가 안쪽 펌프 루프가 큐를 비운 <u>뒤</u>에 도착하면 이 메서드는 <c>True</c>
    ///   를 주고도 아무것도 거두지 못하고, 뒤늦게 온 <c>changed</c> 는 <c>docToken</c>
    ///   불일치로 버려진다 — 실측하지 못한 낮은 확률의 잔여 경합이다.</para>
    ///   <para>주의: <b>그래도 남는 위험</b> — 이것은 결국
    ///   <see cref="TWebView.ExecuteScriptSync"/> 동기 대기라는 사실 자체가 주는 위험(위 펌프)이 남는다:
    ///   대기 중 메시지 펌프가 폼 파괴 메시지(예: <c>TCustomForm.Release</c> 의
    ///   <c>CM_RELEASE</c>)를 디스패치하면 복귀 후 이미 해제된 컨트롤을 만질 수 있다.
    ///   <c>CloseQuery</c> 로 막는 방어는 <c>Application.Terminate</c>·
    ///   <c>WM_QUERYENDSESSION</c>·부모가 이 폼을 임의 시점에 <c>Free</c> 하는 경로를
    ///   타지 않는다 — <b>이 메서드가 실행되는 동안 폼이 해제될 수 있는 자리(부모가
    ///   언제든 자식을 지울 수 있는 구조 등)에서는 쓰지 말 것.</b></para>
    /// </remarks>
    function  FlushPendingChanges: Boolean;
    /// <summary>커서 자리에 그림 하나를 넣습니다(선택이 있으면 대체).</summary>
    /// <param name="AMarkdown">파일에 그대로 남을 마크다운 원문
    ///   (예: <c>![스크린샷](note.assets/image-001.png)</c>). 비면 아무 일도 하지 않습니다.</param>
    /// <param name="ARelativePath">그 마크다운에 적힌 <b>상대</b> 경로. 화면에 보여줄 절대
    ///   URL 은 페이지가 <see cref="DocumentFolder"/> 를 기준으로 만듭니다.</param>
    /// <param name="AAltText">대체 텍스트. <b>비우지 마십시오</b>(접근성).</param>
    /// <returns>페이지로 보냈으면 True. <see cref="ReadOnly"/> 중이거나 <see cref="Ready"/>
    ///   전이면 False.</returns>
    /// <remarks>
    ///   주의: <b>이 컴포넌트는 파일을 만들지 않습니다.</b> 그림을 어디에 어떤 이름으로 떨굴지는
    ///   문서를 아는 호스트 앱의 몫이고, 여기서는 이미 만들어진 파일을 가리키는 마크다운을
    ///   본문에 넣기만 합니다.
    ///   <para>주의: <b>글자로 넣는 <see cref="PasteFromClipboard"/> 와 다릅니다 — 바꿔 쓰지 마십시오.</b>
    ///   <c>insertText</c> 경로로 <c>![alt](경로)</c> 를 넣으면 마크다운 직렬화기가 <c>[</c>·
    ///   <c>]</c> 를 이스케이프해 파일에 <c>!\[alt\](경로)</c> 가 남습니다 — 그림이 안 보이는
    ///   정도가 아니라 <b>파일이 깨집니다</b>. 그래서 이미지 전용 경로가 따로 있습니다.</para>
    ///   <para>주의: <b>비동기입니다</b> — <see cref="Markdown"/>·<see cref="OnChange"/> 는 뒤따르는
    ///   <c>changed</c>(~200ms 디바운스)로 갱신됩니다.</para>
    /// </remarks>
    function  InsertImage(const AMarkdown, ARelativePath, AAltText: string): Boolean;
    /// <summary>WebView2 런타임이 이 컴퓨터에 설치돼 있는지 확인합니다.</summary>
    /// <remarks>
    ///   <c>class function</c> 이라 편집기 인스턴스 없이도 <c>TMarkdownEditor.
    ///   IsRuntimeInstalled</c> 로 바로 물을 수 있다 — 편집기를 만들기(폼에 얹기) 전에
    ///   설치 안내부터 보여줄지 앱이 미리 정할 때 쓴다. 내부적으로
    ///   <see cref="TWebView.IsRuntimeInstalled"/> 를 그대로 옮긴 것이다(그 문서의
    ///   delayed 로드 예외 처리도 그대로 적용된다 — DLL 이 없어도 예외 없이 False).
    ///   <para>주의: <b>이것과 <see cref="Ready"/>·<see cref="RuntimeMissing"/> 은 서로 다른
    ///   질문에 답한다 — 바꿔 쓰지 말 것.</b> 이 메서드는 "이 컴퓨터에 런타임이 깔려
    ///   있는가"(OS 상태, 인스턴스와 무관)를 묻는다. <see cref="RuntimeMissing"/> 은
    ///   "이 특정 인스턴스가 그 런타임을 실제로 못 찾아 편집기를 못 띄웠는가"를 묻고,
    ///   <see cref="Ready"/> 는 "그 인스턴스가 지금 이 순간 문서를 주고받을 수 있는가"
    ///   (런타임이 있어도 페이지 로드 중이면 False)를 묻는다.</para>
    /// </remarks>
    class function IsRuntimeInstalled: Boolean;
    /// <summary>Windows 클립보드의 텍스트를 커서 자리에 넣습니다(선택이 있으면 대체).</summary>
    /// <returns>클립보드에 텍스트가 있어 페이지로 보냈으면 True. <see cref="ReadOnly"/> 중이거나
    ///   준비 전이거나 클립보드에 텍스트가 없으면 False.</returns>
    /// <remarks>
    ///   주의: <b>클립보드를 읽는 것은 호스트(이 컴포넌트)다</b> — 이유는
    ///   <see cref="CopyToClipboard"/> 참조. 페이지는 받은 문자열을 넣기만 한다.
    ///   <para>주의: <b>글자 그대로 들어간다 — 마크다운으로 다시 해석하지 않는다.</b>
    ///   <c>**굵게**</c> 를 붙여넣으면 굵은 글씨가 아니라 별표까지 그대로 보인다. 클립보드에
    ///   우연히 낀 <c>*</c>·<c>-</c> 가 서식으로 둔갑해 <b>사용자가 복사한 텍스트가 조용히
    ///   달라지는</b> 것을 막기 위해서다(페이지의 <c>transformPastedText: false</c> 와 같은
    ///   결정). 편집기 안에서 서식째 옮기려면 <c>Ctrl+C</c>/<c>Ctrl+V</c> 를 쓴다 — 그 경로는
    ///   페이지(브라우저)가 직접 처리해 서식이 보존된다.</para>
    ///   <para>여러 줄 텍스트는 줄마다 문단으로 나뉘어 들어갑니다(코드 블록 안에서는 줄바꿈
    ///   그대로). CRLF 는 LF 로 맞춰집니다.</para>
    ///   <para>주의: <b>비동기다</b> — 메시지를 보내기만 하고 돌아온다. 반영은 페이지가 처리한
    ///   뒤이고, <see cref="Markdown"/>·<see cref="OnChange"/> 는 뒤따르는 <c>changed</c>
    ///   (~200ms 디바운스)로 갱신된다.</para>
    /// </remarks>
    function  PasteFromClipboard: Boolean;
    /// <summary>편집 중인 문서를 인쇄합니다 — 브라우저의 인쇄 미리보기가 뜹니다.</summary>
    /// <returns>페이지로 인쇄 명령을 보냈으면 True. <see cref="Ready"/> 전이면 False.</returns>
    /// <remarks>
    ///   주의: <b>인쇄를 실제로 부르는 것은 페이지다</b>(<c>window.print()</c>) — 이 메서드는
    ///   그 명령을 실어 보내기만 합니다. 그래서 프린터 선택·용지·여백·미리보기는 전부
    ///   <b>WebView2(Edge)의 인쇄 창</b>이 담당하고, 이 컴포넌트는 관여하지 않습니다.
    ///   앱이 따로 「프린터 설정」 대화상자를 띄울 필요가 없습니다.
    ///   <para>주의: <b>인쇄되는 모양은 페이지의 <c>@media print</c> 규칙이 정합니다</b>
    ///   (<c>web\mdeditor\src\style.css</c>). 편집 크롬(찾기 강조·선택 테두리)은 빠지고,
    ///   코드 블록 배경·표 테두리는 <c>print-color-adjust: exact</c> 로 살려 둡니다 —
    ///   그것이 없으면 브라우저가 배경색을 통째로 지웁니다.</para>
    ///   <para>주의: <b>True 는 「보냈다」이지 「대화상자가 떴다」가 아닙니다.</b> 창을 띄우는
    ///   것은 브라우저이고 그 결과는 호스트로 돌아오지 않습니다 — 알 길이 없습니다.
    ///   아주 오래된 WebView2 런타임에는 인쇄 미리보기 자체가 없어 <c>window.print()</c>
    ///   가 <b>예외도 오류도 없이 조용히 무시</b>되는데, 그때도 이 메서드는 True 입니다.
    ///   그런 환경까지 받쳐야 한다면 네이티브에 <c>ICoreWebView2_16.ShowPrintUI</c> 를
    ///   내는 길이 따로 있습니다(지금 <c>lumiwebview.dll</c> 에는 없습니다).</para>
    ///   <para>주의: <see cref="ReadOnly"/> 중에도 됩니다 — 인쇄는 문서를 바꾸지 않습니다
    ///   (<see cref="SelectAll"/> 과 같은 취급).</para>
    ///   <para>주의: <b>거두기(<see cref="FlushPendingChanges"/>)가 필요 없습니다</b> — 인쇄는
    ///   호스트가 들고 있는 <see cref="Markdown"/> 이 아니라 <b>페이지의 화면</b>을 그대로
    ///   찍습니다. 방금 친 글자는 이미 그 화면에 있습니다.</para>
    /// </remarks>
    function  Print: Boolean;
    /// <summary>되돌린 편집을 다시 실행합니다.</summary>
    /// <remarks><see cref="ReadOnly"/> 중이면 아무 일도 하지 않습니다. 비동기입니다
    ///   (<see cref="PasteFromClipboard"/> 의 같은 항목 참조).</remarks>
    procedure Redo;
    /// <summary>문서 전체에서 찾은 것을 <b>모두</b> 바꿉니다.</summary>
    /// <param name="AText">찾을 글자. 비면 아무 일도 하지 않습니다.</param>
    /// <param name="AReplaceWith">바꿔 넣을 글자. 빈 문자열이면 「지우기」입니다.</param>
    /// <param name="AMatchCase">True 면 대소문자를 구분합니다.</param>
    /// <returns>페이지로 보냈으면 True. <see cref="ReadOnly"/> 중이거나 <see cref="Ready"/>
    ///   전이면 False.</returns>
    /// <remarks>
    ///   주의: <b>한 트랜잭션</b>으로 바꿉니다 — 실행취소(<see cref="Undo"/>) 한 번이면 전부
    ///   되돌아옵니다.
    ///   <para>주의: <b>비동기입니다</b> — <see cref="Markdown"/>·<see cref="OnChange"/> 는 뒤따르는
    ///   <c>changed</c>(~200ms 디바운스)로 갱신됩니다. 바꾼 직후에 저장한다면
    ///   <see cref="FlushPendingChanges"/> 를 먼저 부르십시오(이 앱의 저장 관문이 이미 그렇게
    ///   되어 있습니다).</para>
    ///   <para>주의: <b>몇 개를 바꿨는지 돌려주지 않습니다.</b> 알아야 한다면 부르기 <b>전에</b>
    ///   <see cref="FindMatchCount"/> 를 읽으십시오 — 바꾼 뒤의 값은 0(또는 바꿔 넣은 글자가
    ///   찾던 글자를 품고 있으면 그만큼)입니다.</para>
    /// </remarks>
    function  ReplaceAll(const AText, AReplaceWith: string; AMatchCase: Boolean): Boolean;
    /// <summary>지금 강조된 <b>하나</b>를 바꾸고 다음 것으로 넘어갑니다.</summary>
    /// <param name="AText">찾을 글자. 비면 아무 일도 하지 않습니다.</param>
    /// <param name="AReplaceWith">바꿔 넣을 글자.</param>
    /// <param name="AMatchCase">True 면 대소문자를 구분합니다.</param>
    /// <returns><see cref="ReplaceAll"/> 과 같은 계약입니다.</returns>
    /// <remarks>
    ///   아직 찾은 것이 없으면 먼저 찾은 뒤 그 첫 번째를 바꿉니다 — 「바꾸기」를 곧바로
    ///   눌러도 아무 일이 안 일어나는 상태가 없습니다.
    ///   <para>주의: <b>바꿔 넣는 글자가 찾던 글자를 품고 있으면 제자리를 맴돕니다</b>
    ///   (예: <c>a</c> → <c>aa</c>). 이것은 모든 편집기가 같으므로 여기서 막지 않습니다 —
    ///   <see cref="ReplaceAll"/> 은 한 번에 끝나므로 영향이 없습니다.</para>
    ///   <para>주의: 바꿔 넣은 글자는 바뀐 자리의 <b>서식(마크)을 물려받습니다</b> — 굵은 글씨를
    ///   바꾸면 굵게 남습니다.</para>
    /// </remarks>
    function  ReplaceCurrent(const AText, AReplaceWith: string; AMatchCase: Boolean): Boolean;
    /// <summary>지금 본문을 HTML 로 바꿔 달라고 <b>부탁합니다</b> — 결과는
    ///   <see cref="OnExportHtml"/> 로 옵니다.</summary>
    /// <param name="AFormat">갈래(<see cref="TMarkdownExportFormat"/>).</param>
    /// <remarks>주의: 핸들러를 걸지 않으면 아무 일도 일어나지 않습니다. 읽기 전용에서도 됩니다 —
    ///   내보내기는 문서를 바꾸지 않습니다.</remarks>
    procedure RequestExportHtml(AFormat: TMarkdownExportFormat);
    /// <summary>지금 보이는 대로 <b>PDF 파일</b>로 저장합니다.</summary>
    /// <param name="AFileName">쓸 파일 경로.</param>
    /// <returns>성공하면 True.</returns>
    /// <remarks>주의: <b>동기이며 최대 30초 블록됩니다</b>(<see cref="TWebView.PrintToPdf"/>).
    ///   주의: 찾기 강조 같은 <b>편집 표시는 나오지 않습니다</b> — 페이지의 <c>@media print</c> 가
    ///   그것을 걷어내고, 어두운 테마여도 흰 바탕으로 나갑니다.</remarks>
    function  ExportToPdf(const AFileName: string): Boolean;
    /// <summary>고른 부분을 지웁니다 — <b>클립보드는 건드리지 않습니다</b>.</summary>
    /// <remarks>
    ///   주의: <see cref="CutToClipboard"/> 와의 차이가 전부다: 잘라내기는 클립보드에 든 것을
    ///   덮어쓰지만 이것은 그대로 둔다. 「복사해 둔 것을 잃지 않고 지우기」가 필요한 자리
    ///   (편집 메뉴의 「삭제」)를 위한 것이다.
    ///   주의: <see cref="ReadOnly"/> 중이면 아무 일도 하지 않습니다. 고른 것이 없어도 마찬가지입니다.
    ///   비동기입니다(<see cref="PasteFromClipboard"/> 의 같은 항목 참조).
    /// </remarks>
    procedure DeleteSelection;
    /// <summary>문서 전체를 선택합니다.</summary>
    /// <remarks><see cref="ReadOnly"/> 중에도 동작합니다 — 선택은 문서를 바꾸지 않고,
    ///   복사하려면 먼저 골라야 합니다.</remarks>
    procedure SelectAll;
    // IEditTarget — 툴바·메뉴의 표준 편집 액션이 이 편집기에도 닿게 한다.
    /// <summary>잘라낼 수 있으면 True.</summary>
    function  CanCut: Boolean;
    /// <summary>복사할 수 있으면 True.</summary>
    function  CanCopy: Boolean;
    /// <summary>붙여넣을 수 있으면 True.</summary>
    function  CanPaste: Boolean;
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
    // IUndoTarget — CanUndo·CanRedo 는 프로퍼티라 계약 메서드를 다른 이름으로 잇는다.
    function  IUndoTarget.CanUndo = UndoTargetCanUndo;
    function  IUndoTarget.CanRedo = UndoTargetCanRedo;
    /// <summary>되돌릴 편집이 있으면 True.</summary>
    function  UndoTargetCanUndo: Boolean;
    /// <summary>다시 실행할 편집이 있으면 True.</summary>
    function  UndoTargetCanRedo: Boolean;
    /// <summary>마지막 편집을 되돌린다.</summary>
    procedure EditUndo;
    /// <summary>되돌린 편집을 다시 실행한다.</summary>
    procedure EditRedo;
    /// <summary>찾기 명령을 할 수 있는가(IFindTarget).</summary>
    function  CanFind(ACommand: TFindCommand): Boolean;
    /// <summary>찾기 명령을 수행한다(IFindTarget).</summary>
    procedure ExecuteFind(ACommand: TFindCommand);
    /// <summary>서식 명령을 할 수 있는가(IFormatTarget). 마크다운에 없는 밑줄과 정렬은 False.</summary>
    function  CanFormat(ACommand: TFormatCommand): Boolean;
    /// <summary>False — 페이지가 커서 자리의 서식을 알려 주지 않는다(IFormatTarget).</summary>
    function  HasFormat(ACommand: TFormatCommand): Boolean;
    /// <summary>서식을 걸거나 푼다(IFormatTarget).</summary>
    procedure ExecuteFormat(ACommand: TFormatCommand);
    /// <summary>커서 자리에 <b>크기를 정해</b> 표를 넣습니다.</summary>
    /// <param name="ARows">머리글 줄을 <b>포함한</b> 줄 수(1~100. 벗어나면 잘립니다).</param>
    /// <param name="ACols">열 수(1~100. 벗어나면 잘립니다).</param>
    /// <remarks>
    ///   주의: <c>TableCommand(mdtInsert)</c> 와 같은 일을 하되 <b>크기를 정할 수 있습니다</b> —
    ///   그쪽은 기본 크기(3×3)로 넣습니다.
    ///   <para>주의: <b>비동기입니다</b> — 보내고 돌아옵니다. 결과는 <see cref="OnChange"/> 로 옵니다.</para>
    ///   <para>주의: 크기를 사용자에게 물으려면 <c>Vcl.TableSizePicker</c> 의 <c>PickTableSize</c> 를
    ///   쓰십시오 — MS Word 식 격자를 팝업으로 띄웁니다.</para>
    /// </remarks>
    procedure InsertTable(ARows, ACols: Integer);
    /// <summary>커서 자리에 <b>마크다운을 해석해서</b> 넣습니다(조각글·서식 조각).</summary>
    /// <param name="AMarkdown">넣을 마크다운 원문. 비어 있으면 아무 일도 하지 않습니다.</param>
    /// <returns>보냈으면 True. 준비 전이거나 읽기 전용이면 False.</returns>
    /// <remarks>
    ///   주의: <b><see cref="PasteFromClipboard"/>·<c>insertText</c> 와 정반대입니다 — 바꿔 쓰지
    ///   마십시오.</b> 그쪽은 받은 글을 <b>글자 그대로</b> 넣습니다(클립보드에 우연히 낀
    ///   <c>**</c> 를 서식으로 오인하지 않으려는 것이라 그쪽에서는 그것이 맞습니다).
    ///   이쪽은 <b>서식으로 쓰라고 만들어 둔 마크다운</b>을 받으므로 해석하는 것이 맞습니다 —
    ///   표는 표로, 목록은 목록으로 들어가야 그 자리에서 바로 보입니다.
    ///   <para>주의: 글자로 넣으면 저장할 때 <b>파일이 깨집니다</b>: 마크다운 직렬화기의
    ///   <c>esc()</c> 가 <c>|</c>·<c>[</c> 를 이스케이프해 표가 <c>\|</c> 투성이가 됩니다
    ///   (<see cref="InsertImage"/> 가 겪은 것과 같은 계열).</para>
    ///   <para>주의: <b>비동기입니다</b> — 결과는 <see cref="OnChange"/> 로 옵니다.</para>
    /// </remarks>
    function  InsertMarkdown(const AMarkdown: string): Boolean;
    /// <summary>글을 <b>코드 블록 하나로</b> 넣습니다.</summary>
    /// <param name="AText">넣을 글. 줄바꿈은 코드 블록 안의 <b>내용</b>으로 그대로 남습니다.</param>
    /// <param name="ALanguage">울타리에 적을 언어 이름. <b>확실하지 않으면 비웁니다</b>.</param>
    /// <returns>보냈으면 True. 준비 전이거나 읽기 전용이거나 글이 비었으면 False.</returns>
    /// <remarks>
    ///   주의: <b>글자 붙여넣기로는 이것을 만들 수 없습니다</b> — 그쪽은 줄마다 문단을 만들어
    ///   코드가 본문으로 흩어집니다. 그래서 통로를 따로 둡니다.
    ///   <para>주의: 언어 이름은 highlight.js 가 아는 것이라야 강조가 됩니다. 모르는 이름을 주면
    ///   강조 없이 그려지고, <b>틀린 이름</b>을 주면 엉뚱한 낱말이 키워드 색으로 칠해집니다 —
    ///   그래서 「모르면 빈 문자열」이 옳은 기본값입니다.</para>
    ///   <para>주의: <b>비동기입니다</b> — 결과는 <see cref="OnChange"/> 로 옵니다.</para>
    /// </remarks>
    function  InsertCodeBlock(const AText, ALanguage: string): Boolean;
    /// <summary>표 조작 명령 하나를 실행합니다(표 삽입·표 편집·행/열 추가·삭제).</summary>
    /// <param name="ACommand">실행할 명령.</param>
    /// <remarks>
    ///   준비 전이거나 <see cref="ReadOnly"/> 중이면 아무 일도 하지 않습니다 — 페이지도 같은
    ///   조건을 한 번 더 확인합니다(레이스에 대비한 이중 방어).
    ///   <para>주의: <b>비동기입니다</b> — 보내고 돌아옵니다. 결과는 <see cref="OnChange"/> 로 옵니다.</para>
    ///   <para>주의: <c>mdtInsert</c> 를 뺀 나머지는 커서가 <b>편집 가능한 표 안</b>에 있어야
    ///   뜻이 있습니다(<see cref="IsInTable"/>). <c>mdtMakeEditable</c> 은 커서가 <b>읽기 전용
    ///   표</b>를 가리킬 때만 뜻이 있습니다(<see cref="IsOnRawTable"/>). 그 밖에서 부르면
    ///   조용히 아무 일도 하지 않으므로, 호스트가 그 두 프로퍼티로 메뉴를 잠가야
    ///   「눌렀는데 아무 일도 없다」가 되지 않습니다.</para>
    ///   <para>주의: <b>열 너비는 저장되지 않습니다.</b> 마크다운 문법에 폭을 적을 자리가 없어,
    ///   마우스로 끌어 맞춘 폭은 문서를 다시 열면 내용에 맞춰 다시 잡힙니다.</para>
    /// </remarks>
    procedure TableCommand(ACommand: TMarkdownTableCommand);
    /// <summary>마지막 편집을 되돌립니다.</summary>
    /// <remarks><see cref="ReadOnly"/> 중이면 아무 일도 하지 않습니다. 비동기입니다
    ///   (<see cref="PasteFromClipboard"/> 의 같은 항목 참조).</remarks>
    procedure Undo;
    /// <summary>지금 <see cref="Redo"/> 할 것이 있는지(메뉴·툴바를 켜고 끄는 데 쓴다).</summary>
    /// <remarks>
    ///   주의: <b>페이지가 알려 준 값을 그대로 들고 있는 것이다</b> — 물어보는 게 아니라 페이지가
    ///   <c>editState</c> 로 <b>바뀔 때만</b> 밀어 준다(키 입력마다 보내면 호스트가 메뉴를
    ///   계속 다시 그린다). 그래서 아주 짧은 동안 실제와 어긋날 수 있다.
    ///   <para>주의: <b><see cref="Ready"/> 전에는 항상 False 다</b> — "할 것이 없다"가 아니라
    ///   "아직 모른다"는 뜻이다. 그동안 메뉴가 잠기는 것이 맞다(편집기가 뜨지도 않았는데
    ///   실행취소가 켜져 있으면 눌러도 아무 일이 안 일어난다).</para>
    /// </remarks>
    property CanRedo: Boolean read FCanRedo;
    /// <summary>지금 <see cref="Undo"/> 할 것이 있는지(메뉴·툴바를 켜고 끄는 데 쓴다).</summary>
    /// <remarks><see cref="CanRedo"/> 와 같은 계약이다 — 그쪽 설명 참조.</remarks>
    property CanUndo: Boolean read FCanUndo;
    /// <summary>편집 중인 문서가 놓인 폴더 — 본문의 <b>상대 경로 이미지</b>를 화면에 보여줄
    ///   기준입니다. 빈 문자열이면 상대 경로 이미지는 깨진 채로 보입니다.</summary>
    /// <remarks>
    ///   주의: <b>왜 필요한가</b>: 이 편집기의 페이지는 번들 출처에서 돌기 때문에,
    ///   <c>![](note.assets/a.png)</c> 를 그대로 <c>&lt;img src&gt;</c> 에 넣으면 <b>번들</b> 쪽에서
    ///   찾다가 늘 실패합니다 — 파일은 문서 옆에 멀쩡히 있는데 화면에는 깨진 그림만 나옵니다.
    ///   그렇다고 마크다운에 절대 경로를 적을 수는 없습니다(그 글자가 그대로 파일에 남습니다).
    ///   그래서 이 폴더를 WebView2 가상 호스트에 매핑하고, <b>화면에 쓰는 URL 만</b> 그것으로
    ///   절대화합니다. 파일에 남는 글자는 언제나 상대 경로 그대로입니다.
    ///   <para>주의: <b>문서를 열거나 「다른 이름으로 저장」한 직후에 세우십시오</b> —
    ///   <see cref="Markdown"/> 을 대입하기 <b>전에</b> 세워야 그 문서의 그림이 처음부터
    ///   보입니다. 나중에 바꾸면 이미 화면에 있는 그림은 다시 계산되지 않습니다(다음 번
    ///   <see cref="Markdown"/> 대입 때 반영됩니다).</para>
    ///   <para>주의: 이 폴더 <b>아래</b>만 페이지에서 읽을 수 있습니다. URL 의 <c>..</c> 는 브라우저가
    ///   매핑에 닿기 전에 정규화하므로 폴더 밖으로 빠져나갈 수 없습니다.</para>
    /// </remarks>
    property DocumentFolder: string read FDocumentFolder write SetDocumentFolder;
    /// <summary>문서가 <b>웹에서</b> 왔을 때 상대 경로의 기준이 될 URL(끝에 <c>/</c> 를 붙여 주십시오).</summary>
    /// <remarks>
    ///   주의: <b>URL 로 연 문서에는 폴더가 없습니다</b> — <see cref="DocumentFolder"/> 는 로컬
    ///    폴더를 가상 호스트에 매핑하는 장치라 여기에 쓸 수 없습니다. 그대로 두면 그 문서의
    ///    <c>![](docs/a.png)</c> 같은 <b>상대 경로 그림이 전부 깨집니다</b> — 원본 서버에는
    ///    멀쩡히 있는데도 그렇습니다(예: GitHub README 를 URL 로 열 때).
    ///   <para>주의: 이 값이 서 있으면 <see cref="DocumentFolder"/> 보다 <b>먼저</b> 쓰입니다.
    ///    한 문서가 파일이면서 동시에 웹 문서일 수는 없으므로 둘이 다툴 일은 없습니다.</para>
    ///   <para>주의: <b>파일에 남는 글자는 달라지지 않습니다</b> — 절대화는 화면에 쓰는 URL 에만
    ///    적용됩니다(<see cref="DocumentFolder"/> 와 같은 규약).</para>
    /// </remarks>
    property DocumentBaseUrl: string read FDocumentBaseUrl write SetDocumentBaseUrl;
    /// <summary>지금 강조된 것이 <b>몇 번째</b>인지 — 1부터. 0 이면 지금 것이 없습니다.</summary>
    /// <remarks><see cref="FindMatchCount"/> 와 같은 계약입니다 — 그쪽 설명 참조.</remarks>
    property FindCurrentIndex: Integer read FFindCurrentIndex;
    /// <summary>마지막 찾기가 문서에서 찾아낸 개수(막대에 「3 / 12」를 그리는 데 씁니다).</summary>
    /// <remarks>
    ///   주의: <b>페이지가 알려 준 값을 그대로 들고 있는 것</b>입니다 — <see cref="CanUndo"/> 와
    ///   같은 구조라, <see cref="Find"/> 가 돌아온 <b>직후에는 아직 옛 값</b>입니다. 실제
    ///   갱신은 <see cref="OnFindResult"/> 가 발생하는 시점입니다.
    ///   <para>주의: 사용자가 글자를 치면 개수가 달라지므로 이 값도 따라 바뀝니다.</para>
    /// </remarks>
    property FindMatchCount: Integer read FFindMatchCount;
    /// <summary>커서가 <b>편집 가능한</b> 표 안에 있는지(행·열 명령을 켜고 끄는 데 씁니다).</summary>
    /// <remarks>
    ///   주의: <b>페이지가 알려 준 값을 그대로 들고 있는 것</b>입니다 — <see cref="CanUndo"/> 와
    ///   같은 계약이라, 페이지가 <c>editState</c> 로 <b>바뀔 때만</b> 밀어 줍니다. 다만
    ///   이 값은 <b>커서만 움직여도</b> 바뀌므로 문서가 바뀔 때뿐 아니라 선택이 옮겨질 때도
    ///   옵니다.
    ///   <para>주의: <b><see cref="Ready"/> 전에는 항상 False</b> — "표 안이 아니다"가 아니라
    ///   "아직 모른다"는 뜻입니다.</para>
    /// </remarks>
    property IsInTable: Boolean read FInTable;
    /// <summary>커서가 <b>읽기 전용 표</b>(원문을 그대로 붙잡은 표)를 가리키고 있는지 —
    ///   <c>mdtMakeEditable</c> 을 켤 조건입니다.</summary>
    /// <remarks><see cref="IsInTable"/> 과 같은 계약입니다 — 그쪽 설명 참조.
    ///   <para>주의: 둘은 동시에 True 가 되지 않습니다 — 표는 읽기 전용이거나 편집 가능하거나
    ///   둘 중 하나입니다.</para></remarks>
    property IsOnRawTable: Boolean read FOnRawTable;
    /// <summary>지금 <b>고른 것이 있는지</b>(빈 커서가 아닌지).</summary>
    /// <remarks>
    ///   주의: 잘라내기·복사·삭제를 켤 조건입니다. <see cref="IsInTable"/> 과 같은 계약이라
    ///   페이지가 <c>editState</c> 로 <b>바뀔 때만</b> 밀어 줍니다.
    ///   주의: <b>낡은 번들에서는 항상 True</b> 입니다 — 그 번들은 이 값을 보내지 않으므로,
    ///   막는 쪽(False)으로 두면 셋이 영영 잠겨 메뉴가 통째로 죽습니다.
    /// </remarks>
    property HasSelection: Boolean read FHasSelection;
    /// <summary>커서가 놓인 줄(1부터). <b>0 이면 아직 모른다</b>.</summary>
    /// <remarks>
    ///   주의: <b>화면의 줄이지 마크다운 원문의 줄이 아닙니다</b> — 보이는 대로 고치는
    ///   편집기라 사용자가 세는 「줄」은 문단·목록 항목 같은 <b>블록의 차례</b>입니다.
    ///   원문 줄 번호를 주면 표나 코드 블록에서 화면과 어긋나 오히려 헷갈립니다.
    ///   주의: <see cref="IsInTable"/> 과 같은 계약이라 커서만 움직여도 갱신됩니다.
    /// </remarks>
    property CaretLine: Integer read FCaretLine;
    /// <summary>커서가 그 블록 안에서 몇 번째 칸인지(1부터). <b>0 이면 아직 모른다</b>.</summary>
    property CaretColumn: Integer read FCaretColumn;
    /// <summary>편집기가 준비돼 Markdown 을 대입할 수 있는 상태인지.</summary>
    /// <remarks>
    ///   주의: 페이지가 <c>ready</c> 핸드셰이크를 마치기 전까지는 <see cref="RuntimeMissing"/>
    ///   이 False(런타임은 있다)여도 이 값은 계속 False 다 — 탐색·초기화가 비동기라
    ///   True 가 되기까지 시간이 걸린다. "런타임이 없어서 못 쓴다"를 판별하려면 이
    ///   값이 아니라 <see cref="RuntimeMissing"/> 을 볼 것(폼이 뜬 직후 한 틱만 기다리면
    ///   되지만, 페이지 로드까지 기다릴 필요는 없다).
    /// </remarks>
    property Ready: Boolean read FReady;
    /// <summary>밀어 넣은 문서를 페이지가 <b>아직 다 세우지 못했는지</b>.</summary>
    /// <remarks>
    ///   <para><see cref="Markdown"/> 을 넣는 순간 True 가 되고, 페이지가 그 문서의 상태를
    ///   돌려보내면 False 가 되면서 <see cref="OnDocumentLoaded"/> 가 발생합니다.</para>
    ///   <para>주의: <b>긴 문서는 여기서 몇 초가 걸린다</b> — 마크다운을 파싱해 문서 트리를 세우는
    ///   일이 페이지 쪽에서 벌어지기 때문입니다. 그동안 호스트의 UI 는 <b>멈추지 않으므로</b>
    ///   (그 일은 웹뷰가 한다) 「도는 중」 표시를 띄울 수 있고, <b>띄워야 합니다</b> —
    ///   그러지 않으면 사용자에게는 빈 편집기가 한참 떠 있는 것으로 보입니다.</para>
    ///   <para>주의: <b>이 값이 내려오기를 <u>기다리지</u> 마십시오.</b> 대기 루프를 돌면 그 안에서
    ///   메시지 펌프가 돌아 재진입이 생깁니다. <see cref="OnDocumentLoaded"/> 로 받으십시오.</para>
    ///   <para>주의: 페이지가 답하지 못하면(번들 오류·런타임 문제) <b>영영 True 로 남습니다</b> —
    ///   표시를 띄우는 쪽이 시간 제한을 함께 두어야 합니다.</para>
    /// </remarks>
    property Loading: Boolean read FLoading;
    /// <summary>편집기 <b>안쪽</b>에 문서 목차를 보일지.</summary>
    /// <remarks>
    ///   <para>주의: <b>목차는 페이지가 그린다 — 호스트가 그리지 않습니다.</b> 페이지는 이미 문서
    ///   트리를 갖고 있어 제목을 다시 파싱할 필요가 없고, 누르면 그 자리로 굴리는 것도,
    ///   보고 있는 절을 따라 강조하는 것도 거기서만 됩니다. 호스트가 원문을 따로 세어
    ///   「N 번째 제목」으로 주고받으면 <b>두 셈이 같다는 가정</b> 위에 서게 되어, 한쪽 규칙만
    ///   달라지는 날 엉뚱한 자리로 뛰면서 <b>아무 오류도 나지 않습니다</b>.</para>
    ///   <para>주의: 준비 전에 넣어 두면 보관했다가 준비될 때 함께 보냅니다 — 탭을 여는 순간
    ///   설정을 넣어도 놓치지 않습니다.</para>
    ///   <para>주의: <b>편집기마다 따로</b>입니다. 앱 전체의 설정으로 쓰려면 호스트가 열려 있는
    ///   편집기 전부에 같은 값을 넣어야 합니다.</para>
    /// </remarks>
    property OutlineVisible: Boolean read FOutlineVisible write SetOutlineVisible;
    /// <summary>이 인스턴스가 WebView2 런타임을 찾지 못해 편집기를 띄우지 못했는지.</summary>
    /// <remarks>
    ///   주의: <b>왜 필요한가</b> — 이 값으로 앱이 "저장할 때 파일을 그대로 되쓸지,
    ///   편집기가 돌려준 값을 쓸지"를 가른다(런타임이 없으면 페이지가 아예 없으므로
    ///   <see cref="Markdown"/> 은 읽어 들인 원문 그대로 고정된다 — 편집기가 그것을
    ///   바꿀 방법이 없다). 이 판정이 조용히 틀리면 사용자 파일이 달라진다.
    ///   <para>주의: <b>내부 <c>Enabled</c> 를 훔쳐보지 말 것.</b> <c>CreateWnd</c> 가 런타임
    ///   미설치일 때 <c>Enabled := False</c> 로 내리는 것은 D2D 설치 안내를 그리기 위한
    ///   내부 부작용(<see cref="Paint"/> 참조)이지 공개 계약이 아니다 — 앱이 다른 이유로
    ///   <c>Enabled</c> 를 바꿀 수도 있고, 이 필드명이 바뀌거나 그리기 방식이 달라지면
    ///   그 우회는 조용히 깨진다. 이 프로퍼티가 바로 그 판정을 대신하는 공개 창구다.</para>
    ///   <para>주의: <b>핸들이 만들어지기 전(<c>CreateWnd</c> 실행 전)에는 항상 False 다</b> —
    ///   "런타임이 있다"는 뜻이 아니라 "아직 판정하지 않았다"는 뜻이다. 폼을 보인 직후
    ///   한 틱(예: <c>PostMessage</c>) 뒤에 읽을 것 — 생성자 직후에는 핸들이 없어
    ///   아직 확정되지 않았다.</para>
    ///   <para>디자인타임(<c>csDesigning</c>)에는 판정 자체를 하지 않으므로 항상
    ///   False 다.</para>
    /// </remarks>
    property RuntimeMissing: Boolean read FNoRuntime;
  published
    /// <summary>번들을 읽을 폴더. 비면 패키지 리소스를 쓴다(기본).</summary>
    /// <remarks>개발 중 새로고침이나 런타임 교체를 위한 문이다.</remarks>
    property BundleDir: string read FBundleDir write SetBundleDir;
    /// <summary>화면 맨 위를 지나간 <b>마지막 제목</b>의 글자. 그보다 위를 보고 있으면 빈 문자열.</summary>
    /// <remarks>주의: 소스 화면으로 돌아갈 때 <b>같은 절로 옮기는 데</b> 쓴다 —
    ///   <see cref="ScrollToPlace"/> 의 반대 방향이고 규칙도 같다(줄 번호가 아니라 글자로 맞춘다).
    ///   <para>주의: <b>커서가 아니라 스크롤 위치</b>다. 미리보기에서 사용자가 하는 일은
    ///   <b>스크롤</b>이지 커서 옮기기가 아니라, 커서가 든 절(<c>editState</c>)을 쓰면 값이 그대로
    ///   멈춰 있다. 그래서 페이지가 <c>viewPlace</c> 로 <b>스크롤할 때마다</b> 민다.</para>
    ///   <para>주의: 제목을 못 찾는 경우가 흔하므로 <see cref="ActivePlaceRatio"/> 를 함께 본다.</para></remarks>
    property ActiveHeadingText: string read FActiveHeadingText;
    /// <summary>그 제목의 단계(1~6). 없으면 0.</summary>
    property ActiveHeadingLevel: Integer read FActiveHeadingLevel;
    /// <summary>같은 (단계, 글자)의 제목 중 몇 번째인가(0부터).</summary>
    property ActiveHeadingOrdinal: Integer read FActiveHeadingOrdinal;
    /// <summary>미리보기를 스크롤한 <b>비율</b>(0~1). 제목을 못 찾았을 때 쓴다.</summary>
    /// <remarks>주의: 제목이 <b>있어도</b> 함께 온다 — 제목 없는 문서, 첫 제목 위쪽을 보고 있는
    ///   경우가 흔하고 그때 「모르니 그대로 둔다」로 두면 화면이 엉뚱한 자리에 남는다.</remarks>
    property ActivePlaceRatio: Double read FActivePlaceRatio;
    /// <summary>미리보기 화면의 <b>확대 비율</b>(%). 기본 100.</summary>
    /// <remarks>
    ///   주의: 웹뷰의 <c>ZoomFactor</c> 로 그대로 넘어간다 — 브라우저의 Ctrl+휠 확대와 같은 것이라
    ///   글자뿐 아니라 그림·표·다이어그램까지 함께 커진다.
    ///   <para>주의: <b>준비 전에 줘도 된다</b> — 웹뷰가 값을 들고 있다가 만들어질 때 먹인다.</para>
    ///   <para>주의: 10 아래로는 내려가지 않는다 — 0 을 넘기면 화면이 사라지는데 웹뷰는 그것을
    ///   거르지 않는다.</para>
    /// </remarks>
    property ZoomPercent: Integer read FZoomPercent write SetZoomPercent default 100;
    /// <summary>미리보기 <b>본문</b>의 글꼴 묶음. 비우면 페이지 기본을 씁니다.</summary>
    /// <remarks>
    ///   주의: <b>CSS <c>font-family</c> 를 그대로</b> 받습니다 — 이름 하나여도 되고
    ///   <c>'D2Coding', 'Malgun Gothic', sans-serif</c> 처럼 묶음이어도 됩니다.
    ///   주의: <b>비우는 것과 없는 이름을 주는 것은 다릅니다.</b> 비우면 페이지의 대체 글꼴이
    ///   살고, 없는 이름을 주면 브라우저가 그 뒤를 찾다가 제 기본 글꼴로 떨어집니다 —
    ///   한글이 빠진 글꼴 하나만 적으면 <b>한글만 다른 글꼴</b>로 나옵니다.
    ///   주의: 코드 블록에는 <b>먹지 않습니다</b> — 그쪽은 고정폭이라야 합니다.
    /// </remarks>
    property BodyFontName: string read FBodyFontName write SetBodyFontName;
    /// <summary>미리보기 본문의 글자 크기(<b>px</b>). 0 이면 페이지 기본(14px).</summary>
    /// <remarks>주의: pt 가 아니라 <b>px</b> 입니다 — 페이지의 다른 크기가 전부 이 값의 배수(em)라,
    ///   pt 로 받아 환산하면 배수들이 어긋납니다.</remarks>
    property BodyFontSize: Integer read FBodyFontSize write SetBodyFontSize default 0;
    /// <summary>코드 블록의 <b>예약어</b> 색. <c>TColors.SysNone</c>(기본)이면 페이지의 기본 팔레트를 쓴다.</summary>
    /// <remarks>
    ///   주의: <b>이 여섯은 소스 화면과 미리보기의 색을 맞추라고 있다</b>. 미리보기는 highlight.js
    ///   토큰으로, 소스 화면은 편집기 강조 정의로 칠하는데 팔레트가 서로 달라 그대로 두면 같은
    ///   코드가 두 색으로 보인다. 호스트가 <b>제 색을 내려보내</b> 한쪽을 기준으로 삼는다.
    ///   <para>주의: <b>여섯인 까닭</b>: 페이지의 강조 규칙이 highlight.js 토큰 수십 개를 이 여섯
    ///   갈래로 묶어 두었다(<c>--md-syn-*</c>). 더 잘게 나누려면 페이지의 규칙부터 나눠야 한다.</para>
    ///   <para>주의: <c>TColors.SysNone</c> 이면 <b>보내지 않는다</b> — 값을 하나도 주지 않은 소비자는
    ///   페이지의 기본 팔레트를 쓴다. 일부만 주면 준 것만 바뀐다.</para>
    /// </remarks>
    property SyntaxKeywordColor: TColor read FSyntaxKeywordColor write SetSyntaxKeywordColor default TColors.SysNone;
    /// <summary>코드 블록의 <b>문자열·정규식</b> 색. <see cref="SyntaxKeywordColor"/> 참조.</summary>
    property SyntaxStringColor: TColor read FSyntaxStringColor write SetSyntaxStringColor default TColors.SysNone;
    /// <summary>코드 블록의 <b>숫자·기호·메타</b> 색. <see cref="SyntaxKeywordColor"/> 참조.</summary>
    property SyntaxNumberColor: TColor read FSyntaxNumberColor write SetSyntaxNumberColor default TColors.SysNone;
    /// <summary>코드 블록의 <b>주석</b> 색. <see cref="SyntaxKeywordColor"/> 참조.</summary>
    property SyntaxCommentColor: TColor read FSyntaxCommentColor write SetSyntaxCommentColor default TColors.SysNone;
    /// <summary>코드 블록의 <b>함수·클래스 이름</b> 색. <see cref="SyntaxKeywordColor"/> 참조.</summary>
    property SyntaxNameColor: TColor read FSyntaxNameColor write SetSyntaxNameColor default TColors.SysNone;
    /// <summary>코드 블록의 <b>속성·변수·태그 이름</b> 색. <see cref="SyntaxKeywordColor"/> 참조.</summary>
    property SyntaxAttributeColor: TColor read FSyntaxAttributeColor write SetSyntaxAttributeColor default TColors.SysNone;
    /// <summary>편집 중인 내용(마크다운).</summary>
    /// <remarks>
    ///   주의: <see cref="Ready"/> 전에 대입한 값은 그대로 보관했다가 페이지가 <c>ready</c>
    ///   를 보내는 순간 적용한다.
    ///   <para>주의: 사용자가 한 번이라도 편집하면(<see cref="OnChange"/> 발생) 이후 이 값은
    ///   항상 LF 줄바꿈이다 — 페이지가 돌려주는 <c>changed</c> 본문이 항상 LF 다(왕복
    ///   정규화). 대입할 때 CRLF 를 썼어도 편집되기 전까지는 그 값 그대로 남는다.</para>
    ///   <para>주의: <c>published</c> 지만 <c>stored False</c> 다 — 런타임 문서 내용이라 폼을
    ///   저장할 때 <c>.dfm</c> 에 통째로 들어가는 것을 막았다. 그래서 <b>오브젝트
    ///   인스펙터에 입력해도 폼을 다시 열면 사라진다</b>(저장되지 않을 뿐 편집 자체는
    ///   된다) — 디자인타임 값이 아니라 런타임에 앱이 채우는 값이다.</para>
    ///   <para>주의: <b>같은 값을 다시 대입하는 것은 「아무 일도 안 하기」가 아니다.</b>
    ///   동일값 가드가 <b>없다</b> — 값이 같아도 <see cref="Modified"/> 가 False 로 내려가고
    ///   페이지에 <c>setMarkdown</c> 이 다시 나간다. 그 <c>setMarkdown</c> 은 대기 중이던
    ///   디바운스를 취소하므로(<c>main.ts</c> 의 <c>sendChanged.cancel()</c>) <b>아직
    ///   전달되지 않은 타이핑·커서 위치·실행취소 이력이 사라진다</b>. 「어차피 같은
    ///   값이니 안전하겠지」 하고 되대입하지 말 것 — 꼭 다시 실어야 한다면 앞서
    ///   <see cref="FlushPendingChanges"/> 를 부르는 계약을 그대로 지킨다.
    ///   <b>가드를 두지 않은 이유</b>: 값이 같을 때 건너뛰면 「이 문서를 원래 내용으로
    ///   되돌려라」라는 대입이 조용히 무시되어, 앱은 되돌린 줄 아는데 화면에는 사용자의
    ///   편집이 남는다 — 어느 쪽을 택해도 놀랄 자리가 생기므로, <b>덜 조용한 쪽</b>(항상
    ///   대입대로 동작)을 남기고 그 대가를 여기 적어 둔다.</para>
    /// </remarks>
    property Markdown: string read FMarkdown write SetMarkdown stored False;
    /// <summary>사용자가 편집한 뒤 True. 저장하면 앱이 False 로 내린다.</summary>
    /// <remarks>런타임 상태라 <c>stored False</c> 다 — <see cref="Markdown"/> 과 같은 이유로
    ///   디자이너에 넣은 값은 <c>.dfm</c> 에 남지 않는다.</remarks>
    property Modified: Boolean read FModified write SetModified stored False;
    /// <summary>True 면 편집을 막는다.</summary>
    /// <remarks>
    ///   페이지로 <c>setReadOnly</c> 메시지 하나만 보낸다 — 문서를 다시 보내지 않으므로
    ///   입력 중이던 내용·커서·실행취소 이력을 건드리지 않는다.
    ///   <para>이 값은 폼의 정적 설정으로 의미가 있어(예: 읽기전용 뷰어로 배치)
    ///   <see cref="Markdown"/>·<see cref="Modified"/> 와 달리 보통의 <c>default False</c>
    ///   로 <c>.dfm</c> 에 저장된다.</para>
    /// </remarks>
    property ReadOnly: Boolean read FReadOnly write SetReadOnly default False;

    /// <summary>바깥(윈도우 탐색기·다른 앱)에서 끌어온 것을 <b>페이지가 받을지</b>. 기본 True.</summary>
    /// <remarks>
    ///   주의: 내부 <see cref="TWebView.AllowExternalDrop"/> 를 그대로 재공개한다 — 앱은 안쪽에
    ///   웹뷰가 있다는 것을 몰라도 된다.
    ///   주의: <b>끄면 드롭이 호스트 창으로 떨어진다.</b> 페이지가 주는 <see cref="OnDropFiles"/> 는
    ///   브라우저의 <c>File</c> 객체라 <b>이름만 있고 경로가 없는데</b>, 「이 파일을 열어라」에는
    ///   경로가 필요하다. 그림처럼 <b>내용</b>이 필요한 쪽은 켜 둔 채로 두어야 한다.
    /// </remarks>
    property AllowExternalDrop: Boolean read GetAllowExternalDrop write SetAllowExternalDrop default True;

    /// <summary>바깥에서 끌어온 파일을 <b>호스트가 직접</b> 받는다(전체 경로). 기본 False.</summary>
    /// <remarks>
    ///   주의: 내부 <see cref="TWebView.AcceptHostFileDrop"/> 를 그대로 재공개한다.
    ///   주의: <b>켜면 페이지의 파일 드롭이 죽는다</b> — <see cref="OnDropFiles"/> 로 오던 그림 삽입이
    ///   더는 오지 않고, 대신 <see cref="OnExternalFileDrop"/> 로 <b>경로</b>가 온다. 그림도 호스트가
    ///   경로로 읽어 처리해야 한다.
    /// </remarks>
    property AcceptHostFileDrop: Boolean read GetAcceptHostFileDrop write SetAcceptHostFileDrop default False;
    /// <summary>호스트가 받은 외부 파일 드롭 — <b>전체 경로</b>가 온다.</summary>
    property OnExternalFileDrop: TWebViewFilesEvent read GetOnExternalFileDrop write SetOnExternalFileDrop;

    /// <summary>편집기(내부 페이지)에 포커스가 있는 동안 눌린 키를 호스트가 가져갈지
    ///   결정합니다.</summary>
    /// <param name="ASender">이 컴포넌트 자신(<b>내부 웹뷰가 아니다</b> — 앱은 안쪽에
    ///   웹뷰가 있다는 사실을 몰라도 된다).</param>
    /// <param name="AKey">가상 키 코드(<c>VK_*</c>, 문자는 <c>Ord('S')</c> 처럼 대문자).</param>
    /// <param name="AShift">눌려 있는 보조키.</param>
    /// <param name="AForwardToHost">True 로 바꾸면 페이지가 그 키를 받지 못하고 루트
    ///   폼의 창으로 <c>WM_KEYDOWN</c> 이 배달된다. 들어올 때는 항상 False.</param>
    /// <remarks>
    ///   내부 <see cref="TWebView.OnAcceleratorKey"/> 를 그대로 재공개한 것이다 —
    ///   시그니처·계약이 완전히 같다. <see cref="TWebView"/> 가 아직 없을 때(생성
    ///   전이거나 <see cref="TWebView.IsRuntimeInstalled"/> 가 False 라 만들어지지
    ///   않았을 때)는 이 이벤트 자체가 발생하지 않는다 — 그런 상황에는 애초에 페이지도,
    ///   키를 가로챌 대상도 없기 때문이다. 언제 대입하든(생성 전이든 실행 중이든)
    ///   안전하다 — 값을 저장만 해 두었다가 실제 키 이벤트가 올 때 그 시점의 값을 쓴다.
    ///   <para>주의: <b>기본 동작은 「아무 키도 안 가져온다」다 — 그대로 둘 것.</b>
    ///   이 컴포넌트가 편집에 쓰는 키(<c>Ctrl+B</c>·<c>I</c>·<c>C</c>·<c>V</c>·<c>X</c>·
    ///   <c>Z</c>·<c>Y</c> 등)를 짐작해서 가져가면 WYSIWYG 편집(굵게·복사·붙여넣기·
    ///   실행취소 …)이 말없이 죽는다. <b>무엇을 가져갈지는 앱이 정한다.</b></para>
    ///   <para>주의: <b><c>AForwardToHost := True</c> 만으로는 부족하다.</b> 그것은
    ///   「페이지가 키를 안 먹게 하고 루트 폼 창으로 <c>WM_KEYDOWN</c> 을 배달하는」
    ///   데까지다 — <b>그 키를 실제로 처리하는 코드가 폼에 따로 있어야 한다</b>(진짜
    ///   <c>TAction.ShortCut</c>, 또는 <c>KeyPreview</c> + <c>OnKeyDown</c>). 주의:
    ///   <c>TCustomForm.IsShortCut</c> 경로(메뉴·액션리스트의 단축키 처리)는 <b>막다른
    ///   길</b>이다 — 거기서 키가 소비되면 <c>OnKeyDown</c> 자체가 불리지 않는다. 배선
    ///   방법은 <see cref="TWebView.OnAcceleratorKey"/> 의 XML doc 예제를 그대로 참고할 것.</para>
    ///   <para>주의: <b>핸들러는 WebView2 의 키 이벤트 스택 한복판에서 동기로 돈다.</b>
    ///   <c>AForwardToHost</c> 만 세우고 곧바로 나갈 것 — <b>그 안에서 폼·컨트롤을
    ///   해제하거나(<c>Free</c>·<c>Release</c>·<c>Close</c>) 모달 대화상자를 띄우거나
    ///   <see cref="FlushPendingChanges"/> 를 부르지 마라.</b> 폼이 그 안에서 해제되면
    ///   네이티브가 돌아올 자리가 사라져 해제된 컨텍스트 위에서 계속 실행되고(UAF),
    ///   모달 루프나 동기 스크립트 호출은 이 키 이벤트 스택 위에 그대로 얹혀 같은
    ///   위험을 낳는다.</para>
    ///   <para>주의: <c>AShift</c> 비교는 <c>ssCtrl in AShift</c> 대신 <c>AShift = [ssCtrl]</c>
    ///   처럼 <b>집합 전체를 비교</b>할 것 — <c>in</c> 만 보면 <c>Ctrl+Shift+S</c> 같은
    ///   조합까지 함께 가로챈다.</para>
    /// </remarks>
    property OnAcceleratorKey: TWebViewAccelKeyEvent read FOnAcceleratorKey write FOnAcceleratorKey;
    /// <summary>편집 페이지에서 본문이 바뀌었다고 알려 오면 불린다. <see cref="Markdown"/> 은 이미 새 값이다.</summary>
    /// <remarks>주의: 코드에서 <c>Markdown</c> 에 대입할 때는 불리지 않는다 — 페이지가 보낸 변경에만 반응한다.</remarks>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary>편집 영역(또는 그 페이지)에 파일이 떨어졌습니다.</summary>
    /// <param name="ASender">이 컴포넌트 자신.</param>
    /// <param name="AItems">떨어진 파일들. <c>Kind</c> 가 <c>mdkImage</c> 인 것만 <c>Data</c> 에
    ///   바이트가 실립니다.</param>
    /// <remarks>
    ///   주의: <b>이 컴포넌트는 아무것도 하지 않습니다 — 넣을지 말지는 앱이 정합니다.</b> 파일을
    ///   어디에 떨굴지(문서 옆인지 임시 폴더인지), 저장 안 된 문서를 어떻게 다룰지는 문서를
    ///   아는 쪽만 답할 수 있습니다. 앱은 파일을 만든 뒤 <see cref="InsertImage"/> 로 넣습니다.
    ///   <para>주의: <b><c>mdkOther</c> 를 말없이 버리지 마십시오.</b> 사용자는 끌어다 놓았는데
    ///   아무 일도 안 일어나면 고장으로 읽습니다 — 최소한 상태줄에는 남기십시오.</para>
    ///   <para>주의: <c>Kind</c> 가 <c>mdkImage</c> 인데 <c>Data</c> 가 비어 있을 수 있습니다 —
    ///   크기 상한(8MB)을 넘었거나 읽지 못한 경우입니다. <c>Size</c> 로 그 사실을 알릴 수 있습니다.</para>
    ///   <para>주의: <b>이 핸들러는 페이지 메시지 처리 스택 위에서 돕니다</b> — 안에서 모달
    ///   대화상자를 띄우는 것은 됩니다(웹 메시지는 창 메시지로 미뤄져 오므로
    ///   <see cref="OnAcceleratorKey"/> 같은 네이티브 콜백 스택이 아닙니다). 다만 그동안
    ///   메시지 펌프가 도니, 돌아왔을 때 이 편집기·폼이 아직 살아 있는지 확인하십시오.</para>
    /// </remarks>
    property OnDropFiles: TMarkdownDropEvent read FOnDropFiles write FOnDropFiles;
    /// <summary>본문에서 <b>오른쪽 단추</b>를 눌렀습니다 — 앱이 자기 팝업 메뉴를 띄웁니다.</summary>
    /// <param name="ASender">이 컴포넌트 자신.</param>
    /// <remarks>
    ///   주의: <b>좌표는 오지 않습니다 — <c>Mouse.CursorPos</c> 를 쓰십시오.</b> 페이지의 CSS px 를
    ///   화면 좌표로 옮기려면 DPI 와 웹뷰 확대율을 함께 셈해야 하는데, 어긋나면 메뉴가 엉뚱한
    ///   자리에 뜹니다. 방금 그 자리를 눌러서 이 신호가 온 것이므로 마우스 자리가 언제나 답입니다.
    ///   주의: 이 신호가 왔다는 것은 페이지가 <b>브라우저 기본 메뉴를 이미 막았다</b>는 뜻입니다 —
    ///   걸지 않으면 오른쪽 단추는 아무 일도 하지 않습니다.
    /// </remarks>
    property OnContextMenu: TNotifyEvent read FOnContextMenu write FOnContextMenu;
    /// <summary>페이지가 <b>이 글을 클립보드에 넣어 달라</b>고 부탁합니다(코드 블록의 「복사」).</summary>
    /// <remarks>주의: 클립보드에 손대는 것은 <b>호스트</b>입니다 — 브라우저의 클립보드 API 는
    ///   권한·포커스에 걸립니다. 걸지 않으면 그 단추는 아무 일도 하지 않습니다.</remarks>
    property OnCopyText: TMarkdownNoticeEvent read FOnCopyText write FOnCopyText;
    /// <summary>페이지가 <b>이 그림을 클립보드에 넣어 달라</b>고 부탁합니다(괘선 표의 「이미지로 복사」).</summary>
    /// <remarks>주의: 자세한 것은 <see cref="TMarkdownImageEvent"/> 를 보십시오.</remarks>
    property OnCopyImage: TMarkdownImageEvent read FOnCopyImage write FOnCopyImage;
    /// <summary>밀어 넣은 문서를 페이지가 <b>다 세웠습니다</b>(<see cref="Loading"/> 이 False 로 내려감).</summary>
    /// <remarks>
    ///   <para>「도는 중」 표시를 <b>내리는 자리</b>입니다. 긴 문서에서는 <see cref="Markdown"/> 을
    ///   넣은 뒤 몇 초 뒤에 옵니다.</para>
    ///   <para>주의: <b>문서를 넣을 때마다</b> 옵니다 — 파일 열기뿐 아니라 되돌리기·재로드도 포함입니다.</para>
    ///   <para>주의: <b>페이지가 답하지 못하면 오지 않습니다.</b> 이 신호만 믿고 표시를 띄우면
    ///   그 표시가 영영 남으므로, 띄우는 쪽이 <b>시간 제한을 함께</b> 두어야 합니다.</para>
    ///   <para>주의: <see cref="OnReady"/> 와 다릅니다 — 그쪽은 <b>편집기</b>가 처음 준비된 것이고,
    ///   이쪽은 <b>문서 하나</b>가 실린 것입니다.</para>
    /// </remarks>
    property OnDocumentLoaded: TNotifyEvent read FOnDocumentLoaded write FOnDocumentLoaded;
    /// <summary>페이지가 <b>지금 커서 자리에</b> 붙여넣어 달라고 부탁합니다(코드 블록의 「붙여넣기」).</summary>
    /// <remarks>주의: 커서는 페이지가 이미 옮겨 두었습니다 — 호스트는 메뉴의 「붙여넣기」와 같은
    ///   길로 처리하면 됩니다.</remarks>
    property OnRequestPaste: TNotifyEvent read FOnRequestPaste write FOnRequestPaste;
    /// <summary><see cref="RequestExportHtml"/> 이 부탁한 HTML 이 왔습니다.</summary>
    /// <remarks>
    ///   주의: <b>비동기다</b> — 요청과 도착이 갈려 있다. 페이지가 본문을 HTML 로 바꾸는 일은
    ///   호스트가 동기로 기다릴 만한 일이 아니고(문서가 크면 그동안 창이 멈춘다),
    ///   <c>ExecuteScriptSync</c> 는 결과 버퍼가 짧아 본문 길이의 글을 담지 못한다.
    ///   주의: <c>AImageCount</c> 가 0 이 아니면 <b>그림을 뺐다</b>는 뜻이다 — 사용자에게 알릴 것.
    /// </remarks>
    property OnExportHtml: TMarkdownExportEvent read FOnExportHtml write FOnExportHtml;
    /// <summary>찾기 결과가 갱신됐습니다 — <see cref="FindMatchCount"/>·
    ///   <see cref="FindCurrentIndex"/> 가 이 시점에 새 값이 됩니다.</summary>
    /// <remarks>
    ///   주의: <b>이것 말고 결과를 알 길이 없습니다.</b> <see cref="Find"/> 는 비동기라
    ///   「보냈다」만 돌려줍니다 — 「몇 개를 찾았다」·「하나도 없다」를 사용자에게 알리는
    ///   자리는 여기 하나입니다.
    ///   <para>주의: <b>찾기를 부르지 않아도 발생합니다</b> — 질의가 살아 있는 동안 사용자가 글자를
    ///   치면 개수가 달라지므로 그때마다 다시 알려 옵니다(값이 바뀔 때만).</para>
    ///   <para>주의: 문서를 갈아 끼우면(<see cref="Markdown"/> 대입) 개수 0 으로 한 번 발생합니다 —
    ///   옛 문서의 개수를 호스트가 그대로 들고 있지 않게 하기 위해서입니다.</para>
    /// </remarks>
    property OnFindResult: TMarkdownFindResultEvent read FOnFindResult write FOnFindResult;
    /// <summary>사용자가 <b>그림이 든 클립보드</b>를 붙여넣었습니다 — 앱이 이어받아 처리합니다.</summary>
    /// <param name="ASender">이 컴포넌트 자신.</param>
    /// <remarks>
    ///   주의: <b>바이트는 오지 않습니다 — Windows 클립보드에서 직접 읽으십시오.</b> 수 MB 짜리
    ///   비트맵을 페이지→호스트 메시지로 나르지 않는 것이 이 설계의 요점입니다. 이 신호가
    ///   왔다는 것은 페이지가 브라우저 기본 붙여넣기(본문에 거대한 <c>data:</c> URL 을 심는
    ///   것)를 이미 막았다는 뜻이므로, <b>앱이 처리하지 않으면 붙여넣기는 아무 일도 일어나지
    ///   않습니다</b>.
    ///   <para>주의: <b>글자 붙여넣기에는 오지 않습니다</b> — 클립보드에 <c>text/plain</c> 이 함께
    ///   있으면 페이지가 가로채지 않고 보통의 붙여넣기로 흘려보냅니다(엑셀 셀처럼 글자와
    ///   그림을 같이 싣는 경우에 글자를 잃지 않기 위해서입니다).</para>
    ///   <para>주의: <see cref="ReadOnly"/> 중에는 발생하지 않습니다.</para>
    /// </remarks>
    property OnImagePasteRequest: TNotifyEvent read FOnImagePasteRequest write FOnImagePasteRequest;
    /// <summary>사용자에게 한 줄로 알려야 할 일이 생겼습니다(상태 표시줄 자리).</summary>
    /// <param name="ASender">이 컴포넌트 자신.</param>
    /// <remarks>주의: <see cref="TMarkdownNoticeEvent"/> 설명 참조 — 지금은 <b>마크다운으로
    ///   적을 자리가 없어 접힌 편집</b>(표 칸 안의 여러 문단)을 알립니다. 처리하지 않아도
    ///   저장 자체는 정상입니다.</remarks>
    property OnNotice: TMarkdownNoticeEvent read FOnNotice write FOnNotice;
    /// <summary>사용자가 미리보기의 <b>링크를 눌렀을 때</b> — 열기 직전에 옵니다.</summary>
    /// <remarks>
    ///   주의: <b>걸지 않아도 됩니다</b> — 그대로 두면 시스템 기본 브라우저의 새 탭에서 열립니다.
    ///   막거나 앱 안에서 처리하려면 <c>AHandled := True</c> 로 둡니다.
    ///   <para>주의: <b>이 창은 그 주소로 가지 않습니다.</b> 링크를 눌러 편집기가 웹 페이지로
    ///    바뀌는 것은 설계상 금지이고, 그 금지는 이 기능이 생겨도 그대로입니다.</para>
    ///   <para>주의: <b>안전한 꼴만 옵니다</b> — <c>http</c>·<c>https</c>·<c>mailto</c> 가
    ///    아닌 주소는 편집기가 <b>먼저 버립니다</b>(문서는 바깥에서 들어오므로
    ///    <c>javascript:</c>·<c>file:</c> 를 그대로 넘기면 문서가 이 프로그램에게 무엇이든
    ///    시킬 수 있는 통로가 됩니다).</para>
    /// </remarks>
    property OnOpenLink: TMarkdownOpenLinkEvent read FOnOpenLink write FOnOpenLink;
    /// <summary>사용자가 <b>목차 판의 닫기 단추</b>로 목차를 닫았을 때.</summary>
    /// <remarks>
    ///   주의: <b>이것을 처리하지 않으면 메뉴가 고장 난 것처럼 보입니다.</b> 「목차 보기」의 체크는
    ///    호스트가 든 깃발을 비추는데, 페이지에서만 닫히면 그 깃발이 켜진 채로 남습니다 —
    ///    화면에는 목차가 없는데 메뉴에는 켜져 있고, 그다음 「목차」를 누르면 <b>끄는 동작</b>이
    ///    되어 아무 일도 일어나지 않습니다.
    ///   <para>주의: 이 이벤트가 오면 <see cref="OutlineVisible"/> 은 <b>이미 False</b> 입니다 —
    ///    되돌려 보내지 않으므로 앱은 제 상태만 맞추면 됩니다.</para>
    /// </remarks>
    property OnOutlineClosed: TNotifyEvent read FOnOutlineClosed write FOnOutlineClosed;
    /// <summary>편집기가 준비돼 Markdown 을 대입할 수 있게 됐을 때.</summary>
    property OnReady: TNotifyEvent read FOnReady write FOnReady;

  public
    function AutomationKind: TAutomationKind; override;
  end;

implementation

{ 채팅 화면 자산과 같은 이유(SCAIChat.pas) — 경로 의존을 없애려 BPL 에 내장한다. }
// 주의: 경로 없이 이름만 적는다 — Vcl.MarkdownViewer 의 같은 지시어 주석 참조.
{$R res\Vcl.MarkdownEditor.res}

{$REGION 'uses'}
uses
  { 주의: System.SysUtils 는 <b>인터페이스부</b>에 있다(TBytes) — 여기 다시 적으면 E2004 다. }
  System.IOUtils,
  System.Math,        { EnsureRange — 표 크기의 상·하한 }
  System.NetEncoding,
  Winapi.Windows,
  Vcl.Clipbrd,
  Vcl.WinControls,
  System.Json,
  System.JsonHelpers,
  System.Log,
  Vcl.Style,
  Vcl.Themes,
  System.Utils,
  System.ShellExecute,
  Vcl.Color;         { ShellOpen — 링크를 바깥 브라우저로 넘긴다 }
{$ENDREGION}

const
  // BundleDir(개발용 폴더) 경로 — WebView2 의 SetVirtualHostNameToFolderMapping 이
  // 이 호스트를 폴더에 붙인다.
  //
  // 주의: <b>접미어 `.localhost` 를 떼지 말 것 — 2초가 걸려 있다.</b> WebView2 는 가상 호스트
  //   가로채기를 걸어 두어도 그 앞에서 <b>이름 해석을 먼저 기다린다</b>. `.local` 은 mDNS,
  //   단일 라벨은 LLMNR/NetBIOS 로 가는데 둘 다 응답이 없어 2초 타임아웃을 다 채우고,
  //   그러고 나서 가로채기가 이긴다 — 페이지는 멀쩡히 뜨므로 「원래 느린 것」으로 보인다.
  //   실측(같은 페이지): mdedit.local 2021ms · mdedit.localhost 96ms.
  //   근거와 다른 후보(.invalid 등)의 실측은 dll\webview\src\WebViewContext.h 참조.
  MDEDITOR_HOST = 'mdedit.localhost';
  MDEDITOR_ORIGIN = 'https://mdedit.localhost';
  MDEDITOR_URL = 'https://mdedit.localhost/index.html';
  { 번들의 테마 변수를 웹뷰가 첫 칠 전에 심는 --sc-* 로 잇는다(TWebView.PageThemeCss). }
  MDEDITOR_PAGE_THEME_CSS = '''
    :root{--md-bg:var(--sc-bg);--md-text:var(--sc-text);--md-border:var(--sc-border);--md-accent:var(--sc-accent);}
    ''';

  // 주의: 리소스(zip) 번들 경로 — <b>호스트를 마음대로 정할 수 없다.</b> 네이티브가 zip 을
  //   서빙하는 자리는 AddWebResourceRequestedFilter 로 못박혀 있고
  //   (dll\webview\src\WebViewContext.cpp 의 EnsureResourceHandler, SetArchiveMemory 가
  //   그것을 켠다), 그 밖의 호스트는 <b>가로채지 않아 그대로 DNS 로 나간다</b>.
  //   주의: 여기를 다른 호스트(예: mdedit.local)로 두면 기본 구성(리소스 번들)이
  //   ERR_NAME_NOT_RESOLVED 로 <b>한 번도 뜨지 못한다</b>. 빌드도 리뷰도 잡지 못한다 —
  //   띄워 보기 전에는 드러나지 않는다.
  //   주의: <b>스킴이 https 가 아닌 것이 핵심이다.</b> https 로 서빙하면 가로채기 전에 호스트
  //   이름 해석을 먼저 기다려 <b>2초</b>를 문다(https://local 2119ms · scres://local 199ms).
  //   값은 네이티브의 LOCAL_URL_PREFIX(WebViewContext.h)와 <b>짝</b>이다 — 한쪽만 고치면 위의
  //   ERR 증상이 그대로 재현된다. 구형 'https://local' 도 네이티브가 아직 받지만 2초를 문다.
  //   주의: 경로의 첫 조각은 <b>드라이브 문자 자리</b>다(LocalUrlToFilePath 가 {접두}/{드라이브}/{경로}
  //   로 푼다). zip 조회는 그 드라이브 접두를 떼어 내고 상대경로로 맞춰 보므로(ZipArchive.ReadFile
  //   의 "c:/app/x" → "app/x" 폴백) 어떤 글자를 써도 zip 안의 index.html 에 닿는다.
  MDEDITOR_ARCHIVE_ORIGIN = 'scres://local';
  MDEDITOR_ARCHIVE_URL = 'scres://local/z/index.html';

  { 문서가 놓인 폴더를 붙이는 가상 호스트 — 본문의 <b>상대 경로 이미지</b>를 화면에 보여주려고
    쓴다(DocumentFolder 참조). 번들 호스트와 <b>반드시 달라야 한다</b>: 같은 호스트에 두 폴더를
    매핑할 수 없고, 섞으면 문서 폴더의 파일이 번들 경로를 가릴 수도 있다.
    주의: 여기도 `.localhost` 다 — 이유는 MDEDITOR_HOST 주석 참조. index.html 의 CSP `img-src` 에
    같은 이름이 적혀 있으니 둘을 함께 고쳐야 한다(안 고치면 그림만 조용히 차단된다). }
  MDEDITOR_ASSETS_HOST = 'mdassets.localhost';
  MDEDITOR_ASSETS_BASE = 'https://mdassets.localhost/';

  MDEDITOR_RESOURCE = 'MDEDITOR_BUNDLE';
  // web\mdeditor\src\main.ts 의 window.__mdEditorFlush() — 대기 중인 changed 디바운스가
  // 실제로 걸려 있을 때만 즉시 취소하고 현재 마크다운을 그 자리에서 보통의 changed
  // 채널로 내보낸다(대기 중이 아니면 아무것도 안 보낸다 — 재직렬화가 손대지 않은
  // 문서를 "수정됨"으로 만드는 것을 막는다). 반환값은 성공 시 항상 문자열 'true' 다
  // (JSON.stringify(true)) — 본문은 changed 를 타므로 이 값 자체는 길이와 무관하다.
  MDEDITOR_FLUSH_SCRIPT = 'window.__mdEditorFlush()';

  // web\mdeditor\src\main.ts 의 window.__mdEditorClipboard(cut) — 선택 영역을 마크다운으로
  // 직렬화해 clipboardText 로 보내고, cut 이면 그 선택을 지운다. 선택이 비면 아무것도 보내지
  // 않는다(빈 값으로 사용자의 클립보드를 덮지 않으려고).
  // 주의: 메시지(PostWebMessage)가 아니라 스크립트인 이유: 복사·잘라내기는 「보내고 잊는」 명령이
  //   아니라 응답을 받아야 하는 조회인데, PostWebMessage 채널에는 그 자리에서 기다릴 방법이
  //   없다. FlushPendingChanges 가 쓰는 것과 같은 구조다.
  MDEDITOR_CLIPBOARD_SCRIPT = 'window.__mdEditorClipboard(%s)';

  // 두 동기 진입점(__mdEditorFlush·__mdEditorClipboard)이 공통으로 돌려주는 성공값
  // (JSON.stringify(true)). 주의: 스크립트가 예외를 던지면 WebView2 는 문자열 'null' 을 주므로
  //   ExecuteScriptSync 의 Boolean 만으로는 실패를 가릴 수 없다 — 이 값과 비교해야 한다.
  MDEDITOR_SCRIPT_OK = 'true';

  { <see cref="TMarkdownEditor.InsertTable"/> 가 받는 한 변의 상한.
    주의: 페이지도 같은 상한으로 한 번 더 자른다(<c>editableTable.ts</c> 의 <c>MAX_TABLE_SIDE</c>) —
    둘 다 <b>바깥에서 오는 값</b>을 다루므로 한쪽만 믿지 않는다. }
  MDEDITOR_TABLE_MAX_SIDE = 100;

{ changed 는 항상 LF 로 오지만(web\mdeditor\README.md 계약), FMarkdown 은 호스트가
  TStrings.Text(CRLF)로 대입했을 수 있다 — 개행을 맞춘 뒤에만 비교해야 "불러오기만 해도
  수정됨" 이 되는 문제를 피한다. }
function NormalizeLineEndings(const AValue: string): string;
begin
  Result := AValue.Replace(#13#10, #10, [rfReplaceAll]).Replace(#13, #10, [rfReplaceAll]);
end;

{ dropFiles 메시지의 items 배열을 레코드 배열로 푼다.
  주의: base64 를 여기서 바이트로 되돌린다 — 앱이 인코딩을 알 이유가 없다.
  주의: 알 수 없는 kind 는 mdkOther 로 떨어뜨린다: 페이지가 새 갈래를 먼저 알게 되는 조합(앱만
    낡은 경우)에서도 「모르는 것은 그림이 아니다」로 안전하게 끝난다. }
function ParseDropItems(AArray: TJsonArray): TArray<TMarkdownDropItem>;
begin
  Result := nil;

  if not Assigned(AArray) then
  begin
    Exit;
  end;

  SetLength(Result, AArray.Count);

  for var I := 0 to AArray.Count - 1 do
  begin
    Result[I].Kind := mdkOther;
    Result[I].Name := '';
    Result[I].Size := 0;
    Result[I].Data := nil;

    { 주의: 객체가 아닌 원소를 O[] 로 꺼내면 캐스트 예외가 난다 — 페이지가 잘못 보냈다고 앱을
      세우지 않는다(우리가 만든 페이지지만, 낡은 번들을 물릴 수 있다). }
    if AArray.Types[I] <> jdtObject then
    begin
      Continue;
    end;

    var LItem := AArray.O[I];

    Result[I].Name := LItem.Str('name');
    Result[I].Size := LItem.Long('size', 0);
    Result[I].Data := nil;

    if LItem.Str('kind') <> 'image' then
    begin
      Continue;
    end;

    Result[I].Kind := mdkImage;

    var LData := LItem.Str('data');

    if LData = '' then
    begin
      // 상한을 넘었거나 페이지가 읽지 못한 것 — Size 는 실려 있으므로 앱이 사유를 알린다.
      Continue;
    end;

    try
      Result[I].Data := TNetEncoding.Base64.DecodeStringToBytes(LData);
    except
      on E: Exception do
      begin
        TLog.Instance.Warn(Format('마크다운 편집기: 끌어다 놓은 파일의 base64 를 풀지 못했다: %s (%s: %s)',
          [Result[I].Name, E.ClassName, E.Message]), 'MarkdownEditor');
      end;
    end;
  end;
end;

function ColorToHexColor(AColor: TColor): string;
begin
  var LRGB := ColorToRGB(AColor);
  Result := Format('#%.2x%.2x%.2x', [GetRValue(LRGB), GetGValue(LRGB), GetBValue(LRGB)]);
end;

{$REGION 'TMarkdownTableCommandHelper'}

function TMarkdownTableCommandHelper.ToString: string;
begin
  case Self of
    mdtInsert: Result := 'insert';
    mdtMakeEditable: Result := 'edit';
    mdtRowBefore: Result := 'addRowBefore';
    mdtRowAfter: Result := 'addRowAfter';
    mdtRowDelete: Result := 'deleteRow';
    mdtColumnBefore: Result := 'addColumnBefore';
    mdtColumnAfter: Result := 'addColumnAfter';
    mdtColumnDelete: Result := 'deleteColumn';
    mdtDeleteTable: Result := 'deleteTable';
    mdtEndEdit: Result := 'endEdit';
    mdtAlignLeft: Result := 'alignLeft';
    mdtAlignCenter: Result := 'alignCenter';
    mdtAlignRight: Result := 'alignRight';
    mdtAlignNone: Result := 'alignNone';
  else
    Result := '';
  end;
end;

{$ENDREGION}

{$REGION 'TMarkdownEditor'}

constructor TMarkdownEditor.Create(AOwner: TComponent);
begin
  inherited;

  FAliveToken := TAsync.NewAliveToken;

  { 주의: 구문 색은 <b>지정 없음</b>으로 시작한다 — 페이지의 기본 팔레트를 그대로 쓴다.
    주의: <c>TColors.SysNone</c> 은 0 이 아니므로 <b>여기서 세우지 않으면 검정으로 태어난다</b>. }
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

  // 번들의 --md-* 를 웹뷰가 문서 생성 시점에 넣는 --sc-* 로 잇는다 — setTheme 은 더 이상 색을 보내지 않는다.
  FWebView.PageThemeCss := MDEDITOR_PAGE_THEME_CSS;

  { 웹뷰 자신의 기본값과 맞춰 둔다 — 이 필드가 프로퍼티의 진실원본이다. }
  FAllowExternalDrop := FWebView.AllowExternalDrop;

  FWebView.OnAcceleratorKey := HandleAcceleratorKey;
  FWebView.OnNavigationCompleted := HandleNavigationCompleted;
  FWebView.OnSourceChanged := HandleSourceChanged;
  FWebView.OnWebMessage := HandleWebMessage;

  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 0×0 이면 폼에서 보이지 않는다. }
  Width := 480;
  Height := 320;
end;

destructor TMarkdownEditor.Destroy;
begin
  // 주의: 가장 먼저 내린다 — RedirectToBundle 이 미뤄 둔 LoadBundle 호출이 이 시점 이후에
  //   돌면 이 값만 보고 물러난다(PostAlive 가 확인해 준다).
  FAliveToken.Alive := False;

  // 주의: 소유자 체인이 FWebView 를 대신 해제하기 전에 콜백부터 끊는다 — 파괴 도중
  //   자식이 신호를 한 번 더 쏘는 사고를 막는다(전역 CLAUDE.md 의 이벤트 함정).
  if Assigned(FWebView) then
  begin
    FWebView.OnAcceleratorKey := nil;
    FWebView.OnNavigationCompleted := nil;
    FWebView.OnSourceChanged := nil;
    FWebView.OnWebMessage := nil;
  end;

  inherited;
end;

procedure TMarkdownEditor.ApplyFormat(AFormat: TMarkdownFormat);
begin
  if not FReady or FReadOnly or not Assigned(FWebView) then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'applyFormat';
    LMsg.S['format'] := AFormat.ToString;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

function TMarkdownEditor.CopyToClipboard: Boolean;
begin
  Result := RequestClipboardText(False);
end;

procedure TMarkdownEditor.CreateWnd;
begin
  inherited;

  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  if FInitialized then
  begin
    Exit;
  end;

  FInitialized := True;

  // IsRuntimeInstalled(class function) 는 lumiwebview.dll 이 없어도 예외 없이 False 를
  // 돌려준다(Vcl.Edge.pas 의 같은 이유 참조) — 여기서 따로 try..except 로 감쌀 필요가 없다.
  if not IsRuntimeInstalled then
  begin
    FNoRuntime := True;
    FreeAndNil(FWebView);
    Enabled := False;
    Invalidate;

    Exit;
  end;

  LoadBundle;
end;

function TMarkdownEditor.CutToClipboard: Boolean;
begin
  Result := False;

  if FReadOnly then
  begin
    Exit;
  end;

  Result := RequestClipboardText(True);
end;

procedure TMarkdownEditor.DeleteSelection;
begin
  if FReadOnly then
  begin
    Exit;
  end;

  PostEditCommand('delete');
end;

procedure TMarkdownEditor.DoAcceleratorKey(AKey: Word; AShift: TShiftState; var AForwardToHost: Boolean);
begin
  if Assigned(FOnAcceleratorKey) then
  begin
    FOnAcceleratorKey(Self, AKey, AShift, AForwardToHost);
  end;
end;

procedure TMarkdownEditor.DoChange;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TMarkdownEditor.DoDropFiles(const AItems: TArray<TMarkdownDropItem>);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnDropFiles) then
  begin
    FOnDropFiles(Self, AItems);
  end;
end;

procedure TMarkdownEditor.DoEnter;
begin
  inherited;

  { 안의 다른 컨트롤(도구 막대의 칸)이 받았으면 뺏지 않는다 }
  if (csDestroying in ComponentState) or not Assigned(FWebView) or not Focused then
  begin
    Exit;
  end;

  { CanFocus 를 먼저 묻는다 — 숨겨진 탭 안에 있으면 SetFocus 가 예외를 낸다. }
  if FWebView.CanFocus then
  begin
    FWebView.SetFocus;
  end;
end;

procedure TMarkdownEditor.DoFindResult(AMatchCount, ACurrentIndex: Integer);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnFindResult) then
  begin
    FOnFindResult(Self, AMatchCount, ACurrentIndex);
  end;
end;

function TMarkdownEditor.ExportToPdf(const AFileName: string): Boolean;
begin
  Result := Assigned(FWebView) and FWebView.PrintToPdf(AFileName);
end;

procedure TMarkdownEditor.RequestExportHtml(AFormat: TMarkdownExportFormat);
begin
  { 주의: ReadOnly 를 보지 않는다 — 내보내기는 문서를 바꾸지 않는다(SelectAll·찾기와 같은 취급). }
  if not FReady or not Assigned(FWebView) then
  begin
    Exit;
  end;

  var LFormat := 'file';

  if AFormat = mefNaver then
  begin
    LFormat := 'naver';
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'exportHtml';
    LMsg.S['format'] := LFormat;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

procedure TMarkdownEditor.DoExportHtml(AFormat: TMarkdownExportFormat; const AHtml: string;
  AImageCount: Integer);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnExportHtml) then
  begin
    FOnExportHtml(Self, AFormat, AHtml, AImageCount);
  end;
end;

procedure TMarkdownEditor.DoCopyText(const AText: string);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnCopyText) then
  begin
    FOnCopyText(Self, AText);
  end;
end;

procedure TMarkdownEditor.DoCopyImage(const APng: TBytes);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Length(APng) = 0 then
  begin
    Exit;
  end;

  if Assigned(FOnCopyImage) then
  begin
    FOnCopyImage(Self, APng);
  end;
end;

procedure TMarkdownEditor.DoDocumentLoaded;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnDocumentLoaded) then
  begin
    FOnDocumentLoaded(Self);
  end;
end;

procedure TMarkdownEditor.DoRequestPaste;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnRequestPaste) then
  begin
    FOnRequestPaste(Self);
  end;
end;

procedure TMarkdownEditor.DoContextMenu;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnContextMenu) then
  begin
    FOnContextMenu(Self);
  end;
end;

procedure TMarkdownEditor.DoImagePasteRequest;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnImagePasteRequest) then
  begin
    FOnImagePasteRequest(Self);
  end;
end;

procedure TMarkdownEditor.DoNotice(const AText: string);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnNotice) then
  begin
    FOnNotice(Self, AText);
  end;
end;

{ 주의: <b>페이지가 준 주소를 그대로 열지 않는다.</b> 문서는 바깥에서 들어오고, 그 안의 링크는
  문서를 쓴 사람이 정한다 — <c>javascript:</c>·<c>file:</c>·<c>ms-msdt:</c> 따위를 그대로
  ShellExecute 로 넘기면 <b>문서 한 장이 이 프로그램에게 무엇이든 시킬 수 있는 통로</b>가 된다.
  주의: 그래서 <b>허용 목록</b>이다(막을 것을 세는 방식은 새 스킴이 생길 때마다 뚫린다).
  주의: 스킴이 없는 상대 주소(`note.md`·`#절`)는 문서 안의 자리를 가리키는 것이라 여기서 열 것이
  없다 — 조용히 물러난다. }
function MdIsOpenableUrl(const AUrl: string): Boolean;
begin
  var LUrl := AUrl.Trim.ToLowerInvariant;

  Result := LUrl.StartsWith('http://') or LUrl.StartsWith('https://') or
    LUrl.StartsWith('mailto:');
end;

procedure TMarkdownEditor.DoOpenLink(const AUrl: string);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if not MdIsOpenableUrl(AUrl) then
  begin
    TLog.Instance.Warn(Format('열 수 없는 링크를 걸렀습니다: %s', [AUrl]), 'MDEDIT');

    Exit;
  end;

  var LUrl := AUrl.Trim;
  var LHandled := False;

  if Assigned(FOnOpenLink) then
  begin
    FOnOpenLink(Self, LUrl, LHandled);
  end;

  if LHandled or (LUrl = '') then
  begin
    Exit;
  end;

  { 주의: 소비자가 주소를 바꿨을 수 있다 — 다시 판정한다. }
  if not MdIsOpenableUrl(LUrl) then
  begin
    Exit;
  end;

  System.ShellExecute.ShellOpen(LUrl);
end;

procedure TMarkdownEditor.DoOutlineClosed;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnOutlineClosed) then
  begin
    FOnOutlineClosed(Self);
  end;
end;

procedure TMarkdownEditor.DoReady;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnReady) then
  begin
    FOnReady(Self);
  end;
end;

function TMarkdownEditor.Find(const AText: string; ABackward, AMatchCase: Boolean): Boolean;
begin
  Result := PostFind(AText, ABackward, AMatchCase);
end;

function TMarkdownEditor.FindClear: Boolean;
begin
  Result := False;

  if not FReady or not Assigned(FWebView) then
  begin
    Exit;
  end;

  { 주의: 찾던 말도 함께 버린다 — 그러지 않으면 막대를 닫은 뒤 F3 이 지워진 강조를 되살린다. }
  FFindText := '';

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'findClear';
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;

  Result := True;
end;

function TMarkdownEditor.FindNext: Boolean;
begin
  Result := PostFind(FFindText, False, FFindMatchCase);
end;

function TMarkdownEditor.FindPrev: Boolean;
begin
  Result := PostFind(FFindText, True, FFindMatchCase);
end;

function TMarkdownEditor.FlushPendingChanges: Boolean;
begin
  Result := False;

  // 주의: <b>페이지가 없는 것과 거두지 못한 것은 다르다</b>.
  //   준비 전·웹뷰 없음·해제 중에는 <b>페이지에서 돌던 자바스크립트 자체가 없었다</b> —
  //   대기 중인 편집이 있을 수 없으므로 「거둘 것 없음 = True」다. False 로 답하면 그것을
  //   「못 거뒀다」로 읽은 호스트(CloseQuery)가 <b>닫기를 영영 거절</b>한다 — 미리보기를
  //   한 번도 열지 않은 탭이 하나만 있어도 앱이 종료되지 않는다.
  if (csDestroying in ComponentState) or not FReady or not Assigned(FWebView) then
  begin
    Exit(True);
  end;

  // 주의: 재진입 가드 — 펌프가 도는 동안 다른 코드가 다시 부르는 경우, 그리고 이 호출이
  //   거둔 changed 의 OnChange 안에서 다시 부르는 경우 둘 다 여기서 막는다. 이쪽은
  //   <b>지금은 거둘 수 없다</b>이므로 False 가 맞다.
  if FInFlush or FInClipboardRequest then
  begin
    Exit;
  end;

  FInFlush := True;
  try
    // window.__mdEditorFlush() 가 대기 중인 debounce 를 즉시 취소하고 현재 값을
    // 그 자리에서 changed 로 내보낸다 — 그 메시지는 이 호출이 끝나는 순간(Vcl.Edge
    // 의 FSyncScriptDepth 가 0 으로 내려가는 시점) HandleWebMessage 로 정상 처리되므로,
    // 이 함수가 반환한 뒤에는 Markdown/OnChange 가 이미 최신이다. 본문은 그 changed
    // 채널을 타므로 LResult 로 받는 것은 확인값뿐이다.
    // 주의: 단순히 ExecuteScriptSync 의 Bool 만 보면 안 된다 — 그 값은 "돌아온 문자열의
    //   길이" 만 본다. 스크립트가 예외를 던지면 WebView2 가 null(문자열 "null", 4자)
    //   을 주는데 그것도 길이 > 0 이라 True 로 잡힌다(낡은 번들 등으로 __mdEditorFlush
    //   자체가 없을 때 이 경로를 탄다). 그래서 실제로 돌아온 값이 정확히 'true' 인지도
    //   함께 확인한다.
    var LResult: string;
    Result := FWebView.ExecuteScriptSync(MDEDITOR_FLUSH_SCRIPT, LResult) and (LResult = MDEDITOR_SCRIPT_OK);
  finally
    FInFlush := False;
  end;
end;

procedure TMarkdownEditor.HandleAcceleratorKey(ASender: TObject; AKey: Word; AShift: TShiftState;
  var AForwardToHost: Boolean);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  // 주의: ASender 를 FWebView(내부 웹뷰)가 아니라 Self 로 바꿔 준다 — 앱은 편집기 안에
  //   웹뷰가 있다는 사실을 몰라도 된다. 판정 자체는 DoAcceleratorKey 에 그대로 넘긴다.
  DoAcceleratorKey(AKey, AShift, AForwardToHost);
end;

procedure TMarkdownEditor.HandleNavigationCompleted(ASender: TObject; ASuccess: Boolean; AStatusCode: Integer);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if not ASuccess then
  begin
    TLog.Instance.Warn(Format('마크다운 편집기: 탐색 실패(상태 코드 %d)', [AStatusCode]), 'MarkdownEditor');

    Exit;
  end;

  // OnNavigationCompleted 는 URL 을 실어 주지 않는다 — HandleSourceChanged 가 기억해 둔
  // 마지막 소스로 판단한다.
  if not IsAllowedUri(FLastSourceUri) then
  begin
    TLog.Instance.Warn(Format('마크다운 편집기: 번들 밖 URL 로 탐색이 끝나 되돌린다: %s',
      [FLastSourceUri]), 'MarkdownEditor');
    RedirectToBundle;
  end;
end;

procedure TMarkdownEditor.HandleSourceChanged(ASender: TObject; const AUri: string);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  FLastSourceUri := AUri;

  if not IsAllowedUri(AUri) then
  begin
    // 설계 §11 — 붙여넣은 링크를 눌러 편집기가 웹 페이지로 바뀌면 안 된다.
    TLog.Instance.Warn(Format('마크다운 편집기: 번들 밖 URL 로 이동을 시도해 되돌린다: %s',
      [AUri]), 'MarkdownEditor');
    RedirectToBundle;
  end;
end;

procedure TMarkdownEditor.HandleWebMessage(ASender: TObject; const AJson: string);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  var LObj := TJsonHelper.TryParseObj(AJson);

  if not Assigned(LObj) then
  begin
    TLog.Instance.Warn('마크다운 편집기: 메시지 파싱 실패(잘못된 JSON) — 무시한다', 'MarkdownEditor');

    Exit;
  end;

  try
    var LType := LObj.Str('type');

    if LType = 'ready' then
    begin
      FReady := True;

      { 주의: 기동 구간 계측. WebView2 몫 밖의 기동 시간이 어디로 가는지는 페이지 안에서만
        잴 수 있다(main.ts 의 bootTimings).
        Debug 레벨이라 릴리스 기본 설정에서는 기록되지 않는다. }
      var LTimings := LObj.PathObj('timings');

      if Assigned(LTimings) then
      begin
        TLog.Instance.Debug('마크다운 편집기 기동 구간: ' + LTimings.ToJSON, 'MarkdownEditor');
      end;

      PushTheme;

      // 주의: 조건 없이 민다 — 최초 로드든, §11 되돌리기든, BundleDir 교체든, 사용자가
      //   F5 로 새로고침했든(SourceChanged 가 오지 않는 경로라 다른 신호로는 못 잡는다)
      //   페이지의 JS 상태가 방금 초기화됐다는 사실은 같다. "이번엔 밀어야 하나" 를
      //   진입로별로 따지던 이전 설계가 새로고침 경로 하나를 빠뜨려 원래 결함이
      //   재현됐다 — ready 자체를 유일한 합류점으로 삼는다.
      PushMarkdown(FMarkdown);

      { 주의: 같은 이유로 목차 설정도 여기서 한 번 보낸다 — 준비 전에 넣어 둔 값은
        보관만 돼 있다. 빠뜨리면 「켜 두었는데 새 탭에서만 안 나온다」가 된다. }
      PostOutlineVisible;

      DoReady;
    end
    else
    if LType = 'changed' then
    begin
      var LText := LObj.Str('text');

      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        Format('changed(버린 본문 길이=%d)', [Length(LText)])) then
      begin
        Exit;
      end;

      if NormalizeLineEndings(LText) <> NormalizeLineEndings(FMarkdown) then
      begin
        FModified := True;
      end;

      // 주의: 페이지에서 온 값을 SetMarkdown 으로 되쏘지 않는다 — 필드에 직접 대입한다.
      //   되쏘면 changed 처리 중 setMarkdown 을 보내는 셈이라 무한 왕복이 된다.
      FMarkdown := LText;
      DoChange;
    end
    else
    if LType = 'clipboardText' then
    begin
      // 주의: 우리가 연 동기 왕복(RequestClipboardText) 안에서만 받는다. 이 메시지는 그 왕복의
      //   응답으로만 나오는데, WebView2 는 스크립트 완료와 웹 메시지의 상대 순서를 보장하지
      //   않으므로(FlushPendingChanges XML doc 참조) 호출이 끝난 <b>뒤에</b> 도착할 수 있다 —
      //   그것을 그대로 받아 두면 다음 복사가 「지난 선택」을 클립보드에 넣는다.
      if not FInClipboardRequest then
      begin
        TLog.Instance.Warn('마크다운 편집기: 요청하지 않은 clipboardText 가 도착해 버린다 ' +
          '— 동기 왕복이 끝난 뒤 늦게 온 응답으로 보인다', 'MarkdownEditor');

        Exit;
      end;

      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'clipboardText') then
      begin
        Exit;
      end;

      FClipboardText := LObj.Str('text');
      FClipboardReceived := True;
    end
    else
    if LType = 'editState' then
    begin
      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'editState') then
      begin
        Exit;
      end;

      FCanUndo := LObj.Bool('canUndo', False);
      FCanRedo := LObj.Bool('canRedo', False);
      { 주의: 기본값 False 가 「낡은 번들」의 답이기도 하다 — 이 두 필드를 모르는 번들에서는
        표 명령이 계속 잠긴 채로 남는다(눌러도 아무 일이 없는 것보다 낫다). }
      FInTable := LObj.Bool('inTable', False);
      FOnRawTable := LObj.Bool('onRawTable', False);
      { 주의: 기본값을 True 로 둔다 — 이 필드를 모르는 <b>낡은 번들</b>에서는 잘라내기·복사·삭제가
        늘 켜진 채로 남는다. False 로 두면 그 번들에서 셋이 <b>영영 잠겨</b>
        메뉴가 통째로 죽는다 — 모르는 것은 막는 쪽보다 두는 쪽이 덜 해롭다. }
      FHasSelection := LObj.Bool('hasSelection', True);
      { 주의: 0 이 「모른다」다 — 낡은 번들은 이 값을 보내지 않는다. 1 부터가 진짜 자리이므로
        호스트는 0 을 보고 「아직 알 수 없음」으로 다룰 수 있다. }
      FCaretLine := LObj.Int('line', 0);
      FCaretColumn := LObj.Int('column', 0);

      { 주의: <b>문서가 다 실렸다는 신호를 여기서 읽는다.</b> 페이지는 setMarkdown 을 처리한 <b>뒤</b>
        이 상태를 한 번 밀어 준다 — 그것이 도착했다는 것은 파싱·문서 트리 세우기가 끝났다는
        뜻이다. 위의 IsCurrentDoc 이 이미 <b>이 문서 것인지</b>를 걸렀다.
        주의: 신호를 <b>따로 만들지 않은 이유</b>: 프로토콜에 메시지를 하나 더 두면 낡은 번들에서
        영영 오지 않아 표시가 남는다. editState 는 <b>모든 번들이</b> 보낸다. }
      if FLoading then
      begin
        FLoading := False;

        DoDocumentLoaded;
      end;
    end
    else
    if LType = 'viewPlace' then
    begin
      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'viewPlace') then
      begin
        Exit;
      end;

      { 주의: <b>지금 보고 있는 자리</b> — 소비자가 소스 화면으로 돌아갈 때 그 자리를 잇는 데 쓴다.
        페이지가 <b>스크롤할 때마다</b> 민다(까닭은 <see cref="ActiveHeadingText"/>).
        주의: <c>PathObj</c> 로 꺼낸다: <c>O['heading']</c> 은 없으면 <b>만들어 붙이므로</b>
        「없음」이 「빈 객체」가 되어 오류 처리가 사라진다(System.Json 의 함정).
        주의: 없으면 비운다 — 첫 제목보다 위를 보고 있다는 뜻이고, 옛 값을 남기면 그 자리로
        잘못 옮긴다. 그때는 비율만 남는다. }
      var LHead := LObj.PathObj('heading');

      if Assigned(LHead) then
      begin
        FActiveHeadingText := LHead.Str('text', '');
        FActiveHeadingLevel := LHead.Int('level', 0);
        FActiveHeadingOrdinal := LHead.Int('ordinal', 0);
      end
      else
      begin
        FActiveHeadingText := '';
        FActiveHeadingLevel := 0;
        FActiveHeadingOrdinal := 0;
      end;

      FActivePlaceRatio := LObj.Float('ratio', 0);
    end
    else
    if LType = 'openLink' then
    begin
      { 주의: docToken 을 보지 않는다 — 이것은 문서의 상태가 아니라 <b>사용자가 방금 누른 것</b>이라
        낡을 수 없다. 문서가 갈리는 사이에 도착해도 사용자가 그때 본 링크가 맞다. }
      DoOpenLink(LObj.Str('url'));
    end
    else
    if LType = 'exportedHtml' then
    begin
      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'exportedHtml') then
      begin
        Exit;
      end;

      var LExportFormat := mefFile;

      if LObj.Str('format') = 'naver' then
      begin
        LExportFormat := mefNaver;
      end;

      DoExportHtml(LExportFormat, LObj.Str('html'),
        LObj.Int('imageCount', 0));
    end
    else
    if LType = 'copyText' then
    begin
      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'copyText') then
      begin
        Exit;
      end;

      DoCopyText(LObj.Str('text'));
    end
    else
    if LType = 'copyImage' then
    begin
      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'copyImage') then
      begin
        Exit;
      end;

      { 주의: <b>디코드 실패를 예외로 올리지 않는다.</b> 이 글은 페이지가 보낸 것이라 믿을 만하지만,
        바깥에서 온 문자열로 예외를 내면 사용자에게는 <b>단추를 눌렀더니 오류 창</b>이 된다.
        못 읽으면 조용히 물러난다 — 클립보드가 그대로일 뿐 문서는 멀쩡하다. }
      var LPng: TBytes := nil;

      try
        LPng := TNetEncoding.Base64.DecodeStringToBytes(LObj.Str('png'));
      except
        on E: Exception do
        begin
          TLog.Instance.Warn(Format('이미지 복사: base64 를 풀지 못했습니다 (%s: %s)',
            [E.ClassName, E.Message]), 'MDEditor');

          Exit;
        end;
      end;

      DoCopyImage(LPng);
    end
    else
    if LType = 'requestPaste' then
    begin
      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'requestPaste') then
      begin
        Exit;
      end;

      DoRequestPaste;
    end
    else
    if LType = 'contextMenu' then
    begin
      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'contextMenu') then
      begin
        Exit;
      end;

      DoContextMenu;
    end
    else
    if LType = 'outlineClosed' then
    begin
      { 주의: <b>깃발만 내리고 되돌려 보내지 않는다</b> — 페이지는 이미 닫았다. 여기서
        <c>OutlineVisible := False</c> 로 세터를 타면 setOutline 을 한 번 더 쏘게 되는데,
        같은 일을 두 번 하는 왕복은 상태가 어긋날 자리를 하나 더 만들 뿐이다. }
      FOutlineVisible := False;

      DoOutlineClosed;
    end
    else
    if LType = 'notice' then
    begin
      var LNotice := LObj.Str('text');

      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'notice') then
      begin
        Exit;
      end;

      { 빈 글은 보내지 않기로 한 계약이지만, 낡은/손상된 번들이 보내도 사용자에게 빈 줄을
        띄우지는 않는다. }
      if LNotice <> '' then
      begin
        DoNotice(LNotice);
      end;
    end
    else
    if LType = 'findResult' then
    begin
      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'findResult') then
      begin
        Exit;
      end;

      FFindMatchCount := LObj.Int('count', 0);
      FFindCurrentIndex := LObj.Int('current', 0);

      { 주의: <c>editState</c> 와 달리 이벤트를 쏜다 — 이 값을 물어볼 수 있는 자리가 없기
        때문이다. 실행취소는 유휴마다 되물으면 되지만(메뉴가 잠기고 풀리는 것뿐), 「찾은
        것이 없습니다」는 <b>부른 그 순간</b> 알려야 뜻이 있다. }
      DoFindResult(FFindMatchCount, FFindCurrentIndex);
    end
    else
    if LType = 'imagePasteRequest' then
    begin
      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'imagePasteRequest') then
      begin
        Exit;
      end;

      { 주의: 페이지는 이미 브라우저 기본 붙여넣기를 막았다 — 앱이 처리하지 않으면 붙여넣기는
        아무 일도 일어나지 않는다. 그 계약은 OnImagePasteRequest 의 XML doc 에 적어 두었다. }
      DoImagePasteRequest;
    end
    else
    if LType = 'dropFiles' then
    begin
      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'dropFiles') then
      begin
        Exit;
      end;

      DoDropFiles(ParseDropItems(LObj.PathArr('items')));
    end;
  finally
    LObj.Free;
  end;
end;

function TMarkdownEditor.InsertImage(const AMarkdown, ARelativePath, AAltText: string): Boolean;
begin
  Result := False;

  if FReadOnly or not FReady or not Assigned(FWebView) or (AMarkdown = '') then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'insertImage';
    LMsg.S['markdown'] := AMarkdown;
    LMsg.S['alt'] := AAltText;
    LMsg.S['src'] := ARelativePath;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;

  Result := True;
end;

function TMarkdownEditor.IsAllowedUri(const AUri: string): Boolean;
begin
  // 주의: 번들 출처가 둘이다(상수 주석 참조) — BundleDir 은 mdedit.local, 리소스 zip 은
  //   네이티브가 못박은 https://local. 둘 다 「우리 번들 안」으로 인정해야 한다.
  Result := (AUri = '') or SameText(AUri, 'about:blank')
    or SameText(AUri, MDEDITOR_ORIGIN) or AUri.StartsWith(MDEDITOR_ORIGIN + '/', True)
    or SameText(AUri, MDEDITOR_ARCHIVE_ORIGIN) or AUri.StartsWith(MDEDITOR_ARCHIVE_ORIGIN + '/', True);
end;

function TMarkdownEditor.IsCurrentDoc(AHasToken: Boolean; AToken: Integer; const AWhat: string): Boolean;
begin
  Result := True;

  // 주의: 없는 것과 틀린 것을 가른다.
  //   - docToken 자체가 없다 = 이 표식을 모르는 낡은 번들(BundleDir 로 옛 dist 를
  //     물렸을 때)이다. 「불일치」로 처리하면 그 번들에서 오는 모든 메시지가 영원히
  //     버려져 편집기가 소리 없는 블랙홀이 된다 — 조용한 전면 소실은 이따금의 오염보다
  //     나쁘다. 경고만 남기고 받아들인다.
  //   - docToken 이 있는데 FDocToken 과 다르다 = 진짜 재진입 오염(FlushPendingChanges
  //     XML doc 의 「그래도 남는 위험」 참조)이다. 이 경우는 버린다 — 다만 changed 에서
  //     버려지는 내용은 "낡은 문서의 잔재"가 아니라 문서 A 에 대한 **진짜 미저장 편집**
  //     이다. 구조상 구할 길이 없다: 이 토큰이 어느 논리적 문서에 대응하는지는 컴포넌트
  //     내부에만 있는 불투명한 일련번호라 호스트에 알려도 무엇을 구했는지 알 방법이
  //     없다(호출 순서 계약 — flush 직후 바로 Markdown := 새값 — 이 유일한 실질적
  //     방어다). 최소한 사후 진단이 가능하도록 두 토큰 값과 무엇을 버렸는지를 남긴다.
  if not AHasToken then
  begin
    // 주의: 번들마다 한 번만 남긴다 — changed 는 타이핑 내내 ~200ms 마다 오므로, 매번 찍으면
    //   이 한 줄이 로그를 덮어 정작 봐야 할 것이 묻힌다. 사실은 「이 번들이 낡았다」
    //   하나뿐이라 되풀이할 이유도 없다.
    if not FLegacyBundleWarned then
    begin
      FLegacyBundleWarned := True;

      TLog.Instance.Warn('마크다운 편집기: 페이지 메시지에 docToken 이 없다 — 낡은 번들로 보고 ' +
        '그대로 받아들인다(재빌드 권장). 이 경고는 번들마다 한 번만 남긴다', 'MarkdownEditor');
    end;

    Exit;
  end;

  if AToken <> FDocToken then
  begin
    TLog.Instance.Warn(Format('마크다운 편집기: 지난 문서의 %s 를 버린다(받은 토큰=%d, 현재 토큰=%d)',
      [AWhat, AToken, FDocToken]), 'MarkdownEditor');

    Result := False;
  end;
end;

class function TMarkdownEditor.IsRuntimeInstalled: Boolean;
begin
  Result := TWebView.IsRuntimeInstalled;
end;

procedure TMarkdownEditor.LoadBundle;
begin
  // 새 탐색이니 페이지의 ready 핸드셰이크를 다시 기다린다. FMarkdown 자체는 건드리지
  // 않는다 — ready 가 오면 HandleWebMessage 가 그 값을 무조건 다시 밀어 넣는다.
  FReady := False;

  // 새 페이지에는 실행취소 이력이 없다 — 옛 페이지의 값을 들고 있으면 편집기가 뜨기도
  // 전에 메뉴가 켜져 있다가 눌러도 아무 일이 안 일어난다. 찾아 둔 개수도 같다.
  FCanUndo := False;
  FCanRedo := False;
  FInTable := False;
  FOnRawTable := False;
  { 새 페이지에는 고른 것이 없다. }
  FHasSelection := False;
  FFindMatchCount := 0;
  FFindCurrentIndex := 0;

  // 번들이 바뀌면 「낡은 번들」 경고를 다시 낼 자격이 생긴다 — 새로 문 번들이 옛것인지는
  // 별개의 사실이다(BundleDir 를 갈아 끼우며 개발할 때 이 구분이 필요하다).
  FLegacyBundleWarned := False;

  var LIndexPath := '';

  if FBundleDir <> '' then
  begin
    LIndexPath := TPath.Combine(FBundleDir, 'index.html');
  end;

  // 주의: 두 경로는 <b>서로 다른 호스트</b>로 간다 — 하나로 모으고 싶지만 네이티브가 zip 을
  //   https://local/* 에서만 서빙한다(상수 주석 참조). 그래서 어느 쪽으로 갔는지에 따라
  //   탐색 URL 을 고른다.
  var LUrl := MDEDITOR_ARCHIVE_URL;

  if (LIndexPath <> '') and TFile.Exists(LIndexPath) then
  begin
    FWebView.AddVirtualHost(MDEDITOR_HOST, FBundleDir);

    LUrl := MDEDITOR_URL;
  end
  else
  begin
    if LIndexPath <> '' then
    begin
      // BundleDir 을 지정했는데 index.html 이 없다 — 조용히 리소스로 떨어지면 오타를
      // 냈을 때 "왜 옛 번들이 뜨는지" 알 길이 없다.
      TLog.Instance.Warn(Format('마크다운 편집기: BundleDir 에서 index.html 을 찾지 못해 ' +
        '패키지 리소스로 대체한다: %s', [LIndexPath]), 'MarkdownEditor');
    end;

    try
      var LStream := TResourceStream.Create(FindClassHInstance(TMarkdownEditor), MDEDITOR_RESOURCE, RT_RCDATA);
      try
        var LBytes: TBytes;
        SetLength(LBytes, LStream.Size);

        if LStream.Size > 0 then
        begin
          LStream.ReadBuffer(LBytes[0], LStream.Size);
        end;

        // DLL 이 버퍼를 내부 복사하므로(Vcl.Edge.SetArchiveMemory 설명) 곧바로 해제해도 된다.
        FWebView.SetArchiveMemory(LBytes);
      finally
        LStream.Free;
      end;
    except
      on E: Exception do
      begin
        TLog.Instance.Error(Format('마크다운 편집기: 번들 리소스를 읽지 못했다: %s: %s',
          [E.ClassName, E.Message]), 'MarkdownEditor');

        Exit;
      end;
    end;
  end;

  FWebView.Navigate(LUrl);
end;

procedure TMarkdownEditor.Paint;
begin
  if not FNoRuntime then
  begin
    Exit;
  end;

  if not BeginD2DPaint then
  begin
    Exit;
  end;

  try
    { 둥근 모서리 바깥을 부모색으로 먼저 덮는다 — 안 덮으면 네 귀퉁이에 직전 내용이 남는다
      (스타일이 Radius 를 주지 않으면 각진 사각이라 아무 일도 없다). }
    D2D.Clear(ParentBgColor);

    var LStyle := ResolvedStyle(ssNormal);
    StyleFillBox(ClientRect, LStyle, Theme('bg.input'));

    D2D.SetFont(Font.Name, Font.Size);

    var LPad := MulDiv(16, CurrentPPI, 96);

    // 주의: ATrimming 기본값(True)은 좁은 폭에서 안내문을 말줄임(…)으로 잘라 버린다 —
    //   여기서는 전부 읽혀야 하는 문구라 False 로 줄바꿈만 시킨다.
    D2D.DrawTextRect(ClientRect,
      'WebView2 런타임이 설치되어 있지 않아 마크다운 편집기를 사용할 수 없습니다.' + sLineBreak +
      'Microsoft Edge WebView2 런타임을 설치한 뒤 앱을 다시 시작하세요.',
      taCenter, Theme('text.secondary'), 1.0, LPad, False);

    StyleDrawBorder(ClientRect, LStyle, Theme('border'));
  finally
    D2D.EndDraw;
  end;
end;

function TMarkdownEditor.InsertMarkdown(const AMarkdown: string): Boolean;
begin
  Result := False;

  if FReadOnly or not FReady or not Assigned(FWebView) or (AMarkdown = '') then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'insertMarkdown';
    LMsg.S['text'] := AMarkdown;

    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;

  Result := True;
end;

function TMarkdownEditor.InsertCodeBlock(const AText, ALanguage: string): Boolean;
begin
  Result := False;

  if FReadOnly or not FReady or not Assigned(FWebView) or (AText = '') then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'insertCodeBlock';
    LMsg.S['text'] := AText;

    { 주의: <b>비어 있으면 아예 넣지 않는다</b> — 빈 문자열을 실으면 페이지가 그것을 언어 이름으로
      받아 ```(빈 이름) 이 된다. 「모른다」는 <b>키가 없는 것</b>으로 말한다. }
    if ALanguage <> '' then
    begin
      LMsg.S['language'] := ALanguage;
    end;

    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;

  Result := True;
end;

function TMarkdownEditor.PasteFromClipboard: Boolean;
begin
  Result := False;

  if FReadOnly or not FReady or not Assigned(FWebView) then
  begin
    Exit;
  end;

  var LText := '';

  { 주의: 클립보드는 프로세스 사이의 공유 자원이라 다른 앱이 잠가 두면 열기가 실패한다
    (Clipbrd 가 EClipboardException 을 던진다). 흔하지는 않지만 정상 실행 중에 일어날 수
    있는 일이라 예외로 앱을 세우지 않고, 붙여넣기 한 번을 포기하고 로그를 남긴다. }
  try
    if Clipboard.HasFormat(CF_UNICODETEXT) then
    begin
      LText := Clipboard.AsText;
    end;
  except
    on E: Exception do
    begin
      TLog.Instance.Warn(Format('마크다운 편집기: 클립보드를 읽지 못했다: %s: %s',
        [E.ClassName, E.Message]), 'MarkdownEditor');

      Exit;
    end;
  end;

  if LText = '' then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'insertText';
    LMsg.S['text'] := LText;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;

  Result := True;
end;

procedure TMarkdownEditor.PostEditCommand(const ACommand: string);
begin
  if not FReady or not Assigned(FWebView) then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'editCommand';
    LMsg.S['command'] := ACommand;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

function TMarkdownEditor.PostFind(const AText: string; ABackward, AMatchCase: Boolean): Boolean;
begin
  Result := False;

  { 주의: ReadOnly 를 보지 않는다 — 찾기는 문서를 바꾸지 않는다(SelectAll 과 같은 취급). }
  if not FReady or not Assigned(FWebView) then
  begin
    Exit;
  end;

  { 찾을 말이 없으면 「지우기」다 — 사용자가 입력칸을 비운 순간 강조가 남아 있으면 안 된다. }
  if AText = '' then
  begin
    Result := FindClear;

    Exit;
  end;

  { 주의: FindNext/FindPrev 가 다시 쓸 수 있게 기억한다. 페이지도 같은 값을 들고 있다가 「같은
    말이면 한 칸 이동, 다르면 새 검색」을 가른다 — 그 판정은 페이지 한 곳에만 둔다. }
  FFindText := AText;
  FFindMatchCase := AMatchCase;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'find';
    LMsg.S['text'] := AText;
    LMsg.B['backward'] := ABackward;
    LMsg.B['matchCase'] := AMatchCase;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;

  Result := True;
end;

function TMarkdownEditor.PostReplace(const AText, AReplaceWith: string; AAll, AMatchCase: Boolean): Boolean;
begin
  Result := False;

  if FReadOnly or not FReady or not Assigned(FWebView) or (AText = '') then
  begin
    Exit;
  end;

  { 바꾸기도 「찾던 말」을 세운다 — 바꾼 뒤 F3 이 같은 말로 이어지게. }
  FFindText := AText;
  FFindMatchCase := AMatchCase;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'replace';
    LMsg.S['text'] := AText;
    LMsg.S['with'] := AReplaceWith;
    LMsg.B['all'] := AAll;
    LMsg.B['matchCase'] := AMatchCase;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;

  Result := True;
end;

function TMarkdownEditor.Print: Boolean;
begin
  { 주의: PostEditCommand 는 준비 전이면 조용히 나간다 — 그러면 앱이 「눌렀는데 아무 일도 없다」를
    설명할 수 없다. 같은 조건을 여기서 한 번 보고 돌려준다(CopyToClipboard 와 같은 계약).
    주의: ReadOnly 는 보지 않는다 — 인쇄는 문서를 바꾸지 않는다. }
  Result := FReady and Assigned(FWebView);

  if not Result then
  begin
    Exit;
  end;

  PostEditCommand('print');
end;

function TMarkdownEditor.EffectiveAssetsBase: string;
begin
  { 주의: <b>웹에서 온 문서가 우선</b>이다 — <see cref="DocumentBaseUrl"/> 이 서 있으면 문서 자체가
    원격에 있다는 뜻이고, 그때 상대 경로는 <b>그 서버</b>를 가리킨다. 로컬 폴더 매핑을
    함께 걸어 둘 이유가 없다(둘이 동시에 뜻을 가지는 문서는 없다). }
  if FDocumentBaseUrl <> '' then
  begin
    Exit(FDocumentBaseUrl);
  end;

  if FDocumentFolder <> '' then
  begin
    Exit(MDEDITOR_ASSETS_BASE);
  end;

  Result := '';
end;

procedure TMarkdownEditor.PushAssetsBase;
begin
  if not Assigned(FWebView) then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'setAssetsBase';
    LMsg.S['assetsBase'] := EffectiveAssetsBase;

    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

procedure TMarkdownEditor.PushMarkdown(const AValue: string);
begin
  if not Assigned(FWebView) then
  begin
    Exit;
  end;

  // 새 문서가 실리면 실행취소 이력도 갈린다 — 페이지가 곧 editState 로 진짜 값을 밀어
  // 주지만, 그때까지는 「모른다」에 해당하는 False 로 둔다(메뉴가 잠겨 있는 편이 맞다).
  FCanUndo := False;
  FCanRedo := False;

  { 커서 자리도 옛 문서 것이다 — 새 문서에서 커서가 어디에 놓일지는 페이지가 알려 준다. }
  FHasSelection := False;
  FInTable := False;
  FOnRawTable := False;

  { 주의: 보고 있던 자리도 옛 문서 것이다 — 새 문서는 첫머리에서 시작한다. 페이지도 곧
    viewPlace 를 밀어 주지만, 그 사이에 소스로 돌아가면 <b>옛 문서의 절</b>로 옮긴다. }
  FActiveHeadingText := '';
  FActiveHeadingLevel := 0;
  FActiveHeadingOrdinal := 0;
  FActivePlaceRatio := 0;

  { 주의: 찾아 둔 개수도 옛 문서 것이다. 페이지가 곧 findResult(0)를 보내 주지만, 그 사이에
    호스트가 이 값을 읽으면 새 문서에 대해 옛 개수를 답한다.
    주의: FFindText 는 비우지 않는다 — 찾던 말은 문서가 아니라 사용자에게 속한다(선언부 주석). }
  FFindMatchCount := 0;
  FFindCurrentIndex := 0;

  // 주의: 페이지의 편집기 내용을 다시 세우는 모든 자리(문서 전환·§11 되돌리기·재로드)는
  //   이 함수를 거친다 — 그래서 여기서 새 토큰을 발급하는 것이 "새 문서가 실렸다"를
  //   가리키는 유일한 지점이 된다. HandleWebMessage 가 이 값과 다른 changed 를 버린다.
  Inc(FDocToken);

  { 주의: <b>여기부터가 「세우는 중」이다.</b> 긴 문서는 페이지가 파싱해 문서 트리를 세우는 데
    몇 초가 걸리는데, 그동안 화면에는 <b>아무 일도 일어나지 않는 것처럼</b> 보인다.
    이 값을 내려 주는 곳은 editState 를 받는 자리 한 곳뿐이다(HandleWebMessage). }
  FLoading := True;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'setMarkdown';
    LMsg.S['text'] := AValue;
    LMsg.B['readOnly'] := FReadOnly;
    LMsg.I['docToken'] := FDocToken;

    { 주의: 기준을 모르면 빈 값을 보낸다 — 페이지는 그때 상대 경로를 손대지 않는다(상대 경로
      이미지는 깨져 보인다). 아는데도 안 보내면 방금 연 문서의 그림만 깨진다. }
    LMsg.S['assetsBase'] := EffectiveAssetsBase;

    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

procedure TMarkdownEditor.PushReadOnly;
begin
  if not Assigned(FWebView) then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'setReadOnly';
    LMsg.B['readOnly'] := FReadOnly;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

{ 구문 색 하나를 JSON 에 싣는다 — <c>TColors.SysNone</c> 이면 넣지 않는다(페이지의 기본값이 산다). }
procedure AddSyntaxColor(ASyntax: TJsonObject; const AName: string; AColor: TColor);
begin
  if AColor = TColors.SysNone then
  begin
    Exit;
  end;

  ASyntax.S[AName] := ColorToHexColor(AColor);
end;

function TMarkdownEditor.HasSyntaxColors: Boolean;
begin
  Result := (FSyntaxKeywordColor <> TColors.SysNone) or (FSyntaxStringColor <> TColors.SysNone) or
    (FSyntaxNumberColor <> TColors.SysNone) or (FSyntaxCommentColor <> TColors.SysNone) or
    (FSyntaxNameColor <> TColors.SysNone) or (FSyntaxAttributeColor <> TColors.SysNone);
end;

procedure TMarkdownEditor.SetSyntaxColor(var AField: TColor; AValue: TColor);
begin
  if AField = AValue then
  begin
    Exit;
  end;

  AField := AValue;

  { 준비 전이면 PushTheme 가 알아서 물러난다 — ready 때 다시 밀린다. }
  PushTheme;
end;

procedure TMarkdownEditor.SetSyntaxAttributeColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxAttributeColor, AValue);
end;

procedure TMarkdownEditor.SetSyntaxCommentColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxCommentColor, AValue);
end;

procedure TMarkdownEditor.SetBodyFontName(const AValue: string);
begin
  if FBodyFontName = AValue then
  begin
    Exit;
  end;

  FBodyFontName := AValue;

  { 주의: 테마와 <b>같은 메시지</b>로 나간다 — 두 벌을 두면 어느 것이 나중에 도착하는지에 따라
    화면이 달라진다. 아직 준비 전이면 PushTheme 가 조용히 물러나고, 준비되는 순간 한 번
    더 불린다(OnReady 경로). }
  PushTheme;
end;

procedure TMarkdownEditor.SetBodyFontSize(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FBodyFontSize = AValue then
  begin
    Exit;
  end;

  FBodyFontSize := AValue;

  PushTheme;
end;

procedure TMarkdownEditor.SetSyntaxKeywordColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxKeywordColor, AValue);
end;

procedure TMarkdownEditor.SetSyntaxNameColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxNameColor, AValue);
end;

procedure TMarkdownEditor.SetSyntaxNumberColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxNumberColor, AValue);
end;

procedure TMarkdownEditor.SetSyntaxStringColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxStringColor, AValue);
end;

procedure TMarkdownEditor.SetZoomPercent(AValue: Integer);
begin
  { 주의: 0 이하를 그대로 넘기면 <b>화면이 사라진다</b> — 웹뷰의 배율은 0 을 거르지 않는다. }
  if AValue < 10 then
  begin
    AValue := 10;
  end;

  if FZoomPercent = AValue then
  begin
    Exit;
  end;

  FZoomPercent := AValue;

  if Assigned(FWebView) then
  begin
    { 주의: <b>준비 전에 줘도 된다</b> — 웹뷰가 값을 들고 있다가 만들어질 때 스스로 먹인다
      (TWebView.SetZoomFactor / ready 처리). }
    FWebView.ZoomFactor := AValue / 100;
  end;
end;

procedure TMarkdownEditor.ScrollToPlace(const AHeadingText: string;
  AHeadingLevel, AHeadingOrdinal: Integer; ARatio: Double);
begin
  if not FReady or not Assigned(FWebView) then
  begin
    { 주의: 대기열을 만들지 않는다 — 부르는 쪽이 <b>문서가 실린 뒤</b>(OnDocumentLoaded) 부르는
      것이 계약이다. 여기서 미뤄 두면 「언제 적 위치인지」를 아무도 모르게 된다. }
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'scrollTo';

    { 주의: <c>O['heading']</c> 는 <b>없으면 만들어 붙인다</b> — 제목이 있을 때만 만진다(System.Json 함정). }
    if AHeadingText <> '' then
    begin
      var LHead := LMsg.O['heading'];

      LHead.S['text'] := AHeadingText;
      LHead.I['level'] := AHeadingLevel;
      LHead.I['ordinal'] := AHeadingOrdinal;
    end;

    LMsg.F['ratio'] := ARatio;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

procedure TMarkdownEditor.PushTheme;
begin
  if not FReady or not Assigned(FWebView) then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'setTheme';
    { 주의: <b>준 것만 싣는다</b> — 빈 값을 실으면 페이지가 CSS 변수를 <b>무효</b>로 만들어,
      <c>style.css</c> 의 대체 글꼴이 아니라 <b>브라우저 기본 글꼴</b>로 떨어진다.
      「안 준 것」과 「빈 값」은 다르다(아래 구문 색과 같은 규칙). }
    if FBodyFontName <> '' then
    begin
      LMsg.S['fontFamily'] := FBodyFontName;
    end;

    if FBodyFontSize > 0 then
    begin
      LMsg.I['fontSize'] := FBodyFontSize;
    end;

    { 주의: 코드 블록 구문 색 — <b>준 것만</b> 싣는다(published 의 SyntaxKeywordColor 설명 참조).
      하나도 주지 않았으면 <c>syntax</c> 자체를 만들지 않아 페이지가 제 기본값을 그대로 쓴다.
      주의: <c>O['syntax']</c> 는 읽기처럼 보이지만 <b>없으면 만들어 붙인다</b> — 그래서 넣을
      것이 있을 때만 만진다(System.Json 의 함정). }
    if HasSyntaxColors then
    begin
      var LSyn := LMsg.O['syntax'];

      AddSyntaxColor(LSyn, 'keyword', FSyntaxKeywordColor);
      AddSyntaxColor(LSyn, 'string', FSyntaxStringColor);
      AddSyntaxColor(LSyn, 'number', FSyntaxNumberColor);
      AddSyntaxColor(LSyn, 'comment', FSyntaxCommentColor);
      AddSyntaxColor(LSyn, 'name', FSyntaxNameColor);
      AddSyntaxColor(LSyn, 'attr', FSyntaxAttributeColor);
    end;

    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

procedure TMarkdownEditor.RedirectToBundle;
begin
  { 주의: OnSourceChanged/OnNavigationCompleted 는 WebView2 콜백의 스택 위에서 불린다 —
    그 안에서 곧바로 네이티브를 되부르면 재진입이다(Vcl.Edge.pas 의 WMWebViewReady
    설명과 같은 계열: 콜백 스택 안에서 네이티브를 되부르지 않는다). 실행을 한 틱
    미루되, 클로저가 Self 를 그대로 캡처하면 그 사이 컴포넌트가 해제됐을 때 해제된
    메모리를 읽는다 — RemoveQueuedEvents(nil) 로는 못 막는다(RTL 판정이 nil 에서
    항상 거짓이라 no-op, System.Async.pas 설명 참조). 생존 토큰으로 감싼 PostAlive 를
    쓴다: LoadBundle 은 이미 이 클래스의 메서드라 Alive 가 False 로 내려간 뒤에는
    호출 자체가 걸러진다. }
  TAsync.PostAlive(FAliveToken, LoadBundle);
end;

procedure TMarkdownEditor.Redo;
begin
  if FReadOnly then
  begin
    Exit;
  end;

  PostEditCommand('redo');
end;

function TMarkdownEditor.ReplaceAll(const AText, AReplaceWith: string; AMatchCase: Boolean): Boolean;
begin
  Result := PostReplace(AText, AReplaceWith, True, AMatchCase);
end;

function TMarkdownEditor.ReplaceCurrent(const AText, AReplaceWith: string; AMatchCase: Boolean): Boolean;
begin
  Result := PostReplace(AText, AReplaceWith, False, AMatchCase);
end;

function TMarkdownEditor.RequestClipboardText(ACut: Boolean): Boolean;
begin
  Result := False;

  // 주의: 동기 왕복이 이미 진행 중이면 물러난다 — FlushPendingChanges 의 재진입 가드와 같은
  //   이유다(그 XML doc 참조). 특히 이 왕복이 거둔 changed 의 OnChange 안에서 다시
  //   들어오는 경로가 실제로 성립한다.
  if FInClipboardRequest or FInFlush or (csDestroying in ComponentState) or not FReady
    or not Assigned(FWebView) then
  begin
    Exit;
  end;

  var LArg := 'false';

  if ACut then
  begin
    LArg := 'true';
  end;

  FClipboardText := '';
  FClipboardReceived := False;
  FInClipboardRequest := True;
  try
    { 페이지가 선택 영역을 마크다운으로 직렬화해 clipboardText 로 보낸다. 그 메시지는 이
      호출이 끝나는 순간(Vcl.Edge 의 FSyncScriptDepth 가 0 으로 내려가는 시점) 정상 경로로
      HandleWebMessage 를 타므로, 아래로 내려왔을 때는 FClipboardText 가 이미 채워져 있다.
      주의: 본문을 스크립트 반환값으로 받지 않는 이유: ExecuteScriptSync 의 버퍼가 4096자다 —
      「모두 선택 → 복사」면 그 자리에서 잘린다. 반환값은 확인용 'true' 뿐이다. }
    var LResult: string;

    if not (FWebView.ExecuteScriptSync(Format(MDEDITOR_CLIPBOARD_SCRIPT, [LArg]), LResult)
      and (LResult = MDEDITOR_SCRIPT_OK)) then
    begin
      Exit;
    end;
  finally
    FInClipboardRequest := False;
  end;

  // 주의: 선택이 비어 있으면 페이지가 아무것도 보내지 않는다 — 그때는 클립보드를 건드리지
  //   않는다. 빈 값으로 덮으면 사용자가 다른 곳에서 복사해 둔 것이 사라진다.
  if not FClipboardReceived then
  begin
    Exit;
  end;

  // 읽기와 같은 이유로 감싼다(PasteFromClipboard 주석 참조) — 다른 앱이 클립보드를 잠갔을
  // 때 예외로 앱을 세우지 않는다.
  try
    Clipboard.AsText := FClipboardText;
  except
    on E: Exception do
    begin
      TLog.Instance.Warn(Format('마크다운 편집기: 클립보드에 넣지 못했다: %s: %s',
        [E.ClassName, E.Message]), 'MarkdownEditor');

      Exit;
    end;
  end;

  Result := True;
end;

procedure TMarkdownEditor.SetOutlineVisible(AValue: Boolean);
begin
  if FOutlineVisible = AValue then
  begin
    Exit;
  end;

  FOutlineVisible := AValue;

  PostOutlineVisible;
end;

procedure TMarkdownEditor.PostOutlineVisible;
begin
  { 주의: 준비 전이면 보내지 않는다 — 최초 로드 뒤 WMWebViewReady 가 지금 값으로 한 번 보낸다.
    그래야 탭을 여는 순간 설정을 넣어도 놓치지 않는다(ReadOnly 와 같은 규약). }
  if not FReady or not Assigned(FWebView) then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'setOutline';
    LMsg.B['visible'] := FOutlineVisible;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

procedure TMarkdownEditor.SelectAll;
begin
  PostEditCommand('selectAll');
end;

procedure TMarkdownEditor.SetBundleDir(const AValue: string);
begin
  if FBundleDir = AValue then
  begin
    Exit;
  end;

  FBundleDir := AValue;

  // 최초 초기화(CreateWnd) 전이면 필드만 갱신 — 그 초기화가 최신 값으로 처음 로드한다.
  if FInitialized and not FNoRuntime then
  begin
    LoadBundle;
  end;
end;

procedure TMarkdownEditor.SetDocumentBaseUrl(const AValue: string);
begin
  if FDocumentBaseUrl = AValue then
  begin
    Exit;
  end;

  FDocumentBaseUrl := AValue;

  if FReady then
  begin
    PushAssetsBase;
  end;
end;

procedure TMarkdownEditor.SetDocumentFolder(const AValue: string);
begin
  if FDocumentFolder = AValue then
  begin
    Exit;
  end;

  FDocumentFolder := AValue;

  if not Assigned(FWebView) then
  begin
    Exit;
  end;

  { 주의: 같은 호스트 이름으로 다시 부르면 매핑이 «교체»된다(SetVirtualHostNameToFolderMapping
    규정) — 문서를 「다른 이름으로 저장」해 폴더가 바뀌어도 호스트 이름은 그대로 두면 된다.
    주의: 웹뷰가 아직 준비 전이면 TWebView 가 보관해 두었다가 준비되는 순간 걸어 준다.
    주의: 빈 값에는 매핑할 것이 없다(해제하는 export 는 없다 — 다음 매핑이 덮어쓴다). }
  if FDocumentFolder <> '' then
  begin
    FWebView.AddVirtualHost(MDEDITOR_ASSETS_HOST, FDocumentFolder);
  end;

  { 주의: 준비된 뒤에 폴더가 바뀌는 자리가 실제로 있다 — 새 문서에 그림을 붙여넣으면 앱이 그
    자리에서 「다른 이름으로 저장」을 받고, 그때 처음 폴더가 생긴다. 여기서 알려 주지 않으면
    페이지는 기준이 빈 채로 남아 <b>방금 넣은 그림만 깨져 보인다</b>. 본문을 다시 보내는 것으로
    해결하면 대기 중인 타이핑·실행취소 이력이 날아가므로 전용 메시지로 간다. }
  if FReady then
  begin
    PushAssetsBase;
  end;
end;

procedure TMarkdownEditor.SetMarkdown(const AValue: string);
begin
  FMarkdown := AValue;
  FModified := False;

  if not FReady then
  begin
    Exit;
  end;

  PushMarkdown(AValue);
end;

procedure TMarkdownEditor.SetModified(AValue: Boolean);
begin
  FModified := AValue;
end;

function TMarkdownEditor.GetAcceptHostFileDrop: Boolean;
begin
  Result := Assigned(FWebView) and FWebView.AcceptHostFileDrop;
end;

procedure TMarkdownEditor.SetAcceptHostFileDrop(AValue: Boolean);
begin
  if Assigned(FWebView) then
  begin
    FWebView.AcceptHostFileDrop := AValue;
  end;
end;

function TMarkdownEditor.GetOnExternalFileDrop: TWebViewFilesEvent;
begin
  Result := nil;

  if Assigned(FWebView) then
  begin
    Result := FWebView.OnExternalFileDrop;
  end;
end;

procedure TMarkdownEditor.SetOnExternalFileDrop(AValue: TWebViewFilesEvent);
begin
  if Assigned(FWebView) then
  begin
    FWebView.OnExternalFileDrop := AValue;
  end;
end;

function TMarkdownEditor.GetAllowExternalDrop: Boolean;
begin
  Result := FAllowExternalDrop;
end;

procedure TMarkdownEditor.SetAllowExternalDrop(AValue: Boolean);
begin
  FAllowExternalDrop := AValue;

  { 주의: 웹뷰는 CreateWnd 에서 만들어진다 — 그 전에 정해질 수 있으므로 값은 여기 두고,
    만들어질 때 CreateWebView 가 다시 입힌다. }
  if Assigned(FWebView) then
  begin
    FWebView.AllowExternalDrop := AValue;
  end;
end;
procedure TMarkdownEditor.SetReadOnly(AValue: Boolean);
begin
  if FReadOnly = AValue then
  begin
    Exit;
  end;

  FReadOnly := AValue;

  // 주의: Ready 전이면 아무것도 보내지 않는다 — 최초 setMarkdown 에 readOnly 가 함께
  //   실린다(PushMarkdown 참조). 여기서 보내 봐야 페이지에 받을 문서가 아직 없다.
  if FReady then
  begin
    PushReadOnly;
  end;
end;

procedure TMarkdownEditor.InsertTable(ARows, ACols: Integer);
begin
  if not FReady or FReadOnly or not Assigned(FWebView) then
  begin
    Exit;
  end;

  { 페이지도 한 번 더 자른다(둘 다 바깥에서 오는 값을 믿지 않는다) — 여기서 먼저 자르는
    것은 「보낸 것과 만들어진 것이 다르다」를 없애기 위해서다. }
  var LRows := EnsureRange(ARows, 1, MDEDITOR_TABLE_MAX_SIDE);
  var LCols := EnsureRange(ACols, 1, MDEDITOR_TABLE_MAX_SIDE);

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'tableCommand';
    LMsg.S['command'] := mdtInsert.ToString;
    LMsg.I['rows'] := LRows;
    LMsg.I['cols'] := LCols;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

procedure TMarkdownEditor.TableCommand(ACommand: TMarkdownTableCommand);
begin
  { ApplyFormat 과 같은 관문이다 — 준비 전이나 읽기 전용이면 보내지 않는다(페이지도 한 번
    더 확인한다). 주의: 커서가 표 안인지는 <b>여기서 보지 않는다</b>: 그 판단의 근거는 페이지가
    밀어 준 값이라 언제나 조금 낡았고, 실제로 할 수 있는지는 페이지가 그 자리에서 안다. }
  if not FReady or FReadOnly or not Assigned(FWebView) then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'tableCommand';
    LMsg.S['command'] := ACommand.ToString;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

procedure TMarkdownEditor.Undo;
begin
  if FReadOnly then
  begin
    Exit;
  end;

  PostEditCommand('undo');
end;

{$ENDREGION}

{$REGION 'TMarkdownEditor (편집·실행 취소·찾기)'}
function TMarkdownEditor.CanCut: Boolean;
begin
  Result := HasSelection and not ReadOnly;
end;

function TMarkdownEditor.CanCopy: Boolean;
begin
  Result := HasSelection;
end;

function TMarkdownEditor.CanPaste: Boolean;
begin
  Result := not ReadOnly;
end;

function TMarkdownEditor.CanDelete: Boolean;
begin
  Result := HasSelection and not ReadOnly;
end;

function TMarkdownEditor.CanSelectAll: Boolean;
begin
  Result := True;
end;

procedure TMarkdownEditor.EditCut;
begin
  CutToClipboard;
end;

procedure TMarkdownEditor.EditCopy;
begin
  CopyToClipboard;
end;

procedure TMarkdownEditor.EditPaste;
begin
  PasteFromClipboard;
end;

procedure TMarkdownEditor.EditDelete;
begin
  DeleteSelection;
end;

procedure TMarkdownEditor.EditSelectAll;
begin
  SelectAll;
end;

function TMarkdownEditor.UndoTargetCanUndo: Boolean;
begin
  Result := CanUndo and not ReadOnly;
end;

function TMarkdownEditor.UndoTargetCanRedo: Boolean;
begin
  Result := CanRedo and not ReadOnly;
end;

procedure TMarkdownEditor.EditUndo;
begin
  Undo;
end;

procedure TMarkdownEditor.EditRedo;
begin
  Redo;
end;

function TMarkdownEditor.CanFind(ACommand: TFindCommand): Boolean;
begin
  { 찾기 입력은 앱이 붙이는 찾기 막대가 맡는다 — 여기서는 걸린 결과 사이를 오간다. }
  Result := (ACommand in [fdFindNext, fdFindPrev]) and (FindMatchCount > 0);
end;

procedure TMarkdownEditor.ExecuteFind(ACommand: TFindCommand);
begin
  case ACommand of
    fdFindNext:
      FindNext;
    fdFindPrev:
      FindPrev;
  end;
end;

function TMarkdownEditor.CanFormat(ACommand: TFormatCommand): Boolean;
begin
  Result := (ACommand in [fmBold, fmItalic, fmStrikeOut, fmBullets]) and FReady and not FReadOnly;
end;

function TMarkdownEditor.HasFormat(ACommand: TFormatCommand): Boolean;
begin
  Result := False;
end;

procedure TMarkdownEditor.ExecuteFormat(ACommand: TFormatCommand);
begin
  case ACommand of
    fmBold:
      ApplyFormat(mdfBold);
    fmItalic:
      ApplyFormat(mdfItalic);
    fmStrikeOut:
      ApplyFormat(mdfStrike);
    fmBullets:
      ApplyFormat(mdfBulletList);
  end;
end;
{$ENDREGION}

function TMarkdownEditor.AutomationKind: TAutomationKind;
begin
  Result := akDocument;
end;

end.
