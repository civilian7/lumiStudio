unit Vcl.TextEditor.CodeEditor;

{$I Vcl.TextEditor.Defines.inc}

(*
  TextEditor.SCCodeEditor — TCodeEditor
  ============================================
  TTextEditor 기반의 SCEditor 코어 API 네이티브 구현.
  Monaco(SCEditor)의 TCustomEditor editor-core 를 네이티브로 대체함을 증명한다.

  좌표 매핑 규칙 (중요)
  ---------------------
  SCEditor/Monaco  →  TTextEditor
  Line   : 1-base  →  Line : 0-base   (editor.Line := monacoLine - 1)
  Column : 1-base  →  Char : 1-base   (editor.Char := monacoCol)
  따라서 GetCursorPosition 반환 시 :
    Result.Line   := TextPosition.Line + 1
    Result.Column := TextPosition.Char

  JS 이스케이프 해치 — 네이티브 대체 불가 (JS/WebView2 전용)
  -----------------------------------------------------------
  아래 메서드들은 Monaco/WebView2 JS 실행 전용으로,
  TTextEditor 기반 네이티브 구현에서는 제공하지 않는다:
    • ExecuteScript(const AScript: string)
    • ExecuteScriptSync(const AScript: string): string
    • CallJS(const AFunc: string; const AArgs: array of Variant): Variant
    • Eval(const AExpr: string): Variant
    • SetVar(const AName: string; const AValue: Variant)
*)

{$REGION 'uses'}
interface

uses
  Vcl.EditTarget,
  Vcl.ActionTargets,
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Generics.Defaults,   { TComparer — 문제 자리를 줄·칸 차례로 }
  System.IOUtils,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.Menus,
  System.Async,          { IAliveToken — 워커 콜백이 죽은 편집기를 만지지 않게 }
  Vcl.Bar,
  Vcl.UIAProvider,
  Vcl.TextEditor,
  Vcl.TextEditor.Types,
  Vcl.TextEditor.Lines,
  Vcl.TextEditor.KeyCommands,
  Vcl.TextEditor.Highlighter,
  Vcl.TextEditor.CompletionProposal.Snippets,
  Vcl.TextEditor.MacroRecorder,
  Vcl.TextEditor.Painthelper,
  Vcl.TextEditor.Monarch.Converter,
  Vcl.TextEditor.Find,        { TEditorFindController — 찾기의 상태와 동작 }
  Vcl.TextEditor.FindDialog;  { TEditorFindDialog — 내장 찾기 창 }
{$ENDREGION}

var
  /// <summary>
  ///   강조 정의(<c>&lt;언어&gt;.json</c>)를 찾을 폴더. 비어 있으면 자동으로 찾는다.
  /// </summary>
  /// <remarks>
  ///   주의: <b>배포한 앱에서는 자동 탐색이 실패한다</b> — 예전에는 실행 파일 기준
  ///   <c>..\..\Highlighters</c> 와 <c>..\..\..\..\Highlighters</c> 둘만 보고, 없으면
  ///   <b>아무 말 없이 강조 없이</b> 열었다. 소스 트리 안에서 돌릴 때만 우연히 맞는 경로다.
  ///   지금은 <b>실행 파일 옆 <c>Highlighters\</c></b> 를 먼저 보고, 앱이 다른 곳에 두었으면
  ///   이 변수로 알려 준다.
  /// </remarks>
  HighlighterDir: string = '';

type
  /// <summary>언어 id 의 강조 정의 파일을 앱이 따로 알려 주는 함수(빈 문자열: 모름).</summary>
  THighlighterLookup = reference to function(const ALangId: string): string;

var
  /// <summary>
  ///   폴더를 보기 전에 묻는 곳 — 앱이 등록한 언어(플러그인의 강조 정의)가 여기서 나온다.
  /// </summary>
  HighlighterLookup: THighlighterLookup;

/// <summary>언어 id 에 해당하는 강조 정의 파일을 찾는다.</summary>
/// <param name="ALangId">언어 id — <c>Highlighters</c> 폴더의 파일 이름(확장자 제외).</param>
/// <returns>찾은 파일의 전체 경로. 없으면 빈 문자열.</returns>
function FindHighlighterFile(const ALangId: string): string;

// ---------------------------------------------------------------------------
// Mirror types (values MUST match SCEditor.Types)
// ---------------------------------------------------------------------------
type
  TEditorPosition = record
    Line: Integer;
    Column: Integer;
  end;

  TEditorRange = record
    StartLine, StartColumn, EndLine, EndColumn: Integer;
  end;

  TEditorMarkerSeverity = (esHint = 1, esInfo = 2, esWarning = 4, esError = 8);

  /// <summary>문제 하나를 고치는 편집 — 범위를 새 글로 바꾼다(빠른 수정).</summary>
  TEditorMarkerFix = record
    /// <summary>메뉴에 보일 이름(「IS NULL 로 바꾸기」).</summary>
    Title: string;
    /// <summary>바꿀 범위. 줄·칸 모두 1부터, <b>끝 칸은 포함하지 않는다</b>. 시작과 끝이 같으면 끼워 넣기다.</summary>
    Range: TEditorRange;
    NewText: string;
  end;

  /// <summary>거터 표시 칸의 줄 표식 — 재정의 표시(위: 조상 것을 재정의, 아래: 후손이 재정의).</summary>
  TEditorLineGlyph = record
    /// <summary>줄(0부터).</summary>
    Line: Integer;
    Overrides, Overridden: Boolean;
    /// <summary>표식 위에 쉬면 보일 글.</summary>
    Hint: string;
  end;

  TEditorRunMarkKind = (rmNotRun, rmRunning, rmPassed, rmFailed, rmSkipped);

  /// <summary>거터 표시 칸 오른쪽 반의 실행 표시 — 돌릴 수 있는 줄(시험)과 그 마지막 결과.</summary>
  TEditorRunMark = record
    /// <summary>줄(0부터).</summary>
    Line: Integer;
    Kind: TEditorRunMarkKind;
    /// <summary>글을 고치기 전의 결과다 — 흐리게 그린다.</summary>
    IsOld: Boolean;
    Hint: string;
  end;

  /// <summary>줄 끝에 붙는 결과 글(실패한 확인의 두 값). 문제 표시의 글이 있는 줄에서는 그쪽이 이긴다.</summary>
  TEditorLineNote = record
    /// <summary>줄(0부터).</summary>
    Line: Integer;
    Text: string;
    IsOld: Boolean;
  end;

  /// <summary>스크롤 막대의 호스트 표식 — 줄(0부터)과 색(중단점, 실행 자리, 이름의 자리).</summary>
  TEditorOverviewMark = record
    Line: Integer;
    Color: TColor;
  end;

  TEditorMarker = record
    Range: TEditorRange;
    /// <summary>이 문제를 고치는 방법들 — 비어 있으면 빠른 수정이 없다.</summary>
    Fixes: TArray<TEditorMarkerFix>;
    /// <summary>까닭을 적은 한 문장 — 무엇이 잘못됐고 왜 문제인지.</summary>
    Message: string;
    /// <summary>짧은 이름 — 줄 끝 표시처럼 <b>자리가 없는 곳</b>에 이것만 쓴다. 비어도 된다.</summary>
    /// <remarks>주의: <c>Message</c> 와 <b>둘로 나눠</b> 두는 까닭: 호버는 둘 다 보여 줄 자리가
    ///   있지만 줄 끝은 없다. 한 칸에 몰아 담으면 어느 한쪽이 잘린다.</remarks>
    Title: string;
    Severity: TEditorMarkerSeverity;
    /// <summary>안 쓰는 코드: 물결 대신 글자를 흐리게 그린다.</summary>
    Faded: Boolean;
  end;

  /// <summary>린트 한 판 — 글을 받아 마커를 낸다.</summary>
  /// <param name="ALines">검사할 줄들. <b>그 순간의 사본</b>이라 편집기가 바뀌어도 안전하다.</param>
  /// <param name="ACancelled">이따금 물어본다. True 면 바로 돌아온다(결과는 버려진다).</param>
  /// <returns>그릴 마커들. 없으면 빈 배열.</returns>
  /// <remarks>
  ///   주의: <b>워커 스레드에서 불린다 — VCL 을 만지지 마라.</b> 큰 문서에서 규칙을 다 돌리면
  ///   수십 ms 가 예사이고, 그것을 타자 사이에 메인 스레드에서 하면 <b>글자가 밀린다</b>.
  ///   오로지 <paramref name="ALines"/> 만 보고 편집기·폼·전역 상태는 읽지 않는다.
  ///   <para>주의: <b>규칙은 여기에 적지 않는다.</b> 이 훅이 <b>베이스의 전부</b>이고, 무엇을
  ///   문제로 볼지는 편집기마다 다르다 — 마크다운 편집기는 마크다운 규칙을, 코드 편집기는
  ///   그 언어의 규칙을 각자 꽂는다. 규칙이 여럿이고 이름·설정이 붙으면
  ///   <c>TextEditor.SCLint</c> 의 <c>ILinter</c> 로 한 겹 올린다(그쪽이 이쪽을 안다).</para>
  /// </remarks>
  TLintProc = reference to function(const ALines: TArray<string>;
    const ACancelled: TFunc<Boolean>): TArray<TEditorMarker>;

  /// <summary>완성 후보 한 판 — 자리를 보고 목록을 짓는다.</summary>
  /// <param name="AParams">팝업이 쓸 목록과 옵션. 항목을 담고 옵션을 손본다.</param>
  /// <remarks>
  ///   주의: <b>익명 메서드라야 했다.</b> 코어의 <c>OnCompletionProposalExecute</c> 는
  ///   <c>of object</c> 라 클로저를 물릴 수 없는데, 공급자 계층은 <b>인터페이스를 캡처</b>해
  ///   수명을 지켜야 한다(<see cref="TLintProc"/> 와 같은 사정).
  ///   <para>주의: <b>규칙은 여기에 적지 않는다.</b> 이 훅이 베이스의 전부이고, 무엇을 낼지는
  ///   편집기마다 다르다. 자리 판정·공급자 묶기는 <c>TextEditor.SCComplete</c> 가 한 겹
  ///   올린다(그쪽이 이쪽을 안다 — 순서를 뒤집으면 유닛이 순환한다).</para>
  ///   <para>주의: <b>메인 스레드·동기</b>다 — 팝업이 곧바로 이 목록을 그린다.</para>
  /// </remarks>
  TCompleteProc = reference to procedure(var AParams: TCompletionProposalParams);

  TEditorCompletionKind = (
    eckMethod    = 0,
    eckFunction  = 1,
    eckField     = 3,
    eckVariable  = 4,
    eckClass     = 5,
    eckInterface = 7,
    eckModule    = 8,
    eckProperty  = 9,
    eckKeyword   = 13,
    eckSnippet   = 14,
    eckText      = 18,
    eckValue     = 19,
    eckEnum      = 15,
    eckFolder    = 23,
    eckReference = 17,
    eckOperator  = 11
  );

  TEditorCompletionItem = record
    Caption, Detail, InsertText: string;
    Kind: TEditorCompletionKind;
    SortText: string;
    IsSnippet: Boolean;
  end;

  TEditorTheme = (etDark, etLight, etHighContrast);

  IEditor = interface
    ['{7A3F2C91-8D5E-4B6A-92F4-0C1D2E3F4A5B}']
    function  GetText: string;
    procedure SetText(const AValue: string);
    function  GetSelectedText: string;
    function  GetReady: Boolean;
    procedure InsertText(const AText: string);
    procedure FocusEditor;
    property  Text: string read GetText write SetText;
    property  Ready: Boolean read GetReady;
  end;

  // -------------------------------------------------------------------------
  // Decoration record
  // -------------------------------------------------------------------------
  TDecoration = record
    StartLine, StartColumn, EndLine, EndColumn: Integer;
    ClassName: string;
  end;

  // -------------------------------------------------------------------------
  // Cursor-change callback (Monaco-style coords: 1-based line, 1-based col)
  // -------------------------------------------------------------------------
  TEditorCursorChangeEvent = procedure(const ASender: TObject;
    const ALine, AColumn: Integer) of object;

  // -------------------------------------------------------------------------
  // Context-menu customization callback
  // -------------------------------------------------------------------------
  /// <summary>
  ///   내장 컨텍스트 메뉴 커스터마이즈 콜백. 메뉴가 화면에 표시되기 직전, 기본 항목이
  ///   채워진 뒤(<see cref="TCodeEditor.IncludeDefaultItems"/>=True 인 경우) 호출됩니다.
  /// </summary>
  /// <param name="AMenu">표시 직전의 테마 팝업 메뉴. 항목을 추가/제거할 수 있습니다.</param>
  /// <param name="ACaret">메뉴가 표시될 화면 좌표(우클릭 지점 또는 키보드 호출 시 캐럿 아래).</param>
  /// <param name="AHandled">True 로 설정하면 내장 표시를 건너뜁니다(소비자가 직접 처리).</param>
  /// <remarks>
  ///   • AMenu 에 항목을 추가하면 기본 메뉴에 이어붙습니다(추가).
  ///   • AMenu.Clear 후 항목을 추가하면 완전히 대체됩니다(테마는 유지).
  ///   • 매 표시 시 호출되므로 상태에 따라 동적으로 항목을 구성할 수 있습니다.
  /// </remarks>
  TEditorContextMenuEvent = reference to procedure(ASender: TObject;
    AMenu: TPopupMenu; const ACaret: TPoint; var AHandled: Boolean);

  /// <summary>마우스가 머문 자리에 띄울 말을 묻는다(호버).</summary>
  /// <param name="ASender">편집기.</param>
  /// <param name="APosition">마우스가 머문 텍스트 좌표(<b>0 기준</b>).</param>
  /// <param name="AProbe">True 면 <b>띄울 것이 있는지만</b> 묻는다 — 마우스가 움직일 때마다 온다. 아무 글이나
  ///   비우지 않고 돌려주면 「있다」이고, 비싼 일(파일 읽기)은 하지 말 것. False 면 실제로 띄울 말을 묻는다.</param>
  /// <param name="AInfo">띄울 말. 비워 두면 띄우지 않는다. <c>&lt;html&gt;</c> 로 시작하면 서식(<c>&lt;b&gt;</c>·<c>&lt;br&gt;</c>…)을 읽는다.</param>
  TEditorHoverEvent = procedure(ASender: TObject; const APosition: TTextEditorTextPosition;
    AProbe: Boolean; var AInfo: string) of object;

  /// <summary>여백의 변경 줄 표시 하나의 갈래 — 기준 판(마지막 커밋 따위)과 지금 글을 견준 결과.</summary>
  TLineChangeKind = (
    lckAdded,
    lckModified,
    lckDeleted
  );

  /// <summary>여백의 변경 줄 표시 하나(VS Code 의 거터 색 띠).</summary>
  TLineChange = record
    Kind: TLineChangeKind;
    /// <summary>첫 줄(0 기준). 지운 것이면 지운 줄들이 <b>이 줄 앞</b>에 있었다 — 줄 수와 같으면 끝 뒤다.</summary>
    Line: Integer;
    /// <summary>덮는 줄 수. 지운 것이면 지운 줄 수(표시는 줄 사이 한 자리다).</summary>
    Count: Integer;
  end;

  TLineChanges = TArray<TLineChange>;

  /// <summary>변경 줄 표시를 눌렀다.</summary>
  /// <param name="AIndex"><c>LineChanges</c> 의 차례.</param>
  /// <param name="AScreenPoint">누른 화면 좌표 — 메뉴를 띄울 자리.</param>
  TLineChangeClickEvent = procedure(ASender: TObject; AIndex: Integer; const AScreenPoint: TPoint) of object;
  /// <summary>줄 표식을 눌렀다 — 줄은 0부터.</summary>
  TLineGlyphClickEvent = procedure(ASender: TObject; ALine: Integer; const AScreenPoint: TPoint) of object;

  /// <summary>변경 줄 표시 위에 마우스가 머물렀다 — 띄울 말을 묻는다(비우면 띄우지 않는다).</summary>
  TLineChangeHintEvent = procedure(ASender: TObject; AIndex: Integer; var AHint: string) of object;

  /// <summary>줄 끝에 흐린 글로 붙일 말을 묻는다 — 문제 표시(린트)가 그 줄에 없을 때만 불린다.</summary>
  /// <param name="ALine">줄(0 기준).</param>
  /// <param name="AText">붙일 말. 비우면 붙이지 않는다.</param>
  TLineEndTextEvent = procedure(ASender: TObject; ALine: Integer; var AText: string) of object;

  /// <summary><see cref="TLineEndTextEvent"/> 로 붙인 글을 눌렀다.</summary>
  /// <param name="ALine">줄(0 기준).</param>
  TLineEndClickEvent = procedure(ASender: TObject; ALine: Integer) of object;

  // =========================================================================
  //  TCodeEditor
  // =========================================================================
  /// <summary>
  ///   TTextEditor を基盤とした SCEditor コア API 네이티브 구현.
  ///   Monaco(TCustomEditor) の editor-core drop-in 대체를 목적으로 한다.
  /// </summary>
  // IThemeObserver 는 TCustomControl(TCustomTextEditor 의 조상)이 이미 구현하고 있어
  // 여기서 다시 나열하지 않는다 — ThemeChanged 는 override 로 재정의한다.
  [ComponentPlatforms(pfidWindows)]
  TCodeEditor = class(TTextEditor, IEditor, IAccessibleControl, IViewTarget, IFindTarget, IEditTarget, IUndoTarget)
  strict private
    { ── 강조 정의 공유(옵트인) ──
      주의: 정의 하나를 짓는 데 31ms 다(실측 2026-09-16). 같은 언어를 쓰는 편집기가 여럿이면
        <b>똑같은 것</b>을 그만큼 되짓는다 — 탭 열둘이면 0.37초다.
      주의: <c>FDefOwners</c> 가 정의를 <b>소유</b>한다. 아무도 소유하지 않게 두면 안 된다 —
        <c>Highlighter.Clear</c> 가 <c>FEditor.ClearMatchingPair</c> 를 부르므로, 소유자가
        먼저 죽으면 끝낼 때 죽은 편집기를 만진다. }
    class var FShareDefs: Boolean;
    class var FDefOwners: TObjectDictionary<string, TCodeEditor>;
  strict private
    { 이 인스턴스가 <b>정의를 소유하는 숨은 편집기</b>인가 — 그것은 캐시에서 빌리지 않는다.
      주의: <b><c>class var</c> 절을 <u>닫고</u> 선언한다.</b> 그냥 이어 쓰면 이것도
        <b>클래스 변수가 된다</b> — <c>class var</c> 는 다음 가시성 지시자까지 이어지기
        때문이다. 그러면 숨은 소유자 하나가 True 로 두는 순간 <b>모든 편집기가 소유자</b>가
        되어 아무도 빌려 쓰지 않는다(실측 2026-09-16: 공유를 켰는데 값이 하나도 안 줄었고,
        로그를 찍고서야 전부 「소유자=True」인 것이 드러났다). }
    FIsDefOwner: Boolean;

    class destructor Destroy;
    class function SharedHighlighter(const APath: string): TTextEditorHighlighter; static;
  private
    { ── 마지막으로 고친 자리 ──
      주의: <b>긴 글에서 가장 자주 하는 이동이다</b> — 읽으러 위로 올라갔다가 「아까 쓰던 데」로
        돌아오는 일. 스크롤로 되찾으면 어디까지 썼는지 눈으로 다시 세어야 한다. }
    FLastEditPos: TTextEditorTextPosition;
    FHasLastEdit: Boolean;
    /// <summary>마지막 편집 자리로 <b>떠나오기 전</b>의 자리 — 한 번 더 누르면 여기로 돌아온다.</summary>
    FReturnPos: TTextEditorTextPosition;
    FHasReturn: Boolean;

    // --- marker storage ---
    FMarkers: TDictionary<Integer, TList<TEditorMarker>>;
    /// <summary>스크롤바 표식 툴팁이 지금 가리키는 줄(0 기준). 없으면 -1.</summary>
    /// <remarks>주의: <b>같은 표식 위에서 다시 만들지 않으려고</b> 든다. 이 값이 없으면 마우스가
    ///   1px 움직일 때마다 <c>Hint</c> 를 다시 대입하고 <c>CancelHint</c> 를 불러,
    ///   툴팁이 <b>뜨자마자 사라지기를 되풀이</b>한다.</remarks>
    FOverviewHintLine: Integer;

    // --- lint ---
    FOnLint: TLintProc;
    /// <summary>린트를 돌릴 것인가. 훅이 없으면 이 값과 무관하게 아무 일도 없다.</summary>
    FLintEnabled: Boolean;
    /// <summary>지금 돌고 있는 검사의 세대. 새 검사를 걸 때마다 올라간다.</summary>
    /// <remarks>
    ///   주의: <b>취소도, 늦은 결과 버리기도 이 숫자 하나로 한다.</b> 워커는 시작할 때의 세대를
    ///   들고 있다가 매번 지금 세대와 견준다 — 다르면 자기가 <b>옛 글</b>을 보고 있다는 뜻이다.
    ///   타자가 이어지면 400ms 마다 새 검사가 걸리므로, 이 장치가 없으면 <b>앞의 결과가
    ///   뒤늦게 도착해 새 결과를 덮는다</b>(줄이 줄어든 문서에서는 엉뚱한 줄에 밑줄이 남는다).
    /// </remarks>
    FLintGeneration: Integer;
    /// <summary>소멸 뒤에 도착하는 워커 콜백을 막는 표식.</summary>
    /// <remarks>주의: <c>TThread.RemoveQueuedEvents(nil)</c> 은 아무것도 지우지 않는다 —
    ///   「실행되지 않게」가 아니라 <b>「실행돼도 아무것도 만지지 않게」</b>가 답이다(CLAUDE.md).</remarks>
    FLintAlive: IAliveToken;
    /// <summary>거터에 문제 표식을 그릴 것인가.</summary>
    FGutterIssueIcons: Boolean;
    FIssueInlineMessage: Boolean;
    FOnIssuesChanged: TNotifyEvent;

    // --- 변경 줄 표시 ---
    FLineChanges: TLineChanges;
    /// <summary>줄(0 기준) → 그 줄을 덮는 추가·수정 표시의 차례(없으면 -1). 그릴 때 행마다 목록을 훑지 않으려고 둔다.</summary>
    FLineChangeOf: TArray<Integer>;
    /// <summary>줄(0 기준, 줄 수까지) → 그 줄 앞의 지운 표시의 차례(없으면 -1).</summary>
    FLineDeletedOf: TArray<Integer>;
    /// <summary>띠의 가로 자리 — 그릴 때 정해 두고 맞히기가 읽는다(거터 폭은 코어의 비공개 값이라).</summary>
    FLineChangeBarLeft: Integer;
    FLineChangeBarRight: Integer;
    /// <summary>툴팁이 지금 가리키는 표시(-1 = 없음) — 같은 표시 위에서 툴팁을 다시 만들지 않으려고.</summary>
    FLineChangeHintIndex: Integer;
    FOnLineChangeClick: TLineChangeClickEvent;
    FOnLineChangeHint: TLineChangeHintEvent;

    // --- 호스트의 줄 끝 글 ---
    /// <summary>호스트 글을 마지막으로 준 줄(0 기준, -1 = 없음)과 그 글이 그려진 자리.</summary>
    FLineEndHostLine: Integer;
    FLineEndHitLine: Integer;
    FLineEndHitRect: TRect;
    FOnLineEndClick: TLineEndClickEvent;
    { 거터 전구: 캐럿 줄에 빠른 수정이 있으면 표시 칸에 그리고(누를 자리), 누르면 알린다 }
    FOnLightBulbClick: TNotifyEvent;
    FBulbLine: Integer;
    FBulbRect: TRect;
    FQuickFixHint: string;
    FOnLineEndText: TLineEndTextEvent;
    { 줄 표식: 표식들, 그린 칸의 가로 자리(맞히기가 읽는다), 툴팁이 가리키는 줄(-1 = 없음) }
    FLineGlyphs: TArray<TEditorLineGlyph>;
    FOverviewMarks: TArray<TEditorOverviewMark>;
    FGlyphLeft, FGlyphRight: Integer;
    FGlyphHintLine: Integer;
    FOnLineGlyphClick: TLineGlyphClickEvent;

    { 실행 표시와 줄 끝의 결과 글 — 줄 차례. 그린 칸과 글의 자리, 툴팁이 가리키는 줄(-1 = 없음) }
    FRunMarks: TArray<TEditorRunMark>;
    FLineNotes: TArray<TEditorLineNote>;
    FLineNoteRects: TArray<TRect>;
    FRunMarkLeft, FRunMarkRight: Integer;
    FRunHintLine: Integer;
    FPaintedNote: Integer;
    FOnRunMarkClick: TLineGlyphClickEvent;
    FOnLineNoteClick: TLineEndClickEvent;

    // --- 자동 완성 ---
    FOnComplete: TCompleteProc;

    // --- 찾기 ---
    /// <summary>찾기의 상태와 동작. 처음 쓸 때 만든다.</summary>
    FFindController: TEditorFindController;
    /// <summary>내장 찾기 창. 처음 띄울 때 만들고 닫아도 살려 둔다(찾던 말이 남는다).</summary>
    FFindDialog: TEditorFindDialog;
    /// <summary>어떤 종류의 창을 만들 것인가.</summary>
    FFindDialogClass: TEditorFindDialogClass;

    // --- decoration storage ---
    FDecorations: TDictionary<Integer, TDecoration>;
    FNextDecoId: Integer;

    // --- 링크(Ctrl+hover) 밑줄 강조 — 한 구간만 유지 ---
    FLinkLine: Integer;       // 0-based 줄, -1 = 없음
    FLinkStartChar: Integer;  // 1-based 시작(포함)
    FLinkEndChar: Integer;    // 1-based 끝(제외)

    // --- pretty comment(특수 주석 색상 강조) ---
    FPrettyComments: Boolean;

    // --- keyboard macro record/playback ---
    FMacro: TTextEditorMacroRecorder;

    // --- ready flag ---
    FReady: Boolean;

    // --- 내장 컨텍스트 메뉴 ---
    FInternalPopup: TPopupMenu;
    FUseInternalPopupMenu: Boolean;
    FIncludeDefaultItems: Boolean;

    // --- published events ---
    FOnReady: TNotifyEvent;
    FOnCursorChange: TEditorCursorChangeEvent;
    FOnContextMenu: TEditorContextMenuEvent;

    // --- original event slots (chain) ---
    FOnColorsRebuilt: TNotifyEvent;
    FOnHoverInfo: TEditorHoverEvent;
    FOrigOnCustomTokenAttribute: TTextEditorCustomTokenAttributeEvent;
    FOrigOnCustomLineColors: TTextEditorCustomLineColorsEvent;
    FOrigOnCaretChanged: TTextEditorCaretChangedEvent;

    // internal handlers
    procedure HandleCustomTokenAttribute(const ASender: TObject; const AText: string;
      const ALine: Integer; const AChar: Integer;
      var AForegroundColor: TColor; var ABackgroundColor: TColor;
      var AStyles: TFontStyles;
      var AUnderline: TTextEditorUnderline; var AUnderlineColor: TColor);

    /// <summary>포함 강조 정의(<c>"File"</c>)를 이름으로 찾아 스트림으로 연다.</summary>
    /// <remarks>주의: <see cref="FindHighlighterFile"/> 와 같은 규칙으로 찾는다 — 못 찾으면
    ///   <c>nil</c> 을 두어 임포터가 그 포함만 건너뛰게 한다(본체는 그대로 산다).</remarks>
    procedure HandleCreateHighlighterStream(const ASender: TObject; const AName: string;
      var AStream: TStream);
    procedure HandleCustomLineColors(const ASender: TObject; const ALine: Integer;
      var AUseColors: Boolean; var AForeground: TColor; var ABackground: TColor);

    procedure HandleCaretChanged(const ASender: TObject; const X, Y, AOffset: Integer);

    function ClassNameToColor(const AClassName: string): TColor;
    /// <summary>린트 한 판을 건다 — 줄을 베껴 워커로 보내고 결과만 받아 앉힌다.</summary>
    function  GetFindController: TEditorFindController;
    procedure RunLint;
    /// <summary>마커가 있는 자리들(1 기준), 줄·칸 차례로.</summary>
    function  IssuePositions: TArray<TEditorPosition>;
    procedure SetGutterIssueIcons(const AValue: Boolean);
    procedure SetIssueInlineMessage(const AValue: Boolean);
    /// <summary>캐럿 줄의 문제 글(줄 끝) — 없으면 빈 문자열.</summary>
    function  IssueLineEndText(const ALine: Integer; var AColor: TColor; var ABackColor: TColor): string;
    procedure SetLineChanges(const AValue: TLineChanges);
    /// <summary>변경 줄 툴팁을 지금 자리에 맞춘다. 표시 위가 아니면 False(다른 툴팁에 맡긴다).</summary>
    function  UpdateLineChangeHint(const X, Y: Integer): Boolean;

    // pretty comment — 줄 주석 마커 접두를 판별해 색상/스타일을 적용(적용 시 True).
    function ApplyPrettyComment(const AComment: string; var AForeground: TColor;
      var AStyles: TFontStyles): Boolean;
    // 줄에서 문자열 밖 '//'(줄 주석 시작) 위치를 0-based 로 반환. 없으면 -1.
    function FindLineCommentStart(const ALineText: string): Integer;


    // 내장 컨텍스트 메뉴 — 기본 편집 항목 채우기 + 표시
    procedure BuildDefaultContextItems(AMenu: TPopupMenu);
    procedure ShowInternalContextMenu(const AScreenX, AScreenY: Integer);

    // IInterface (no-ref for VCL component)
    function  _AddRef: Integer; stdcall;
    function  _Release: Integer; stdcall;
  strict private
    { 생성 직후의 하위 설정 묶음(테두리·접기·자동 완성 …)을 .dfm 꼴로 떠 둔 것 — PartOf 의 차례다.
      주의: 파생(TSQLEditor 등)이 생성자에서 바꾼 값도 기본이다. 조상의 default 지정자는 그것을 모르므로,
        이것과 같으면 묶음째 쓰지 않는다 — 쓰면 새로 놓은 편집기마다 같은 줄이 .dfm 에 남는다. }
    FPartDefaults: array[0..7] of TBytes;
    function  PartOf(const AIndex: Integer): TPersistent;
    function  PartBytes(const APart: TPersistent): TBytes;
    function  IsPartStored(const AIndex: Integer): Boolean;
    function  IsBorderStored: Boolean;
    function  IsCodeFoldingStored: Boolean;
    function  IsCompletionProposalStored: Boolean;
    function  IsLeftMarginStored: Boolean;
    function  IsMatchingPairsStored: Boolean;
    function  IsRightMarginStored: Boolean;
    function  IsSelectionStored: Boolean;
    function  IsTabsStored: Boolean;
    function  GetEditorLines: TTextEditorLines;
    procedure SetEditorLines(const AValue: TTextEditorLines);
    { 테마 색을 칠하고 그 색을 기본으로 삼는다 — 테마 색은 .dfm 에 쓰지 않는다. }
    procedure ApplyThemeColors;
  protected
    /// <summary>타자가 멈추고 400ms 뒤 — 여기서 린트를 건다.</summary>
    /// <remarks>주의: 코어가 이미 디바운스 타이머를 들고 있다(<c>FLanguageTimer</c>) — 우리가
    ///   타이머를 또 두지 않는다. 두 벌이 되면 간격이 갈리고 한쪽만 꺼진다.</remarks>
    procedure DoLanguageRescan; override;
    /// <summary>마우스가 멈춘 자리에 마커가 있으면 그 설명을 띄운다.</summary>
    /// <remarks>
    ///   주의: <b>밑줄만 긋고 까닭을 말하지 않으면 린트가 아니다.</b> 지금까지 <c>TEditorMarker</c>
    ///   의 <c>Message</c> 는 담기기만 하고 화면 어디에도 나오지 않았다.
    ///   주의: 단어가 아니라 <b>자리</b>로 찾는다(<c>HoverTextPosition</c>) — 마커는 낱말 경계와
    ///     무관한 구간일 수 있다(표 한 줄, 빈 줄 두 개).
    /// </remarks>
    function  GetHoverInfo(const AWord: string): string; override;
    /// <summary>그 자리에 걸린 마커들의 말 — 없으면 빈 문자열.</summary>
    /// <param name="ATextPosition">텍스트 좌표(<b>0 기준</b>).</param>
    /// <returns>겹친 것이 여럿이면 줄을 바꿔 잇는다.</returns>
    /// <remarks>주의: 호버가 「뜰까」와 「무엇이 뜰까」를 <b>같은 함수</b>로 판단하게 하려고 뽑았다.</remarks>
    function  MarkerMessagesAt(const ATextPosition: TTextEditorTextPosition): string;
    /// <summary>그 줄에 걸린 마커들의 말 — 오버뷰 툴팁이 쓴다. 없으면 빈 문자열.</summary>
    /// <param name="ALine">줄 번호(<b>0 기준</b> — <see cref="FMarkers"/> 의 열쇠와 같다).</param>
    /// <returns>겹친 것이 여럿이면 줄을 바꿔 잇는다. 맨 앞에 몇 행인지 적는다.</returns>
    /// <remarks>주의: <see cref="MarkerMessagesAt"/> 와 다른 점은 <b>열을 보지 않는다</b>는 것뿐이다 —
    ///   스크롤바에는 열이라는 것이 없다.</remarks>
    function  MarkerMessagesForLine(const ALine: Integer): string;
    /// <summary>그 자리가 오버뷰 띠의 표식 위인가 — 맞으면 그 줄(0 기준)을 돌려준다.</summary>
    /// <remarks>주의: <b>표식의 가로 레인까지 보지 않는다.</b> 레인은 3px 이라 그것만 받으면
    ///   맞히기가 너무 어렵다 — 바 위에서 <b>높이만</b> 맞으면 받는다.</remarks>
    function  OverviewMarkerLineAt(const X, Y: Integer; out ALine: Integer): Boolean;
    /// <summary>오버뷰 표식 툴팁을 지금 자리에 맞춘다.</summary>
    procedure UpdateOverviewHint(const X, Y: Integer);
    function  HasHoverInfoAt(const ATextPosition: TTextEditorTextPosition): Boolean; override;
    function  DoGetLineEndText(const ALine: Integer; var AColor: TColor;
      var ABackColor: TColor): string; override;
    procedure Loaded; override;
    /// <summary>이름을 바꾼다 — 디자인 중이어도 글은 건드리지 않는다.</summary>
    /// <remarks>주의: 조상은 디자인 중 글이 이름과 같으면 글을 새 이름으로 바꾼다. 글은 <see cref="Lines"/> 로 .dfm 에
    ///   실리므로, 그대로 두면 새로 놓은 편집기마다 「SCCodeEditor1」 한 줄이 남는다.</remarks>
    procedure SetName(const AValue: TComponentName); override;
    /// <summary>글이 바뀌었다 — <b>고친 자리</b>를 적어 둔다(<see cref="GoToLastEditPosition"/>).</summary>
    procedure DoChange; override;
    // 우클릭/메뉴 키 → 내장 테마 컨텍스트 메뉴(활성 시). 외부 VCL PopupMenu 가 있으면 기존 동작 유지.
    procedure WMContextMenu(var AMessage: TWMContextMenu); message WM_CONTEXTMENU;

    // pretty comment — D2D 페인트가 토큰마다 줄 텍스트와 함께 호출. 줄 주석 마커에 따라
    // 색/스타일을 반환한다(멀티 토큰 주석 안전).
    function DoGetPrettyCommentColor(const ALineText: string; const ATokenPos: Integer;
      const ADefault: TColor; var AStyles: TFontStyles; out AApplied: Boolean): TColor; override;

    /// <summary>그 줄에서 <b>가장 나쁜</b> 심각도. 마커가 없으면 False.</summary>
    /// <param name="ALine">1부터 세는 줄 번호.</param>
    /// <param name="ASeverity">찾았으면 그 줄의 최고 심각도.</param>
    /// <returns>그 줄에 마커가 하나라도 있으면 True.</returns>
    /// <remarks>
    ///   주의: 거터에는 <b>하나만</b> 그린다 — 한 줄에 경고 셋과 오류 하나가 있으면 사람이 알아야
    ///   할 것은 「이 줄에 오류가 있다」다. 나머지는 밑줄과 목록이 말한다.
    ///   주의: <c>protected</c> 인 까닭: 표식 모양을 바꾸려는 파생이 <c>DoPaintLineGutter</c> 만
    ///     덮고 <b>어느 줄이 얼마나 나쁜가</b>는 그대로 물어볼 수 있어야 한다 — 없으면
    ///     마커 사전을 훑는 코드가 파생마다 한 벌씩 생긴다.
    /// </remarks>
    function  LineWorstSeverity(const ALine: Integer; out ASeverity: TEditorMarkerSeverity): Boolean;
    /// <summary>거터의 표시 칸에 이 줄의 문제 표식을 그린다.</summary>
    procedure DoPaintLineGutter(const ALine: Integer; const ARect: TRect); override;
    /// <summary>거터 행마다 변경 줄 띠를 그린다(<see cref="LineChanges"/>).</summary>
    /// <remarks>
    ///   주의: <b>자리는 거터와 본문 사이의 빈 띠(<c>GutterGap</c>) 왼쪽 끝</b>이다 — 표시 칸(북마크·문제 점)과
    ///   줄 번호·접기 칸은 이미 주인이 있다. 빈 띠가 띠 폭보다 좁으면 접기 칸의 오른쪽 끝을 빌린다.
    ///   주의: <b>줄 바꿈 행에도</b> 칠한다 — 한 줄의 변경이 첫 행에서만 보이면 그 아래 행들은 바뀌지 않은 것처럼 읽힌다.
    /// </remarks>
    procedure DoPaintGutterRow(const ALine: Integer; const ARowRect: TRect; const AIsFirstRow, AIsLastRow: Boolean); override;
    /// <summary>호스트 글을 그린 자리를 적어 둔다 — 누름을 받으려고.</summary>
    procedure DoLineEndTextPainted(const ALine: Integer; const ARect: TRect); override;
    procedure DoLinesShifted(const AIndex, ACount: Integer); override;
    /// <summary>변경 줄 띠와 호스트의 줄 끝 글을 누른 것이면 그 사건만 내고 편집기의 누름 처리를 건너뛴다.</summary>
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer); override;
    /// <summary>세로 스크롤바의 오버뷰 띠에 <b>문서 전체의</b> 문제 자리를 찍는다.</summary>
    /// <remarks>
    ///   주의: <b>거터 표식만으로는 모자란다.</b> 그것은 <b>지금 보이는 줄</b>에만 있어, 천 줄
    ///   문서의 오백째 줄에 오류가 있으면 스크롤해 그 앞을 지나가야 알 수 있다. 오버뷰 띠는
    ///   문서 전체를 한 자에 담으므로 <b>「어디에 무엇이 있나」</b>를 한눈에 준다
    ///   (VS Code 의 오버뷰 룰러가 하는 일이 이것이다).
    ///   주의: <b>오류를 나중에 그린다</b> — 같은 y 에 힌트와 오류가 겹치면 <b>급한 쪽이 위</b>여야
    ///     한다. 심각도 순으로 세 벌 돌아 힌트·경고·오류 차례로 얹는다.
    /// </remarks>
    procedure DoPaintScrollBarOverview(const ABarRect, ATrack: TRect); override;
    /// <summary>오버뷰 띠의 표식 위에 마우스가 오면 그 줄의 문제를 툴팁으로 낸다.</summary>
    /// <remarks>
    ///   주의: <b>표식은 색 점일 뿐이라 그 자체로는 아무것도 말하지 않는다.</b> 「저기 빨간 것이
    ///   있다」까지는 보이지만 무엇인지 알려면 그리로 <b>스크롤해 가야</b> 했다 — 오버뷰가
    ///   줄이려던 수고가 그대로 남아 있었다(사용자 지시 2026-09-16).
    ///   주의: <b>본문 호버와 같은 글을 쓴다</b>(<see cref="MarkerMessagesAt"/> 와 같은 모양) —
    ///   같은 문제를 두 자리에서 다르게 적으면 어느 쪽이 맞는지 알 수 없다.
    /// </remarks>
    procedure MouseMove(AShift: TShiftState; X, Y: Integer); override;
    /// <summary>찾기 창을 만든다 — 기본은 <see cref="FindDialogClass"/> 로 만든다.</summary>
    /// <param name="AMode">찾기만인지 바꾸기까지인지.</param>
    /// <returns>만든 창. <c>nil</c> 을 내면 <see cref="ShowFindDialog"/> 가 아무 일도 하지 않는다.</returns>
    /// <remarks>
    ///   주의: <b>갈아 끼우는 길이 둘이다.</b> 창의 <b>모양</b>만 바꾸려면 <c>TEditorFindDialog</c>
    ///   를 상속해 <see cref="FindDialogClass"/> 에 넣으면 되고(한 줄), <b>만드는 방식</b>까지
    ///   바꾸려면(창을 안 쓰고 막대를 띄운다든지) 이 메서드를 덮는다.
    ///   주의: <b>컨트롤러는 편집기가 쥔다</b> — 창에 넘겨주되 소유권은 넘기지 않는다. 그래야
    ///     창을 닫았다 다시 열어도 찾던 말과 옵션이 남고, 막대·사이드바가 같은 것을 쓴다.
    /// </remarks>
    function CreateFindDialog(AMode: TFindDialogMode): TEditorFindDialog; virtual;
    /// <summary>완성 후보를 묻는다 — 이벤트를 먼저 쏘고 <see cref="OnComplete"/> 를 부른다.</summary>
    /// <param name="AParams">팝업이 쓸 목록과 옵션.</param>
    /// <remarks>
    ///   주의: <b>차례가 뜻을 갖는다</b>: 이벤트(디자이너·옛 코드)가 먼저이고 훅이 나중이라,
    ///   공급자 계층을 붙여도 <b>이미 이벤트를 쓰던 앱이 죽지 않는다</b>. 둘 다 있으면
    ///   나중에 도는 훅이 이긴다 — 옵션을 덮어쓰기 때문이다.
    /// </remarks>
    procedure DoCompletionProposalExecute(var AParams: TCompletionProposalParams); override;

  public
    constructor Create(AOwner: TComponent); override;
    destructor  Destroy; override;
    /// <summary>생성자가 정한 색과 하위 설정을 기본으로 떠 둔다 — 파생의 생성자까지 끝난 뒤다.</summary>
    procedure AfterConstruction; override;

    /// <summary>[SC] 겉모양과 도우미를 옮겨 온다 — 코어 것에 더해 린트(공급자·켬)·완성 공급자·호버 공급자·주석 꾸밈·
    ///   이슈 표시 방식·찾기 대화상자 클래스·내장 오른쪽 단추 메뉴 설정.</summary>
    /// <param name="ASource">본뜰 편집기. <c>TCodeEditor</c> 가 아니면 코어 것만 옮긴다.</param>
    /// <remarks>린트 결과(표식)·변경 줄 띠 자료·장식은 칸마다 따로라 옮기지 않는다 — 린트는 이 편집기가 스스로 다시 돈다.</remarks>
    procedure AssignEditorSettings(const ASource: TCustomTextEditor); override;

    /// <summary>심각도 하나의 색. 물결 밑줄·거터 아이콘·오버뷰 띠가 <b>이 한 곳</b>에서 색을 받는다.</summary>
    /// <param name="ASeverity">칠할 심각도.</param>
    /// <returns>그 심각도의 색(<c>TColor</c>).</returns>
    /// <remarks>
    ///   주의: <b>두 벌이 되면 언젠가 갈린다</b> — 밑줄은 빨강인데 거터는 주황인 상태가 되면
    ///   사용자는 둘을 <b>다른 것</b>으로 읽는다. 색을 바꾸고 싶은 파생은 여기만 덮는다.
    ///   <para>주의: <c>protected</c> 에서 <b>올려 왔다</b>(2026-09-16) — 편집기 <u>밖</u>의 문제
    ///   목록도 같은 색으로 심각도를 표시해야 하는데, 파생이 아닌 쪽에서는 닿을 수가 없어
    ///   <b>색표가 앱에 한 벌 더 생길 뻔했다</b>. 위 경고가 그대로 그 까닭이다.</para>
    /// </remarks>
    function  MarkerSeverityColor(const ASeverity: TEditorMarkerSeverity): TColor; virtual;

    // ---- IEditor implementation (public so callers can use directly) ----
    function  GetText: string;
    procedure SetText(const AValue: string);
    function  GetSelectedText: string;
    function  GetReady: Boolean;
    procedure InsertText(const AText: string);
    procedure FocusEditor;

    // ---- Text ----
    function  GetLineCount: Integer;
    function  GetLineText(const ALineIndex: Integer): string;
    procedure AppendText(const AText: string);
    procedure ReplaceSelection(const AText: string);

    // ---- Navigation ----
    /// <summary>
    ///   SCEditor/Monaco の 1-based line に移動する.
    ///   TTextEditor.GoToLine は 0-base line を受け取るため
    ///   ALine-1 を渡す.
    /// </summary>
    procedure GoToLine(const ALine: Integer); reintroduce;
    /// <summary><b>마지막으로 고친 자리</b>로 간다. 이미 거기 있으면 <b>떠나온 자리</b>로 돌아온다.</summary>
    /// <returns>옮겼으면 True. 고친 적이 없으면 False.</returns>
    /// <remarks>
    ///   주의: <b>오가는 토글이다</b> — 한 방향으로만 가면 「아까 그 자리」를 잃는다. 읽으러
    ///   올라갔다가 돌아오고, 다시 읽으러 가는 것이 이 명령을 쓰는 모양이다.
    ///   <para>주의: 문서가 줄었을 수 있으므로 자리를 <b>가둬서</b> 간다 — 없는 줄로 가면
    ///   캐럿이 엉뚱한 데 서고 그 뒤 타자가 거기 들어간다.</para>
    ///   <para>주의: 문서를 새로 열면 <see cref="ClearLastEditPosition"/> 으로 지운다 — 앞 문서의
    ///   자리가 남아 있으면 열자마자 엉뚱한 데로 뛴다.</para>
    /// </remarks>
    function  GoToLastEditPosition: Boolean;
    /// <summary>기억해 둔 편집 자리를 지운다 — 문서를 새로 실을 때 부른다.</summary>
    procedure ClearLastEditPosition;
    /// <summary>돌아갈 편집 자리가 있는가 — 메뉴를 잠그는 데 쓴다.</summary>
    function  HasLastEditPosition: Boolean;
    /// <summary>1-based Monaco line を表示範囲に収める.</summary>
    procedure RevealLine(const ALine: Integer);
    /// <summary>
    ///   Monaco 1-based (sl,sc,el,ec) でセレクション設定.
    ///   TTextEditor: Line=0-base, Char=1-base.
    ///   Mapping: editor.Line := monacoLine-1; editor.Char := monacoCol.
    /// </summary>
    procedure SetSelection(const AStartLine, AStartCol, AEndLine, AEndCol: Integer);
    /// <summary>カーソル位置を Monaco 1-based (Line, Column) で返す.</summary>
    function  GetCursorPosition: TEditorPosition;

    // ---- Edit ----
    procedure UndoEdit;
    procedure RedoEdit;
    procedure FoldAll;
    procedure UnfoldAll;
    /// <summary>
    ///   현재 줄(또는 선택 범위) 라인 주석 토글. Monaco 의 editor.action.commentLine 대응.
    ///   네이티브 LineComment 키 명령(TKeyCommands.LineComment)을 CommandProcessor 로 실행한다.
    /// </summary>
    procedure ToggleLineComment;
    /// <summary>
    ///   자동완성(완성 제안) 팝업을 강제로 표시한다. Monaco 의 triggerSuggest 대응.
    ///   네이티브 DoExecuteCompletionProposal 은 strict private 이라 직접 호출 불가 →
    ///   CompletionProposal.ShortCut(기본 Ctrl+Space)을 KeyDown 으로 주입해 동일 경로를 탄다.
    /// </summary>
    procedure ShowCompletion;
    /// <summary>テキスト検索. Monaco の findText に相当.</summary>
    procedure FindText(const AText: string);
    /// <summary>문서 포맷(정렬). 에디터 자체 포매터가 없으므로 <b>no-op</b> 이다.
    ///   포맷이 필요한 호스트는 언어에 맞는 포매터로 텍스트를 만든 뒤 <c>SetText</c> 로 적용한다.</summary>
    procedure FormatDocument;

    // ---- Appearance ----
    function  GetFontSize: Integer;
    procedure SetFontSize(const ASize: Integer);
    /// <summary>
    ///   言語 ID を設定してハイライターをロードする.
    ///   ..\..\Highlighters\&lt;ALangId&gt;.json が存在する場合にロードする.
    ///   存在しない場合は無視する.
    /// </summary>
    /// <summary>같은 강조 정의를 <b>편집기끼리 나눠 쓴다</b>(기본 꺼짐).</summary>
    /// <remarks>
    ///   주의: <b>켜는 사람이 알고 켜야 한다 — 색이 함께 공유된다.</b> 색은 정의 객체에
    ///   얹히므로(<c>Highlighter.Colors.Elements</c>), 편집기마다 <b>다른 색</b>을 주는
    ///   화면에서 켜면 한 색으로 합쳐진다. 한 테마를 쓰는 화면(문서 탭 여럿 같은)에서만 켠다.
    ///   <para>값: 정의 하나를 짓는 데 <b>31ms</b> 다(실측 2026-09-16). 탭 열둘이면 0.37초.</para>
    ///   <para>주의: <b>문서에 따라 정의가 달라지는 갈래(YAML)는 켜도 공유되지 않는다</b> —
    ///   아래에서 거른다.</para>
    /// </remarks>
    class property ShareDefinitions: Boolean read FShareDefs write FShareDefs;

    procedure SetLanguage(const ALangId: string);
    function  GetMinimapVisible: Boolean;
    procedure SetMinimapVisible(const AVisible: Boolean);
    function  GetWordWrapActive: Boolean;
    procedure SetWordWrapActive(const AActive: Boolean);
    function  GetReadOnly: Boolean; reintroduce;
    procedure SetReadOnly(const AValue: Boolean); reintroduce;
    /// <summary>
    ///   테마를 적용한다.
    ///   Themes 폴더의 JSON 파일을 Highlighter.Colors.LoadFromFile 로 로드한다(구문 하이라이트 전용).
    ///   JSON 파일이 없으면 <see cref="ApplyThemeFromSCTheme"/> 로 폴백해 Vcl.Themes 전역 테마
    ///   토큰 기반 크로마를 대신 적용한다 — JSON 없이도 다크/라이트가 정상 구동됨을 보장.
    /// </summary>
    procedure SetTheme(const ATheme: TEditorTheme);
    /// <summary>
    ///   Vcl.Themes(전역 테마) 토큰으로 에디터 크로마(<see cref="Colors"/>)를 채운다.
    ///   JSON 컬러 파일 없이도 다크/라이트 테마가 기본 구동되도록 하는 Layer 1 구현이다.
    ///   구문 하이라이트 전경색(Editor&lt;Type&gt;Foreground)도 <c>Theme('syntax.*')</c> 토큰에서
    ///   구동된다(Phase 2 완성) — 팔레트가 바뀌면 구문색도 함께 파생되어 일관성을 유지한다.
    ///   호출 시점: 생성자에서 1회, 이후 <see cref="ThemeChanged"/>(전역 테마 변경 알림)에서 재호출.
    /// </summary>
    /// <remarks>
    ///   주의: <b><c>virtual</c> 이다 — 파생은 <u>덮되 <c>inherited</c> 부터 부른다</u></b>(2026-09-15).
    ///   예전에는 파생 셋(<c>SCEditor.Lite</c>·<c>JS</c>·<c>Code</c>)이 이 함수를 <b>부르지 않고</b>
    ///   제 <c>ThemeChanged</c> 에서 <c>Colors</c> 를 다시 칠했다 — 여기서 120줄을 채우는데
    ///   그쪽은 10·22·26줄이라 <b>부분집합이 서로 달랐다</b>(하나는 접힘 배경을 빼먹고, 하나는
    ///   선택색을 <c>$0000E6FF</c> 로 박아 두어 테마를 따르지 않았다). <c>inherited</c> 로
    ///   전부 칠한 뒤 <b>정말 다른 것만</b> 얹는다.
    /// </remarks>
    procedure ApplyThemeFromSCTheme; virtual;
    /// <summary>설정에서 고른 글꼴과 크기를 편집기에 입힌다.</summary>
    /// <param name="ASizePt">글자 크기(pt). <b>0 이면 설정</b>(<c>editor.fontSize</c>, px)에서 읽어 pt 로 바꾼다.</param>
    /// <remarks>
    ///   주의: <c>editor.fontSize</c> 는 <b>px</b> 다(모나코 시절 값). 편집기의 <c>Fonts.Text.Size</c> 는
    ///   <b>pt</b> 라 그대로 쓰면 96DPI 에서 약 1.33배 커진다 — <c>pt = px × 72/96</c> 으로 바꾼다.
    ///   이 변환도 파생 셋이 각자 적고 있었다.
    /// </remarks>
    /// <remarks>
    ///   주의: <b>고정폭인지 <u>여기서</u> 검사한다.</b> 파생 셋이 각자
    ///   <c>TAppConfig.Default 'editor.fontFamily'</c> 를 읽고 <c>Cascadia Code</c>→<c>Consolas</c>
    ///   폴백을 적고 있었는데, 셋 다 「깔려 있나」만 보고 <b>고정폭인지는 보지 않았다</b> —
    ///   설정에 <c>Segoe UI</c> 가 적히면 그대로 물렸고, 그러면 긴 줄의 40~50%가 가로
    ///   스크롤로도 닿지 않는다(실측 2026-09-15 · <see cref="FixedPitchFont"/>).
    ///   주의: <b>막지 않고 되돌린다</b> — 가변폭이 오면 폴백 글꼴로 내리고 로그에 남긴다.
    ///     사용자가 고른 것을 조용히 버리지도, 깨진 채로 두지도 않는다.
    /// </remarks>
    procedure ApplyEditorFont(const ASizePt: Integer = 0); virtual;
    /// <summary>강조 정의와 그 색 파일을 짝으로 읽는다.</summary>
    /// <param name="AName">정의 이름(확장자 없이). 빈 문자열이면 아무 일도 하지 않는다.</param>
    /// <returns>정의를 읽었으면 True. 색 파일은 없어도 True 다(테마가 대신한다).</returns>
    /// <remarks>
    ///   주의: <c>&lt;data&gt;\editor\highlighters\&lt;이름&gt;.json</c> 과 같은 이름의
    ///   <c>colors\</c> 짝을 읽는다 — 파생 셋이 이 조립을 각자 적고 있었다.
    ///   주의: <b>색 파일이 없으면 그대로 둔다</b> — <see cref="ApplyThemeFromSCTheme"/> 가 이미
    ///   칠해 둔 것을 지우면 화면이 기본색으로 돌아간다.
    /// </remarks>
    function LoadHighlighter(const AName: string): Boolean; virtual;
    /// <summary>
    ///   IThemeObserver 구현(TCustomControl 조상에서 상속) override.
    ///   전역 테마(Vcl.Themes)가 변경되면 즉시 크로마를 재적용한다.
    /// </summary>
    procedure ThemeChanged; override;

    // ---- IAccessibleControl (UI Automation) ----
    // 다른 SC 컨트롤 66개가 이미 구현하는 인터페이스인데 에디터만 빠져 있어, 자동화 도구에
    // 문서 내용·읽기전용 여부가 노출되지 않았다. 역할은 urDocument(코드 문서).
    /// <summary>UIA 역할 — 코드 문서이므로 <c>urDocument</c>.</summary>
    function  UIARole: TUIARole;
    /// <summary>UIA Name — Hint 가 있으면 Hint, 없으면 컴포넌트 Name.</summary>
    function  UIAName: string;
    /// <summary>UIA Value — 편집 중인 전체 텍스트.</summary>
    function  UIAValue: string;
    /// <summary>지원 패턴 — 값 읽기/쓰기, 텍스트, 스크롤.</summary>
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    /// <summary>읽기 전용 여부 — 에디터의 ReadOnly 를 그대로 노출.</summary>
    function  UIAReadOnly: Boolean;
    /// <summary>UIA 로 전체 텍스트를 교체한다(읽기 전용이면 무시).</summary>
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
    function LineGlyphIndex(const ALine: Integer): Integer;
    function LineGlyphAt(const X, Y: Integer): Integer;
    function UpdateGlyphHint(const X, Y: Integer): Boolean;
    procedure SetLineGlyphs(const AGlyphs: TArray<TEditorLineGlyph>);
    function RunMarkIndex(const ALine: Integer): Integer;
    function LineNoteIndex(const ALine: Integer): Integer;
    function LineNoteAt(const X, Y: Integer): Integer;
    function UpdateRunMarkHint(const X, Y: Integer): Boolean;
    procedure PaintRunMark(const AMark: TEditorRunMark; const ARect: TRect);
    procedure SetRunMarks(const AMarks: TArray<TEditorRunMark>);
    procedure SetLineNotes(const ANotes: TArray<TEditorLineNote>);
    procedure SetOverviewMarks(const AMarks: TArray<TEditorOverviewMark>);

    // ---- Markers ----
    procedure SetMarkers(const AMarkers: TArray<TEditorMarker>);
    /// <summary>캐럿 자리에 걸친 문제들의 빠른 수정을 모은다.</summary>
    /// <param name="ALine">줄(0부터 — <c>TextPosition.Line</c>).</param>
    /// <param name="AChar">칸(1부터 — <c>TextPosition.Char</c>). 문제 범위의 바로 뒤 칸도 받는다(방금 친 낱말 끝).</param>
    /// <returns>수정들. 없으면 빈 배열.</returns>
    function  MarkerFixesAt(const ALine, AChar: Integer): TArray<TEditorMarkerFix>;
    /// <summary>그 줄(0부터)에 걸린 문제들의 빠른 수정 — 칸은 보지 않는다(거터 전구).</summary>
    function  LineMarkerFixes(const ALine: Integer): TArray<TEditorMarkerFix>;
    /// <summary>빠른 수정 하나를 적용한다 — 실행 취소 한 번으로 되돌릴 수 있다.</summary>
    /// <param name="AFix">적용할 수정. 범위가 문서 밖이면 아무것도 하지 않는다.</param>
    procedure ApplyMarkerFix(const AFix: TEditorMarkerFix);
    procedure ClearMarkers;

    // ---- 린트 ----
    /// <summary>지금 곧바로 린트를 건다(저장할 때처럼 <b>기다릴 수 없는</b> 자리).</summary>
    /// <remarks>주의: 디바운스를 지나지 않는다. 검사 자체는 여전히 워커에서 돌고 결과만 돌아온다.</remarks>
    procedure Lint;
    /// <summary>린트 결과를 지운다 — 훅을 떼거나 문서를 닫을 때.</summary>
    procedure ClearLint;
    /// <summary>다음(또는 이전) 문제로 커서를 옮긴다.</summary>
    /// <param name="AForward">앞으로 갈 것인가. False 면 뒤로.</param>
    /// <returns>옮겼으면 True. 문제가 하나도 없으면 False.</returns>
    /// <remarks>
    ///   주의: <b>끝에서 되돌아 감는다</b>(wrap). 마지막 문제에서 한 번 더 누르면 첫 문제로 간다 —
    ///   그러지 않으면 「더 없다」와 「키가 안 먹는다」를 구별할 수 없다.
    ///   주의: <b>같은 자리의 마커는 하나로 센다</b> — 한 자리에 규칙이 둘 걸렸다고 두 번 눌러야
    ///     넘어가면 세는 사람만 헷갈린다.
    /// </remarks>
    function  GoToNextIssue(AForward: Boolean = True): Boolean;
    /// <summary>지금 들고 있는 문제의 개수(마커 자리 기준).</summary>
    function  IssueCount: Integer;
    /// <summary>지금 들고 있는 문제들 — 줄·칸 차례로.</summary>
    /// <remarks>
    ///   주의: <b>목록 패널이 스스로 모아 두지 않게 한다.</b> 편집기가 이미 마커를 들고 있으므로
    ///   바깥에서 또 한 벌을 쌓으면 <b>둘이 어긋나는 날</b>이 온다(되돌리기로 줄이 바뀔 때 특히).
    ///   물어보는 편이 늘 맞다.
    ///   주의: 한 마커가 여러 줄에 걸치면 <c>SetMarkers</c> 가 줄마다 등록해 두었으므로, 여기서는
    ///     <b>시작 줄에 선 것만</b> 낸다 — 그러지 않으면 같은 문제가 여러 번 목록에 선다.
    /// </remarks>
    function  Issues: TArray<TEditorMarker>;
    /// <summary>린트 한 판. <c>nil</c> 이면 린트를 하지 않는다(기본).</summary>
    /// <remarks>
    ///   주의: <b>이것이 베이스의 전부다.</b> 편집기는 규칙을 하나도 모르고, 무엇을 문제로 볼지는
    ///   꽂는 쪽이 정한다 — 마크다운 편집기는 마크다운 규칙을, 코드 편집기는 그 언어의 규칙을.
    ///   주의: 규칙이 여럿이고 이름·설정이 붙으면 <c>TextEditor.SCLint</c> 의 <c>ILinter</c> 와
    ///     <c>AttachLinter</c> 로 한 겹 올린다. <b>편집기는 그 유닛을 모른다</b> —
    ///     아는 쪽이 늘 그쪽이라야 유닛이 순환하지 않는다.
    ///   주의: <b>워커 스레드에서 불린다</b> — 자세한 것은 <see cref="TLintProc"/>.
    /// </remarks>
    property OnLint: TLintProc read FOnLint write FOnLint;
    /// <summary>찾기 창을 띄운다(처음이면 만든다).</summary>
    /// <param name="AMode">찾기만 보일지, 바꾸기까지 보일지.</param>
    /// <param name="AInitialText">찾을 칸에 미리 적을 글자. 비우면 <b>지금 고른 글</b>을 쓴다.</param>
    /// <remarks>
    ///   주의: <b>모덜리스다</b> — 곧바로 돌아온다. 창은 편집기가 들고 있다가 함께 버린다.
    ///   주의: <b>닫아도 버리지 않는다</b> — 다시 열면 찾던 말과 옵션이 그대로 있어야 한다.
    ///   주의: 한 줄로 쓸 수 있는 것이 이 메서드를 둔 까닭이다: 앱이 컨트롤러와 창을 손수
    ///     만들어 엮지 않아도 <c>Ctrl+F</c> 에 이것만 걸면 찾기가 선다.
    /// </remarks>
    procedure ShowFindDialog(AMode: TFindDialogMode = sfmReplace;
      const AInitialText: string = '');
    /// <summary>보기 명령을 할 수 있는가(IViewTarget).</summary>
    function  CanView(ACommand: TViewCommand): Boolean;
    /// <summary>보기 명령을 수행한다(IViewTarget).</summary>
    procedure ExecuteView(ACommand: TViewCommand);
    /// <summary>찾기 명령을 할 수 있는가(IFindTarget).</summary>
    function  CanFind(ACommand: TFindCommand): Boolean;
    /// <summary>찾기 명령을 수행한다(IFindTarget).</summary>
    procedure ExecuteFind(ACommand: TFindCommand);
    // IEditTarget·IUndoTarget — 표준 편집 액션(TEditAction)이 이 편집기에도 닿게 한다.
    //   주의: CanUndo·CanRedo·CanPaste 는 조상의 프로퍼티라 계약 메서드를 다른 이름으로 잇는다.
    function  IEditTarget.CanPaste = EditCanPaste;
    function  IUndoTarget.CanUndo = EditCanUndo;
    function  IUndoTarget.CanRedo = EditCanRedo;
    /// <summary>선택이 있고 읽기 전용이 아니면 True.</summary>
    function  CanCut: Boolean;
    /// <summary>선택이 있으면 True.</summary>
    function  CanCopy: Boolean;
    /// <summary>읽기 전용이 아니고 붙여넣을 것이 있으면 True.</summary>
    function  EditCanPaste: Boolean;
    /// <summary>선택이 있고 읽기 전용이 아니면 True.</summary>
    function  CanDelete: Boolean;
    /// <summary>글이 있으면 True.</summary>
    function  CanSelectAll: Boolean;
    /// <summary>선택을 잘라낸다.</summary>
    procedure EditCut;
    /// <summary>선택을 복사한다.</summary>
    procedure EditCopy;
    /// <summary>붙여넣는다.</summary>
    procedure EditPaste;
    /// <summary>선택을 지운다.</summary>
    procedure EditDelete;
    /// <summary>전체를 선택한다.</summary>
    procedure EditSelectAll;
    /// <summary>되돌릴 편집이 있으면 True.</summary>
    function  EditCanUndo: Boolean;
    /// <summary>다시 실행할 편집이 있으면 True.</summary>
    function  EditCanRedo: Boolean;
    /// <summary>마지막 편집을 되돌린다.</summary>
    procedure EditUndo;
    /// <summary>되돌린 편집을 다시 실행한다.</summary>
    procedure EditRedo;

    /// <summary>찾기의 상태와 동작. 처음 읽을 때 만들어진다.</summary>
    /// <remarks>주의: 막대·사이드바처럼 <b>제 화면</b>을 쓰는 앱은 창을 띄우지 않고 이것만 쓴다.</remarks>
    property FindController: TEditorFindController read GetFindController;
    /// <summary>어떤 종류의 찾기 창을 만들 것인가. 기본은 내장 <c>TEditorFindDialog</c>.</summary>
    /// <remarks>
    ///   주의: <b>창을 만들기 <u>전에</u> 넣어야 한다</b> — 이미 만든 창은 그대로 쓰인다(닫아도
    ///   살려 두므로). 보통은 편집기를 만든 직후에 한 번 넣는다.
    /// </remarks>
    property FindDialogClass: TEditorFindDialogClass read FFindDialogClass write FFindDialogClass;

    /// <summary>완성 후보를 짓는 훅. <c>nil</c> 이면 편집기의 기본 동작만 돈다.</summary>
    /// <remarks>
    ///   주의: <b>손으로 꽂지 말고 <c>AttachCompletion</c>(<c>TextEditor.SCComplete</c>)을 쓴다</b> —
    ///   자리 판정과 「목록을 내가 짓는다」의 함정 셋이 거기 한 곳에 모여 있다.
    ///   주의: <b>워커가 아니라 메인 스레드</b>다(<see cref="TCompleteProc"/>).
    /// </remarks>
    property OnComplete: TCompleteProc read FOnComplete write FOnComplete;
    /// <summary>린트를 돌릴 것인가. 기본 True — 훅이 없으면 어차피 아무 일도 없다.</summary>
    property LintEnabled: Boolean read FLintEnabled write FLintEnabled;
    /// <summary>거터(표시 칸)에 문제 표식을 그릴 것인가. 기본 True.</summary>
    /// <remarks>
    ///   주의: 밑줄은 <b>그 자리</b>를 말하고 거터 표식은 <b>그 줄</b>을 말한다 — 접혀 있거나
    ///   가로로 밀려 밑줄이 화면 밖일 때도 거터는 남는다. 그래서 둘 다 둔다.
    ///   주의: 표시 칸이 꺼져 있으면(<c>LeftMargin.MarksPanel</c>) 이 값과 무관하게 그려지지 않는다 —
    ///     그릴 자리가 없기 때문이다.
    /// </remarks>
    property GutterIssueIcons: Boolean read FGutterIssueIcons write SetGutterIssueIcons;
    /// <summary>캐럿이 있는 줄의 문제를 <b>줄 끝에 글로</b> 보여 준다(기본 켬).</summary>
    /// <remarks>
    ///   주의: <b>캐럿 줄만이다</b> — VS Code 의 Error Lens 확장은 모든 줄에 붙이는데, 그것은
    ///   코드에 맞는 방식이고 <b>산문에서는 글을 읽을 수 없게</b> 만든다. 여기서는 읽을 때
    ///   물결만 보이고, 고치러 그 줄로 가면 까닭이 저절로 나온다.
    ///   <para>주의: 마우스를 올릴 필요가 없다는 것이 요점이다 — 호버는 보조 수단으로 남는다.</para>
    /// </remarks>
    property IssueInlineMessage: Boolean read FIssueInlineMessage write SetIssueInlineMessage;
    /// <summary>문제 목록이 바뀌었다 — 검사가 끝났거나 지워졌을 때.</summary>
    /// <remarks>주의: 목록 패널·상태표시줄이 이것으로 다시 그린다. <b>메인 스레드에서</b> 온다.</remarks>
    property OnIssuesChanged: TNotifyEvent read FOnIssuesChanged write FOnIssuesChanged;

    /// <summary>그 자리가 변경 줄 띠 위인가 — 맞으면 <see cref="LineChanges"/> 의 차례, 아니면 -1.</summary>
    /// <param name="X">클라이언트 X.</param>
    /// <param name="Y">클라이언트 Y.</param>
    /// <remarks>주의: 띠는 3px 남짓이라 맞히기는 그보다 넓게 받는다. 한 번이라도 그린 뒤에만 맞는다(자리는 그릴 때 정한다).</remarks>
    function  LineChangeAt(const X, Y: Integer): Integer;
    /// <summary>여백의 변경 줄 표시 — 추가(초록 띠)·수정(파랑 띠)·삭제(줄 사이 빨간 쐐기).</summary>
    /// <remarks>
    ///   주의: <b>밀어 넣는 값이다</b> — 글이 바뀌어도 편집기가 스스로 다시 셈하지 않는다. 비교 기준을 아는 쪽(호스트)이
    ///   고친 뒤 다시 넣는다. 그 사이 줄이 밀린 표시가 잠깐 보일 수 있다.
    ///   주의: 빈 배열을 넣으면 지운다.
    /// </remarks>
    property LineChanges: TLineChanges read FLineChanges write SetLineChanges;
    /// <summary>변경 줄 띠를 눌렀다. 주의: 편집기의 누름 처리(캐럿 옮기기)는 건너뛴다 — 메뉴는 누름이 끝난 뒤에 띄울 것.</summary>
    property OnLineChangeClick: TLineChangeClickEvent read FOnLineChangeClick write FOnLineChangeClick;
    /// <summary>변경 줄 띠 위의 툴팁 글을 묻는다.</summary>
    property OnLineChangeHint: TLineChangeHintEvent read FOnLineChangeHint write FOnLineChangeHint;
    /// <summary>호스트의 줄 끝 글(<see cref="OnLineEndText"/>)을 눌렀다. 주의: 편집기의 누름 처리는 건너뛴다.</summary>
    property OnLineEndClick: TLineEndClickEvent read FOnLineEndClick write FOnLineEndClick;
    /// <summary>거터 전구를 눌렀다 — 있으면 캐럿 줄에 빠른 수정이 있을 때 전구를 그린다.</summary>
    property OnLightBulbClick: TNotifyEvent read FOnLightBulbClick write FOnLightBulbClick;
    /// <summary>문제 툴팁 끝의 빠른 수정 안내 — 비면 기본(SQuickFixHint). 호스트의 단축키를 적는다.</summary>
    property QuickFixHint: string read FQuickFixHint write FQuickFixHint;
    /// <summary>거터 표시 칸의 줄 표식(재정의 표시). 문제 점이 있는 줄에서는 점이 이긴다. 빈 배열이면 지운다.</summary>
    property LineGlyphs: TArray<TEditorLineGlyph> read FLineGlyphs write SetLineGlyphs;
    /// <summary>스크롤 막대에 찍을 호스트 표식(문제 표식 밑에). 빈 배열이면 지운다.</summary>
    property OverviewMarks: TArray<TEditorOverviewMark> read FOverviewMarks write SetOverviewMarks;
    /// <summary>줄 표식을 눌렀다. 주의: 편집기의 누름 처리는 건너뛴다.</summary>
    property OnLineGlyphClick: TLineGlyphClickEvent read FOnLineGlyphClick write FOnLineGlyphClick;
    /// <summary>실행 표시(시험) — <b>줄 차례</b>로, 한 줄에 하나. 표시 칸의 오른쪽 반이라 문제 점·전구·재정의 표시와
    ///   함께 보인다. 줄이 늘거나 줄면 따라 옮긴다. 빈 배열이면 지운다.</summary>
    property RunMarks: TArray<TEditorRunMark> read FRunMarks write SetRunMarks;
    /// <summary>실행 표시를 눌렀다. 주의: 편집기의 누름 처리는 건너뛴다.</summary>
    property OnRunMarkClick: TLineGlyphClickEvent read FOnRunMarkClick write FOnRunMarkClick;
    /// <summary>그 자리의 실행 표시가 있는 줄(0부터), 없으면 -1. 책갈피에 덮인 것은 없는 것이다.</summary>
    function RunMarkAt(const X, Y: Integer): Integer;
    /// <summary>줄 끝의 결과 글 — <b>줄 차례</b>로, 한 줄에 하나.</summary>
    property LineNotes: TArray<TEditorLineNote> read FLineNotes write SetLineNotes;
    property OnLineNoteClick: TLineEndClickEvent read FOnLineNoteClick write FOnLineNoteClick;
    /// <summary>글을 고쳤다: 실행 표시와 결과 글을 모두 옛 것으로(흐리게).</summary>
    procedure AgeRunMarks;
    /// <summary>줄 끝에 흐린 글로 붙일 말을 묻는다(blame 따위).</summary>
    /// <remarks>
    ///   주의: <b>문제 표시가 이긴다</b> — 그 줄에 줄 끝 문제 글이 있으면 묻지 않는다. 고칠 것이 먼저다.
    ///   주의: 그리는 줄마다 묻는다 — 싸게 답할 것. 산문 편집기라면 캐럿 줄만 답하는 것을 권한다(<see cref="IssueInlineMessage"/>).
    /// </remarks>
    property OnLineEndText: TLineEndTextEvent read FOnLineEndText write FOnLineEndText;

    /// <summary>테마가 바뀌어 <b>강조 색표를 다시 지은 직후</b> 발생합니다.</summary>
    /// <remarks>
    ///   주의: <b>호스트가 넣어 둔 요소 색은 이때 <u>사라진 상태</u>입니다</b> —
    ///   <c>Highlighter.Colors.AddElements</c> 가 표를 비우고 <b>아는 이름만</b> 다시 담기
    ///   때문입니다. 앱이 직접 채워 넣은 요소(문서 문법의 색 따위)가 있으면 이 이벤트에서
    ///   <b>다시 넣어야</b> 합니다. 그러지 않으면 테마를 바꾼 순간 그 색들이 조용히 없어집니다.
    ///   <para>주의: 앱의 테마 훅에서 다시 칠하는 것으로는 부족합니다 — 관찰자 순서에 따라 그쪽이
    ///   <b>먼저</b> 돌면 곧바로 다시 지워집니다.</para>
    /// </remarks>
    property OnColorsRebuilt: TNotifyEvent read FOnColorsRebuilt write FOnColorsRebuilt;
    /// <summary>마우스가 머문 자리에 띄울 말을 묻는다 — 문제 표시(마커)가 없는 자리에서만 불린다.</summary>
    /// <remarks>주의: 「뜰까」(<c>AProbe = True</c>, 마우스가 움직일 때마다)와 「무엇이 뜰까」(<c>False</c>, 띄울 때 한 번)로
    ///   나뉘어 온다 — 앞의 것에서는 싼 판정만 하십시오.</remarks>
    property OnHoverInfo: TEditorHoverEvent read FOnHoverInfo write FOnHoverInfo;
    // ---- Decorations ----
    function  AddDecoration(const AStartLine, AStartCol, AEndLine, AEndCol: Integer;
      const AClassName: string; const AOptionsJson: string = ''): Integer;
    procedure RemoveDecoration(const AId: Integer);
    procedure ClearDecorations;

    // ---- 링크(Ctrl+hover) 밑줄 ----
    /// <summary>
    ///   지정 구간(0-based 줄, 1-based [AStartChar, AEndChar) 문자 범위)에 하이퍼링크식
    ///   직선 밑줄을 표시한다. Ctrl+hover 로 열 수 있는 참조(예: require 경로)를 강조하는 용도.
    ///   같은 구간이면 재그리지 않는다.
    /// </summary>
    procedure SetLinkHighlight(const ALine0, AStartChar, AEndChar: Integer);
    /// <summary>링크 밑줄 강조를 제거한다.</summary>
    procedure ClearLinkHighlight;

    /// <summary>
    ///   특수 주석 색상 강조("Better Comments" 스타일). 켜면 줄 주석의 접두 마커에 따라
    ///   색을 달리한다: <c>// !</c> 빨강, <c>// ?</c> 파랑, <c>// *</c> 초록,
    ///   <c>// TODO/FIXME/HACK/NOTE/BUG</c> 주황, <c>// //</c>(주석 처리된 코드) 취소선+흐림.
    ///   일반 주석은 그대로. 기본 False(opt-in).
    /// </summary>
    property PrettyComments: Boolean read FPrettyComments write FPrettyComments;

    // ---- Language registration ----
    /// <summary>
    ///   Monarch JSON を TTextEditor ハイライタ JSON に変換してロードする.
    ///   ConvertMonarch (Phase 1) を利用.
    /// </summary>
    procedure RegisterLanguage(const ALangId, AMonarchJson: string);
    /// <summary>テーマ JSON をロードする. 一時ファイル経由.</summary>
    procedure RegisterTheme(const AId, AJson: string);
    /// <summary>
    ///   スニペット JSON をパースして CompletionProposal.Snippets に追加する.
    ///   VSCode 形式: { "name": { "prefix": "kw", "body": ["line1"] } }
    ///   パース失敗時は無視する.
    /// </summary>
    procedure RegisterSnippets(const ALangId, ASnippetsJson: string);

    // ---- Events ----
    /// <summary>
    ///   ネイティブエディタは生成直後に即 ready となる.
    ///   Loaded/AfterConstruction 後に一度だけ発火するか,
    ///   フォーム側で MarkReady を呼ぶことでも発火できる.
    /// </summary>
    procedure MarkReady;

    property FontSize: Integer read GetFontSize write SetFontSize;
    // ---- Keyboard macro (record / playback) — SCEditor 매크로 기능 이식 ----
    /// <summary>기록 중이면 중지, 아니면 키 동작 기록 시작 (토글).</summary>
    procedure MacroRecordToggle;
    /// <summary>기록된 키 동작을 재생.</summary>
    procedure MacroPlay;
    /// <summary>기록/재생을 중지.</summary>
    procedure MacroStop;
    /// <summary>현재 매크로 상태(msStopped/msRecording/msPlaying/msPaused).</summary>
    function  MacroState: TTextEditorMacroState;
    /// <summary>기록된 이벤트가 없으면 True.</summary>
    function  MacroIsEmpty: Boolean;
    /// <summary>매크로를 파일로 저장.</summary>
    procedure MacroSaveToFile(const AFileName: string);
    /// <summary>파일에서 매크로를 불러옴.</summary>
    procedure MacroLoadFromFile(const AFileName: string);
    /// <summary>슬롯(번호)별 매크로 저장 — 실행파일 폴더의 macro_slot_N.tmac.</summary>
    procedure MacroSaveSlot(const ASlot: Integer);
    /// <summary>슬롯(번호)에서 매크로 불러오기. 파일 없으면 무시.</summary>
    procedure MacroLoadSlot(const ASlot: Integer);

    // ---- Bookmarks (슬롯별 토글/이동) ----
    /// <summary>지정 슬롯의 북마크를 토글(현재 위치에 설정/해제). 네이티브 ToggleBookmark(ASlot) 위임.</summary>
    procedure ToggleBookmarkSlot(const ASlot: Integer);
    /// <summary>지정 슬롯의 북마크 위치로 이동. 네이티브 GoToBookmark(ASlot) 위임.</summary>
    procedure GoToBookmarkSlot(const ASlot: Integer);

    property MinimapVisible: Boolean read GetMinimapVisible write SetMinimapVisible;
    property WordWrapActive: Boolean read GetWordWrapActive write SetWordWrapActive;

    /// <summary>
    ///   내장 테마 컨텍스트 메뉴 사용 여부. True 이고 외부 VCL PopupMenu 가 지정되지 않았을 때,
    ///   우클릭 또는 메뉴 키에 기본 편집 메뉴(실행 취소·다시 실행·잘라내기·복사·붙여넣기·삭제·
    ///   모두 선택)를 SC 테마로 표시합니다. 항목의 활성/비활성은 편집기 상태에 따라 자동 갱신됩니다.
    ///   기본값 False(무회귀 — 기존 소비자는 그대로 VCL PopupMenu 를 사용).
    /// </summary>
    property UseInternalPopupMenu: Boolean read FUseInternalPopupMenu write FUseInternalPopupMenu default False;
    /// <summary>
    ///   내장 메뉴 표시 시 기본 편집 항목을 포함할지. False 면 <see cref="OnContextMenu"/> 에서
    ///   추가한 항목만 표시됩니다(코드에서 AMenu.Clear 를 부르지 않고도 "내 항목만" 구성 가능). 기본값 True.
    /// </summary>
    property IncludeDefaultItems: Boolean read FIncludeDefaultItems write FIncludeDefaultItems default True;
    property OnReady: TNotifyEvent read FOnReady write FOnReady;
    property OnCursorChange: TEditorCursorChangeEvent read FOnCursorChange write FOnCursorChange;
    /// <summary>
    ///   내장 컨텍스트 메뉴를 커스터마이즈하는 이벤트. 메뉴 표시 직전(기본 항목이 채워진 뒤)
    ///   호출됩니다. 항목 추가·완전 대체·억제가 모두 가능합니다. <see cref="TEditorContextMenuEvent"/> 참조.
    /// </summary>
    property OnContextMenu: TEditorContextMenuEvent read FOnContextMenu write FOnContextMenu;
  published
    /// <summary>편집기의 글 — 폼 디자이너에서 넣은 글이 .dfm 에 실린다.</summary>
    /// <remarks>
    ///   .dfm 에는 <c>TMemo.Lines</c> 와 같은 꼴(<c>Lines.Strings = (...)</c>)로 쓴다. 비어 있으면 쓰지 않는다.
    ///   주의: 대입하면 글만 옮긴다(<see cref="TCustomTextEditor.Text"/> 와 같다) — 줄 상태·접기는 옮기지 않는다.
    /// </remarks>
    property Lines: TTextEditorLines read GetEditorLines write SetEditorLines;
    property Border stored IsBorderStored;
    property CodeFolding stored IsCodeFoldingStored;
    property CompletionProposal stored IsCompletionProposalStored;
    property LeftMargin stored IsLeftMarginStored;
    property MatchingPairs stored IsMatchingPairsStored;
    property RightMargin stored IsRightMarginStored;
    property Selection stored IsSelectionStored;
    property Tabs stored IsTabsStored;
  end;

resourcestring
  STextEditorCodeEditorIncludedHighlighterNotFound = '포함 강조 정의를 찾지 못했습니다: %s';
  STextEditorCodeEditorHighlighterNotFound = '강조 정의를 찾지 못했습니다: %s (HighlighterDir 로 폴더를 지정하십시오)';
  STextEditorCodeEditorFontNotMonospaceFormat = '「%s」는 고정폭이 아니라 코드 편집기에 맞지 않습니다 — 「%s」로 바꿉니다.';
  STextEditorCodeEditorHighlighterFileMissing = '강조 정의 파일이 없습니다: %s';
  STextEditorCodeEditorHighlighterReadFailed = '강조 정의를 읽지 못했습니다: %s (%s: %s)';
  STextEditorCodeEditorMarkerMessagesForLine = '<b>%d행</b><br>';
  SQuickFixHint = '빠른 수정: Ctrl+.';

implementation

{$REGION 'uses'}
uses
  System.Math,      { Max · Min — 마지막 편집 자리를 문서 범위 안으로 가둔다 }
  Vcl.WinForms,        { Screen.Fonts — 글꼴이 깔려 있나 }
  Vcl.Color,          { BlendColor — 변경 표시 띠 색을 누그러뜨린다 }
  System.AppInfo,        { TAppInfo.Paths.Resources — data\editor\… }
  System.Json,
  System.JsonHelpers,
  System.Lang,
  System.Log,
  System.Settings,       { editor.fontFamily — 파생 셋이 각자 읽던 자리 }
  Vcl.Themes,
  Vcl.TextEditor.Highlighter.Colors,
  Vcl.ControlEvents;
{$ENDREGION}

// ---------------------------------------------------------------------------
// className → background color mapping
// 簡略マッピング。unknown は light gray.
// ---------------------------------------------------------------------------
function TCodeEditor.ClassNameToColor(const AClassName: string): TColor;
begin
  if SameText(AClassName, 'error-line') then
    Result := $00CCE0FF  // pale red (BGR)
  else
  if SameText(AClassName, 'highlight') then
    Result := $0000FFFF  // yellow
  else
  if SameText(AClassName, 'current-line') then
    Result := $00FFE8CC  // light blue
  else
  // 디버거 줄 강조(델파이 IDE 스타일 — 줄 전체 밴드). 다크/라이트 양쪽에서 읽히는 밴드색.
  if SameText(AClassName, 'breakpoint-line') then
    Result := $001E1E82  // 진한 빨강 밴드 = 브레이크포인트 줄 (RGB 130,30,30)
  else
  if SameText(AClassName, 'exec-line') then
    Result := $00784623  // 파랑 밴드 = 현재 실행 줄 (RGB 35,70,120)
  else
    Result := $00E0E0E0; // light gray
end;

// ---------------------------------------------------------------------------
// IInterface — no-ref for VCL component (owned by parent/owner)
// ---------------------------------------------------------------------------
function TCodeEditor._AddRef: Integer;
begin
  Result := -1;
end;

function TCodeEditor._Release: Integer;
begin
  Result := -1;
end;

// ---------------------------------------------------------------------------
// constructor / destructor
// ---------------------------------------------------------------------------
constructor TCodeEditor.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FMarkers     := TDictionary<Integer, TList<TEditorMarker>>.Create;

  { -1 = 「지금 아무 표식도 가리키지 않는다」. 0 은 첫 줄이라 뜻이 있는 값이다. }
  FOverviewHintLine := -1;
  FLineChangeHintIndex := -1;
  FLineEndHostLine := -1;
  FLineEndHitLine := -1;

  { 주의: 린트는 <b>훅이 꽂혔을 때만</b> 돈다 — 기본값이 켬이어도 아무 비용이 없다. }
  FLintEnabled := True;
  FLintAlive   := TAsync.NewAliveToken;
  FGutterIssueIcons := True;
  FBulbLine := -1;
  FGlyphHintLine := -1;
  FRunHintLine := -1;
  FPaintedNote := -1;
  FIssueInlineMessage := True;

  { 주의: 기본은 <b>내장 창</b>이다 — 앱이 아무것도 하지 않아도 찾기가 선다. }
  FFindDialogClass := TEditorFindDialog;
  FDecorations := TDictionary<Integer, TDecoration>.Create;
  FNextDecoId  := 1;
  FReady       := False;

  FLinkLine      := -1;   // 링크 밑줄 없음
  FLinkStartChar := 0;
  FLinkEndChar   := 0;

  FPrettyComments := False;   // opt-in

  // 내장 컨텍스트 메뉴 — 기본 비활성(opt-in), 활성 시 기본 편집 항목 포함.
  FUseInternalPopupMenu := False;
  FIncludeDefaultItems  := True;

  // 우측 마진 컬럼 가이드(수직선)는 SC 에디터에서 기본 숨김. 필요 시 RightMargin.Visible := True.
  RightMargin.Visible := False;

  // 짝 괄호는 캐럿이 괄호 <b>바로 뒤</b>에 있어도 강조한다 — 괄호를 막 닫은 순간이 짝을 확인하고
  // 싶은 때인데, 엔진 기본은 캐럿이 괄호 앞에 있을 때만 칠했다.
  MatchingPairs.SetOption(mpoHighlightAfterToken, True);

  FMacro :=TTextEditorMacroRecorder.Create(Self); // 키 동작 기록/재생
  FMacro.Editor := Self; // 커맨드 후킹 설치(필수). RecordMacro 만으로는 후킹이 안 됨.

  // hook events (chain via stored originals if already assigned externally)
  FOrigOnCustomTokenAttribute := OnCustomTokenAttribute;
  FOrigOnCustomLineColors     := OnCustomLineColors;
  FOrigOnCaretChanged         := OnCaretChanged;

  OnCustomTokenAttribute := HandleCustomTokenAttribute;
  OnCustomLineColors     := HandleCustomLineColors;
  OnCaretChanged         := HandleCaretChanged;

  { 주의: <b>포함 강조 정의를 열어 주는 자리</b>(MultiHighlighter). 조상은 이 콜백이 없으면
    <c>CreateHighlighterStream</c> 이 <b>nil 을 돌려주고</b>, 임포터는 그것을 조용히 건너뛴다 —
    JSON 에 <c>"File"</c> 을 적어도 <b>아무 일도 일어나지 않는다</b>(오류도 없다).
    주의: 파일을 찾는 규칙은 <c>SetLanguage</c> 와 같다(<c>FindHighlighterFile</c>) — 두 경로가
    갈리면 「본체는 찾는데 포함이 안 되는」 상태가 생긴다. }
  if not Assigned(OnCreateHighlighterStream) then
  begin
    OnCreateHighlighterStream := HandleCreateHighlighterStream;
  end;

  // JSON 컬러 파일 없이도 다크/라이트가 정상 구동되도록 Vcl.Themes 토큰으로 크로마를 1회 적용.
  // (관찰자 등록/해제는 조상 TCustomControl.Create/Destroy 가 이미 수행 — 여기서 중복 등록하지 않는다)
  ApplyThemeFromSCTheme;
end;

destructor TCodeEditor.Destroy;
begin
  { 주의: <b>가장 먼저 표식을 내린다.</b> 돌고 있는 린트 워커가 끝나면 메인 스레드로 결과를 보내는데,
    그때 이 편집기는 이미 없을 수 있다 — 토큰이 죽어 있으면 그 콜백은 아무것도 만지지 않고 물러난다.
    주의: <c>FLintGeneration</c> 도 올려 둔다: 아직 돌고 있는 워커가 다음에 물어볼 때 곧바로 그만둔다. }
  Inc(FLintGeneration);

  if Assigned(FLintAlive) then
  begin
    FLintAlive.Alive := False;
  end;

  { 주의: <b>창을 먼저, 컨트롤러를 나중에</b> — 창이 컨트롤러의 <c>OnStatus</c> 를 잡고 있다.
    거꾸로 하면 사라진 컨트롤러를 창 소멸자가 만진다. }
  FreeAndNil(FFindDialog);
  FreeAndNil(FFindController);
  // 테마 관찰자 등록/해제는 조상 TCustomControl 이 Create/Destroy 에서 전담한다
  // (inherited 호출 시 UnregisterThemeObserver(Self) 가 수행됨 — 여기서 중복 해제하지 않는다).
  if Assigned(FMacro) then
  begin
    FMacro.Stop;
    FMacro.Free;
  end;

  { 주의: 생성자가 도중에 예외를 내면 아직 만들지 않은 필드로 여기 온다 — nil 이면 건너뛴다. }
  if Assigned(FMarkers) then
    for var LList in FMarkers.Values do
      LList.Free;

  FMarkers.Free;
  FDecorations.Free;
  FreeAndNil(FInternalPopup);
  inherited;
end;

procedure TCodeEditor.AssignEditorSettings(const ASource: TCustomTextEditor);
begin
  inherited AssignEditorSettings(ASource);

  if not (ASource is TCodeEditor) or (ASource = Self) then
  begin
    Exit;
  end;

  var LSource := TCodeEditor(ASource);

  FOnLint := LSource.FOnLint;
  FLintEnabled := LSource.FLintEnabled;
  FOnComplete := LSource.FOnComplete;
  FOnHoverInfo := LSource.FOnHoverInfo;
  FPrettyComments := LSource.FPrettyComments;
  FFindDialogClass := LSource.FFindDialogClass;
  FUseInternalPopupMenu := LSource.FUseInternalPopupMenu;
  FIncludeDefaultItems := LSource.FIncludeDefaultItems;
  GutterIssueIcons := LSource.GutterIssueIcons;
  IssueInlineMessage := LSource.IssueInlineMessage;
end;

// ---------------------------------------------------------------------------
// Loaded — fire OnReady once after streaming
// ---------------------------------------------------------------------------
procedure TCodeEditor.Loaded;
begin
  inherited;
  MarkReady;
end;

procedure TCodeEditor.SetName(const AValue: TComponentName);
begin
  var LText := Text;

  inherited;

  if (csDesigning in ComponentState) and (Text <> LText) then
  begin
    Text := LText;
  end;
end;

procedure TCodeEditor.AfterConstruction;
begin
  inherited;

  Colors.MarkDefaults;

  for var LIndex := Low(FPartDefaults) to High(FPartDefaults) do
  begin
    FPartDefaults[LIndex] := PartBytes(PartOf(LIndex));
  end;
end;

procedure TCodeEditor.ApplyThemeColors;
begin
  ApplyThemeFromSCTheme;
  Colors.MarkDefaults;
end;

function TCodeEditor.PartOf(const AIndex: Integer): TPersistent;
begin
  case AIndex of
    0:
      Result := Border;
    1:
      Result := CodeFolding;
    2:
      Result := CompletionProposal;
    3:
      Result := LeftMargin;
    4:
      Result := MatchingPairs;
    5:
      Result := RightMargin;
    6:
      Result := Selection;
    7:
      Result := Tabs;
  else
    Result := nil;
  end;
end;

function TCodeEditor.PartBytes(const APart: TPersistent): TBytes;
begin
  var LStream := TBytesStream.Create;
  try
    { 주의: Root 를 주어야 한다 — 하위 묶음의 이벤트(CodeFolding.OnChange 등)를 쓸지 가릴 때 그 이름을 Root 에서 찾는다. }
    var LWriter := TWriter.Create(LStream, 1024);
    try
      LWriter.Root := Self;
      LWriter.WriteProperties(APart);
      LWriter.WriteListEnd;
    finally
      LWriter.Free;
    end;
    Result := Copy(LStream.Bytes, 0, LStream.Size);
  finally
    LStream.Free;
  end;
end;

function TCodeEditor.IsPartStored(const AIndex: Integer): Boolean;
begin
  var LDefault := FPartDefaults[AIndex];
  if LDefault = nil then
  begin
    Exit(True);
  end;

  var LNow := PartBytes(PartOf(AIndex));
  Result := (Length(LNow) <> Length(LDefault)) or not CompareMem(@LNow[0], @LDefault[0], Length(LNow));
end;

function TCodeEditor.IsBorderStored: Boolean;
begin
  Result := IsPartStored(0);
end;

function TCodeEditor.IsCodeFoldingStored: Boolean;
begin
  Result := IsPartStored(1);
end;

function TCodeEditor.IsCompletionProposalStored: Boolean;
begin
  Result := IsPartStored(2);
end;

function TCodeEditor.IsLeftMarginStored: Boolean;
begin
  Result := IsPartStored(3);
end;

function TCodeEditor.IsMatchingPairsStored: Boolean;
begin
  Result := IsPartStored(4);
end;

function TCodeEditor.IsRightMarginStored: Boolean;
begin
  Result := IsPartStored(5);
end;

function TCodeEditor.IsSelectionStored: Boolean;
begin
  Result := IsPartStored(6);
end;

function TCodeEditor.IsTabsStored: Boolean;
begin
  Result := IsPartStored(7);
end;

function TCodeEditor.GetEditorLines: TTextEditorLines;
begin
  Result := inherited Lines;
end;

procedure TCodeEditor.SetEditorLines(const AValue: TTextEditorLines);
begin
  if Assigned(AValue) and (AValue <> inherited Lines) then
  begin
    Text := AValue.Text;
  end;
end;

// ---------------------------------------------------------------------------
// MarkReady
// ---------------------------------------------------------------------------
procedure TCodeEditor.MarkReady;
begin
  if not FReady then
  begin
    FReady := True;

    if Assigned(FOnReady) then
      FOnReady(Self);
  end;
end;

// ---------------------------------------------------------------------------
// 내장 컨텍스트 메뉴
// ---------------------------------------------------------------------------
procedure TCodeEditor.BuildDefaultContextItems(AMenu: TPopupMenu);
begin
  // 각 항목의 활성/비활성은 표시 직전 OnUpdate 훅으로 편집기 상태에서 갱신한다.
  AMenu.AddItem(SLangDef('texteditor.ctx.undo', '실행 취소(&U)'),
    procedure(Sender: TObject)
    begin
      DoUndo;
    end, 'Ctrl+Z').OnUpdate := MapEvent(AMenu,
    procedure(AItem: TMenuItem)
    begin
      AItem.Enabled := CanUndo;
    end);

  AMenu.AddItem(SLangDef('texteditor.ctx.redo', '다시 실행(&R)'),
    procedure(Sender: TObject)
    begin
      DoRedo;
    end, 'Ctrl+Y').OnUpdate := MapEvent(AMenu,
    procedure(AItem: TMenuItem)
    begin
      AItem.Enabled := CanRedo;
    end);

  AMenu.AddSeparator;

  AMenu.AddItem(SLangDef('texteditor.ctx.cut', '잘라내기(&T)'),
    procedure(Sender: TObject)
    begin
      CutToClipboard;
    end, 'Ctrl+X').OnUpdate := MapEvent(AMenu,
    procedure(AItem: TMenuItem)
    begin
      AItem.Enabled := SelectionAvailable;
    end);

  AMenu.AddItem(SLangDef('texteditor.ctx.copy', '복사(&C)'),
    procedure(Sender: TObject)
    begin
      CopyToClipboard;
    end, 'Ctrl+C').OnUpdate := MapEvent(AMenu,
    procedure(AItem: TMenuItem)
    begin
      AItem.Enabled := SelectionAvailable;
    end);

  AMenu.AddItem(SLangDef('texteditor.ctx.paste', '붙여넣기(&P)'),
    procedure(Sender: TObject)
    begin
      PasteFromClipboard;
    end, 'Ctrl+V').OnUpdate := MapEvent(AMenu,
    procedure(AItem: TMenuItem)
    begin
      AItem.Enabled := CanPaste;
    end);

  AMenu.AddItem(SLangDef('texteditor.ctx.delete', '삭제(&D)'),
    procedure(Sender: TObject)
    begin
      DeleteSelection;
    end, 'Del').OnUpdate := MapEvent(AMenu,
    procedure(AItem: TMenuItem)
    begin
      AItem.Enabled := SelectionAvailable;
    end);

  AMenu.AddSeparator;

  AMenu.AddItem(SLangDef('texteditor.ctx.selectall', '모두 선택(&A)'),
    procedure(Sender: TObject)
    begin
      SelectAll;
    end, 'Ctrl+A');
end;

procedure TCodeEditor.ShowInternalContextMenu(const AScreenX, AScreenY: Integer);
begin
  if not Assigned(FInternalPopup) then
  begin
    FInternalPopup := TPopupMenu.Create(Self);
  end;

  // 매 표시 시 재구성 — 기본 항목(옵션) 후 소비자 이벤트로 추가/대체/억제.
  FInternalPopup.Clear;

  if FIncludeDefaultItems then
  begin
    BuildDefaultContextItems(FInternalPopup);
  end;

  var LHandled := False;
  if Assigned(FOnContextMenu) then
  begin
    FOnContextMenu(Self, FInternalPopup, Point(AScreenX, AScreenY), LHandled);
  end;

  if LHandled then
  begin
    Exit;
  end;

  if FInternalPopup.Items.Count = 0 then
  begin
    Exit;
  end;

  FInternalPopup.Popup(AScreenX, AScreenY);
end;

procedure TCodeEditor.WMContextMenu(var AMessage: TWMContextMenu);
var
  LPt: TPoint;
begin
  // 내장 메뉴 비활성이거나 외부 VCL PopupMenu 가 지정돼 있으면 기존(VCL) 동작 유지.
  if not FUseInternalPopupMenu or Assigned(PopupMenu) then
  begin
    inherited;
    Exit;
  end;

  if (AMessage.XPos = -1) and (AMessage.YPos = -1) then
  begin
    // 키보드(Shift+F10 / 메뉴 키) 호출 — 좌표가 없으므로 캐럿 바로 아래에 표시.
    var LView := TextToViewPosition(TextPosition);
    var LPixel := ViewPositionToPixels(LView);
    LPt := ClientToScreen(Point(LPixel.X, LPixel.Y + LineHeight));
  end
  else
  begin
    LPt := Point(AMessage.XPos, AMessage.YPos);

    // 좌측 마진(라인 번호·북마크·코드 폴딩) 우클릭은 편집 메뉴에서 제외 — 기존(VCL) 동작 유지.
    var LClient := ScreenToClient(LPt);
    if LClient.X < LeftMargin.GetWidth + CodeFolding.GetWidth then
    begin
      inherited;
      Exit;
    end;
  end;

  ShowInternalContextMenu(LPt.X, LPt.Y);
  AMessage.Result := 1;
end;

// ---------------------------------------------------------------------------
// Internal event handlers
// ---------------------------------------------------------------------------
procedure TCodeEditor.HandleCustomTokenAttribute(
  const ASender: TObject; const AText: string;
  const ALine: Integer; const AChar: Integer;
  var AForegroundColor: TColor; var ABackgroundColor: TColor;
  var AStyles: TFontStyles;
  var AUnderline: TTextEditorUnderline; var AUnderlineColor: TColor);
begin
  // chain original handler first
  if Assigned(FOrigOnCustomTokenAttribute) then
    FOrigOnCustomTokenAttribute(ASender, AText, ALine, AChar,
      AForegroundColor, ABackgroundColor, AStyles, AUnderline, AUnderlineColor);

  // pretty comment 는 줄 단위 문맥이 필요해(주석이 여러 토큰으로 쪼개짐) DoGetPrettyCommentColor
  // (D2D 페인트가 줄 텍스트와 함께 호출)에서 처리한다 — 여기서는 다루지 않는다.

  // --- marker underline ---
  // ALine, AChar are 0-based (TTextEditor convention).
  // SCEditor markers store 1-based line/col; convert: markerLine0 = marker.Range.StartLine-1.
  if FMarkers.Count > 0 then
  begin
    var LList: TList<TEditorMarker>;

    if FMarkers.TryGetValue(ALine, LList) then
    begin
      for var I := 0 to LList.Count - 1 do
      begin
        var LMarker := LList[I];
        // 멀티라인 마커: 현재 줄(ALine)에서의 유효 문자 구간을 계산한다.
        //   시작 줄: [StartColumn-1, ∞)  /  끝 줄: [0, EndColumn-1)  /  중간 줄: 줄 전체
        var LStartChar := 0;
        var LEndChar   := MaxInt;
        if ALine = LMarker.Range.StartLine - 1 then
          LStartChar := LMarker.Range.StartColumn - 1;
        if ALine = LMarker.Range.EndLine - 1 then
          LEndChar := LMarker.Range.EndColumn - 1;

        // 토큰 구간 [AChar, AChar+Len) 와 마커 구간 [LStartChar, LEndChar) 의 겹침 검사.
        // (토큰 시작만 검사하면 하이라이터 미로드 시 줄 전체가 한 토큰이라 매칭 실패)
        if (AChar < LEndChar) and (AChar + Length(AText) > LStartChar) then
        begin
          AUnderline := ulWaveLine;
          AUnderlineColor := MarkerSeverityColor(LMarker.Severity);
        end;
      end;
    end;
  end;

  // --- decoration background (character-range only) ---
  // whole-line 데코레이션(collapsed range, StartColumn=EndColumn<=1)은 HandleCustomLineColors가
  // 전담한다. 여기서는 실제 문자 범위를 가진 데코레이션만 토큰 단위로 칠해 줄 전체 오염을 막는다.
  if FDecorations.Count > 0 then
  begin
    for var LDeco in FDecorations.Values do
    begin
      if (LDeco.StartColumn <= 1) and (LDeco.EndColumn <= 1) then
        Continue; // whole-line → line-colors 담당

      var LDecoLine0Start := LDeco.StartLine - 1;
      var LDecoLine0End   := LDeco.EndLine - 1;
      if (ALine < LDecoLine0Start) or (ALine > LDecoLine0End) then
        Continue;

      // 해당 줄에서의 데코 문자 구간 [LStartChar, LEndChar) (0-base). 중간 줄은 줄 전체.
      var LStartChar := 0;
      var LEndChar   := MaxInt;
      if ALine = LDecoLine0Start then
        LStartChar := LDeco.StartColumn - 1;
      if ALine = LDecoLine0End then
        LEndChar := LDeco.EndColumn - 1;

      // 토큰 구간 [AChar, AChar+Len) 와 겹치면 배경 적용
      if (AChar < LEndChar) and (AChar + Length(AText) > LStartChar) then
        ABackgroundColor := ClassNameToColor(LDeco.ClassName);
    end;
  end;

  // --- 링크(Ctrl+hover) 밑줄 — 하이퍼링크식 직선 밑줄 + 링크색(파랑) ---
  // 링크 구간(1-based)을 토큰(0-based) 좌표로 변환해 겹치는 토큰만 강조한다.
  if (FLinkLine >= 0) and (ALine = FLinkLine) then
  begin
    var LLinkStart0 := FLinkStartChar - 1;
    var LLinkEnd0   := FLinkEndChar - 1;
    if (AChar < LLinkEnd0) and (AChar + Length(AText) > LLinkStart0) then
    begin
      // 링크 파랑 + 직선 밑줄. D2D 렌더러가 확실히 그리는 fsUnderline(폰트 스타일)로 밑줄을
      // 낸다(AUnderline enum 은 렌더 경로가 물결/진단용이라 직선 보장이 안 됨).
      AForegroundColor := TColor($00FF9437); // RGB(55,148,255) (BGR)
      AStyles := AStyles + [fsUnderline];
    end;
  end;
end;

procedure TCodeEditor.HandleCreateHighlighterStream(const ASender: TObject;
  const AName: string; var AStream: TStream);
begin
  var LPath := FindHighlighterFile(AName);

  if LPath = '' then
  begin
    { 주의: 못 찾은 것은 오류가 아니다 — 그 언어만 색 없이 나오고 본체는 그대로 산다.
      대신 로그에 남긴다: 조용히 빠지면 「왜 저 코드만 색이 없지」를 한참 뒤진다. }
    TLog.Instance.Warn(SRes(@STextEditorCodeEditorIncludedHighlighterNotFound, [AName]), 'Editor');

    Exit;
  end;

  { 주의: 공유 읽기로 연다 — 같은 파일을 여러 편집기가 동시에 읽는다. }
  AStream := TFileStream.Create(LPath, fmOpenRead or fmShareDenyWrite);
end;

procedure TCodeEditor.HandleCustomLineColors(
  const ASender: TObject; const ALine: Integer;
  var AUseColors: Boolean; var AForeground: TColor; var ABackground: TColor);
begin
  if Assigned(FOrigOnCustomLineColors) then
    FOrigOnCustomLineColors(ASender, ALine, AUseColors, AForeground, ABackground);

  // whole-line decoration background only (char-range 데코는 HandleCustomTokenAttribute가 담당)
  if FDecorations.Count > 0 then
  begin
    for var LDeco in FDecorations.Values do
    begin
      if not ((LDeco.StartColumn <= 1) and (LDeco.EndColumn <= 1)) then
        Continue; // char-range → 토큰 핸들러 담당

      // ALine is 0-based; decoration lines are Monaco 1-based
      var LDecoLine0Start := LDeco.StartLine - 1;
      var LDecoLine0End   := LDeco.EndLine - 1;

      if (ALine >= LDecoLine0Start) and (ALine <= LDecoLine0End) then
      begin
        AUseColors  := True;
        ABackground := ClassNameToColor(LDeco.ClassName);
      end;
    end;
  end;
end;

procedure TCodeEditor.HandleCaretChanged(
  const ASender: TObject; const X, Y, AOffset: Integer);
begin
  if Assigned(FOrigOnCaretChanged) then
    FOrigOnCaretChanged(ASender, X, Y, AOffset);

  if Assigned(FOnCursorChange) then
  begin
    // X = Char (1-based), Y = Line (0-based) → convert to Monaco 1-based
    FOnCursorChange(Self, Y + 1, X);
  end;
end;

// ---------------------------------------------------------------------------
// IEditor
// ---------------------------------------------------------------------------
function TCodeEditor.GetText: string;
begin
  Result := Lines.Text;
end;

procedure TCodeEditor.SetText(const AValue: string);
begin
  // TCustomTextEditor.SetText 경유 — 캐럿/언두 초기화 + 언어 재분석 타이머 시작까지 일임.
  // (Lines.Text 직접 대입은 SetText 의 재분석 트리거를 우회해 파일 첫 로딩 시
  //  문장/region 폴딩·codelens 가 첫 편집 전까지 그려지지 않았다.)
  inherited Text := AValue;
end;

function TCodeEditor.GetSelectedText: string;
begin
  Result := SelectedText;
end;

function TCodeEditor.GetReady: Boolean;
begin
  Result := True; // native editor is always ready
end;

procedure TCodeEditor.InsertText(const AText: string);
begin
  SelectedText := AText;
end;

procedure TCodeEditor.FocusEditor;
begin
  SetFocus;
end;

// ---------------------------------------------------------------------------
// Text helpers
// ---------------------------------------------------------------------------
function TCodeEditor.GetLineCount: Integer;
begin
  Result := Lines.Count;
end;

function TCodeEditor.GetLineText(const ALineIndex: Integer): string;
begin
  if (ALineIndex >= 0) and (ALineIndex < Lines.Count) then
    Result := Lines[ALineIndex]
  else
    Result := '';
end;

procedure TCodeEditor.AppendText(const AText: string);
begin
  Lines.Text := Lines.Text + AText;
end;

procedure TCodeEditor.ReplaceSelection(const AText: string);
begin
  SelectedText := AText;
end;

// ---------------------------------------------------------------------------
// Navigation
// ---------------------------------------------------------------------------
procedure TCodeEditor.GoToLine(const ALine: Integer);
begin
  { 주의: <b>빼지 않는다 — <c>TCustomTextEditor.GoToLine</c> 은 <u>1-based</u> 다.</b>
    여기 있던 주석은 「SCEditor 1-based → TTextEditor 0-based」라고 적고 <c>ALine - 1</c> 을
    넘겼는데, 물려받는 쪽 본문이 <c>GetPosition(1, ALine - 1)</c> 이다 — <b>제가 이미 뺀다</b>.
    두 번 빼는 바람에 <b>늘 한 줄 위로</b> 갔다(사용자 신고 2026-09-13: 「검색을 클릭하면
    자리가 잘못가는 것임」. 실측: <c>GoToLine(3)</c> 뒤 <c>TextPosition.Line</c> 이 2 가 아니라
    <b>1</b> 이었다).

    주의: <b>오래 숨어 있던 까닭</b>: 한 줄 차이는 화면에서 눈에 띄지 않는다 — 목차로 뛰든 나란히
    보기가 따라가든 「대충 그 근처」로 보인다. <b>찾기 결과 목록에 줄 번호가 나오고 나서야</b>
    비교할 기준이 생겨 드러났다.

    주의: <b>같은 클래스의 형제가 좌표계가 다르다</b>: <c>GoToLineAndSetPosition</c> 은 0-based 다
    (LumiSource 가 그렇게 쓰고 있다). 그쪽을 부를 때는 여전히 빼야 한다 — 혼동의 근원이므로
    새로 부를 때마다 어느 쪽인지 확인할 것. }
  inherited GoToLine(ALine);
end;

procedure TCodeEditor.DoChange;
begin
  inherited;

  { 주의: <b>고친 그 자리</b>를 적는다. 캐럿은 방금 고친 자리에 있다.
    주의: 새로 고쳤으면 「돌아올 자리」는 뜻을 잃는다 — 그 자리는 <u>이 편집으로부터</u> 떠나온
      자리여야 하는데, 편집이 새로 났으니 기준이 바뀌었다. }
  FLastEditPos := TextPosition;
  FHasLastEdit := True;
  FHasReturn := False;
end;

procedure TCodeEditor.ClearLastEditPosition;
begin
  FHasLastEdit := False;
  FHasReturn := False;
end;

function TCodeEditor.HasLastEditPosition: Boolean;
begin
  Result := FHasLastEdit;
end;

function TCodeEditor.GoToLastEditPosition: Boolean;
begin
  Result := FHasLastEdit;

  if not Result then
  begin
    Exit;
  end;

  var LNow := TextPosition;
  var LTo: TTextEditorTextPosition;

  { 이미 그 줄에 서 있으면 떠나온 자리로 되돌아간다. }
  if FHasReturn and (LNow.Line = FLastEditPos.Line) then
  begin
    LTo := FReturnPos;
    FHasReturn := False;
  end
  else
  begin
    FReturnPos := LNow;
    FHasReturn := True;
    LTo := FLastEditPos;
  end;

  { 주의: <b>가둔다</b> — 그 사이 문서가 줄었을 수 있다. }
  if Lines.Count = 0 then
  begin
    Exit(False);
  end;

  LTo.Line := System.Math.Max(0, System.Math.Min(LTo.Line, Lines.Count - 1));
  LTo.Char := System.Math.Max(1, System.Math.Min(LTo.Char, Length(Lines[LTo.Line]) + 1));

  SetTextPositionAndSelection(LTo, LTo, LTo);
  EnsureCursorPositionVisible(True);

  if CanFocus then
  begin
    SetFocus;
  end;
end;

procedure TCodeEditor.RevealLine(const ALine: Integer);
begin
  GoToLine(ALine);
  EnsureCursorPositionVisible;
end;

procedure TCodeEditor.SetSelection(
  const AStartLine, AStartCol, AEndLine, AEndCol: Integer);
var
  LStart: TTextEditorTextPosition;
  LEnd: TTextEditorTextPosition;
begin
  // SCEditor: 1-based line, 1-based col
  // TTextEditor: Line = 0-base, Char = 1-base
  LStart.Line := AStartLine - 1;
  LStart.Char := AStartCol;
  LEnd.Line   := AEndLine - 1;
  LEnd.Char   := AEndCol;

  // 주의: 캐럿부터 옮긴다 — 시작=끝(캐럿만 놓기)이면 선택이 생기지 않아 캐럿이 그대로 남았다
  //   (스크립트 editor.SetCursorPosition 이 줄만 바뀌고 칸은 제자리였다).
  TextPosition := LEnd;
  SelectionStartPosition := LStart;
  SelectionEndPosition   := LEnd;
end;

function TCodeEditor.GetCursorPosition: TEditorPosition;
begin
  // TTextEditor: Line 0-based, Char 1-based → Monaco: Line 1-based, Column 1-based
  Result.Line   := TextPosition.Line + 1;
  Result.Column := TextPosition.Char;
end;

// ---------------------------------------------------------------------------
// Edit
// ---------------------------------------------------------------------------
procedure TCodeEditor.UndoEdit;
begin
  DoUndo;
end;

procedure TCodeEditor.RedoEdit;
begin
  DoRedo;
end;

procedure TCodeEditor.FoldAll;
begin
  CollapseAll;
end;

procedure TCodeEditor.UnfoldAll;
begin
  ExpandAll;
end;

procedure TCodeEditor.ToggleLineComment;
begin
  // 네이티브 라인 주석 토글 — DoLineComment 은 strict private 이므로
  // public CommandProcessor 로 LineComment 키 명령을 실행한다.
  CommandProcessor(TKeyCommands.LineComment, #0, nil);
end;

procedure TCodeEditor.ShowCompletion;
begin
  // CompletionProposal 비활성 시 트리거해도 팝업이 뜨지 않으므로 가드.
  if not CompletionProposal.Active then
  begin
    Exit;
  end;

  // 완성 직접 실행. (구 구현은 ShortCut 을 KeyDown 으로 합성 주입했는데, 호스트가
  // KeyDown 을 오버라이드해 Ctrl+Space 에서 ShowCompletion 을 호출하면
  // KeyDown ↔ ShowCompletion 무한 상호 재귀 → EStackOverflow. 내부 진입점 직접 호출로 차단.)
  DoExecuteCompletionProposal(False);
end;

procedure TCodeEditor.FindText(const AText: string);
begin
  SearchString := AText;
  SearchAll(AText);
end;

procedure TCodeEditor.FormatDocument;
begin
  // 에디터 자체 포매터 없음 — no-op.
  // 호스트가 언어에 맞는 포매터로 텍스트를 만든 뒤 SetText 로 적용한다.
end;

// ---------------------------------------------------------------------------
// Appearance
// ---------------------------------------------------------------------------
function TCodeEditor.GetFontSize: Integer;
begin
  Result := Font.Size;
end;

procedure TCodeEditor.SetFontSize(const ASize: Integer);
begin
  Font.Size := ASize;
end;

function FindHighlighterFile(const ALangId: string): string;

  { 후보 하나를 시험한다 — 있으면 그 경로를 돌려주고 없으면 빈 문자열.
    주의: 이름을 <c>Try</c> 로 두면 예약어라 E2029 가 난다. }
  function Probe(const ADir: string): string;
  begin
    Result := '';
    if ADir = '' then
    begin
      Exit;
    end;

    var LPath := ExpandFileName(TPath.Combine(ADir, ALangId + '.json'));
    if TFile.Exists(LPath) then
    begin
      Result := LPath;
    end;
  end;

begin
  if ALangId = '' then
  begin
    Exit('');
  end;

  if Assigned(HighlighterLookup) then
  begin
    Result := HighlighterLookup(ALangId);
    if (Result <> '') and TFile.Exists(Result) then
    begin
      Exit;
    end;
  end;

  var LExeDir := ExtractFilePath(ParamStr(0));

  { ① 앱이 지정한 폴더 ② 실행 파일 옆 — 배포된 앱이 실제로 쓰는 두 경로다. }
  Result := Probe(HighlighterDir);
  if Result = '' then
  begin
    Result := Probe(LExeDir + 'Highlighters');
  end;

  { ③④ 소스 트리 안에서 돌릴 때의 옛 상대 경로(빌드 산출물 위치에 따라 깊이가 다르다). }
  if Result = '' then
  begin
    Result := Probe(LExeDir + '..\..\Highlighters');
  end;

  if Result = '' then
  begin
    Result := Probe(LExeDir + '..\..\..\..\Highlighters');
  end;
end;

class destructor TCodeEditor.Destroy;
begin
  { 소유자들을 놓으면 그들이 든 정의도 정상 경로로 간다(소멸자가 Clear 를 부를 때
    FEditor 가 <b>살아 있는</b> 자기 자신이라 안전하다). }
  FreeAndNil(FDefOwners);
end;

class function TCodeEditor.SharedHighlighter(const APath: string): TTextEditorHighlighter;
begin
  Result := nil;

  if FDefOwners = nil then
  begin
    FDefOwners := TObjectDictionary<string, TCodeEditor>.Create([doOwnsValues]);
  end;

  { 주의: 열쇠에 <b>고친 시각</b>을 넣는다 — 개발 중에 정의를 갈아 끼우면 새로 짓는다.
    안 넣으면 파일을 고쳐도 옛 정의가 프로세스가 끝날 때까지 남는다. }
  var LKey := APath.ToLower + '|' + DateTimeToStr(TFile.GetLastWriteTime(APath));
  var LOwner: TCodeEditor := nil;

  if not FDefOwners.TryGetValue(LKey, LOwner) then
  begin
    { 숨은 소유자 — 화면에 붙지 않고 정의만 든다. }
    LOwner := TCodeEditor.Create(nil);
    LOwner.FIsDefOwner := True;
    LOwner.Highlighter.LoadFromFile(APath);

    FDefOwners.Add(LKey, LOwner);
  end;

  { 주의: <b>문서에 따라 규칙이 달라지는 갈래는 나눠 쓸 수 없다.</b> YAML 은 <b>그 문서의
    글자에서</b> 예약어를 뽑아 규칙을 고친다(<c>PrepareYAMLHighlighter</c>) — 공유하면
    한 문서의 낱말이 다른 문서의 강조가 된다. 그런 정의는 빌려 주지 않는다. }
  if Assigned(LOwner.Highlighter.BeforePrepare) then
  begin
    Exit(nil);
  end;

  Result := LOwner.Highlighter;
end;

procedure TCodeEditor.SetLanguage(const ALangId: string);
begin
  var LPath := FindHighlighterFile(ALangId);
  if LPath = '' then
  begin
    { 주의: 찾지 못하면 <b>강조 없이</b> 열린다 — 예외를 던지지 않는다(문서 자체는 멀쩡하므로).
      대신 로그에 남긴다. 예전에는 이 실패가 아무 흔적도 남기지 않아, 배포한 앱에서
      강조가 통째로 빠진 것을 아무도 알아채지 못했다. }
    TLog.Instance.Warn(
      SRes(@STextEditorCodeEditorHighlighterNotFound, [ALangId]), 'Editor');

    Exit;
  end;

  { 공유가 켜져 있고, 내가 <b>소유자 자신이 아니면</b> 지어 둔 것을 빌린다. }
  if FShareDefs and not FIsDefOwner then
  begin
    var LShared := SharedHighlighter(LPath);

    if Assigned(LShared) then
    begin
      ShareHighlighter(LShared);

      Exit;
    end;
  end;

  Highlighter.LoadFromFile(LPath);
end;

function TCodeEditor.GetMinimapVisible: Boolean;
begin
  Result := Minimap.Visible;
end;

procedure TCodeEditor.SetMinimapVisible(const AVisible: Boolean);
begin
  Minimap.Visible := AVisible;
end;

function TCodeEditor.GetWordWrapActive: Boolean;
begin
  Result := WordWrap.Active;
end;

procedure TCodeEditor.SetWordWrapActive(const AActive: Boolean);
begin
  WordWrap.Active := AActive;
end;

function TCodeEditor.GetReadOnly: Boolean;
begin
  Result := inherited ReadOnly;
end;

procedure TCodeEditor.SetReadOnly(const AValue: Boolean);
begin
  inherited ReadOnly := AValue;
end;

procedure TCodeEditor.SetTheme(const ATheme: TEditorTheme);
const
  CThemesDir = '..\..\Themes\';
begin
  var LFileName: string;

  case ATheme of
    etDark:
      LFileName := 'Dark.json';
    etLight:
      LFileName := 'Default.json';
    etHighContrast:
      LFileName := 'Windows 11 Dark.json';
  end;

  var LBase := ExtractFilePath(ParamStr(0));
  var LPath := ExpandFileName(LBase + CThemesDir + LFileName);

  if not TFile.Exists(LPath) then
    LPath := ExpandFileName(LBase + '..\..\..\Themes\' + LFileName);

  if TFile.Exists(LPath) then
    Highlighter.Colors.LoadFromFile(LPath)
  else
    // JSON 파일이 없으면 Vcl.Themes 전역 테마 토큰 기반 크로마로 폴백 — JSON 없이도 정상 구동 보장.
    ApplyThemeColors;
end;

// ---------------------------------------------------------------------------
// ApplyThemeFromSCTheme — Vcl.Themes 전역 테마 토큰으로 크로마 구동 (Layer 1)
// 화면에 실제로 렌더되는 색은 전부 Vcl.Themes 토큰에서 파생시킨다. 매핑을 빠뜨리면 그 필드만
// 네이티브 기본값(대부분 밝은색)이 남아 다크 테마에서 해당 영역이 하얗게 뜨므로,
// 새 색상 필드를 쓰기 시작할 때는 여기 매핑도 함께 추가할 것.
// ---------------------------------------------------------------------------
procedure TCodeEditor.ApplyThemeFromSCTheme;
begin
  // --- 배경/전경 기본 ---
  Colors.EditorBackground := Vcl.Themes.Theme('editor.bg');
  Colors.CodeFoldingBackground := Vcl.Themes.Theme('editor.bg');
  Colors.MinimapBackground := Vcl.Themes.Theme('editor.bg');
  Colors.RulerBackground := Vcl.Themes.Theme('editor.bg');
  Colors.EditorForeground := Vcl.Themes.Theme('editor.fg');

  // --- 거터(좌측 여백) ---
  Colors.LeftMarginBackground := Vcl.Themes.Theme('editor.gutter.bg');
  Colors.CodeFoldingHintIndicatorBackground := Vcl.Themes.Theme('bg.secondary');
  Colors.LeftMarginLineNumbers := Vcl.Themes.Theme('editor.gutter.fg');
  Colors.LeftMarginActiveLineNumber := Vcl.Themes.Theme('editor.fg');
  // 거터 활성 라인 배경 — 미설정 시 네이티브 기본값($00E6FAFF/$00F0F0F0, 밝은색)이
  // 남아 다크 테마에서 현재 줄 거터가 밝게 뜬다. 거터 기본 배경과 동일 토큰으로 맞춰 균일하게.
  Colors.LeftMarginActiveLineBackground := Vcl.Themes.Theme('editor.line.active');
  Colors.LeftMarginActiveLineBackgroundUnfocused := Vcl.Themes.Theme('editor.line.active');

  // --- 선택 영역 ---
  Colors.SelectionBackground := Vcl.Themes.Theme('editor.selection.bg');
  Colors.SelectionForeground := Vcl.Themes.Theme('editor.selection.fg');

  // --- 활성 라인 ---
  Colors.ActiveLineBackground := Vcl.Themes.Theme('editor.line.active');
  Colors.ActiveLineForeground := clNone; // 배경만 강조, 글자색은 구문색 유지

  // --- 테두리 ---
  Colors.LeftMarginBorder := Vcl.Themes.Theme('border');
  Colors.RulerBorder := Vcl.Themes.Theme('border');
  Colors.RightMargin := Vcl.Themes.Theme('border.subtle');
  Colors.CodeFoldingHintBorder := Vcl.Themes.Theme('border');
  Colors.CodeFoldingHintIndicatorBorder := Vcl.Themes.Theme('border');

  // --- 스크롤바 --- (SC 컨트롤 TScrollController.Paint 와 동일한 색 배정)
  // hover 는 scrollbar.thumb.hover, accent 는 드래그 중에만 쓴다.
  Colors.ScrollBarThumb := Vcl.Themes.Theme('scrollbar.thumb');
  Colors.ScrollBarTrack := Vcl.Themes.Theme('scrollbar.track');
  Colors.ScrollBarThumbHot := Vcl.Themes.Theme('scrollbar.thumb.hover');
  Colors.ScrollBarThumbDrag := Vcl.Themes.Theme('accent');

  // --- 캐럿 / 매칭 페어 / 검색 / SyncEdit — accent 계열 ---
  Colors.CaretNonBlinkingBackground := Vcl.Themes.Theme('accent');
  Colors.CaretNonBlinkingForeground := Vcl.Themes.Theme('text.inverse');
  Colors.CaretMultiEditBackground := Vcl.Themes.Theme('accent');
  Colors.CaretMultiEditForeground := Vcl.Themes.Theme('text.inverse');
  Colors.MatchingPairMatched := Vcl.Themes.Theme('accent.subtle');
  Colors.MatchingPairUnderline := Vcl.Themes.Theme('accent');
  Colors.SearchHighlighterBackground := Vcl.Themes.Theme('accent.subtle');
  Colors.SearchInSelectionBackground := Vcl.Themes.Theme('accent.subtle');
  Colors.SyncEditBackground := Vcl.Themes.Theme('accent.subtle');
  Colors.SyncEditEditBorder := Vcl.Themes.Theme('accent');
  Colors.SyncEditWordBorder := Vcl.Themes.Theme('accent');

  // --- 자동완성(Completion Proposal) 팝업 ---
  Colors.CompletionProposalBackground := Vcl.Themes.Theme('bg.card');
  Colors.CompletionProposalForeground := Vcl.Themes.Theme('text');
  Colors.CompletionProposalBorder := Vcl.Themes.Theme('border');
  Colors.CompletionProposalSelectedBackground := Vcl.Themes.Theme('selection');
  Colors.CompletionProposalSelectedText := Vcl.Themes.Theme('selection.text');

  // --- 코드 폴딩 힌트 팝업(접힌 블록 미리보기) ---
  Colors.CodeFoldingHintBackground := Vcl.Themes.Theme('bg.card');
  Colors.CodeFoldingHintText := Vcl.Themes.Theme('text');

  // --- 구문색(Editor<타입>Foreground) — Vcl.Themes syntax 토큰 (Phase 2 완성) ---
  // 하드코딩 VS Code 팔레트 제거. 팔레트가 바뀌면 구문색도 함께 파생된다.
  var LKeyword := Vcl.Themes.Theme('syntax.keyword');
  var LString := Vcl.Themes.Theme('syntax.string');
  var LNumber := Vcl.Themes.Theme('syntax.number');
  var LFunction := Vcl.Themes.Theme('syntax.function');
  var LType := Vcl.Themes.Theme('syntax.type');
  var LOperator := Vcl.Themes.Theme('syntax.operator');
  var LVariable := Vcl.Themes.Theme('syntax.variable');
  var LDirective := Vcl.Themes.Theme('syntax.directive');
  var LComment := Vcl.Themes.Theme('syntax.comment'); // 정하지 않으면 text.secondary

  Colors.EditorReservedWordForeground := LKeyword;
  Colors.EditorStringForeground := LString;
  Colors.EditorCommentForeground := LComment;
  Colors.EditorNumberForeground := LNumber;
  Colors.EditorSymbolForeground := LOperator;
  Colors.EditorMethodForeground := LFunction;
  Colors.EditorDirectiveForeground := LDirective;

  // 근접 타입 재사용 (별도 팔레트 항목을 두지 않고 §8.1 그룹 매핑에 따라 공유)
  Colors.EditorHexNumberForeground := LNumber;
  Colors.EditorLogicalOperatorForeground := LKeyword;
  Colors.EditorMethodNameForeground := LFunction;
  Colors.EditorMethodItalicForeground := LFunction;
  Colors.EditorAttributeForeground := LVariable;
  Colors.EditorCharacterForeground := LString;
  Colors.EditorValueForeground := LVariable;
  Colors.EditorWebLinkForeground := Vcl.Themes.Theme('text.link');
  Colors.EditorAssemblerCommentForeground := LComment;
  Colors.EditorAssemblerReservedWordForeground := LKeyword;
  Colors.EditorHighlightedBlockForeground := LType;
  Colors.EditorHighlightedBlockSymbolForeground := LOperator;
  Colors.EditorHighlightedBlockBackground := Vcl.Themes.Theme('accent.subtle');
  Colors.EditorHighlightedBlockSymbolBackground := Vcl.Themes.Theme('accent.subtle');

  // 각 Editor<타입>Background 는 배경 상속(clNone) — EditorBackground 위에 구문색 글자만 얹는다.
  // (원래 기본값이 White 라 다크 테마에서 글자 뒤에 흰 상자가 뜨는 것을 방지)
  Colors.EditorReservedWordBackground := clNone;
  Colors.EditorStringBackground := clNone;
  Colors.EditorCommentBackground := clNone;
  Colors.EditorCommentTagQuestionBackground := clNone;
  Colors.EditorCommentTagBangBackground := clNone;
  Colors.EditorCommentTagStarBackground := clNone;
  Colors.EditorCommentTagTodoBackground := clNone;
  Colors.EditorNumberBackground := clNone;
  Colors.EditorHexNumberBackground := clNone;
  Colors.EditorSymbolBackground := clNone;
  Colors.EditorLogicalOperatorBackground := clNone;
  Colors.EditorMethodBackground := clNone;
  Colors.EditorMethodNameBackground := clNone;
  Colors.EditorMethodItalicBackground := clNone;
  Colors.EditorDirectiveBackground := clNone;
  Colors.EditorAttributeBackground := clNone;
  Colors.EditorCharacterBackground := clNone;
  Colors.EditorValueBackground := clNone;
  Colors.EditorWebLinkBackground := clNone;
  Colors.EditorAssemblerCommentBackground := clNone;
  Colors.EditorAssemblerReservedWordBackground := clNone;

  // --- 워드랩 표시(줄바꿈 화살표/보조선) ---
  Colors.WordWrapIndicatorArrow := Vcl.Themes.Theme('text.secondary');
  Colors.WordWrapIndicatorLines := Vcl.Themes.Theme('border.subtle');

  // --- 포커스 잃은 상태(Unfocused) — 포커스 시 색과 짝을 맞춘다 ---
  // 매핑이 없으면 네이티브 기본값(밝은색)이 남아 다크 테마에서 해당 영역만 하얗게 뜬다.
  Colors.ActiveLineBackgroundUnfocused := Vcl.Themes.Theme('editor.line.active');
  Colors.ActiveLineForegroundUnfocused := clNone;
  Colors.SelectionBackgroundUnfocused := Vcl.Themes.Theme('bg.tertiary'); // 포커스 시보다 흐리게
  Colors.SelectionForegroundUnfocused := Vcl.Themes.Theme('editor.fg');

  // --- 코드 폴딩 — 접힘 선/들여쓰기 가이드/힌트 마크 ---
  Colors.CodeFoldingActiveLineBackground := Vcl.Themes.Theme('editor.line.active');
  Colors.CodeFoldingActiveLineBackgroundUnfocused := Vcl.Themes.Theme('editor.line.active');
  Colors.CodeFoldingCollapsedLine := Vcl.Themes.Theme('border');
  Colors.CodeFoldingFoldingLine := Vcl.Themes.Theme('border.subtle');
  Colors.CodeFoldingFoldingLineHighlight := Vcl.Themes.Theme('accent');
  Colors.CodeFoldingIndent := Vcl.Themes.Theme('border.subtle');
  Colors.CodeFoldingIndentHighlight := Vcl.Themes.Theme('accent');
  Colors.CodeFoldingHintIndicatorMark := Vcl.Themes.Theme('text.secondary');

  // --- 주석 태그(? ! * TODO) — 일반 주석보다 눈에 띄게 상태색 계열 사용 ---
  Colors.EditorCommentTagQuestionForeground := Vcl.Themes.Theme('syntax.type');
  Colors.EditorCommentTagBangForeground := Vcl.Themes.Theme('status.danger');
  Colors.EditorCommentTagStarForeground := Vcl.Themes.Theme('status.warning');
  Colors.EditorCommentTagTodoForeground := Vcl.Themes.Theme('status.success');

  // --- 거터 — 북마크 패널/구분선/줄 상태 표시 ---
  Colors.LeftMarginBookmarkPanelBackground := Vcl.Themes.Theme('editor.gutter.bg');
  Colors.LeftMarginLineNumberLine := Vcl.Themes.Theme('border.subtle');
  Colors.LeftMarginLineStateModified := Vcl.Themes.Theme('status.warning'); // 수정됨(미저장)
  Colors.LeftMarginLineStateNormal := Vcl.Themes.Theme('status.success');   // 저장됨

  // --- 매칭 페어 실패 ---
  Colors.MatchingPairUnmatched := Vcl.Themes.Theme('status.danger');

  // --- 미니맵 ---
  Colors.MinimapBookmark := Vcl.Themes.Theme('accent');
  Colors.MinimapSearchResult := Vcl.Themes.Theme('status.warning');
  Colors.MinimapSelection := Vcl.Themes.Theme('accent');
  Colors.MinimapVisibleRows := Vcl.Themes.Theme('scrollbar.thumb.hover'); // 현재 보이는 구간 — 바탕색에 가까우면 비쳐 보일 때 사라진다

  // --- 눈금자(Ruler) / 이동 표시선 ---
  // RulerNumbers 는 아래에서 Fonts.Ruler.Color 로도 쓰이므로 반드시 매핑되어야 한다.
  Colors.RulerNumbers := Vcl.Themes.Theme('editor.gutter.fg');
  Colors.RulerLines := Vcl.Themes.Theme('border.subtle');
  Colors.RulerSelection := Vcl.Themes.Theme('accent.subtle');
  Colors.RulerMovingEdge := Vcl.Themes.Theme('accent');
  Colors.RightMovingEdge := Vcl.Themes.Theme('accent');

  // --- 검색 하이라이트 / 검색 맵 ---
  Colors.SearchHighlighterBorder := Vcl.Themes.Theme('accent');
  Colors.SearchHighlighterForeground := Vcl.Themes.Theme('editor.fg');
  Colors.SearchMapBackground := Vcl.Themes.Theme('bg.secondary');
  Colors.SearchMapForeground := Vcl.Themes.Theme('accent');
  Colors.SearchMapActiveLine := Vcl.Themes.Theme('accent.hover');

  // --- 북마크가 있는 줄 ---
  Colors.BookmarkLineBackground := Vcl.Themes.Theme('accent.subtle');

  // Highlighter.Colors.AddElements 는 (JSON 컬러 미로드 상태의) 기본 토큰 색상표를
  // Editor<타입>Foreground/Background 필드에서 다시 빌드한다 — 위에서 갱신한 구문색이
  // 실제 렌더링(FElements)에 반영되도록 강제 재빌드한다. (design-time 은 내부에서 자동 스킵)
  Highlighter.Colors.AddElements;
  Highlighter.UpdateAttributes;

  { 주의: <b>여기서 호스트에게 알린다.</b> 바로 위 <c>AddElements</c> 는 색표를 <b>비우고</b>
    아는 이름만 다시 담는다 — 호스트가 넣어 둔 요소(마크다운의 구문 색, 코드 블록 안
    언어별 색 따위)는 <b>그 순간 사라진다</b>. 테마를 바꾸면 그 색들이 조용히 없어지고,
    사용자에게는 「강조가 갑자기 풀렸다」로 보인다(실측 2026-09-08, LumiMD).
    주의: 알리는 자리가 여기라야 한다 — 호스트가 제 테마 훅에서 다시 칠하면 관찰자 순서에 따라
    <b>우리보다 먼저</b> 돌 수 있어 다시 지워진다. }
  if Assigned(FOnColorsRebuilt) then
  begin
    FOnColorsRebuilt(Self);
  end;

  // TTextEditorColors.DoChange 는 InDesign(csDesigning) 일 때만 OnChange 를 발화하므로
  // 런타임에는 여기서 TCustomTextEditor.UpdateColors + Invalidate 를 수동으로 재현한다.
  Color := Colors.EditorBackground;
  Fonts.Text.Color := Colors.EditorForeground;
  Fonts.CodeFoldingHint.Color := Colors.CodeFoldingHintText;
  Fonts.CompletionProposal.Color := Colors.CompletionProposalForeground;
  Fonts.LineNumbers.Color := Colors.LeftMarginLineNumbers;
  Fonts.Ruler.Color := Colors.RulerNumbers;
  Invalidate;
end;

{ ---- IAccessibleControl (UI Automation) ---- }

function TCodeEditor.UIARole: TUIARole;
begin
  Result := urDocument;
end;

function TCodeEditor.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCodeEditor.UIAValue: string;
begin
  Result := Text;
end;

function TCodeEditor.UIAPatterns: TUIAPatterns;
begin
  { 주의: upText 를 뺐다(2026-08-29). 프로바이더에 ITextProvider 구현이 없어,
    광고를 보고 TextPattern 을 요청한 클라이언트가 <b>있다고 믿고 실패</b>했다.
    조용히 이상해지는 종류다 — 광고는 약속이므로 지킬 수 있을 때만 한다.
    주의: TextPattern 을 구현하면 그때 다시 넣는다. 저시력 사용자에게
    "여기서부터 읽어줘"·"이 단락 다시"는 그것 없이는 불가능하다. }
  Result := [upValue, upScroll];
end;

function TCodeEditor.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCodeEditor.UIAInvoke;
begin
  // 문서는 Invoke 패턴 미지원 — 무동작.
end;

function TCodeEditor.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCodeEditor.UIAToggle;
begin
  // 문서는 Toggle 패턴 미지원 — 무동작.
end;

function TCodeEditor.UIAReadOnly: Boolean;
begin
  Result := ReadOnly;
end;

procedure TCodeEditor.UIASetValue(const AValue: string);
begin
  if not ReadOnly then
  begin
    SetText(AValue);
  end;
end;

function TCodeEditor.UIAElements: TUIAElements;
begin
  // 줄 단위 하위 요소는 노출하지 않는다 — 대용량 문서에서 요소 수가 폭증한다.
  // 내용은 UIAValue(Value 패턴)로 읽는다.
  Result := nil;
end;

procedure TCodeEditor.UIAElementInvoke(const AId: Integer);
begin
  // 하위 요소를 노출하지 않으므로 무동작.
end;

procedure TCodeEditor.UIAElementSelect(const AId: Integer);
begin
  // 하위 요소를 노출하지 않으므로 무동작.
end;

procedure TCodeEditor.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 하위 요소를 노출하지 않으므로 무동작.
end;

procedure TCodeEditor.UIAElementToggle(const AId: Integer);
begin
  // 하위 요소를 노출하지 않으므로 무동작.
end;

function TCodeEditor.UIASelected: Boolean;
begin
  Result := Focused;
end;

procedure TCodeEditor.UIASelectSelf;
begin
  if CanFocus then
  begin
    SetFocus;
  end;
end;

function TCodeEditor.UIARange: TUIARange;
begin
  // RangeValue 패턴 미지원(문서는 수치 범위가 아니다).
  Result := Default(TUIARange);
end;

procedure TCodeEditor.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TCodeEditor.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TCodeEditor.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원 — 무동작.
end;

procedure TCodeEditor.ApplyEditorFont(const ASizePt: Integer);
const
  { 설정이 비었을 때의 차례 — 앞엣것이 없으면 뒤로 내려간다. }
  FALLBACKS: array[0..2] of string = ('Cascadia Code', 'Consolas', 'Courier New');

  function FirstInstalled: string;
  begin
    for var LName in FALLBACKS do
    begin
      if Screen.Fonts.IndexOf(LName) >= 0 then
      begin
        Exit(LName);
      end;
    end;

    Result := FALLBACKS[High(FALLBACKS)];
  end;

begin
  var LSize := ASizePt;

  if LSize <= 0 then
  begin
    var LPx := TAppConfig.Default.ReadInteger('editor.fontSize', 14);

    if (LPx < 6) or (LPx > 48) then
    begin
      LPx := 14;
    end;

    LSize := Max(6, (LPx * 3) div 4);   { px -> pt }
  end;

  var LWanted := TAppConfig.Default.ReadString('editor.fontFamily', '');

  if (LWanted = '') or (Screen.Fonts.IndexOf(LWanted) < 0) then
  begin
    LWanted := FirstInstalled;
  end;

  Fonts.Text.Name := LWanted;
  Fonts.Text.Size := LSize;

  { 주의: <b>고정폭인지는 <u>입혀 본 뒤</u>라야 안다</b> — 글꼴 이름만으로는 알 수 없고,
    <see cref="FixedPitchFont"/> 는 편집기가 실제로 재어 둔 값이다(<c>'W'</c> 와 <c>'!'</c>).
    가변폭이면 셀 격자가 뜻을 잃어 긴 줄의 절반이 가로 스크롤로도 닿지 않는다. }
  if not FixedPitchFont then
  begin
    var LSafe := FirstInstalled;

    TLog.Instance.Warn(
      SRes(@STextEditorCodeEditorFontNotMonospaceFormat, [LWanted, LSafe]), 'Editor');

    Fonts.Text.Name := LSafe;
  end;

  Fonts.LineNumbers.Name := Fonts.Text.Name;
  Fonts.Minimap.Name := Fonts.Text.Name;
end;

function TCodeEditor.LoadHighlighter(const AName: string): Boolean;
begin
  Result := False;

  if AName = '' then
  begin
    Exit;
  end;

  var LPath := TPath.Combine(TPath.Combine(TAppInfo.Paths.Resources, 'editor', 'highlighters'),
    AName + '.json');

  if not TFile.Exists(LPath) then
  begin
    TLog.Instance.Warn(SRes(@STextEditorCodeEditorHighlighterFileMissing, [LPath]), 'Editor');

    Exit;
  end;

  { 주의: <b>읽다 실패해도 편집기를 무너뜨리지 않는다</b> — 강조는 <b>보조</b>이고, 정의 파일이
    깨졌다고 글을 못 고치게 만들 이유가 없다. 파생 셋이 저마다 <c>try..except</c> 로 감싸
    로그만 남기던 것을 여기로 옮겼다(그 동작을 바꾸지 않으려고 그대로 삼킨다 — 다시 던지면
    호출자가 전부 새 처리를 해야 한다). }
  try
    Highlighter.LoadFromFile(LPath);
    Result := True;

    { 주의: 색 파일은 <b>테마에 따라 둘</b>이다. 없으면 <c>ApplyThemeFromSCTheme</c> 가 칠해 둔
      것을 그대로 둔다 — 지우면 화면이 기본색으로 돌아간다. }
    var LColor := 'light.json';

    if IsDarkTheme then
    begin
      LColor := 'dark.json';
    end;

    var LColorPath := TPath.Combine(TPath.Combine(TAppInfo.Paths.Resources, 'editor', 'colors'), LColor);

    if TFile.Exists(LColorPath) then
    begin
      Highlighter.Colors.LoadFromFile(LColorPath);
    end;
  except
    on E: Exception do
    begin
      Result := False;

      TLog.Instance.Warn(SRes(@STextEditorCodeEditorHighlighterReadFailed, [LPath, E.ClassName, E.Message]), 'Editor');
    end;
  end;
end;

procedure TCodeEditor.ThemeChanged;
begin
  inherited; // TCustomControl.ThemeChanged (Invalidate)

  ApplyThemeColors;
end;

// ---------------------------------------------------------------------------
// Markers
// ---------------------------------------------------------------------------
// ---------------------------------------------------------------------------
// Lint
// ---------------------------------------------------------------------------

procedure TCodeEditor.DoCompletionProposalExecute(var AParams: TCompletionProposalParams);
begin
  inherited;

  if Assigned(FOnComplete) then
  begin
    FOnComplete(AParams);
  end;
end;

function TCodeEditor.GetFindController: TEditorFindController;
begin
  { 주의: <b>처음 쓸 때 만든다</b> — 찾지 않는 편집기에 만들어 둘 값이 없다. }
  if not Assigned(FFindController) then
  begin
    FFindController := TEditorFindController.Create(Self);
  end;

  Result := FFindController;
end;

function TCodeEditor.CreateFindDialog(AMode: TFindDialogMode): TEditorFindDialog;
begin
  { 주의: <c>AOwnsController = False</c> — 컨트롤러는 편집기가 쥔다(선언부 주석). }
  Result := FFindDialogClass.CreateFor(FindController, AMode, False);
end;

procedure TCodeEditor.ShowFindDialog(AMode: TFindDialogMode; const AInitialText: string);
begin
  { 주의: 모드가 바뀌면 창을 다시 짓는다 — 「찾기」로 연 창에는 바꿀 칸이 아예 없다. }
  if Assigned(FFindDialog) and (FFindDialog.Mode <> AMode) then
  begin
    FreeAndNil(FFindDialog);
  end;

  if not Assigned(FFindDialog) then
  begin
    FFindDialog := CreateFindDialog(AMode);
  end;

  if not Assigned(FFindDialog) then
  begin
    Exit;
  end;

  var LText := AInitialText;

  { 주의: <b>고른 글이 있으면 그것으로 연다</b> — 낱말을 고르고 Ctrl+F 를 누르는 손버릇이다.
    주의: 여러 줄이 고른 상태면 쓰지 않는다 — 찾을 말로 쓰기에 말이 안 된다. }
  if (LText = '') and SelectionAvailable and (SelectionStartPosition.Line = SelectionEndPosition.Line) then
  begin
    LText := SelectedText;
  end;

  FFindDialog.ShowFor(LText);
end;

procedure TCodeEditor.DoPaintScrollBarOverview(const ABarRect, ATrack: TRect);
const
  { 표식 두께·폭 — 96DPI 기준 논리값. 북마크(2px)보다 조금 굵게 해 눈에 먼저 들어오게 한다. }
  MARK_H_96 = 3;
  { 급한 차례대로 <b>나중에</b> 그린다 — 뒤엣것이 위에 온다. }
  ORDER: array[0..2] of TEditorMarkerSeverity = (esHint, esWarning, esError);
begin
  inherited;

  var LThick := Max(MulDiv(MARK_H_96, CurrentPPI, 96), 2);

  { 호스트 표식: 오른쪽 레인, 문제 표식보다 먼저(밑에) }
  if (Length(FOverviewMarks) > 0) and not ATrack.IsEmpty and (Lines.Count > 0) then
  begin
    var LHostLane := ScrollBarOverviewLane(ABarRect);

    if LHostLane.Width >= 1 then
    begin
      for var LMark in FOverviewMarks do
      begin
        var LMarkY := ScrollBarBookmarkY(ATrack, LMark.Line);
        D2D.FillRect(Rect(LHostLane.Left, LMarkY, LHostLane.Right, LMarkY + LThick), LMark.Color);
      end;
    end;
  end;

  if not FGutterIssueIcons or (FMarkers.Count = 0) or ATrack.IsEmpty or (Lines.Count < 1) then
  begin
    Exit;
  end;

  { 주의: <b>오른쪽 레인에 찍는다 — 왼쪽은 북마크가 쓴다.</b> 같은 자리에 얹으면 <b>둘 중 하나가
    덮인다</b>(처음에 그렇게 짰다가 프로브로 잡았다). VS Code 의 오버뷰 룰러도 표식 종류마다
    <b>레인</b>을 나눠 쓴다 — 같은 줄에 둘이 있어도 둘 다 보여야 한다.
    가르는 셈은 <c>ScrollBarOverviewLane</c> 하나에 있다(여기서 절반을 다시 세지 않는다). }
  var LLane := ScrollBarOverviewLane(ABarRect);

  if LLane.Width < 1 then
  begin
    Exit;
  end;

  for var LPass := Low(ORDER) to High(ORDER) do
  begin
    for var LPair in FMarkers do
    begin
      var LSeverity: TEditorMarkerSeverity;

      { 주의: <c>LPair.Key</c> 는 0 기준 줄이고 <see cref="LineWorstSeverity"/> 는 1 기준을 받는다. }
      if not LineWorstSeverity(LPair.Key + 1, LSeverity) or (LSeverity <> ORDER[LPass]) then
      begin
        Continue;
      end;

      var LY := ScrollBarBookmarkY(ATrack, LPair.Key);

      D2D.FillRect(Rect(LLane.Left, LY, LLane.Right, LY + LThick),
        MarkerSeverityColor(LSeverity));
    end;
  end;
end;

function TCodeEditor.MarkerMessagesForLine(const ALine: Integer): string;
begin
  Result := '';

  var LList: TList<TEditorMarker>;

  if not FMarkers.TryGetValue(ALine, LList) or (LList = nil) then
  begin
    Exit;
  end;

  for var LMarker in LList do
  begin
    if Result <> '' then
    begin
      Result := Result + '<br>';
    end;

    if LMarker.Title <> '' then
    begin
      Result := Result + '<b>' + LMarker.Title + '</b><br>';
    end;

    Result := Result + LMarker.Message;
  end;

  if Result = '' then
  begin
    Exit;
  end;

  { 주의: <b>몇 행인지 먼저 말한다.</b> 본문 호버는 가리키는 자리가 곧 답이지만, 스크롤바에서는
    그 표식이 문서 어디인지 알 길이 없다 — 그것을 안 적으면 「무슨 문제인가」는 알아도
    「어디로 가야 하나」는 여전히 모른다. }
  Result := SRes(@STextEditorCodeEditorMarkerMessagesForLine, [ALine + 1]) + Result;
end;

function TCodeEditor.OverviewMarkerLineAt(const X, Y: Integer; out ALine: Integer): Boolean;
begin
  Result := False;
  ALine := -1;

  if not FGutterIssueIcons or (FMarkers.Count = 0) then
  begin
    Exit;
  end;

  var LTrack := ScrollBarOverviewTrack;

  if LTrack.IsEmpty or not PtInRect(LTrack, Point(X, Y)) then
  begin
    Exit;
  end;

  { 표식 두께가 3px 이라 그것만 받으면 손이 떨리는 만큼 놓친다 — 위아래로 조금 넉넉히. }
  var LSlack := Max(MulDiv(4, CurrentPPI, 96), 3);
  var LBest := MaxInt;

  { 주의: <b>같은 자에 맞춘다</b> — 그리는 쪽(<see cref="DoPaintScrollBarOverview"/>)과 같은
    <c>ScrollBarBookmarkY</c> 를 쓴다. 여기서 비율을 다시 세면 보이는 자리와 반응하는 자리가
    어긋나고, 그 어긋남은 문서가 길어질수록 커진다. }
  for var LPair in FMarkers do
  begin
    var LDist := Abs(ScrollBarBookmarkY(LTrack, LPair.Key) - Y);

    if (LDist <= LSlack) and (LDist < LBest) then
    begin
      LBest := LDist;
      ALine := LPair.Key;
      Result := True;
    end;
  end;
end;

procedure TCodeEditor.UpdateOverviewHint(const X, Y: Integer);
begin
  var LLine := -1;

  if not OverviewMarkerLineAt(X, Y, LLine) then
  begin
    LLine := -1;
  end;

  { 같은 표식 위에서는 아무것도 하지 않는다 — 아래 CancelHint 가 툴팁을 걷으므로,
    움직일 때마다 지나가면 <b>뜨자마자 사라지기</b>를 되풀이한다. }
  if LLine = FOverviewHintLine then
  begin
    Exit;
  end;

  FOverviewHintLine := LLine;

  if LLine < 0 then
  begin
    Hint := '';
  end
  else
  begin
    Hint := MarkerMessagesForLine(LLine);
  end;

  ShowHint := Hint <> '';

  { 주의: 이미 떠 있는 툴팁은 <c>Hint</c> 를 갈아 끼워도 <b>스스로 바뀌지 않는다</b> — 한 번
    걷어야 다음 멈춤에서 새 글로 다시 뜬다. }
  Application.CancelHint;
end;

procedure TCodeEditor.MouseMove(AShift: TShiftState; X, Y: Integer);
begin
  inherited;

  if not UpdateRunMarkHint(X, Y) and not UpdateGlyphHint(X, Y) and not UpdateLineChangeHint(X, Y) then
  begin
    UpdateOverviewHint(X, Y);
  end;
end;

function TCodeEditor.LineGlyphIndex(const ALine: Integer): Integer;
begin
  for var LIndex := 0 to High(FLineGlyphs) do
  begin
    if FLineGlyphs[LIndex].Line = ALine then
    begin
      Exit(LIndex);
    end;
  end;

  Result := -1;
end;

{ 그 자리(거터 표시 칸)에 표식이 있는 줄(0부터), 없으면 -1 — 칸의 가로 자리는 마지막으로 그린 때의 것 }
function TCodeEditor.LineGlyphAt(const X, Y: Integer): Integer;
begin
  Result := -1;

  if (Length(FLineGlyphs) = 0) or (FGlyphRight <= FGlyphLeft) or (X < FGlyphLeft) or (X >= FGlyphRight) then
  begin
    Exit;
  end;

  var LLine := PixelsToTextPosition(FGlyphRight + 1, Y).Line;

  if LineGlyphIndex(LLine) >= 0 then
  begin
    Result := LLine;
  end;
end;

function TCodeEditor.UpdateGlyphHint(const X, Y: Integer): Boolean;
begin
  var LLine := LineGlyphAt(X, Y);
  Result := LLine >= 0;

  { 같은 표식 위에서는 아무것도 하지 않는다(UpdateLineChangeHint 와 같다) }
  if LLine = FGlyphHintLine then
  begin
    Exit;
  end;

  var LWasShown := FGlyphHintLine >= 0;
  FGlyphHintLine := LLine;

  if LLine < 0 then
  begin
    if LWasShown then
    begin
      Hint := '';
      ShowHint := False;
      Application.CancelHint;
    end;

    Exit;
  end;

  Hint := FLineGlyphs[LineGlyphIndex(LLine)].Hint;
  ShowHint := Hint <> '';
  Application.CancelHint;
end;

{ 줄 차례로 늘어선 것에서 찾는다 — 그리는 줄마다 묻는다 }
function TCodeEditor.RunMarkIndex(const ALine: Integer): Integer;
begin
  var LLow := 0;
  var LHigh := High(FRunMarks);

  while LLow <= LHigh do
  begin
    Result := (LLow + LHigh) div 2;

    if FRunMarks[Result].Line = ALine then
      Exit;

    if FRunMarks[Result].Line < ALine then
      LLow := Result + 1
    else
      LHigh := Result - 1;
  end;

  Result := -1;
end;

function TCodeEditor.LineNoteIndex(const ALine: Integer): Integer;
begin
  for var LIndex := 0 to High(FLineNotes) do
    if FLineNotes[LIndex].Line = ALine then
      Exit(LIndex);

  Result := -1;
end;

function TCodeEditor.RunMarkAt(const X, Y: Integer): Integer;
begin
  Result := -1;

  if (Length(FRunMarks) = 0) or (X < FRunMarkLeft) or (X >= FRunMarkRight) then
    Exit;

  var LLine := PixelsToTextPosition(LeftMargin.MarksPanel.Width + 1, Y).Line;

  if RunMarkIndex(LLine) < 0 then
    Exit;

  for var I := 0 to Bookmarks.Count - 1 do
    if Bookmarks[I].Visible and (Bookmarks[I].Line = LLine) then
      Exit;

  Result := LLine;
end;

function TCodeEditor.LineNoteAt(const X, Y: Integer): Integer;
begin
  Result := -1;

  for var I := 0 to High(FLineNotes) do
    if PtInRect(FLineNoteRects[I], Point(X, Y)) and (PixelsToTextPosition(X, Y).Line = FLineNotes[I].Line) then
      Exit(FLineNotes[I].Line);
end;

function TCodeEditor.UpdateRunMarkHint(const X, Y: Integer): Boolean;
begin
  var LLine := RunMarkAt(X, Y);
  Result := LLine >= 0;

  if LLine = FRunHintLine then
    Exit;

  FRunHintLine := LLine;
  { 옆의 표식들이 제 툴팁을 다시 걸게 한다 }
  FGlyphHintLine := -1;
  Hint := if Result then FRunMarks[RunMarkIndex(LLine)].Hint else '';
  ShowHint := Hint <> '';
  Application.CancelHint;
end;

procedure TCodeEditor.SetRunMarks(const AMarks: TArray<TEditorRunMark>);
begin
  if (Length(AMarks) = 0) and (Length(FRunMarks) = 0) then
    Exit;

  FRunMarks := Copy(AMarks);
  FRunHintLine := -1;
  Invalidate;
end;

procedure TCodeEditor.SetLineNotes(const ANotes: TArray<TEditorLineNote>);
begin
  if (Length(ANotes) = 0) and (Length(FLineNotes) = 0) then
    Exit;

  FLineNotes := Copy(ANotes);
  FLineNoteRects := nil;
  SetLength(FLineNoteRects, Length(FLineNotes));
  FPaintedNote := -1;
  Invalidate;
end;

procedure TCodeEditor.AgeRunMarks;
begin
  var LChanged := False;

  for var I := 0 to High(FRunMarks) do
    if not FRunMarks[I].IsOld and (FRunMarks[I].Kind in [rmPassed, rmFailed, rmSkipped]) then
    begin
      FRunMarks[I].IsOld := True;
      LChanged := True;
    end;

  for var I := 0 to High(FLineNotes) do
    if not FLineNotes[I].IsOld then
    begin
      FLineNotes[I].IsOld := True;
      LChanged := True;
    end;

  if LChanged then
    Invalidate;
end;

{ 다시 훑을 때까지의 자리 — 지운 줄의 것은 없앤다 }
procedure TCodeEditor.DoLinesShifted(const AIndex, ACount: Integer);

  function Moved(const ALine: Integer): Integer;
  begin
    if ALine < AIndex then
      Result := ALine
    else if (ACount < 0) and (ALine < AIndex - ACount) then
      Result := -1
    else
      Result := ALine + ACount;
  end;

begin
  inherited;

  if Length(FRunMarks) > 0 then
  begin
    var LKept := 0;
    for var I := 0 to High(FRunMarks) do
    begin
      var LLine := Moved(FRunMarks[I].Line);
      if LLine < 0 then
        Continue;
      FRunMarks[LKept] := FRunMarks[I];
      FRunMarks[LKept].Line := LLine;
      Inc(LKept);
    end;
    SetLength(FRunMarks, LKept);
  end;

  if Length(FLineNotes) > 0 then
  begin
    var LKept := 0;
    for var I := 0 to High(FLineNotes) do
    begin
      var LLine := Moved(FLineNotes[I].Line);
      if LLine < 0 then
        Continue;
      FLineNotes[LKept] := FLineNotes[I];
      FLineNotes[LKept].Line := LLine;
      Inc(LKept);
    end;
    SetLength(FLineNotes, LKept);
    FLineNoteRects := nil;
    SetLength(FLineNoteRects, LKept);
    FPaintedNote := -1;
  end;
end;

{ 돌린 적 없음: 빈 세모, 도는 중: 점, 통과: 체크, 실패: 가위표, 건너뜀: 줄 — 색이 안 보여도 모양으로 갈린다 }
procedure TCodeEditor.PaintRunMark(const AMark: TEditorRunMark; const ARect: TRect);
const
  SIZE_96 = 8;
  OLD_ALPHA = 0.4;
begin
  var LRight := ARect.Right - MulDiv(1, CurrentPPI, 96);
  var LSize := Min(Min(Max(MulDiv(SIZE_96, CurrentPPI, 96), ARect.Height * 2 div 5), ARect.Height), ARect.Width div 2);
  if LSize < 4 then
    Exit;

  FRunMarkLeft := ARect.Left + ARect.Width div 2;
  FRunMarkRight := ARect.Right;
  var LCenterX := LRight - LSize div 2 - 1;
  var LCenterY := ARect.Top + ARect.Height div 2;
  var LHalf := LSize div 2;
  var LAlpha: Single := if AMark.IsOld then OLD_ALPHA else 1.0;
  var LWidth: Single := Max(1.0, LSize / 6);
  var LPlain := Colors.LeftMarginLineNumbers;

  case AMark.Kind of
    rmNotRun:
      begin
        var LLeft := LCenterX - LHalf * 3 div 4;
        D2D.DrawLine(LLeft, LCenterY - LHalf, LLeft, LCenterY + LHalf, LPlain, 1.0, LWidth * 0.75);
        D2D.DrawLine(LLeft, LCenterY - LHalf, LCenterX + LHalf, LCenterY, LPlain, 1.0, LWidth * 0.75);
        D2D.DrawLine(LLeft, LCenterY + LHalf, LCenterX + LHalf, LCenterY, LPlain, 1.0, LWidth * 0.75);
      end;
    rmRunning:
      D2D.FillCircle(LCenterX, LCenterY, Max(2, LHalf * 2 div 3), Vcl.Themes.Theme('accent'));
    rmPassed:
      D2D.DrawCheckmark(LCenterX, LCenterY, LSize + 1, Vcl.Themes.Theme('status.success'), LAlpha, LWidth * 1.3);
    rmFailed:
      D2D.DrawClose(LCenterX, LCenterY, LSize, Vcl.Themes.Theme('status.danger'), LAlpha, LWidth * 1.3);
    rmSkipped:
      D2D.DrawLine(LCenterX - LHalf, LCenterY, LCenterX + LHalf, LCenterY, LPlain, LAlpha, LWidth * 1.3);
  end;
end;

procedure TCodeEditor.SetOverviewMarks(const AMarks: TArray<TEditorOverviewMark>);
begin
  if (Length(AMarks) = 0) and (Length(FOverviewMarks) = 0) then
  begin
    Exit;
  end;

  FOverviewMarks := Copy(AMarks);
  Invalidate;
end;

procedure TCodeEditor.SetLineGlyphs(const AGlyphs: TArray<TEditorLineGlyph>);
begin
  FLineGlyphs := Copy(AGlyphs);
  FGlyphHintLine := -1;
  Invalidate;
end;

procedure TCodeEditor.MouseDown(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer);
begin
  if (AButton = mbLeft) and (AShift * [ssShift, ssCtrl, ssAlt] = []) then
  begin
    var LIndex := -1;

    if Assigned(FOnLineChangeClick) then
    begin
      LIndex := LineChangeAt(X, Y);
    end;

    if LIndex >= 0 then
    begin
      FOnLineChangeClick(Self, LIndex, ClientToScreen(Point(X, Y)));

      Exit;
    end;

    { 실행 표시, 줄 끝의 결과 글 }
    if Assigned(FOnRunMarkClick) then
    begin
      var LRunLine := RunMarkAt(X, Y);
      if LRunLine >= 0 then
      begin
        FOnRunMarkClick(Self, LRunLine, ClientToScreen(Point(X, Y)));

        Exit;
      end;
    end;

    if Assigned(FOnLineNoteClick) then
    begin
      var LNoteLine := LineNoteAt(X, Y);
      if LNoteLine >= 0 then
      begin
        FOnLineNoteClick(Self, LNoteLine);

        Exit;
      end;
    end;

    { 줄 표식(재정의) }
    if Assigned(FOnLineGlyphClick) then
    begin
      var LGlyphLine := LineGlyphAt(X, Y);
      if LGlyphLine >= 0 then
      begin
        FOnLineGlyphClick(Self, LGlyphLine, ClientToScreen(Point(X, Y)));

        Exit;
      end;
    end;

    { 전구: 마지막으로 그린 자리, 캐럿이 그 줄에 있을 때만 }
    if Assigned(FOnLightBulbClick) and (FBulbLine >= 0) and (FBulbLine = TextPosition.Line) and
      PtInRect(FBulbRect, Point(X, Y)) then
    begin
      FOnLightBulbClick(Self);

      Exit;
    end;

    { 주의: 자리는 마지막으로 그린 때의 것이다 — 캐럿이 다른 줄로 갔으면 그 글은 이미 지워졌으므로 받지 않는다. }
    if Assigned(FOnLineEndClick) and (FLineEndHitLine >= 0) and (FLineEndHitLine = TextPosition.Line) and
      PtInRect(FLineEndHitRect, Point(X, Y)) then
    begin
      FOnLineEndClick(Self, FLineEndHitLine);

      Exit;
    end;
  end;

  inherited;
end;

function TCodeEditor.LineChangeAt(const X, Y: Integer): Integer;
begin
  Result := -1;

  if (Length(FLineChanges) = 0) or (FLineChangeBarRight <= FLineChangeBarLeft) then
  begin
    Exit;
  end;

  { 띠는 몇 px 라 그대로 받으면 맞히기 어렵다 — 양옆으로 넓혀 받는다(96DPI 기준 3px). }
  var LSlack := MulDiv(3, CurrentPPI, 96);

  if (X < FLineChangeBarLeft - LSlack) or (X >= FLineChangeBarRight + LSlack) then
  begin
    Exit;
  end;

  var LLine := PixelsToTextPosition(FLineChangeBarRight + 1, Y).Line;

  if (LLine >= 0) and (LLine <= High(FLineChangeOf)) and (FLineChangeOf[LLine] >= 0) then
  begin
    Exit(FLineChangeOf[LLine]);
  end;

  { 지운 표시는 줄 사이에 선다 — 그 줄의 위, 또는 바로 위 줄의 아래를 눌러도 받는다. }
  if (LLine >= 0) and (LLine <= High(FLineDeletedOf)) and (FLineDeletedOf[LLine] >= 0) then
  begin
    Exit(FLineDeletedOf[LLine]);
  end;

  if (LLine + 1 >= 0) and (LLine + 1 <= High(FLineDeletedOf)) and (FLineDeletedOf[LLine + 1] >= 0) then
  begin
    Exit(FLineDeletedOf[LLine + 1]);
  end;
end;

procedure TCodeEditor.SetLineChanges(const AValue: TLineChanges);
begin
  FLineChanges := Copy(AValue);
  FLineChangeOf := nil;
  FLineDeletedOf := nil;

  var LCount := Lines.Count;

  SetLength(FLineChangeOf, LCount);
  SetLength(FLineDeletedOf, LCount + 1);

  for var I := 0 to LCount - 1 do
  begin
    FLineChangeOf[I] := -1;
  end;

  for var I := 0 to LCount do
  begin
    FLineDeletedOf[I] := -1;
  end;

  for var I := 0 to High(FLineChanges) do
  begin
    var LChange := FLineChanges[I];

    if LChange.Kind = lckDeleted then
    begin
      if (LChange.Line >= 0) and (LChange.Line <= LCount) then
      begin
        FLineDeletedOf[LChange.Line] := I;
      end;

      Continue;
    end;

    for var LLine := System.Math.Max(0, LChange.Line) to System.Math.Min(LCount - 1, LChange.Line + LChange.Count - 1) do
    begin
      FLineChangeOf[LLine] := I;
    end;
  end;

  FLineChangeHintIndex := -1;
  Invalidate;
end;

function TCodeEditor.UpdateLineChangeHint(const X, Y: Integer): Boolean;
begin
  var LIndex := -1;

  if Assigned(FOnLineChangeHint) then
  begin
    LIndex := LineChangeAt(X, Y);
  end;

  Result := LIndex >= 0;

  { 같은 표시 위에서는 아무것도 하지 않는다 — 툴팁을 걷었다 다시 띄우기를 되풀이하지 않게(UpdateOverviewHint 와 같다). }
  if LIndex = FLineChangeHintIndex then
  begin
    Exit;
  end;

  var LWasShown := FLineChangeHintIndex >= 0;
  FLineChangeHintIndex := LIndex;

  if LIndex < 0 then
  begin
    if LWasShown then
    begin
      Hint := '';
      ShowHint := False;
      Application.CancelHint;
    end;

    Exit;
  end;

  var LHint := '';
  FOnLineChangeHint(Self, LIndex, LHint);
  Hint := LHint;
  ShowHint := LHint <> '';
  Application.CancelHint;
end;

procedure TCodeEditor.DoPaintGutterRow(const ALine: Integer; const ARowRect: TRect;
  const AIsFirstRow, AIsLastRow: Boolean);
const
  { 띠 폭·지운 표시의 반높이 — 96DPI 기준 논리값. }
  BAR_W_96 = 2;
  WEDGE_H_96 = 4;
begin
  inherited;

  var LBarW := System.Math.Max(1, MulDiv(BAR_W_96, CurrentPPI, 96));
  var LGapLeft := ARowRect.Right - GutterGap;
  var LLeft := LGapLeft;

  if GutterGap < LBarW + 1 then
  begin
    LLeft := LGapLeft - LBarW;
  end;

  FLineChangeBarLeft := LLeft;
  FLineChangeBarRight := LLeft + LBarW;

  if Length(FLineChanges) = 0 then
  begin
    Exit;
  end;

  var LIndex := ALine - 1;

  if (LIndex >= 0) and (LIndex <= High(FLineChangeOf)) and (FLineChangeOf[LIndex] >= 0) then
  begin
    var LColor := Vcl.Themes.Theme('accent');

    if FLineChanges[FLineChangeOf[LIndex]].Kind = lckAdded then
    begin
      LColor := Vcl.Themes.Theme('status.success');
    end;

    // 여백 바탕 쪽으로 절반 섞는다 — 상태색 그대로는 글보다 눈에 먼저 들어온다(사용자 지시 2026-10-09).
    LColor := BlendColor(LColor, Colors.LeftMarginBackground, 0.5);
    D2D.FillRect(Rect(LLeft, ARowRect.Top, LLeft + LBarW, ARowRect.Bottom), LColor);
  end;

  { 주의: 지운 표시는 <b>줄 사이</b>에 선 쐐기다 — 그 줄의 첫 행 윗변, 끝 뒤에서 지웠으면 마지막 줄의 마지막 행 아랫변.
    거터는 행마다 클립하지 않으므로 경계를 넘어 그려도 잘리지 않는다. }
  var LWedgeH := System.Math.Max(3, MulDiv(WEDGE_H_96, CurrentPPI, 96));
  var LWedgeW := LBarW * 2;
  var LDanger := Vcl.Themes.Theme('status.danger');

  if AIsFirstRow and (LIndex >= 0) and (LIndex <= High(FLineDeletedOf)) and (FLineDeletedOf[LIndex] >= 0) then
  begin
    D2D.FillTriangle(Point(LLeft, ARowRect.Top - LWedgeH), Point(LLeft + LWedgeW, ARowRect.Top),
      Point(LLeft, ARowRect.Top + LWedgeH), LDanger);
  end;

  if AIsLastRow and (LIndex = Lines.Count - 1) and (Lines.Count <= High(FLineDeletedOf)) and
    (FLineDeletedOf[Lines.Count] >= 0) then
  begin
    D2D.FillTriangle(Point(LLeft, ARowRect.Bottom - LWedgeH), Point(LLeft + LWedgeW, ARowRect.Bottom),
      Point(LLeft, ARowRect.Bottom + LWedgeH), LDanger);
  end;
end;

procedure TCodeEditor.DoLineEndTextPainted(const ALine: Integer; const ARect: TRect);
begin
  inherited;

  if (FPaintedNote >= 0) and (FPaintedNote <= High(FLineNotes)) and (FLineNotes[FPaintedNote].Line = ALine - 1) then
  begin
    FLineNoteRects[FPaintedNote] := ARect;
    FPaintedNote := -1;

    Exit;
  end;

  if ALine - 1 = FLineEndHostLine then
  begin
    FLineEndHitLine := ALine - 1;
    FLineEndHitRect := ARect;
  end
  else
  if ALine - 1 = FLineEndHitLine then
  begin
    { 이 줄의 끝 글이 이제 호스트 것이 아니다(문제 글이 이겼다) — 누름을 받지 않는다. }
    FLineEndHitLine := -1;
  end;
end;

function TCodeEditor.MarkerSeverityColor(const ASeverity: TEditorMarkerSeverity): TColor;
begin
  case ASeverity of
    esError:
      Result := clRed;
    esWarning:
      { 주의: <c>TColor</c> 는 <b>BGR</b> 이다 — 여기 웹 색 <c>$FFA500</c> 을 그대로 적으면 파랑이 된다. }
      Result := $0000A5FF;
  else
    Result := clBlue;
  end;
end;

function TCodeEditor.LineWorstSeverity(const ALine: Integer;
  out ASeverity: TEditorMarkerSeverity): Boolean;
begin
  Result := False;
  ASeverity := esHint;

  var LList: TList<TEditorMarker>;

  { 주의: <c>FMarkers</c> 의 열쇠는 <b>0 기준</b>이다(<c>SetMarkers</c> 가 그렇게 담는다). }
  if not FMarkers.TryGetValue(ALine - 1, LList) then
  begin
    Exit;
  end;

  for var LMarker in LList do
  begin
    { 주의: 열거형 값이 <b>1·2·4·8</b> 이라 그냥 견주면 나쁜 쪽이 크다(선언부 참조). }
    if not Result or (LMarker.Severity > ASeverity) then
    begin
      ASeverity := LMarker.Severity;
      Result := True;
    end;
  end;
end;

procedure TCodeEditor.SetIssueInlineMessage(const AValue: Boolean);
begin
  if FIssueInlineMessage = AValue then
  begin
    Exit;
  end;

  FIssueInlineMessage := AValue;
  Invalidate;
end;

procedure TCodeEditor.SetGutterIssueIcons(const AValue: Boolean);
begin
  if FGutterIssueIcons = AValue then
  begin
    Exit;
  end;

  FGutterIssueIcons := AValue;

  Invalidate;
end;

{ 거터의 표시 칸에 이 줄의 문제 표식을 그린다.

  주의: <b>글리프가 아니라 <u>점</u>이다.</b> 표시 칸은 96DPI 기준 20px 이고 그 자리는 이미
  북마크 캡이 쓰고 있다 — 거기에 느낌표·삼각형을 욱여넣으면 무슨 모양인지 알아볼 수 없는
  얼룩이 된다. 점은 <b>작아도 색이 읽힌다</b>(빨강·주황·파랑), 그리고 사용자가 알아야 할
  것은 「이 줄에 무엇이 있다」와 「얼마나 나쁜가」 둘뿐이다. 무엇인지는 밑줄에 마우스를
  올리면 말해 주고, 목록 패널이 한꺼번에 보여 준다.

  주의: <b>왼쪽에 붙인다</b> — 북마크 캡은 <c>Bookmarks.LeftMargin</c>(기본 2)부터 칸을 거의 다
  쓰므로, 겹치는 줄에서는 캡이 이 점을 덮는다(호출 순서로 그렇게 정했다 — 코어의
  <c>DoPaintLineGutter</c> 주석). 왼쪽 끝에 두면 캡의 둥근 모서리 바깥으로 <b>살짝 비쳐</b>
  둘 다 있다는 것이 그래도 읽힌다. }
procedure TCodeEditor.DoPaintLineGutter(const ALine: Integer; const ARect: TRect);
const
  { 점 지름·왼쪽 여백 — 96DPI 기준 논리값이다(쓰는 자리에서 배율로 올린다). }
  DOT_D_96 = 6;
  DOT_X_96 = 1;
  { 이보다 작아지면 점이 아니라 티끌이라 색도 안 읽힌다 — 그럴 바엔 그리지 않는다. }
  DOT_MIN = 3;
begin
  inherited;

  if Length(FRunMarks) > 0 then
  begin
    var LRun := RunMarkIndex(ALine - 1);
    if LRun >= 0 then
      PaintRunMark(FRunMarks[LRun], ARect);
  end;

  { 전구: 캐럿 줄에 고칠 수 있는 문제가 있으면 점 대신 — 노란 알과 회색 받침, 누를 자리를 적어 둔다 }
  if (ALine - 1 = TextPosition.Line) then
  begin
    FBulbLine := -1;
    var LFixable := False;
    var LList: TList<TEditorMarker>;
    if Assigned(FOnLightBulbClick) and FMarkers.TryGetValue(ALine - 1, LList) then
      for var LMarker in LList do
        if Length(LMarker.Fixes) > 0 then
          LFixable := True;
    if LFixable then
    begin
      var LSize := Min(ARect.Height - 2, Max(ARect.Width - 2, MulDiv(8, CurrentPPI, 96)));
      var LLeft := ARect.Left + 1;
      var LTop := ARect.Top + (ARect.Height - LSize) div 2;
      var LBulb := (LSize * 2) div 3;
      D2D.FillCircle(LLeft + LSize div 2, LTop + LBulb div 2 + 1, LBulb div 2 + 1, TColor($00C8F0));
      D2D.FillRect(Rect(LLeft + LSize div 2 - LBulb div 4, LTop + LBulb, LLeft + LSize div 2 + LBulb div 4 + 1, LTop + LSize),
        TColor($808080));
      FBulbLine := ALine - 1;
      FBulbRect := Rect(ARect.Left, ARect.Top, ARect.Right, ARect.Bottom);
      Exit;
    end;
  end;

  { 주의: <b>줄 높이를 따라 키운다 — <c>CurrentPPI</c> 만으로는 모자란다.</b> 앱의 글자 확대는
    <c>ScaleBy</c> 로 오므로 <c>CurrentPPI</c> 를 <b>바꾸지 않는다</b>(Vcl.Controls 의 그 주석).
    DPI 만 보면 크게 키운 글자 사이에 <b>점만 옛 크기로</b> 남아 티끌이 된다. }
  var LX := ARect.Left + MulDiv(DOT_X_96, CurrentPPI, 96);
  var LD := Min(Max(MulDiv(DOT_D_96, CurrentPPI, 96), ARect.Height div 3), ARect.Right - LX);
  var LCenterX := LX + LD div 2;
  var LCenterY := ARect.Top + ARect.Height div 2;

  { 줄 표식(재정의): 문제 점이 없는 줄에 — 위 삼각형은 조상 것을 재정의, 아래는 후손이 재정의 }
  var LGlyph := LineGlyphIndex(ALine - 1);
  if LGlyph >= 0 then
  begin
    FGlyphLeft := ARect.Left;
    FGlyphRight := ARect.Right;
    var LDotted: TEditorMarkerSeverity;
    if not (FGutterIssueIcons and (FMarkers.Count > 0) and LineWorstSeverity(ALine, LDotted)) then
    begin
      if LD < DOT_MIN then
        Exit;
      var LHalf := LD div 2;
      var LBoth := FLineGlyphs[LGlyph].Overrides and FLineGlyphs[LGlyph].Overridden;
      var LGap := Max(1, MulDiv(1, CurrentPPI, 96));
      var LHeight := Min(ARect.Height, Max(2, LD * 3 div 4));
      if LBoth then
        LHeight := Min(LHeight, (ARect.Height - LGap) div 2);
      if LHeight < 2 then
        Exit;
      var LRadius := Min(CurrentPPI / 192, LHeight / 6);
      var LTop := LCenterY - LHeight div 2;
      if LBoth then
        LTop := LCenterY - LHeight - LGap div 2;
      if FLineGlyphs[LGlyph].Overrides then
        D2D.FillTriangleSoft(Point(LCenterX, LTop), Point(LCenterX + LHalf, LTop + LHeight),
          Point(LCenterX - LHalf, LTop + LHeight), TColor($C07830), LRadius);
      if FLineGlyphs[LGlyph].Overridden then
      begin
        if LBoth then
          Inc(LTop, LHeight + LGap);
        D2D.FillTriangleSoft(Point(LCenterX - LHalf, LTop), Point(LCenterX + LHalf, LTop),
          Point(LCenterX, LTop + LHeight), TColor($3C9A3C), LRadius);
      end;
      Exit;
    end;
  end;

  if not FGutterIssueIcons or (FMarkers.Count = 0) then
  begin
    Exit;
  end;

  var LSeverity: TEditorMarkerSeverity;

  if not LineWorstSeverity(ALine, LSeverity) then
  begin
    Exit;
  end;

  if LD < DOT_MIN then
  begin
    Exit;
  end;

  D2D.FillCircle(LCenterX, LCenterY, LD div 2,
    MarkerSeverityColor(LSeverity));
end;

{ 마커가 있는 자리들을 <b>줄·칸 차례</b>로 모은다. 같은 자리는 한 번만 담는다. }
function TCodeEditor.IssuePositions: TArray<TEditorPosition>;
begin
  Result := nil;

  for var LPair in FMarkers do
  begin
    for var LMarker in LPair.Value do
    begin
      var LPos: TEditorPosition;

      LPos.Line := LMarker.Range.StartLine;
      LPos.Column := LMarker.Range.StartColumn;

      var LFound := False;

      for var LHave in Result do
      begin
        if (LHave.Line = LPos.Line) and (LHave.Column = LPos.Column) then
        begin
          LFound := True;

          Break;
        end;
      end;

      if not LFound then
      begin
        Result := Result + [LPos];
      end;
    end;
  end;

  TArray.Sort<TEditorPosition>(Result, TComparer<TEditorPosition>.Construct(
    function(const A, B: TEditorPosition): Integer
    begin
      Result := A.Line - B.Line;

      if Result = 0 then
      begin
        Result := A.Column - B.Column;
      end;
    end));
end;

function TCodeEditor.Issues: TArray<TEditorMarker>;
begin
  Result := nil;

  for var LPair in FMarkers do
  begin
    for var LMarker in LPair.Value do
    begin
      { 주의: <b>시작 줄에 선 것만</b> 담는다 — 여러 줄짜리 마커는 줄마다 등록돼 있다(선언부 주석). }
      if LPair.Key = LMarker.Range.StartLine - 1 then
      begin
        Result := Result + [LMarker];
      end;
    end;
  end;

  TArray.Sort<TEditorMarker>(Result, TComparer<TEditorMarker>.Construct(
    function(const A, B: TEditorMarker): Integer
    begin
      Result := A.Range.StartLine - B.Range.StartLine;

      if Result = 0 then
      begin
        Result := A.Range.StartColumn - B.Range.StartColumn;
      end;
    end));
end;

function TCodeEditor.IssueCount: Integer;
begin
  Result := Length(IssuePositions);
end;

function TCodeEditor.GoToNextIssue(AForward: Boolean): Boolean;
begin
  var LAll := IssuePositions;

  Result := Length(LAll) > 0;

  if not Result then
  begin
    Exit;
  end;

  { 주의: <c>TextPosition</c> 은 0 기준, 마커는 1 기준이다 — 여기서 한 번만 맞춘다. }
  var LNow := TextPosition;
  var LLine := LNow.Line + 1;
  var LChar := LNow.Char + 1;
  var LPick := -1;

  if AForward then
  begin
    for var I := 0 to High(LAll) do
    begin
      if (LAll[I].Line > LLine) or ((LAll[I].Line = LLine) and (LAll[I].Column > LChar)) then
      begin
        LPick := I;

        Break;
      end;
    end;

    { 뒤에 없으면 <b>처음으로 되돌아 감는다</b>(선언부 주석). }
    if LPick < 0 then
    begin
      LPick := 0;
    end;
  end
  else
  begin
    for var I := High(LAll) downto 0 do
    begin
      if (LAll[I].Line < LLine) or ((LAll[I].Line = LLine) and (LAll[I].Column < LChar)) then
      begin
        LPick := I;

        Break;
      end;
    end;

    if LPick < 0 then
    begin
      LPick := High(LAll);
    end;
  end;

  { 주의: <b>화면 가운데</b>에 놓는다 — 문제만 보이고 그 앞뒤가 안 보이면 무엇이 잘못됐는지 모른다. }
  { 주의: <c>GoToLineAndSetPosition</c> 의 줄은 <b>0 기준</b>이다(<c>TextPosition.Line</c> 과 같다) — 마커는 1 기준이라
    빼서 넘긴다. 빼지 않아 늘 한 줄 아래로 갔다(실측 2026-10-06, LumiIss: 7행 오류에서 8행으로). }
  GoToLineAndSetPosition(LAll[LPick].Line - 1, LAll[LPick].Column, rpMiddle);
end;

procedure TCodeEditor.ClearLint;
begin
  { 주의: <b>세대를 올려 돌고 있는 검사를 버린다</b> — 그러지 않으면 방금 지운 마커를 그 검사가
    도로 앉힌다. }
  Inc(FLintGeneration);
  ClearMarkers;
end;

procedure TCodeEditor.DoLanguageRescan;
begin
  inherited;

  RunLint;
end;

procedure TCodeEditor.Lint;
begin
  RunLint;
end;

procedure TCodeEditor.RunLint;
var
  { 주의: <b>클로저가 잡는 변수는 <u>인라인 선언이 아니라</u> <c>var</c> 블록이다</b>(CLAUDE.md).
    인라인 변수를 익명 메서드가 캡처하면 컴파일이 막힌다.
    주의: <c>LProc</c> 에 <b>타입을 적는다</b> — <c>var LProc := FOnLint</c> 로 두면 델파이가
      「함수를 <b>부른</b> 결과」로 읽어 «Not enough actual parameters» 가 난다(실측). }
  LLines: TArray<string>;
  LGeneration: Integer;
  LToken: IAliveToken;
  LProc: TLintProc;
begin
  if not FLintEnabled or not Assigned(FOnLint) or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  { 주의: <b>줄을 <u>지금</u> 베껴 둔다.</b> 워커는 잠시 뒤에 도는데 그때 <c>Lines</c> 는 이미
    다른 글일 수 있고, 무엇보다 <b>VCL 객체라 워커가 만지면 안 된다</b>. 배열 하나를 뜨는
    값은 규칙을 다 도는 값에 비하면 없는 것과 같다. }
  SetLength(LLines, Lines.Count);

  for var I := 0 to Lines.Count - 1 do
  begin
    LLines[I] := Lines[I];
  end;

  Inc(FLintGeneration);

  LGeneration := FLintGeneration;
  LToken := FLintAlive;
  LProc := FOnLint;

  { 주의: <c>System.Async.</c> 로 한정한다 — 다른 유닛에도 <c>Run</c> 이 있어 <c>E2250 no overloaded
    version of 'Run'</c> 이 난다(<c>System.Global</c>·<c>System.Settings</c> 를 uses 에 들이면서 드러났다).
    한정하면 그 다툼이 사라지고 어느 <c>Run</c> 인지도 읽는 사람에게 보인다. }
  System.Async.TAsync.Run(
    procedure
    begin
      { 주의: <b>취소는 <u>세대 비교</u>다</b> — 사람이 계속 치면 새 검사가 걸리고, 그 순간부터
        이 검사의 결과는 옛 글의 것이라 쓸 수 없다. 규칙이 긴 루프에서 이따금 물어본다. }
      var LMarkers: TArray<TEditorMarker> := LProc(LLines,
        function: Boolean
        begin
          Result := not LToken.Alive or (LGeneration <> FLintGeneration);
        end);

      TAsync.PostAlive(LToken,
        procedure
        begin
          { 주의: <b>늦게 도착한 결과는 버린다.</b> 이 검사가 도는 동안 사람이 더 쳤으면 세대가
            달라져 있다 — 그대로 앉히면 <b>앞의 결과가 새 결과를 덮어</b> 엉뚱한 줄에 밑줄이
            남는다(줄이 줄어든 문서에서 특히 눈에 띈다). }
          if LGeneration <> FLintGeneration then
          begin
            Exit;
          end;

          SetMarkers(LMarkers);
        end);
    end, nil);
end;

function TCodeEditor.MarkerMessagesAt(const ATextPosition: TTextEditorTextPosition): string;
begin
  Result := '';

  if FMarkers.Count = 0 then
  begin
    Exit;
  end;

  var LList: TList<TEditorMarker>;

  if not FMarkers.TryGetValue(ATextPosition.Line, LList) then
  begin
    Exit;
  end;

  { 주의: <b>줄·칸 셈이 두 가지다</b> — <c>TTextEditorTextPosition</c> 은 0 기준, 마커의
    <c>Range</c> 는 1 기준이다. 여기서 한 번만 맞춘다. }
  var LLine1 := ATextPosition.Line + 1;
  var LChar1 := ATextPosition.Char + 1;

  for var LMarker in LList do
  begin
    var LFrom := 1;
    var LTo := MaxInt;

    if LLine1 = LMarker.Range.StartLine then
    begin
      LFrom := LMarker.Range.StartColumn;
    end;

    if LLine1 = LMarker.Range.EndLine then
    begin
      LTo := LMarker.Range.EndColumn;
    end;

    if (LChar1 >= LFrom) and (LChar1 <= LTo) then
    begin
      { 주의: <b>겹친 마커는 줄을 바꿔 잇는다</b> — 한 자리에 문제가 둘일 수 있고, 먼저 찾은 것만
        보이면 나머지는 있는 줄도 모른다. }
      if Result <> '' then
      begin
        Result := Result + '<br>';
      end;

      { 주의: <b>이름과 까닭을 나눠 보인다</b>(사용자 지시 2026-09-15). 한 줄로 이어 붙이면
        「무슨 문제인가」와 「왜 문제인가」가 뭉개져, 급히 볼 때 어느 쪽도 눈에 안 들어온다.
        주의: <c>THintWindow</c> 가 <c>&lt;b&gt;</c>·<c>&lt;br&gt;</c> 를 렌더한다 — 평문 툴팁이면
        태그가 그대로 보이므로, 마크업을 쓰는 이상 <b>줄바꿈도 태그로</b> 맞춘다. }
      if LMarker.Title <> '' then
      begin
        Result := Result + '<b>' + LMarker.Title + '</b><br>';
      end;

      Result := Result + LMarker.Message;
      if Length(LMarker.Fixes) > 0 then
      begin
        Result := Result + '<br><i>' + (if FQuickFixHint <> '' then FQuickFixHint else SQuickFixHint) + '</i>';
      end;
    end;
  end;
end;

function TCodeEditor.LineMarkerFixes(const ALine: Integer): TArray<TEditorMarkerFix>;
begin
  Result := nil;
  var LList: TList<TEditorMarker>;
  if FMarkers.TryGetValue(ALine, LList) then
    for var LMarker in LList do
      Result := Result + LMarker.Fixes;
end;

function TCodeEditor.MarkerFixesAt(const ALine, AChar: Integer): TArray<TEditorMarkerFix>;
begin
  Result := nil;
  var LList: TList<TEditorMarker>;
  if not FMarkers.TryGetValue(ALine, LList) or (LList = nil) then
  begin
    Exit;
  end;

  var LLine1 := ALine + 1;
  for var LMarker in LList do
  begin
    if Length(LMarker.Fixes) = 0 then
    begin
      Continue;
    end;

    var LFrom := 1;
    var LTo := MaxInt;
    if LLine1 = LMarker.Range.StartLine then
    begin
      LFrom := LMarker.Range.StartColumn;
    end;

    if LLine1 = LMarker.Range.EndLine then
    begin
      LTo := LMarker.Range.EndColumn;
    end;

    if (AChar >= LFrom) and (AChar <= LTo) then
    begin
      Result := Result + LMarker.Fixes;
    end;
  end;
end;

procedure TCodeEditor.ApplyMarkerFix(const AFix: TEditorMarkerFix);
begin
  if (AFix.Range.StartLine < 1) or (AFix.Range.EndLine > Lines.Count) then
  begin
    Exit;
  end;

  BeginUndoBlock;
  try
    var LStart: TTextEditorTextPosition;
    LStart.Char := AFix.Range.StartColumn;
    LStart.Line := AFix.Range.StartLine - 1;
    var LEnd: TTextEditorTextPosition;
    LEnd.Char := AFix.Range.EndColumn;
    LEnd.Line := AFix.Range.EndLine - 1;
    // 주의: 캐럿부터 옮긴다 — 시작과 끝이 같은(끼워 넣기) 범위는 선택이 생기지 않아, 글이 지정한 자리가 아니라
    //   직전 캐럿 자리에 들어갔다(CTE 추출에서 WITH 가 문장 머리가 아닌 JOIN 뒤에 붙었다).
    TextPosition := LStart;
    SelectionStartPosition := LStart;
    SelectionEndPosition := LEnd;
    SelectedText := AFix.NewText;
  finally
    EndUndoBlock;
  end;
end;

function TCodeEditor.GetHoverInfo(const AWord: string): string;
begin
  Result := inherited GetHoverInfo(AWord);

  if Result <> '' then
  begin
    Exit;
  end;

  Result := MarkerMessagesAt(HoverTextPosition);

  if (Result = '') and Assigned(FOnHoverInfo) then
  begin
    FOnHoverInfo(Self, HoverTextPosition, False, Result);
  end;
end;

function TCodeEditor.HasHoverInfoAt(const ATextPosition: TTextEditorTextPosition): Boolean;
begin
  { 주의: <b>같은 함수로 찾는다</b> — 「뜰까」와 「무엇이 뜰까」가 다른 셈을 쓰면, 타이머는 도는데
    내용이 비어 <b>아무 일도 안 일어나는</b> 자리가 생긴다(반대도 마찬가지다). }
  Result := MarkerMessagesAt(ATextPosition) <> '';

  if not Result and Assigned(FOnHoverInfo) then
  begin
    var LInfo := '';
    FOnHoverInfo(Self, ATextPosition, True, LInfo);
    Result := LInfo <> '';
  end;
end;

function TCodeEditor.DoGetLineEndText(const ALine: Integer; var AColor: TColor;
  var ABackColor: TColor): string;
begin
  Result := inherited DoGetLineEndText(ALine, AColor, ABackColor);

  if Result = '' then
  begin
    Result := IssueLineEndText(ALine, AColor, ABackColor);
  end;

  if ALine - 1 = FLineEndHostLine then
  begin
    FLineEndHostLine := -1;
  end;

  FPaintedNote := -1;

  if (Result = '') and (Length(FLineNotes) > 0) then
  begin
    var LNote := LineNoteIndex(ALine - 1);
    if LNote >= 0 then
    begin
      Result := FLineNotes[LNote].Text;
      FPaintedNote := LNote;

      { 옛 결과는 줄 번호의 색으로, 판 없이 — 지금 것으로 읽히지 않게 }
      if not FLineNotes[LNote].IsOld then
      begin
        ABackColor := Vcl.Themes.Theme('status.danger');
        AColor := BlendColor(ABackColor, Colors.EditorForeground, 0.35);
      end;

      Exit;
    end;
  end;

  if (Result <> '') or not Assigned(FOnLineEndText) then
  begin
    Exit;
  end;

  FOnLineEndText(Self, ALine - 1, Result);

  if Result <> '' then
  begin
    FLineEndHostLine := ALine - 1;
  end;
end;

function TCodeEditor.IssueLineEndText(const ALine: Integer; var AColor: TColor;
  var ABackColor: TColor): string;
begin
  Result := '';

  if not FIssueInlineMessage or (FMarkers.Count = 0) then
  begin
    Exit;
  end;

  { 주의: <b>캐럿이 있는 줄만</b>(사용자 지시 2026-09-15). 모든 줄에 붙이는 방식(Error Lens 기본)은
      코드에는 맞아도 <b>산문에서는 글을 읽을 수 없게</b> 한다 — 문단마다 오른쪽에 글이 하나 더
      붙는 셈이다. 읽을 땐 물결만 보이고, 고치러 그 줄에 가면 까닭이 저절로 나온다. }
  if ALine <> TextPosition.Line + 1 then
  begin
    Exit;
  end;

  var LList: TList<TEditorMarker>;

  { 주의: <c>FMarkers</c> 의 열쇠는 <b>0 기준</b>이다. }
  if not FMarkers.TryGetValue(ALine - 1, LList) or (LList.Count = 0) then
  begin
    Exit;
  end;

  { 주의: <b>짧은 이름만 쓴다</b> — 줄 끝은 자리가 없다. 까닭은 호버와 문제 패널이 말한다.
    이름이 없는 마커(다른 린터)는 어쩔 수 없이 까닭을 쓴다. }
  for var LMarker in LList do
  begin
    if Result <> '' then
    begin
      Result := Result + ' · ';
    end;

    if LMarker.Title <> '' then
    begin
      Result := Result + LMarker.Title;
    end
    else
    begin
      Result := Result + LMarker.Message;
    end;
  end;

  var LSeverity: TEditorMarkerSeverity;

  if LineWorstSeverity(ALine, LSeverity) then
  begin
    { 주의: <b>색으로 등급을 말하는 것은 <u>판</u>이고, 글자는 읽히는 것이 먼저다.</b> 둘을 같은
      색으로 두면 옅은 판 위에 같은 색 글자가 올라가 <b>대비가 사라진다</b> — 판만 보이고
      글은 안 읽혔다(실측 2026-09-15). 글자는 본문 색을 그대로 쓴다. }
    ABackColor := MarkerSeverityColor(LSeverity);
    AColor := Colors.EditorForeground;
  end;
end;

procedure TCodeEditor.ClearMarkers;
begin
  for var LList in FMarkers.Values do
    LList.Free;

  FMarkers.Clear;
  Invalidate;

  { 주의: <c>SetMarkers</c> 도 이 함수를 먼저 부른다 — 거기서 다시 한 번 알리므로 <b>두 번</b> 오지만,
    「비었다 → 채워졌다」는 실제로 두 번 바뀐 것이 맞다(목록이 잠깐 비는 편이 거짓말보다 낫다). }
  if Assigned(FOnIssuesChanged) then
  begin
    FOnIssuesChanged(Self);
  end;
end;

procedure TCodeEditor.SetMarkers(const AMarkers: TArray<TEditorMarker>);
begin
  ClearMarkers;
  // 코어 D2D 진단 물결 밑줄도 함께 초기화 — 실제 렌더는 코어(TCustomTextEditor)가 담당한다.
  // (기존 FMarkers 표면은 OnCustomTokenAttribute 소비처 호환을 위해 그대로 유지한다.)
  ClearDiagnostics;

  for var LMarker in AMarkers do
  begin
    // 멀티라인 마커: 범위 내 모든 줄(0-base)에 등록해 각 줄에서 렌더되도록 한다.
    var LFrom := LMarker.Range.StartLine - 1;
    var LTo   := LMarker.Range.EndLine - 1;
    if LTo < LFrom then
      LTo := LFrom;

    var LWaveColor := MarkerSeverityColor(LMarker.Severity);

    for var LLine0 := LFrom to LTo do
    begin
      var LList: TList<TEditorMarker>;
      if not FMarkers.TryGetValue(LLine0, LList) then
      begin
        LList := TList<TEditorMarker>.Create;
        FMarkers.Add(LLine0, LList);
      end;

      LList.Add(LMarker);

      // 줄별 유효 컬럼 구간(0-base, 배타): 시작 줄 [StartColumn-1, 줄끝) / 끝 줄 [0, EndColumn-1) /
      // 중간 줄 [0, 줄끝). 끝(줄끝)은 코어 렌더가 줄 길이로 클램프하도록 MaxInt 로 넘긴다.
      var LStartCol := 0;
      var LEndCol := MaxInt;
      if LLine0 = LMarker.Range.StartLine - 1 then
        LStartCol := LMarker.Range.StartColumn - 1;
      if LLine0 = LMarker.Range.EndLine - 1 then
        LEndCol := LMarker.Range.EndColumn - 1;

      AddDiagnostic(LLine0, LStartCol, LEndCol, LWaveColor, LMarker.Faded);
    end;
  end;

  Invalidate;

  { 주의: <b>여기서 한 번 더 알린다.</b> 위에서 <c>ClearMarkers</c> 를 지나며 이미 한 번 갔지만
    그때는 <b>목록이 빈 상태</b>였다 — 그것만 믿는 쪽은 새 결과를 영영 못 본다.
    「비었다 → 채워졌다」는 실제로 두 번 바뀐 것이 맞다(목록이 한 프레임 비는 편이 거짓말보다 낫다). }
  if Assigned(FOnIssuesChanged) then
  begin
    FOnIssuesChanged(Self);
  end;
end;

// ---------------------------------------------------------------------------
// Decorations
// ---------------------------------------------------------------------------
function TCodeEditor.AddDecoration(
  const AStartLine, AStartCol, AEndLine, AEndCol: Integer;
  const AClassName: string; const AOptionsJson: string): Integer;
var
  LDeco: TDecoration;
begin
  LDeco.StartLine   := AStartLine;
  LDeco.StartColumn := AStartCol;
  LDeco.EndLine     := AEndLine;
  LDeco.EndColumn   := AEndCol;
  LDeco.ClassName   := AClassName;

  Result := FNextDecoId;
  Inc(FNextDecoId);

  FDecorations.Add(Result, LDeco);
  Invalidate;
end;

procedure TCodeEditor.RemoveDecoration(const AId: Integer);
begin
  FDecorations.Remove(AId);
  Invalidate;
end;

procedure TCodeEditor.ClearDecorations;
begin
  FDecorations.Clear;
  Invalidate;
end;

procedure TCodeEditor.SetLinkHighlight(const ALine0, AStartChar, AEndChar: Integer);
begin
  // 같은 구간이면 재그리기 생략(호버 이동 시 매 픽셀마다 Invalidate 되는 것 방지).
  if (FLinkLine = ALine0) and (FLinkStartChar = AStartChar) and (FLinkEndChar = AEndChar) then
  begin
    Exit;
  end;

  FLinkLine      := ALine0;
  FLinkStartChar := AStartChar;
  FLinkEndChar   := AEndChar;
  Invalidate;
end;

procedure TCodeEditor.ClearLinkHighlight;
begin
  if FLinkLine < 0 then
  begin
    Exit;
  end;

  FLinkLine      := -1;
  FLinkStartChar := 0;
  FLinkEndChar   := 0;
  Invalidate;
end;

function TCodeEditor.ApplyPrettyComment(const AComment: string; var AForeground: TColor;
  var AStyles: TFontStyles): Boolean;
const
  TAGS: array[0..4] of string = ('TODO', 'FIXME', 'HACK', 'NOTE', 'BUG');
begin
  Result := False;

  // AComment 는 '//' 부터 시작하는 줄 주석 텍스트.
  var LTrim := AComment.TrimLeft;
  if not LTrim.StartsWith('//') then
  begin
    Exit;
  end;

  // '//' 이후의 첫 의미 문자/키워드로 마커를 판별한다.
  var LRest := LTrim.Substring(2).TrimLeft;
  if LRest = '' then
  begin
    Exit;   // 빈 '//' 는 일반 주석
  end;

  // 주석 처리된 코드(// // ...) — 취소선 + 흐림
  if LRest.StartsWith('//') then
  begin
    AForeground := TColor($00787878);   // 회색 RGB(120,120,120)
    AStyles := AStyles + [fsStrikeOut];
    Result := True;
    Exit;
  end;

  case LRest.Chars[0] of
    '!':
    begin
      AForeground := TColor($003030E0);   // 빨강 RGB(224,48,48)
      Result := True;
    end;
    '?':
    begin
      AForeground := TColor($00E09030);   // 파랑 RGB(48,144,224)
      Result := True;
    end;
    '*':
    begin
      AForeground := TColor($005ABE5A);   // 초록 RGB(90,190,90)
      Result := True;
    end;
  end;

  if Result then
  begin
    Exit;
  end;

  // TODO/FIXME/HACK/NOTE/BUG (대소문자 무시) → 주황
  for var LTag in TAGS do
  begin
    if LRest.StartsWith(LTag, True) then
    begin
      AForeground := TColor($002896E6);   // 주황 RGB(230,150,40)
      Result := True;
      Exit;
    end;
  end;
end;

function TCodeEditor.FindLineCommentStart(const ALineText: string): Integer;
begin
  Result := -1;

  var LInStr := #0;   // 0 = 문자열 밖, 그 외 = 여는 따옴표 문자
  var I := 1;         // string 은 1-based
  while I <= ALineText.Length do
  begin
    var LCh := ALineText[I];
    if LInStr <> #0 then
    begin
      if LCh = '\' then
      begin
        Inc(I);   // 이스케이프 문자 건너뜀
      end
      else
      if LCh = LInStr then
      begin
        LInStr := #0;
      end;
    end
    else
    begin
      if (LCh = '"') or (LCh = '''') or (LCh = '`') then
      begin
        LInStr := LCh;
      end
      else
      if (LCh = '/') and (I < ALineText.Length) and (ALineText[I + 1] = '/') then
      begin
        Result := I - 1;   // 0-based 시작 위치
        Exit;
      end;
    end;

    Inc(I);
  end;
end;

function TCodeEditor.DoGetPrettyCommentColor(const ALineText: string; const ATokenPos: Integer;
  const ADefault: TColor; var AStyles: TFontStyles; out AApplied: Boolean): TColor;
begin
  AApplied := False;
  Result := ADefault;

  if not FPrettyComments then
  begin
    Exit;
  end;

  var LCommentCol := FindLineCommentStart(ALineText);   // 0-based, -1 = 없음
  if LCommentCol < 0 then
  begin
    Exit;   // 이 줄에 줄 주석 없음
  end;

  if ATokenPos < LCommentCol then
  begin
    Exit;   // 주석 시작 이전 토큰(코드) — 그대로
  end;

  // 주석 시작(//)부터의 텍스트로 마커를 판별한다.
  var LComment := ALineText.Substring(LCommentCol);
  var LFg := ADefault;
  if ApplyPrettyComment(LComment, LFg, AStyles) then
  begin
    AApplied := True;
    Result := LFg;
  end;
end;

// ---------------------------------------------------------------------------
// Language registration
// ---------------------------------------------------------------------------
procedure TCodeEditor.RegisterLanguage(const ALangId, AMonarchJson: string);
begin
  var LReport: string;
  var LConverted := ConvertMonarch(AMonarchJson, ALangId, LReport);

  var LStream := TStringStream.Create(LConverted, TEncoding.UTF8);
  try
    Highlighter.LoadFromStream(LStream);
  finally
    LStream.Free;
  end;
end;

procedure TCodeEditor.RegisterTheme(const AId, AJson: string);
begin
  var LTmpFile := TPath.GetTempFileName;
  try
    TFile.WriteAllText(LTmpFile, AJson, TEncoding.UTF8);
    Highlighter.Colors.LoadFromFile(LTmpFile);
  finally
    if TFile.Exists(LTmpFile) then
      TFile.Delete(LTmpFile);
  end;
end;

procedure TCodeEditor.RegisterSnippets(const ALangId, ASnippetsJson: string);
begin
  // VSCode snippet format:
  //   { "name": { "prefix": "keyword", "body": ["line1", "line2"], "description": "..." } }
  // Best-effort parse; on any exception, silently ignore.
  try
    var LObj := TJsonHelper.TryParseObj(ASnippetsJson);
    if not Assigned(LObj) then
      Exit;

    try
      for var LPair in LObj do
      begin
        if (LObj.Types[LPair.Name] <> jdtObject) then
          Continue;

        var LSnippetObj := LObj.O[LPair.Name];
        var LPrefix     := LSnippetObj.Str('prefix');
        var LDesc       := LSnippetObj.Str('description', LPair.Name);

        var LBodyText := '';

        { body 는 줄 배열이 표준이지만 한 줄 문자열로 적힌 것도 받아 준다. }
        if LSnippetObj.Contains('body') then
        begin
          if (LSnippetObj.Types['body'] = jdtArray) then
          begin
            var LBodyArr := LSnippetObj.A['body'];
            for var LI := 0 to LBodyArr.Count - 1 do
              LBodyText := LBodyText + LBodyArr.S[LI] + sLineBreak;
          end
          else
          begin
            LBodyText := LSnippetObj.S['body'];
          end;
        end;

        if LPrefix = '' then
          Continue;

        var LItem := CompletionProposal.Snippets.Items.Add;
        LItem.Keyword     := LPrefix;
        LItem.Description := LDesc;
        LItem.Snippet.Text := LBodyText;
      end;
    finally
      LObj.Free;
    end;
  except
    // パース失敗は無視
  end;
end;

// ---------------------------------------------------------------------------
// Keyboard macro (record / playback) — TTextEditorMacroRecorder 래핑
// SCEditor 의 매크로 기록/재생 기능을 네이티브로 이식.
// ---------------------------------------------------------------------------
procedure TCodeEditor.MacroRecordToggle;
begin
  if FMacro.State = msRecording then
    FMacro.Stop
  else
  begin
    if FMacro.State <> msStopped then
      FMacro.Stop;
    FMacro.RecordMacro(Self);
  end;
end;

procedure TCodeEditor.MacroPlay;
begin
  if FMacro.State <> msStopped then
    FMacro.Stop;

  if not FMacro.IsEmpty then
    FMacro.PlaybackMacro(Self);
end;

procedure TCodeEditor.MacroStop;
begin
  FMacro.Stop;
end;

function TCodeEditor.MacroState: TTextEditorMacroState;
begin
  Result := FMacro.State;
end;

function TCodeEditor.MacroIsEmpty: Boolean;
begin
  Result := FMacro.IsEmpty;
end;

procedure TCodeEditor.MacroSaveToFile(const AFileName: string);
begin
  FMacro.SaveToFile(AFileName);
end;

procedure TCodeEditor.MacroLoadFromFile(const AFileName: string);
begin
  if TFile.Exists(AFileName) then
    FMacro.LoadFromFile(AFileName);
end;

function MacroSlotPath(const ASlot: Integer): string;
begin
  Result := TPath.Combine(ExtractFilePath(ParamStr(0)),
    Format('macro_slot_%d.tmac', [ASlot]));
end;

procedure TCodeEditor.MacroSaveSlot(const ASlot: Integer);
begin
  MacroSaveToFile(MacroSlotPath(ASlot));
end;

procedure TCodeEditor.MacroLoadSlot(const ASlot: Integer);
begin
  MacroLoadFromFile(MacroSlotPath(ASlot));
end;

procedure TCodeEditor.ToggleBookmarkSlot(const ASlot: Integer);
begin
  // 현재 캐럿 위치에 해당 슬롯 북마크를 설정/해제(토글).
  ToggleBookmark(ASlot);
end;

procedure TCodeEditor.GoToBookmarkSlot(const ASlot: Integer);
begin
  // 해당 슬롯 북마크가 설정돼 있으면 그 위치로 이동(없으면 무동작).
  GoToBookmark(ASlot);
end;


{$REGION 'TCodeEditor (보기·찾기·편집 계약)'}
function TCodeEditor.CanView(ACommand: TViewCommand): Boolean;
begin
  Result := ACommand in [vwZoomIn, vwZoomOut, vwZoomReset, vwExpandAll, vwCollapseAll];
end;

procedure TCodeEditor.ExecuteView(ACommand: TViewCommand);
begin
  case ACommand of
    vwZoomIn:
      ZoomIn;
    vwZoomOut:
      ZoomOut;
    vwZoomReset:
      ZoomReset;
    vwExpandAll:
      ExpandAll;
    vwCollapseAll:
      CollapseAll;
  end;
end;

function TCodeEditor.CanFind(ACommand: TFindCommand): Boolean;
begin
  case ACommand of
    fdFind, fdFindNext, fdFindPrev, fdFindFirst:
      Result := Text <> '';
    fdReplace:
      Result := (Text <> '') and not ReadOnly;
  else
    Result := False;
  end;
end;

procedure TCodeEditor.ExecuteFind(ACommand: TFindCommand);
begin
  { 찾기 창을 닫으면 강조와 함께 찾던 말도 비워진다 — F3 은 그 말을 이어서 찾고, 강조는 다시 남기지 않는다 }
  if (ACommand in [fdFindNext, fdFindPrev]) and (SearchString = '') and Assigned(FFindController) and
    (FFindController.FindText <> '') then
  begin
    if ACommand = fdFindNext then
      FFindController.FindNext
    else
      FFindController.FindPrevious;
    if not (Assigned(FFindDialog) and FFindDialog.Visible) then
      FFindController.ClearHighlight;
    Exit;
  end;

  case ACommand of
    fdFind:
      ShowFindDialog(sfmFind);
    fdFindNext:
      FindNext;
    fdFindPrev:
      FindPrevious;
    fdReplace:
      ShowFindDialog(sfmReplace);
    fdFindFirst:
      if Search.SearchText = '' then
        ShowFindDialog(sfmFind)
      else
      begin
        MoveCaretToBeginning;
        FindNext;
      end;
  end;
end;

function TCodeEditor.CanCut: Boolean;
begin
  Result := SelectionAvailable and not ReadOnly;
end;

function TCodeEditor.CanCopy: Boolean;
begin
  Result := SelectionAvailable;
end;

function TCodeEditor.EditCanPaste: Boolean;
begin
  Result := not ReadOnly and CanPaste;
end;

function TCodeEditor.CanDelete: Boolean;
begin
  Result := SelectionAvailable and not ReadOnly;
end;

function TCodeEditor.CanSelectAll: Boolean;
begin
  Result := Text <> '';
end;

procedure TCodeEditor.EditCut;
begin
  CutToClipboard;
end;

procedure TCodeEditor.EditCopy;
begin
  CopyToClipboard;
end;

procedure TCodeEditor.EditPaste;
begin
  PasteFromClipboard;
end;

procedure TCodeEditor.EditDelete;
begin
  if CanDelete then
  begin
    DeleteSelection;
  end;
end;

procedure TCodeEditor.EditSelectAll;
begin
  SelectAll;
end;

function TCodeEditor.EditCanUndo: Boolean;
begin
  Result := not ReadOnly and CanUndo;
end;

function TCodeEditor.EditCanRedo: Boolean;
begin
  Result := not ReadOnly and CanRedo;
end;

procedure TCodeEditor.EditUndo;
begin
  DoUndo;
end;

procedure TCodeEditor.EditRedo;
begin
  DoRedo;
end;
{$ENDREGION}

var
  CodeEditorResStrings: array[0..6] of TResStringItem;

initialization
  CodeEditorResStrings[0].Res := @STextEditorCodeEditorIncludedHighlighterNotFound; CodeEditorResStrings[0].Name := 'STextEditorCodeEditorIncludedHighlighterNotFound';
  CodeEditorResStrings[1].Res := @STextEditorCodeEditorHighlighterNotFound; CodeEditorResStrings[1].Name := 'STextEditorCodeEditorHighlighterNotFound';
  CodeEditorResStrings[2].Res := @STextEditorCodeEditorFontNotMonospaceFormat; CodeEditorResStrings[2].Name := 'STextEditorCodeEditorFontNotMonospaceFormat';
  CodeEditorResStrings[3].Res := @STextEditorCodeEditorHighlighterFileMissing; CodeEditorResStrings[3].Name := 'STextEditorCodeEditorHighlighterFileMissing';
  CodeEditorResStrings[4].Res := @STextEditorCodeEditorHighlighterReadFailed; CodeEditorResStrings[4].Name := 'STextEditorCodeEditorHighlighterReadFailed';
  CodeEditorResStrings[5].Res := @STextEditorCodeEditorMarkerMessagesForLine; CodeEditorResStrings[5].Name := 'STextEditorCodeEditorMarkerMessagesForLine';
  CodeEditorResStrings[6].Res := @SQuickFixHint; CodeEditorResStrings[6].Name := 'SQuickFixHint';
  RegisterLangStrings('Vcl.TextEditor.CodeEditor', CodeEditorResStrings);

finalization
  UnregisterLangStrings(CodeEditorResStrings);

end.
