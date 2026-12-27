/// <summary>
///   테마 지원 멀티라인 텍스트 표시/편집 컨트롤 (Direct2D 자체 구현).
///   Task 1: TStrings 저장소 + 읽기전용 표시 + 수직 스크롤 + 가시행 가상화.
///   Task 2: 캐럿 + 키보드 내비 + 선택 + 마우스 hit-test + 깜빡임.
///   Task 4: WordWrap 레이아웃 + 수평 스크롤 + ScrollBars 매핑 마감.
///   Task 5: 멀티라인 IME(조합 인라인 표시·확정) + EM_LINESCROLL/EM_SCROLLCARET 호환 shim.
/// </summary>
unit Vcl.Memo;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Imm,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Color,
  Vcl.StdCtrls,
  Vcl.Controls,
  Vcl.Ime,
  Vcl.Direct2D,
  Vcl.EditMenu,
  Vcl.ScrollControl,
  Vcl.Style,          { TControlStyleState — ImeHighlightColor 의 인자 }
  Vcl.Themes,
  Vcl.EditMessages,   { Win32 에디트의 메시지(EM_SETSEL …) }
  Vcl.EditTarget,     { IEditTarget }
  Vcl.UIAProvider,
  Vcl.UITypes;
{$ENDREGION}

const
  /// <summary>메모의 글 둘레 안쪽 여백 기본값(96DPI 논리 px) — 좌우는 <c>Vcl.Edit</c> 의 좌우 여백(8)과 맞춘 값이다.</summary>
  CMemoPaddingX = 8;
  CMemoPaddingY = 4;

type
  /// <summary>커서 위치 — 논리 줄(Line) + 열(Col, 0-based 문자 인덱스).</summary>
  TMemoPos = record
    Line: Integer;
    Col: Integer;
  end;

  /// <summary>시각행(visual row) — 논리 줄 번호 + 시작 열 + 문자 수.</summary>
  TMemoRow = record
    Line: Integer;      // 논리 줄 인덱스
    StartCol: Integer;  // 시각행 시작 열 (0-based)
    Len: Integer;       // 이 시각행의 문자 수
  end;

  /// <summary>undo 레코드 — 삽입/삭제 원자 동작을 기록합니다.</summary>
  TMemoUndoRec = record
    Caret: TMemoPos;      // 동작 전 캐럿 위치
    Anchor: TMemoPos;     // 동작 전 선택 앵커 (Line=-1 = 선택 없음)
    InsertedText: string;   // 삽입된 텍스트 (삽입 동작 시)
    DeletedText: string;    // 삭제된 텍스트 (삭제 동작 시)
    DeletedAt: TMemoPos;  // 삭제/삽입이 일어난 시작 위치
  end;

  { 전방 선언 }
  TCustomMemo = class;

  /// <summary>TMemo 의 TStrings 저장소. 내부 TStringList 를 백킹으로 사용하며
  ///   변경 시 소유 메모의 LinesChanged 를 호출합니다.</summary>
  TMemoStrings = class(TStrings)
  private
    FList: TStringList;
    FMemo: TCustomMemo;
    /// <summary>줄바꿈이 든 문자열을 줄 배열로 가른다. 없으면 원문 한 개.</summary>
    /// <remarks>
    ///   주의: <b>한 항목 = 한 줄</b>이 이 목록의 불변식이다. 깨지면 <b>화면이 겹쳐 그려진다</b> —
    ///   그리기는 DirectWrite 가 하므로 개행이 든 항목은 <b>여러 줄로 그려지는데 높이는
    ///   한 줄로 계산</b>돼 다음 줄이 그 위에 포개진다.
    ///   <para>표준 <c>TMemo</c> 는 <c>Lines.Add(여러 줄)</c> 을 여러 줄로 풀어 주므로,
    ///   그쪽에서 그대로 옮겨 온 코드가 <b>조용히</b> 깨진다 — 예외도 경고도 없다
    ///   (예: JSON 을 통째로 <c>Add</c> 하면 글자가 겹친다).</para>
    /// </remarks>
    class function SplitToLines(const AStr: string): TArray<string>; static;
  protected
    function  Get(AIndex: Integer): string; override;
    function  GetCount: Integer; override;
    function  GetObject(AIndex: Integer): TObject; override;
    procedure Put(AIndex: Integer; const AStr: string); override;
    procedure PutObject(AIndex: Integer; AObject: TObject); override;
    procedure SetUpdateState(AUpdating: Boolean); override;
  public
    constructor Create(AMemo: TCustomMemo);
    destructor Destroy; override;
    /// <summary>모든 줄을 지웁니다.</summary>
    procedure Clear; override;
    /// <summary>줄 하나를 지웁니다.</summary>
    procedure Delete(AIndex: Integer); override;
    /// <summary>지정한 자리에 줄 하나를 끼워 넣습니다.</summary>
    procedure Insert(AIndex: Integer; const AStr: string); override;
  end;

  /// <summary>
  ///   메모의 글 둘레 안쪽 여백 — 기본은 좌우 8·위아래 4(96DPI 논리 px). 그룹 상자의
  ///   <c>TGroupBoxPadding</c> 과 같은 방식이다(기본값인 변은 폼 파일에 실리지 않는다).
  /// </summary>
  TMemoPadding = class(TPadding)
  protected
    class procedure InitDefaults(Margins: TMargins); override;
  published
    property Left default CMemoPaddingX;
    property Top default CMemoPaddingY;
    property Right default CMemoPaddingX;
    property Bottom default CMemoPaddingY;
  end;

  /// <summary>
  ///   테마 지원 Direct2D 멀티라인 텍스트 편집 컨트롤.
  ///   Task 1 범위: TStrings 저장소, 읽기전용 표시, 수직 스크롤, 가시행 가상화.
  ///   Task 2 범위: 캐럿/선택 필드, 좌표 변환, 키보드 내비, 마우스 hit-test, 깜빡임.
  /// </summary>
  TCustomMemo = class(TScrollControl, IAccessibleControl, IErrorState, IEditTarget, IEditMessageTarget, IUndoTarget, IValidatable, ILineSized)
  private
    FLines: TMemoStrings;
    FPlaceholder: string;
    FRows: TList<TMemoRow>;
    { 접힌 줄의 줄바꿈 결과(줄 글자 → 시각행). FWrapCacheSig 가 폭·글꼴·배율이다 — WrapLine 참조. }
    FWrapCache: TDictionary<string, TArray<TMemoRow>>;
    FWrapCacheSig: string;
    { 줄 글자 → 그 폭(px). FWidthCacheSig 가 글꼴·배율이다 — LineWidth 참조. }
    FWidthCache: TDictionary<string, Integer>;
    FWidthCacheSig: string;
    FErrorText: string;       // 비어 있지 않으면 오류 상태 — 테두리를 status.danger 로 + 힌트로 사유
    { 오류가 힌트를 덮어쓰는 동안 보관하는 앱의 원래 힌트 — 오류를 지우면 되돌린다. }
    FSavedHint: string;
    FSavedParentShowHint: Boolean;
    FSavedShowHint: Boolean;
    FHintSaved: Boolean;
    FRequired: Boolean;       // 필수 입력 — 테두리를 required.border 로, ValidateInput 이 빈 값을 잡는다
    FOnValidate: TValidateInputEvent;
    FReadOnly: Boolean;
    FByProgram: Boolean;       { SelText·EM_REPLACESEL 이 바꾸는 중 — 읽기 전용이어도 된다 }
    FWantReturns: Boolean;
    FCharCase: TEditCharCase;
    FHideSelection: Boolean;
    FLeftMargin: Integer;
    FRightMargin: Integer;
    FContentPadding: TPadding;
    { 지금의 줄 배치(RebuildLayout)가 쓴 뷰포트 폭 — 스타일시트가 여백을 바꾸면 그릴 때 알아채 다시 배치한다. }
    FLayoutWidth: Integer;
    FImeMode: TImeMode;
    /// imDisable 로 떼어낸 입력 컨텍스트(복원용)
    FImeSavedContext: HIMC;
    FWantTabs: Boolean;
    FLineSpacing: Integer;
    FWordWrap: Boolean;
    FAlignment: TAlignment;
    FScrollStyle: System.UITypes.TScrollStyle;
    FOnChange: TNotifyEvent;
    FInLinesChanged: Boolean;
    { FOwnEdit — 지금의 줄 변경이 메모 자신의 편집(입력·삭제·실행 취소)이다. 아니면 코드가 Lines 를 바꾼 것이다.
      FLinesDirty — OnChange 처리기 안에서 줄이 또 바뀌었다(LinesChanged 참조). }
    FOwnEdit: Boolean;
    FLinesDirty: Boolean;
    FMaxLength: Integer;
    FAutoPopupMenu: Boolean;   // PopupMenu 미지정 시 표준 편집 메뉴를 띄울지

    // Task 3 — Undo/Redo 스택
    FUndo: TList<TMemoUndoRec>;
    { UndoEdit 가 되돌릴 글. 사람이 고치기 시작할 때 적는다 }
    FBeforeText: string;
    FBeforeKept: Boolean;
    FBeforeModified: Boolean;
    FRedo: TList<TMemoUndoRec>;

    // Task 2 — 캐럿/선택 필드
    FCaret: TMemoPos;
    FSelAnchor: TMemoPos;   // Line=-1 → 선택 없음
    FCaretOn: Boolean;
    FModified: Boolean;
    FMouseSel: Boolean;
    FWordDrag: Boolean;       // 더블클릭한 채 끄는 중 — 낱말 단위로 선택을 넓힌다
    FWordLoCol, FWordHiCol: Integer;   // 더블클릭으로 고른 낱말의 열 범위(FWordClickLine 줄)
    FLastMouseX, FLastMouseY: Integer;  // 끄는 중 마지막 마우스 위치 — 밖에 머물 때 자동 스크롤에 쓴다
    FDesiredX: Integer;   // 위·아래 이동 중 유지할 가로 위치(픽셀). -1 이면 아직 없음
    FKeepX: Boolean;      // MoveCaret 이 FDesiredX 를 지우지 않게 하는 표식
    FTypingRun: Boolean;  // 직전 편집이 이어 치는 글자 입력인가 — True 면 다음 글자를 같은 되돌리기 단계에 합친다
    FWordClickTick: Cardinal;   // 마지막 더블클릭 시각 — 이어 한 번 더 누르면(트리플클릭) 줄을 고른다
    FWordClickLine: Integer;

    // Task 5 — IME 조합 중 문자열 (GCS_COMPSTR)
    FImeComp: string;

    function  GetLines: TStrings;
    function  GetText: string;
    procedure SetText(const AValue: string);
    procedure SetLines(const AValue: TStrings);
    procedure SetImeMode(AValue: TImeMode);
    procedure SetPlaceholder(const AValue: string);
    procedure SetRequired(AValue: Boolean);
    procedure SetLineSpacing(AValue: Integer);
    procedure SetWordWrap(AValue: Boolean);
    procedure SetAlignment(AValue: TAlignment);
    /// <summary>정렬을 반영해 <c>AText</c> 한 줄이 뷰포트 안에서 밀려나는 픽셀 수를 돌려줍니다.</summary>
    function  AlignOffsetX(const AText: string): Integer;
    procedure SetReadOnly(AValue: Boolean);
    function  IsLocked: Boolean;
    procedure SetLeftMargin(AValue: Integer);
    procedure SetRightMargin(AValue: Integer);
    procedure SetContentPadding(const AValue: TPadding);
    procedure ContentPaddingChanged(ASender: TObject);
    procedure SetHideSelection(AValue: Boolean);
    procedure SetScrollStyle(AValue: System.UITypes.TScrollStyle);
    procedure ApplyScrollBars;

    // 빈 모델 안전 접근
    /// <summary>글자가 하나도 없는 상태인지 돌려줍니다.</summary>
    /// <remarks>
    ///   주의: <b>빈 상태는 모양이 둘</b>이다 — 생성 직후·<c>Clear</c> 뒤의 <c>Count = 0</c> 과,
    ///   한 줄만 남고 그 줄이 빈 <c>Count = 1</c>. 앞의 것을 빠뜨리면 <b>새로 만든 메모가
    ///   빈 것으로 세어지지 않는다.</b>
    ///   <c>FLines.Text = ''</c> 로 대신하지 말 것 — 그때마다 전체 줄을 이어붙인다.
    /// </remarks>
    function  IsEmptyText: Boolean;
    /// <summary>IME 조합·선택 배경에 쓸 강조색.</summary>
    /// <param name="AState">지금 상태(비활성·포커스·일반).</param>
    /// <param name="ABg">바탕색 — 강조색이 이것과 같아지면 테마로 되돌린다.</param>
    /// <returns>강조색.</returns>
    function  ImeHighlightColor(AState: TControlStyleState; ABg: TColor): TColor;
    /// <summary>조합 중인 IME 글자를 캐럿 자리에 그린다(배경 강조 + 글자 + 밑줄).</summary>
    /// <param name="ALineTop">그 행의 위쪽 Y.</param>
    /// <param name="ATextY">글자를 놓을 Y — 본문과 같은 줄이어야 한다.</param>
    /// <param name="ALineH">행 높이.</param>
    /// <param name="AHighlight">배경 강조색.</param>
    /// <param name="AFg">글자·밑줄 색.</param>
    /// <remarks>
    ///   주의: <b>본문 루프와 빈 메모 두 자리가 부른다.</b> 한 벌만 있어야 두 경우의 모양이
    ///   같다 — 복사해 두면 한쪽만 고쳐져, 빈 메모의 첫 글자만 다르게 보이는 일이 생긴다.
    /// </remarks>
    procedure PaintImeComposition(ALineTop, ATextY, ALineH: Integer;
      AHighlight, AFg: TColor);
    /// <summary>범위를 벗어나거나 빈 리스트면 '' 를 반환하는 안전한 줄 접근자(Count=0 대응).</summary>
    function  LineStr(AIndex: Integer): string;

    // Task 3 — 내부 편집 헬퍼 (undo 기록은 호출부, 모델만 수정)
    procedure DeleteRange(const ALo, AHi: TMemoPos);
    procedure InsertRaw(const APos: TMemoPos; const AStr: string; out AEnd: TMemoPos);
    function  PosAfter(const AStart: TMemoPos; const AStr: string): TMemoPos;

    // Task 3 — SelStart/SelLength/SelText 접근자
    function  GetCaretPos: TPoint;
    procedure SetCaretPos(const AValue: TPoint);
    function  GetSelStart: Integer;
    procedure SetSelStart(AValue: Integer);
    function  GetSelLength: Integer;
    procedure SetSelLength(AValue: Integer);
    { what is chosen, as the memo has it: what is copied and undone }
    function  ChosenText: string;
    procedure SetSelText(const AStr: string);

    // Task 4 — WordWrap 헬퍼
    /// <summary>ALineIdx 번 논리줄을 뷰포트 폭에 맞춰 시각행 배열로 분할합니다.</summary>
    function  WrapLine(ALineIdx: Integer): TArray<TMemoRow>;
  protected
    /// <summary>고른 글 — <see cref="SelText"/> 와 <see cref="GetSelTextBuf"/> 가 읽는다. 파생이 재정의해 바꿔 줄 수 있다(델파이와 같다).</summary>
    /// <remarks>복사·잘라내기·실행 취소는 이것이 아니라 칸의 글을 그대로 쓴다.</remarks>
    function  GetSelText: string; virtual;
    /// <summary>줄 사이 여백을 지금 DPI 로 올린 값(device px).</summary>
    function  LineSpacingPx: Integer;

    /// <summary>
    ///   시각행 하나의 글자를 그립니다. <b>색을 나눠 칠하려는 파생이 갈아 끼우는 자리</b>입니다.
    /// </summary>
    /// <param name="AText">이 시각행에 실제로 그릴 글(줄바꿈으로 잘린 조각).</param>
    /// <param name="AX">그리기 시작 X (정렬·가로 스크롤이 이미 반영된 값).</param>
    /// <param name="AY">그리기 시작 Y.</param>
    /// <param name="AColor">본문 글자색 — 파생이 따로 정하지 않는 부분에 씁니다.</param>
    /// <param name="ALine">논리 줄 번호(<c>Lines</c> 의 인덱스).</param>
    /// <param name="AStartCol">이 시각행이 논리 줄의 몇 번째 글자에서 시작하는지(0 기준).</param>
    /// <remarks>
    ///   주의: <b>이 자리를 가른 까닭.</b> 간단한 강조(가사의 시각 표시, 키=값, 로그 수준)를
    ///    하자고 텍스트 에디터 엔진을 통째로 들이는 것은 값이 맞지 않습니다. 여기 하나만
    ///    갈아 끼우면 <b>편집·선택·캐럿·IME 는 그대로</b> 두고 색만 더할 수 있습니다.
    ///   주의: <b>선택 배경·캐럿은 이 메서드 밖에서</b> 그립니다 — 파생은 글자만 신경 쓰면 됩니다.
    ///   주의: 기본 구현은 한 색으로 그립니다.
    ///   <para>바로 쓸 수 있는 파생은 <c>Vcl.Memo.Syntax</c> 의 <c>TSyntaxMemo</c> 입니다.</para>
    /// </remarks>
    procedure DrawRowText(const AText: string; AX, AY: Integer; AColor: TColor;
      ALine, AStartCol: Integer); virtual;
    { 글자는 데이터다 — '&' 를 가속키로 삼키면 보이는 글자와 캐럿 자리가 어긋난다 }
    function  DrawsLiteralText: Boolean; override;

    /// <summary>현재 DPI 기준 폰트 행 높이(device px).</summary>
    function  LineHeight: Integer;
    { IEditMessageTarget: the messages of Win32's edit control (Vcl.EditMessages) }
    procedure RememberBefore;
    function  MessageText: string;
    procedure SetMessageText(const AValue: string);
    function  GetModified: Boolean;
    procedure SetModified(AValue: Boolean);
    function  GetMaxLength: Integer;
    procedure SetMaxLength(AValue: Integer);
    function  GetPasswordChar: Char;
    procedure SetPasswordChar(AValue: Char);
    function  GetTextHint: string;
    procedure SetTextHint(const AValue: string);
    function  GetMargins: TPoint;
    procedure SetMargins(ALeft, ARight: Integer);
    function  IsMultiLine: Boolean;
    /// <summary>가장 긴 시각행의 폭(device px).</summary>
    function  ContentTextWidth: Integer;
    /// <summary>FRows 재계산 + SetContentSize 호출.</summary>
    procedure RebuildLayout;
    { 한 줄 글의 폭 — 같은 글은 기억해 둔 것을 쓴다(D2D 글꼴이 이미 맞춰져 있어야 한다). }
    function  LineWidth(const AText: string): Integer;
    /// <summary>모델 변경 콜백 — RebuildLayout + Invalidate + DoChange.</summary>
    procedure LinesChanged;
    /// <summary>FOnChange 디스패치.</summary>
    procedure DoChange; virtual;
    /// <summary>델파이의 <c>Change</c> — 글이 바뀌었다. OnChange 를 낸다. 옮겨 온 메모가 재정의한다.</summary>
    procedure Change; virtual;
    /// <summary>스크롤 뷰포트 — 패딩 인셋 적용.</summary>
    function  ScrollViewportRect: TRect; override;
    /// <summary>스크롤바 영역 — 텍스트 패딩과 무관하게 테두리 안쪽 가장자리에 배치.</summary>
    function  ScrollBarBoundsRect: TRect; override;
    /// <summary>
    ///   글 둘레 안쪽 여백을 지금 DPI 의 픽셀로 돌려줍니다(<c>Left</c>·<c>Top</c>·<c>Right</c>·<c>Bottom</c> 이 각 변의 여백).
    /// </summary>
    /// <remarks>
    ///   주의: <b>여백을 정하는 곳은 여기 하나다.</b> 줄바꿈 폭·스크롤 범위·캐럿·선택·좌표 변환·IME 자리는 모두
    ///   <c>ScrollViewportRect</c> 를 거치고, 그것이 이 값을 쓴다.
    ///   주의: <c>ContentPadding</c> 을 기본값 그대로 두었으면 스타일시트의 <c>padding</c> 이 정한 변은 그 값을 따른다.
    ///   <c>ContentPadding</c> 을 한 변이라도 바꾸면 네 변 모두 속성 값이다.
    /// </remarks>
    function  ContentPaddingPx: TRect;
    function  PaintsChosenColor: Boolean; override;
    function  IsDefaultColor(AValue: TColor): Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure PaintMemoD2D(ACanvas: TD2DCanvas);
    procedure Resize; override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure CreateParams(var AParams: TCreateParams); override;

    // Task 2 — 포커스/타이머/키보드/마우스 핸들러
    procedure WMTimer(var AMsg: TWMTimer); message WM_TIMER;
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure CMWantSpecialKey(var AMsg: TWMKey); message CM_WANTSPECIALKEY;

    // Task 5 — IME 메시지 핸들러 + 호환 shim
    /// <summary>키보드 레이아웃이 바뀌면 모드를 다시 건다(Vcl.Edit 와 같은 사정).</summary>
    procedure WMInputLangChange(var AMsg: TMessage); message WM_INPUTLANGCHANGE;
    procedure WMImeStartComposition(var AMsg: TMessage); message WM_IME_STARTCOMPOSITION;
    procedure WMImeComposition(var AMsg: TMessage); message WM_IME_COMPOSITION;
    procedure WMImeEndComposition(var AMsg: TMessage); message WM_IME_ENDCOMPOSITION;
    procedure WMImeChar(var AMsg: TMessage); message WM_IME_CHAR;
    procedure WMContextMenu(var AMsg: TWMContextMenu); message WM_CONTEXTMENU;

    /// <summary>표준 편집 메뉴에서 지금 활성화할 명령들.</summary>
    function  EditMenuCommands: TEditMenuCommands; virtual;
    /// <summary>표준 편집 메뉴에서 고른 명령을 실행한다.</summary>
    procedure ExecEditMenuCommand(ACommand: TEditMenuCommand); virtual;

    procedure UpdateImePosition;
    function  GetImeStr(AType: DWORD): string;

    /// <summary>현재 ImeMode 를 창에 적용한다(포커스 진입·레이아웃 변경 시).</summary>
    procedure ApplyImeMode;
    procedure SetIme(AWindow: HWND); overload; override;
    procedure ResetIme(AWindow: HWND); overload; override;
    procedure DoEnter; override;
    procedure DoExit; override;
    /// <summary>
    ///   방향키·Home·End·PageUp·PageDown 이 <b>캐럿을 옮긴다</b> — 스크롤 컨트롤의 스크롤 처리로 내려보내지 않는다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>TScrollControl.KeyDown</c> 은 이것이 False 면 방향키를 스크롤로 먹고 <c>Key := 0</c> 으로 만들어,
    ///   아래 <c>KeyDown</c> 의 캐럿 이동(Ctrl+Home/End·Ctrl+←/→ 포함)이 한 번도 돌지 않는다.
    /// </remarks>
    function  ArrowKeysMoveSelection: Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>더블클릭은 낱말을 고른다(공백 덩어리·기호 덩어리도 하나로). 이어 한 번 더 누르면 그 줄을 고른다.</summary>
    procedure DoubleClick(X, Y: Single); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;

    // Task 2 — 좌표 변환 (공개 판은 public 절에 있다)
    /// <summary>
    ///   시각행 <c>ARowIdx</c> 의 글자가 시작되는 클라이언트 X 좌표(가로 스크롤·정렬 반영).
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="Alignment"/> 가 <c>taLeftJustify</c> 가 아니면 <b>행마다 값이 다르다</b> —
    ///   글자 폭에 따라 밀리는 양이 달라지기 때문이다. 렌더·캐럿·선택이 <b>모두 이것</b>을
    ///   써야 셋이 같은 자리를 가리킨다.
    /// </remarks>
    function  RowOriginX(ARowIdx: Integer): Integer;

    // Task 2 — 선택 정규화
    /// <summary>선택 영역이 있으면 True.</summary>
    function  HasSel: Boolean;
    /// <summary>단조 증가 절대 오프셋(선택 정렬용).</summary>
    function  PosToAbsolute(const APos: TMemoPos): Integer;
    /// <summary>선택 범위 낮은쪽(캐럿/앵커 중 앞).</summary>
    function  NormSelLo: TMemoPos;
    /// <summary>선택 범위 높은쪽(캐럿/앵커 중 뒤).</summary>
    function  NormSelHi: TMemoPos;
    /// <summary>절대 오프셋을 (Line, Col) 로 변환합니다.</summary>
    function  AbsoluteToPos(AAbs: Integer): TMemoPos;
    /// <summary>위치를 <c>Text</c> 안의 글자 번호로 — 줄바꿈을 2글자(CR+LF)로 센다(윈도우 메모와 같다).</summary>
    function  PosToTextOffset(const APos: TMemoPos): Integer;
    /// <summary><c>Text</c> 안의 글자 번호를 위치로 — <see cref="PosToTextOffset"/> 의 반대.</summary>
    function  TextOffsetToPos(AOffset: Integer): TMemoPos;
    /// <summary>줄 안의 한 열이 속한 같은 종류(공백·낱말·기호) 구간을 구한다.</summary>
    procedure WordBoundsAt(ALine, ACol: Integer; out AStart, AEnd: Integer);
    procedure SelScrollTick;

    // Task 2 — 캐럿 이동
    /// <summary>(Line, Col) 경계를 FLines/FRows 범위로 보정합니다.</summary>
    function  ClampPos(const APos: TMemoPos): TMemoPos;
    /// <summary>캐럿을 ANew 로 이동합니다. AExtend=True 면 선택 확장.</summary>
    procedure MoveCaret(const ANew: TMemoPos; AExtend: Boolean);
    /// <summary>캐럿이 뷰포트 안에 들어오도록 스크롤을 조정합니다.</summary>
    procedure EnsureCaretVisible;
    // 단어 단위 이동·삭제 (Ctrl+←/→, Ctrl+Backspace/Delete)
    /// <summary>APos 의 앞 낱말 시작. 줄 맨 앞이면 앞 줄의 끝.</summary>
    /// <summary>위·아래 이동이 맞출 가로 위치(픽셀) — 이어지는 이동 동안 처음 값을 유지해 짧은 줄을 지나도 돌아온다.</summary>
    function  DesiredX: Integer;
    function  PrevWordPos(const APos: TMemoPos): TMemoPos;
    /// <summary>APos 의 다음 낱말 시작. 줄 끝이면 다음 줄의 시작.</summary>
    function  NextWordPos(const APos: TMemoPos): TMemoPos;
    /// <summary>선택이 없으면 캐럿에서 앞(뒤) 낱말 시작까지를 지웁니다. 선택이 있으면 선택을 지웁니다.</summary>
    procedure DeleteWord(AForward: Boolean);
  public
    procedure DefaultHandler(var AMessage); override;
    /// <summary>이 칸에 온 뒤 고친 것을 고치기 전으로 되돌린다. <see cref="TControl.UndoEdit"/> 참조.</summary>
    function  UndoEdit: Boolean; override;
    /// <summary>조합 중이던 글자를 넣고 값으로 확정한다. <see cref="TControl.FinishEdit"/> 참조.</summary>
    function  FinishEdit: Boolean; override;
    procedure KeepEdit; override;
    function  EditsWithKey(AKey: Word; AShift: TShiftState): Boolean; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>첫 줄 글자의 기준선(디자이너의 기준선 맞춤) — Paint 와 같은 자리: 뷰포트 위 + 행 여백 절반 + 글꼴 기준선.</summary>
    function TextBaseline: Single; override;
    { ILineSized }
    function HeightForLines(ACount: Integer): Integer;
    function UsualLines: Integer;
    /// <summary>여러 줄 입력 칸의 제자리는 <c>Text</c> 다.</summary>
    function SetDisplayText(const AValue: string): Boolean; override;

    // IAccessibleControl — 여러줄 텍스트 편집기(Value=Text).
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

    /// <summary>모든 줄을 지웁니다.</summary>
    procedure Clear;

    // Task 3 — 편집 API
    /// <summary>현재 캐럿 위치에 AStr 을 삽입합니다. 선택이 있으면 먼저 삭제합니다.</summary>
    procedure InsertText(const AStr: string);
    /// <summary>현재 선택 영역을 삭제합니다. 선택이 없으면 아무 동작도 하지 않습니다.</summary>
    procedure DeleteSelection;
    /// <summary>고른 글을 지운다(VCL 과 같다). 고른 것이 없으면 아무것도 하지 않는다.</summary>
    procedure ClearSelection;
    /// <summary>고른 글을 <c>ABuffer</c> 에 담는다(끝의 #0 까지 <c>ABufSize</c> 자). 담은 글자 수를 돌려준다.</summary>
    function  GetSelTextBuf(ABuffer: PChar; ABufSize: Integer): Integer;
    procedure SetSelTextBuf(ABuffer: PChar);
    /// <summary><c>AStart</c> 에서 <c>AEnd</c> 까지 고른다. 캐럿은 <c>AEnd</c> 에 선다 — 앞쪽에 두려면 거꾸로 넣는다. 둘이 같으면 캐럿만 옮긴다(EM_SETSEL).</summary>
    procedure SelectRange(AStart, AEnd: Integer);
    /// <summary>고른 글을 <c>AText</c> 로 바꾼다. 고른 것이 없으면 캐럿 자리에 넣는다. 읽기 전용이어도 바꾸고, 되돌릴 수 있다(EM_REPLACESEL).</summary>
    procedure ReplaceSelection(const AText: string);
    /// <summary>화면의 행 수. 접힌 줄은 여러 행이다 — 글의 줄 수는 <c>Lines.Count</c>(EM_GETLINECOUNT).</summary>
    function  RowCount: Integer;
    /// <summary>행의 첫 글자 자리(<c>SelStart</c> 와 같은 셈, EM_LINEINDEX).</summary>
    function  RowStart(ARow: Integer): Integer;
    /// <summary>행의 글자 수(EM_LINELENGTH).</summary>
    function  RowLength(ARow: Integer): Integer;
    /// <summary>행의 글, 줄바꿈은 빼고(EM_GETLINE).</summary>
    function  RowText(ARow: Integer): string;
    /// <summary>그 글자 자리가 든 행. 캐럿의 행은 <c>RowOfOffset(SelStart)</c>(EM_LINEFROMCHAR).</summary>
    function  RowOfOffset(AOffset: Integer): Integer;
    /// <summary>보이는 첫 행(EM_GETFIRSTVISIBLELINE).</summary>
    function  FirstVisible: Integer;
    /// <summary>글자 폭·행 단위로 굴린다. 캐럿은 그대로다(EM_LINESCROLL).</summary>
    procedure ScrollRows(AColumns, ARows: Integer);
    /// <summary>한 화면에 드는 행 수.</summary>
    function  RowsInView: Integer;
    /// <summary>캐럿이 보이게 굴린다(EM_SCROLLCARET).</summary>
    procedure ScrollCaretIntoView;
    /// <summary>글자 자리의 왼쪽 위 점, 컨트롤 기준(EM_POSFROMCHAR).</summary>
    function  OffsetToPoint(AOffset: Integer): TPoint;
    /// <summary>그 점에 가장 가까운 글자 자리(EM_CHARFROMPOS).</summary>
    function  PointToOffset(const APoint: TPoint): Integer;
    /// <summary>글이 보이는 영역, 컨트롤 기준(EM_GETRECT).</summary>
    function  TextArea: TRect;
    procedure ClearUndo;
    /// <summary>캐럿 앞 문자를 삭제합니다(Backspace). 선택이 있으면 선택 영역을 삭제합니다.</summary>
    procedure DeleteBackward;
    /// <summary>캐럿 뒤 문자를 삭제합니다(Delete). 선택이 있으면 선택 영역을 삭제합니다.</summary>
    procedure DeleteForward;
    /// <summary>전체 텍스트를 선택합니다.</summary>
    procedure SelectAll;

    /// <summary>오류 사유를 세우거나(문자열) 지웁니다(빈 문자열) — <c>IErrorState</c>.</summary>
    /// <param name="AValue">사용자에게 보일 사유. 빈 문자열이면 정상 상태로 되돌립니다.</param>
    /// <remarks>주의: <c>TValidator</c> 가 이 경로로 사유를 세웁니다. 값은
    ///   <see cref="ErrorText"/> 로도 읽고 쓸 수 있습니다.</remarks>
    procedure SetErrorText(const AValue: string);
    /// <summary>지금 세워져 있는 오류 사유 — <c>IErrorState</c>. 없으면 빈 문자열.</summary>
    /// <returns>오류 사유.</returns>
    function  GetErrorText: string;
    /// <summary>
    ///   <c>Required</c> 와 <c>OnValidate</c> 를 평가합니다(<c>IValidatable</c>). 판정만 하고
    ///   오류 표시는 하지 않습니다. 항목 이름은 이 메모를 <c>FocusControl</c> 로 가리키는
    ///   <c>TLabel</c> 의 캡션에서 가져옵니다.
    /// </summary>
    /// <param name="AError">실패 사유.</param>
    /// <returns>통과면 True.</returns>
    function  ValidateInput(out AError: string): Boolean;
    /// <summary>선택 영역을 클립보드로 복사합니다.</summary>
    procedure CopyToClipboard;
    /// <summary>선택 영역을 클립보드로 잘라냅니다.</summary>
    procedure CutToClipboard;
    /// <summary>클립보드의 텍스트를 현재 캐럿 위치에 붙여넣습니다.</summary>
    procedure PasteFromClipboard;
    // IEditTarget — 툴바·메뉴가 포커스된 컨트롤에 표준 편집을 시킬 때 쓴다.
    /// <summary>선택된 글자가 있고 <c>ReadOnly</c> 가 아닐 때 참.</summary>
    function  CanCut: Boolean;
    /// <summary>선택된 글자가 있으면 참.</summary>
    function  CanCopy: Boolean;
    /// <summary><c>ReadOnly</c> 가 아니고 클립보드에 유니코드 텍스트가 있을 때 참.</summary>
    function  CanPaste: Boolean;
    /// <summary>선택된 글자가 있고 <c>ReadOnly</c> 가 아닐 때 참.</summary>
    function  CanDelete: Boolean;
    /// <summary>글자가 하나라도 있으면 참.</summary>
    function  CanSelectAll: Boolean;
    /// <summary><see cref="CutToClipboard"/> 를 부른다.</summary>
    procedure EditCut;
    /// <summary><see cref="CopyToClipboard"/> 를 부른다.</summary>
    procedure EditCopy;
    /// <summary><see cref="PasteFromClipboard"/> 를 부른다.</summary>
    procedure EditPaste;
    /// <summary>선택된 글자를 지운다(클립보드는 건드리지 않는다).</summary>
    procedure EditDelete;
    /// <summary><c>SelectAll</c> 을 부른다.</summary>
    procedure EditSelectAll;

    /// <summary>마지막 편집 동작을 취소합니다.</summary>
    procedure Undo;
    /// <summary>취소한 편집 동작을 다시 실행합니다.</summary>
    procedure Redo;
    /// <summary>취소 가능한 동작이 있으면 True.</summary>
    function  CanUndo: Boolean;
    /// <summary>다시 실행 가능한 동작이 있으면 True.</summary>
    function  CanRedo: Boolean;
    /// <summary><see cref="Undo"/> 를 부른다(<c>IUndoTarget</c>).</summary>
    procedure EditUndo;
    /// <summary><see cref="Redo"/> 를 부른다(<c>IUndoTarget</c>).</summary>
    procedure EditRedo;

    /// <summary>
    ///   <paramref name="APos"/> 가 속한 <b>시각행</b> 인덱스를 돌려줍니다.
    /// </summary>
    /// <param name="APos">논리 줄·열 위치.</param>
    /// <returns>시각행 인덱스(0-based). <c>WordWrap</c> 이 꺼져 있으면 줄 번호와 같습니다.</returns>
    /// <remarks>
    ///   주의: <b>논리 줄이 아니라 시각행</b>이다 — <c>WordWrap</c> 으로 접힌 줄은 논리 줄 하나가
    ///   시각행 여럿이 된다. 화면 Y 를 구하려면 이 값을 <see cref="RowToY"/> 에 넘긴다.
    /// </remarks>
    function  CaretToRow(const APos: TMemoPos): Integer;
    /// <summary>
    ///   캐럿 위치를 <b>클라이언트 픽셀 좌표</b>로 바꿉니다(스크롤·정렬 반영).
    /// </summary>
    /// <param name="APos">논리 줄·열 위치.</param>
    /// <returns>글자 왼쪽 위 모서리의 클라이언트 좌표. 높이는 줄 높이입니다.</returns>
    /// <remarks>
    ///   주의: 스크롤 위치가 <b>이미 빠진</b> 화면 좌표다 — 화면 밖으로 스크롤된 자리에는
    ///   음수나 컨트롤 밖 좌표가 나온다. <see cref="Alignment"/> 도 반영된다.
    /// </remarks>
    function  CaretToPixel(const APos: TMemoPos): TPoint;
    /// <summary>
    ///   클라이언트 픽셀 좌표를 가장 가까운 캐럿 위치로 바꿉니다.
    /// </summary>
    /// <param name="AX">클라이언트 X.</param>
    /// <param name="AY">클라이언트 Y.</param>
    /// <returns>가장 가까운 논리 줄·열. 범위 밖 좌표는 <b>가장자리로 잘려</b> 돌아옵니다.</returns>
    /// <remarks>
    ///   주의: <b>드래그앤드롭에서 "놓은 자리"를 캐럿으로 옮길 때 쓰라고 연 것이다</b> — 파생
    ///   클래스 hack(<c>class(TMemo)</c>)으로 뚫지 말고 이것을 쓴다. 좌표는 <c>ScreenToClient</c> 로 먼저 옮겨 넣는다.
    /// </remarks>
    function  PixelToCaret(AX, AY: Integer): TMemoPos;
    /// <summary>
    ///   시각행 인덱스를 <b>콘텐츠 기준</b> Y 좌표(px)로 바꿉니다.
    /// </summary>
    /// <param name="ARow">시각행 인덱스(0-based).</param>
    /// <returns>콘텐츠 최상단에서의 Y(px).</returns>
    /// <remarks>
    ///   주의: <b>클라이언트 좌표가 아니다</b> — 스크롤이 빠지지 않은 값이다. 화면 좌표가 필요하면
    ///   <c>ScrollViewportRect.Top - ScrollTop</c> 을 더하거나 <see cref="CaretToPixel"/> 을 쓴다.
    /// </remarks>
    function  RowToY(ARow: Integer): Integer;

    /// <summary>표준 편집 메뉴(잘라내기·복사·붙여넣기…)를 화면 좌표에 띄웁니다.</summary>
    /// <param name="AScreenPos">메뉴가 놓일 <b>화면</b> 좌표.</param>
    /// <remarks><c>AutoPopupMenu</c> 와 무관하게 동작합니다.</remarks>
    procedure ShowEditMenu(const AScreenPos: TPoint);

    /// <summary>
    ///   캐럿 위치 — <c>X</c> 는 열, <c>Y</c> 는 줄(둘 다 0부터). VCL <c>TMemo.CaretPos</c> 대응.
    /// </summary>
    /// <remarks>
    ///   주의: 범위를 벗어난 값을 넣으면 <b>잘려서</b> 들어간다(예외를 던지지 않는다) —
    ///   줄 수·줄 길이를 호출자가 다시 확인하지 않아도 안전하다.
    /// </remarks>
    property CaretPos: TPoint read GetCaretPos write SetCaretPos;
    /// <summary>
    ///   내용이 바뀌었는지(VCL <c>TMemo.Modified</c> 대응). 저장 뒤 <c>False</c> 로 되돌립니다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>Lines</c> 를 코드로 채우는 것도 변경으로 친다 — VCL 과 같다. 불러오기 직후에는
    ///   호출자가 <c>False</c> 로 내려 주어야 "저장하시겠습니까" 가 헛되이 뜨지 않는다.
    /// </remarks>
    property Modified: Boolean read FModified write FModified default False;
    /// <summary>선택 시작 절대 오프셋. 쓰기 시 캐럿 이동 및 선택 해제.</summary>
    property SelStart: Integer read GetSelStart write SetSelStart;
    /// <summary>선택 문자 수. 쓰기 시 현재 SelStart 기준 선택 범위 설정.</summary>
    property SelLength: Integer read GetSelLength write SetSelLength;
    /// <summary>선택된 텍스트. 쓰기 시 선택 영역을 대체합니다.</summary>
    property SelText: string read GetSelText write SetSelText;

    /// <summary>전체 텍스트(CRLF 결합).</summary>
    property Text: string read GetText write SetText;
    /// <summary>
    ///   자리표시 문구. <see cref="Placeholder"/> 와 <b>같은 값</b>입니다.
    /// </summary>
    /// <remarks>
    ///   주의: 에디트 계열(<c>TCustomEdit</c>)은 VCL 표준 이름인 <c>TextHint</c> 로 같은 것을
    ///   내놓습니다 — 형제끼리 이름이 갈리면 코드를 옮길 때마다 걸립니다. 다만 <c>.dfm</c> 에
    ///   이미 <c>Placeholder</c> 로 저장된 폼이 있으므로 <b>published 는 그쪽 하나만</b> 두고
    ///   이 별칭은 코드 전용(public)으로 둡니다. 둘 다 published 면 폼 파일에 같은 값이 두 번 실립니다.
    /// </remarks>
    property TextHint: string read FPlaceholder write SetPlaceholder;

    /// <summary>
    ///   배경색. <see cref="TCustomControl.UseTheme"/> 를 <c>False</c> 로 둘 때에만 뜻이
    ///   있습니다 — 그때 스타일이 비워 둔 배경 자리가 이 값으로 채워집니다.
    /// </summary>
    /// <remarks>
    ///   <para>주의: <c>published</c> 가 아니라 <c>public</c> 이다 — 스트리밍 대상이 늘면 기존 폼의
    ///   저장 결과가 달라진다. <c>UseTheme := False</c> 와 짝으로 <b>코드에서</b> 지정하는
    ///   용도만 연다(<see cref="TListBox"/> 와 같은 관례). 색을 칠하는 자리에 얹는
    ///   인플레이스 편집기가 바탕색을 그대로 이어받아야 할 때 쓴다.</para>
    ///   <para>주의: <c>UseTheme := False</c> 로 두면 <b>글자색은 <c>Font.Color</c></b> 가 되고,
    ///   선택 영역 배경도 지정이 없으면 이 <c>Color</c> 로 떨어진다(라이브러리 공통 규칙
    ///   <c>ApplyNoTheme</c>). 그래서 선택이 배경에 묻히지 않도록 <b>이 컨트롤은 둘이 같아지면
    ///   선택색만 테마로 되돌린다</b> — 배경만 바꾸려던 것이 글자·선택까지 지우지 않게 하기
    ///   위해서다.</para>
    /// </remarks>
    property Color;

  published
    /// <summary>
    ///   글의 가로 정렬(VCL <c>TMemo.Alignment</c> 대응). 기본 <c>taLeftJustify</c>.
    /// </summary>
    /// <remarks>
    ///   <para>렌더·캐럿·선택 영역이 <b>모두</b> 이 값을 따릅니다 — 가운데 정렬한 글을 편집해도
    ///   글자가 왼쪽으로 튀지 않습니다.</para>
    ///   <para>주의: <b>줄마다 미는 양이 다르다</b> — 정렬은 줄 단위 계산이라 글자를 하나 지우면
    ///   그 줄 전체가 움직인다. 문단 정렬(양쪽 맞춤)은 없습니다.</para>
    ///   <para>주의: 줄이 뷰포트보다 <b>길면 정렬이 사라진다</b>(밀 여백이 없으므로 왼쪽 기준).
    ///   <c>WordWrap</c> 이 꺼진 긴 줄에서 그렇습니다.</para>
    /// </remarks>
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    /// <summary>줄 목록. TStrings 인터페이스로 외부에서 접근합니다.</summary>
    property Lines: TStrings read GetLines write SetLines;
    /// <summary>읽기 전용 여부. True 면 키보드 입력을 무시합니다(Task 3 편집 구현).</summary>
    property ReadOnly: Boolean read FReadOnly write SetReadOnly default False;
    /// <summary>
    ///   포커스를 받을 때 맞출 입력기 상태. 기본 <c>imDontCare</c>(건드리지 않음).
    /// </summary>
    /// <remarks>여러 줄 입력이라 대개 <c>imDontCare</c> 나 <c>imOpen</c> 가 맞습니다.</remarks>
    property ImeMode: TImeMode read FImeMode write SetImeMode default imDontCare;
    /// <summary>
    ///   글이 <b>비었을 때</b> 대신 보일 안내 문구. 비우면(기본) 아무것도 그리지 않는다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>상자 밖 라벨을 대신한다.</b> "무엇을 적는 칸인가" 를 옆에 라벨로 두면
    ///   글을 적고 난 뒤에도 그 줄이 자리를 차지한다 — 안내는 필요할 때(비었을 때)만
    ///   있으면 된다. 라벨을 없애면 대화상자가 한 줄 줄어든다.
    ///   주의: <b>안내는 글이 아니다</b> — <c>Text</c> 에 담기지 않고 저장되지도 않으며,
    ///   포커스가 있어도 글이 비어 있으면 그대로 보인다(입력을 시작하면 사라진다).
    /// </remarks>
    property Placeholder: string read FPlaceholder write SetPlaceholder;
    /// <summary>
    ///   True 면 필수 입력 — 테두리를 테마 토큰 'required.border' 색으로 표시하고(<c>TCustomEdit</c> 와
    ///   같은 규칙: 값이 있어도 유지, 오류색이 이김, 비활성이면 없음), <c>TCustomForm.ValidateInputs</c> 가
    ///   빈 메모를 잡아냅니다.
    /// </summary>
    property Required: Boolean read FRequired write SetRequired default False;
    /// <summary>앱 규칙. <c>Required</c> 를 통과한 뒤 불리며 <c>AError</c> 를 채우면 실패입니다.</summary>
    property OnValidate: TValidateInputEvent read FOnValidate write FOnValidate;

    /// <summary>
    ///   오류 사유. 비어 있지 않으면 테두리를 <c>status.danger</c> 색으로 그리고 힌트로 사유를 보입니다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>TValidator</c> 가 <see cref="IErrorState"/> 로 이 값을 세웁니다 — 말풍선은
    ///   한 번 뜨고 사라지므로 <b>테두리에 상태가 남아야</b> 어느 칸이 문제였는지 알 수 있습니다.
    /// </remarks>
    property ErrorText: string read FErrorText write SetErrorText;

    /// <summary>
    ///   True 면 Tab 키가 본문에 탭 문자를 넣습니다. 기본 False — Tab/Shift+Tab 은 폼 안의 다른
    ///   컨트롤로 포커스를 옮깁니다(VCL <c>TMemo.WantTabs</c> 와 같은 뜻).
    /// </summary>
    /// <remarks>
    ///   주의: 기본이 False 인 이유: 메모가 폼의 여러 칸 중 하나일 때 Tab 이 갇히면 키보드로 다음 칸에
    ///   갈 길이 없다. 코드·표를 편집하는 메모만 켠다.
    ///   구현은 <c>WM_GETDLGCODE</c> 의 <c>DLGC_WANTTAB</c> 이다 — VCL 이 Tab 을 폼 이동으로 돌릴지 이 비트로
    ///   묻는다. Enter 는 여전히 메모가 받는다(<see cref="WantReturns"/>). Esc 는 대화상자의 취소 단추로 간다.
    /// </remarks>
    /// <summary>끄면 Enter 는 대화상자의 기본 단추로 가고, 줄은 Ctrl+Enter 로 바꾼다.</summary>
    property WantReturns: Boolean read FWantReturns write FWantReturns default True;
    property CharCase: TEditCharCase read FCharCase write FCharCase default ecNormal;
    /// <summary>끄면 포커스가 없을 때도 고른 자리가 보인다.</summary>
    property HideSelection: Boolean read FHideSelection write SetHideSelection default True;
    /// <summary>글의 왼쪽·오른쪽에 더 두는 자리(96DPI 논리 픽셀).</summary>
    property LeftMargin: Integer read FLeftMargin write SetLeftMargin default 0;
    property RightMargin: Integer read FRightMargin write SetRightMargin default 0;
    /// <summary>
    ///   글 둘레의 안쪽 여백(96DPI 논리 px). 기본은 좌우 8·위아래 4 이고, 0 이면 글이 가장자리에 붙는다.
    /// </summary>
    /// <remarks>
    ///   주의: 줄바꿈 폭·스크롤 범위·캐럿·선택·누른 자리 찾기가 모두 이 여백을 따른다. <c>LeftMargin</c>·
    ///   <c>RightMargin</c> 은 이 여백에 <b>더해진다</b>.
    ///   주의: 기본값 그대로 두면 스타일시트의 <c>padding</c> 을 따른다(스타일이 정하지 않은 변은 기본값).
    ///   한 변이라도 바꾸면 스타일보다 이 속성이 이긴다.
    ///   주의: 테두리(1px)는 여백 밖이 아니라 안에 그려진다 — 0 으로 두면 글이 테두리 선과 닿으므로,
    ///   셀 편집기처럼 쓸 때는 <c>Border.Visible</c> 도 끄는 것이 보통이다.
    /// </remarks>
    property ContentPadding: TPadding read FContentPadding write SetContentPadding;
    property WantTabs: Boolean read FWantTabs write FWantTabs default False;
    /// <summary>
    ///   줄 사이에 <b>더</b> 벌릴 여백(96DPI 논리 px). 기본 0 — 글꼴 높이 그대로.
    /// </summary>
    /// <remarks>
    ///   주의: 짧은 줄이 이어지는 글(가사·시·목록)은 글꼴 높이만큼만 띄우면 덩어리로 보여
    ///    눈이 줄을 잃습니다. 2~6 이면 충분합니다.
    ///   주의: <b>캐럿·선택·히트테스트가 모두 <c>LineHeight</c> 를 거치므로</b> 이 값 하나로
    ///    셋이 함께 움직입니다 — 그리기만 따로 늘리면 누른 자리와 캐럿이 어긋납니다.
    ///   주의: 글자는 늘어난 줄의 <b>가운데</b>에 옵니다(여백을 위아래로 반씩 나눕니다).
    /// </remarks>
    property LineSpacing: Integer read FLineSpacing write SetLineSpacing default 0;

    /// <summary>
    ///   긴 줄을 폭에 맞춰 접을지(기본 True). 끄면 가로 스크롤이 생깁니다.
    /// </summary>
    property WordWrap: Boolean read FWordWrap write SetWordWrap default True;
    /// <summary>스크롤바 표시 정책. TScrollStyle 매핑으로 ScrollBarVisible 에 위임합니다.</summary>
    property ScrollBars: System.UITypes.TScrollStyle read FScrollStyle write SetScrollStyle default ssNone;
    /// <summary>입력 가능한 최대 문자 수. 0이면 무제한(기본값). 줄바꿈은 1문자로 계산합니다.</summary>
    property MaxLength: Integer read FMaxLength write FMaxLength default 0;
    /// <summary>
    ///   오른쪽 클릭 시 표준 편집 메뉴(실행 취소·잘라내기·복사·붙여넣기·삭제·모두 선택)를
    ///   띄울지 여부. 기본 True.
    /// </summary>
    /// <remarks>
    ///   주의: <c>PopupMenu</c> 를 지정하면 <b>그쪽이 이깁니다</b> — 앱이 정한 메뉴를 기본 메뉴가
    ///   가로채면 안 되기 때문입니다. 메뉴 자체를 없애려면 이 값을 False 로 두십시오.
    /// </remarks>
    property AutoPopupMenu: Boolean read FAutoPopupMenu write FAutoPopupMenu default True;
    property PopupMenu;
    property Font;
    property Align;
    property Anchors;
    property TabOrder;
    property TabStop default True;
    /// <summary>
    ///   드래그한 것을 이 위에 놓았을 때 발생합니다(VCL <c>TControl.OnDragDrop</c>).
    /// </summary>
    /// <remarks>
    ///   주의: 그리기는 D2D 로 바뀌었지만 드래그드롭은 VCL 의 메시지 경로를 그대로 쓴다 —
    ///   게시만 하면 표준 컨트롤과 똑같이 동작한다. 게시하지 않으면 <c>.dfm</c> 의
    ///   <c>OnDragDrop</c> 배선이 <b>조용히 사라진다</b>.
    /// </remarks>
    property OnDragDrop;
    /// <summary>드래그한 것이 이 위를 지날 때 발생합니다(받을지 여부를 정합니다).</summary>
    property OnDragOver;
    /// <summary>Lines 변경 시 발생합니다.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  [ComponentPlatforms(pfidWindows)]
  TMemo = class(TCustomMemo)
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.Clipbrd,
  Vcl.Forms,
  System.Lang,           { SLangDef — 검증 기본 문구 }
  Vcl.InputStyle,     { InputMarkedBorderColor — 오류·필수 테두리색 }
  Vcl.Labels;         { TLabel.CaptionFor — 검증 문구의 항목 이름 }
{$ENDREGION}

const
  // 캐럿 깜빡임 타이머 ID
  CARET_TIMER_ID = 1;
  // 끌어서 고르는 중 컨트롤 밖에서 자동 스크롤하는 타이머 ID와 간격(ms)
  SELSCROLL_TIMER_ID = 2;
  SELSCROLL_INTERVAL = 50;

{$REGION 'TMemoStrings'}

constructor TMemoStrings.Create(AMemo: TCustomMemo);
begin
  inherited Create;
  FMemo := AMemo;
  FList := TStringList.Create;
end;

destructor TMemoStrings.Destroy;
begin
  FreeAndNil(FList);
  inherited;
end;

function TMemoStrings.Get(AIndex: Integer): string;
begin
  Result := FList[AIndex];
end;

function TMemoStrings.GetCount: Integer;
begin
  Result := FList.Count;
end;

function TMemoStrings.GetObject(AIndex: Integer): TObject;
begin
  Result := FList.Objects[AIndex];
end;

class function TMemoStrings.SplitToLines(const AStr: string): TArray<string>;
begin
  { 흔한 쪽(개행 없음)에서 문자열 복사·분해를 하지 않는다 — 편집 중 줄마다 지나는 길이다. }
  if (AStr.IndexOf(#10) < 0) and (AStr.IndexOf(#13) < 0) then
  begin
    Result := [AStr];

    Exit;
  end;

  Result := AStr.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
end;

procedure TMemoStrings.Put(AIndex: Integer; const AStr: string);
begin
  var LParts := SplitToLines(AStr);
  FList[AIndex] := LParts[0];

  { 남은 줄은 뒤에 끼운다 — 표준 TMemo 에서 Lines[i] 에 여러 줄을 넣었을 때와 같다. }
  for var I := 1 to High(LParts) do
  begin
    FList.Insert(AIndex + I, LParts[I]);
  end;

  if UpdateCount = 0 then
  begin
    FMemo.LinesChanged;
  end;
end;

procedure TMemoStrings.PutObject(AIndex: Integer; AObject: TObject);
begin
  FList.Objects[AIndex] := AObject;
end;

procedure TMemoStrings.Clear;
begin
  FList.Clear;
  if UpdateCount = 0 then
  begin
    FMemo.LinesChanged;
  end;
end;

procedure TMemoStrings.Delete(AIndex: Integer);
begin
  FList.Delete(AIndex);
  if UpdateCount = 0 then
  begin
    FMemo.LinesChanged;
  end;
end;

procedure TMemoStrings.Insert(AIndex: Integer; const AStr: string);
begin
  var LParts := SplitToLines(AStr);
  for var I := 0 to High(LParts) do
  begin
    FList.Insert(AIndex + I, LParts[I]);
  end;

  if UpdateCount = 0 then
  begin
    FMemo.LinesChanged;
  end;
end;

procedure TMemoStrings.SetUpdateState(AUpdating: Boolean);
begin
  if not AUpdating then
  begin
    // EndUpdate 시점 — 배치 변경을 1회 반영
    FMemo.LinesChanged;
  end;
end;

{$ENDREGION}

{$REGION 'TMemo'}

class procedure TMemoPadding.InitDefaults(Margins: TMargins);
begin
  Margins.SetBounds(CMemoPaddingX, CMemoPaddingY, CMemoPaddingX, CMemoPaddingY);
end;

constructor TCustomMemo.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: 뷰포트(ScrollViewportRect)가 이 값을 읽는다 — 아래의 배치보다 먼저 만든다.
    조상 생성자 안에서 불릴 때는 아직 없으므로 ContentPaddingPx 가 기본값으로 답한다. }
  FContentPadding := TMemoPadding.Create(Self);
  FContentPadding.OnChange := ContentPaddingChanged;

  { 주의: <b>「그린다」가 이 컨트롤의 기본이다.</b> <c>TBorder</c> 의 공장 기본은
    <c>Visible = False</c> 인데 여기는 늘 그려 왔다 — Paint 가 그 값을 보게 되면서
    기본을 <b>여기서 선언</b>하지 않으면 <b>모든 메모의 테두리가 사라진다</b>.
    주의: <c>InitDefaults</c> 는 현재값과 기본값을 함께 세운다 — <c>stored</c> 판정이
      「기본과 다른가」라 <c>.dfm</c> 에 군더더기가 안 실린다. }
  Border.InitDefaults(True, bscRounded, clNone, 0);

  FLines := TMemoStrings.Create(Self);
  FWantReturns := True;
  FHideSelection := True;
  FRows := TList<TMemoRow>.Create;
  FWrapCache := TDictionary<string, TArray<TMemoRow>>.Create;
  FWidthCache := TDictionary<string, Integer>.Create;
  FUndo := TList<TMemoUndoRec>.Create;
  FRedo := TList<TMemoUndoRec>.Create;
  FWordWrap := True;
  FMaxLength := 0;
  FImeMode := imDontCare;
  FAutoPopupMenu := True;
  FScrollStyle := ssNone;
  TabStop := True;
  ScrollBarAutoHide := False;   // 메모는 내용이 넘치면 스크롤바를 항상 표시(에디터 관례)
  Width := 185;
  Height := 89;
  ApplyScrollBars;
  // 캐럿 초기 위치 (0, 0), 선택 없음
  FCaret.Line := 0;
  FCaret.Col := 0;
  FSelAnchor.Line := -1;
  FSelAnchor.Col := 0;
  FCaretOn := False;
  FMouseSel := False;
  FDesiredX := -1;
  FWordClickLine := -1;
  RebuildLayout;
end;

destructor TCustomMemo.Destroy;
begin
  if HandleAllocated then
  begin
    KillTimer(Handle, CARET_TIMER_ID);
    KillTimer(Handle, SELSCROLL_TIMER_ID);
  end;

  { 포커스를 쥔 채 파괴될 수 있다 — 그때도 컨텍스트는 돌려준다. }
  ImeRestore(WindowHandle, FImeSavedContext);

  FreeAndNil(FUndo);
  FreeAndNil(FRedo);
  FreeAndNil(FRows);
  FreeAndNil(FWrapCache);
  FreeAndNil(FWidthCache);
  FreeAndNil(FLines);
  FreeAndNil(FContentPadding);
  inherited;
end;

procedure TCustomMemo.Clear;
begin
  FCaret.Line := 0;
  FCaret.Col := 0;
  FSelAnchor.Line := -1;
  FLines.Clear;   // LinesChanged 가 불변식 복원 + 재레이아웃
end;

procedure TCustomMemo.CreateParams(var AParams: TCreateParams);
begin
  inherited;
  AParams.Style := AParams.Style or WS_TABSTOP;
end;

procedure TCustomMemo.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  // 방향키·문자를 직접 받는다. Enter 는 CMWantSpecialKey 가 답한다 — DLGC_WANTALLKEYS 는 Enter 와 함께 Esc 까지
  // 가져와, 메모에 있으면 대화상자를 Esc 로 닫지 못하고 WantReturns 를 꺼도 Enter 가 기본 단추로 가지 못한다.
  // 주의: Tab 은 WantTabs 일 때만 — VCL(TWinControl.CNKeyDown)은 Tab 에 대해 DLGC_WANTTAB 비트만 보고
  //   포커스 이동(CM_DIALOGKEY)으로 돌릴지 정한다.
  AMsg.Result := DLGC_WANTARROWS or DLGC_WANTCHARS;
  if FWantTabs then
  begin
    AMsg.Result := AMsg.Result or DLGC_WANTTAB;
  end;
end;

procedure TCustomMemo.CMWantSpecialKey(var AMsg: TWMKey);
begin
  inherited;

  { Enter 로 줄을 바꾸는 메모의 Ctrl+Enter 는 KeyEntry 를 켠 폼에서 기본 단추의 것이다. Enter 가 칸을 떠나는 메모
    (WantReturns 를 끈)에서는 줄을 바꾸는 단 하나의 키라 어디서나 메모의 것이다. }
  var LControl := GetKeyState(VK_CONTROL) < 0;
  if (AMsg.CharCode = VK_RETURN) and (if FWantReturns then not LControl or not Vcl.Forms.UsesKeyEntry(Self) else LControl) then
  begin
    AMsg.Result := 1;
  end;
end;

function TCustomMemo.GetLines: TStrings;
begin
  Result := FLines;
end;

function TCustomMemo.GetText: string;
begin
  Result := MessageText;
end;

function TCustomMemo.SetDisplayText(const AValue: string): Boolean;
begin
  Text := AValue;
  Result := True;
end;

procedure TCustomMemo.SetText(const AValue: string);
begin
  { 줄바꿈으로 끝나는 글은 빈 줄 하나로 끝난다 — 넣은 글을 그대로 돌려주고, 캐럿도 그 줄에 설 수 있다. }
  if (AValue <> '') and CharInSet(AValue[Length(AValue)], [#10, #13]) then
    FLines.Text := AValue + #13#10
  else
    FLines.Text := AValue;
end;

procedure TCustomMemo.SetLines(const AValue: TStrings);
begin
  FLines.Assign(AValue);
end;

function TCustomMemo.TextBaseline: Single;
begin
  { 주의: 재기 전용 캔버스로 잰다 — 설계 중에는 핸들·D2D 가 아직 없을 수 있다(TCustomEdit.TextBaseline 과 같음). }
  var LD2D := TD2DCanvas.Create;
  try
    LD2D.PPI := CurrentPPI;
    LD2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);

    var LLineHeight, LBaseline: Single;
    LD2D.MeasureTextLine(LLineHeight, LBaseline);
    if LLineHeight <= 0 then
    begin
      Exit(inherited TextBaseline);
    end;

    Result := ScrollViewportRect.Top + LineSpacingPx div 2 + LBaseline;
  finally
    LD2D.Free;
  end;
end;

function TCustomMemo.HeightForLines(ACount: Integer): Integer;
begin
  { 주의: 재기 전용 캔버스로 잰다 — 배치는 창이 생기기 전에도 묻는다(LineHeight 는 그때 어림값이다). }
  var LLineHeight, LBaseline: Single;
  var LCanvas := MeasureBegin(CurrentPPI);
  try
    LCanvas.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
    LCanvas.MeasureTextLine(LLineHeight, LBaseline);
  finally
    MeasureEnd;
  end;

  var LPadding := ContentPaddingPx;
  Result := LPadding.Top + LPadding.Bottom + ACount * (Max(Ceil(LLineHeight), LineHeight - LineSpacingPx) + LineSpacingPx);
end;

function TCustomMemo.UsualLines: Integer;
begin
  Result := 3;
end;

function TCustomMemo.LineHeight: Integer;
begin
  if D2D <> nil then
  begin
    D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
    Result := D2D.TextHeight('Ag');
  end
  else
  begin
    Result := MulDiv(16, CurrentPPI, 96);
  end;

  { 주의: 여백은 <b>행 높이에</b> 더한다 — 캐럿·선택·히트테스트가 전부 여기를 거친다 }
  Inc(Result, LineSpacingPx);

  if Result <= 0 then
  begin
    Result := MulDiv(16, CurrentPPI, 96);
  end;
end;

function TCustomMemo.RowCount: Integer;
begin
  Result := FRows.Count;
end;

procedure TCustomMemo.RebuildLayout;
begin
  { 주의: 재는 캔버스를 여기서 준비한다 — 줄바꿈(WrapLine)과 줄 폭이 그것으로 잰다. 없으면 줄바꿈이 한 줄로 물러나고,
    캔버스를 만들던 내용 폭 계산을 건너뛰는 줄바꿈 모드에서는 그리기까지 캔버스 없이 들어갔다. }
  InitD2D;

  { 줄마다 묻지 않고 한 번만 잰다 — WrapLine 이 이 폭으로 접는다. }
  FLayoutWidth := ScrollViewportRect.Width;

  FRows.Clear;

  for var I := 0 to FLines.Count - 1 do
  begin
    if FWordWrap then
    begin
      // WordWrap=True: 논리줄 → 다중 시각행
      for var LRow in WrapLine(I) do
      begin
        FRows.Add(LRow);
      end;
    end
    else
    begin
      // WordWrap=False: 논리줄 1개 = 시각행 1개
      var LRow: TMemoRow;
      LRow.Line := I;
      LRow.StartCol := 0;
      LRow.Len := Length(FLines[I]);
      FRows.Add(LRow);
    end;
  end;

  // 빈 메모도 최소 1행 유지 (센티넬)
  if FRows.Count = 0 then
  begin
    var LEmpty: TMemoRow;
    LEmpty.Line := 0;
    LEmpty.StartCol := 0;
    LEmpty.Len := 0;
    FRows.Add(LEmpty);
  end;

  { WordWrap=True 이면 콘텐츠 폭 = 뷰포트 폭(수평 스크롤 없음). 주의: 그때는 줄 폭을 재지 않는다 — 버릴 값을 얻으려고
    글자 하나마다 모든 줄을 재고 있었다. }
  var LContentW: Integer;
  if FWordWrap then
  begin
    LContentW := FLayoutWidth;
  end
  else
  begin
    LContentW := ContentTextWidth;
  end;

  SetContentSize(LContentW, FRows.Count * LineHeight);
end;

function TCustomMemo.LineWidth(const AText: string): Integer;
begin
  { 주의: 글자 하나를 칠 때마다 모든 줄을 다시 배치한다 — 그때마다 줄 폭을 DirectWrite 로 다시 재면 2만 줄 문서에서 키 하나에
    0.7초(줄바꿈이면 1.4초)가 걸렸다. 바뀐 줄의 글만 새로 재고, 나머지는 기억한 폭을 쓴다. 글꼴·배율이 바뀌면 통째로 버리고,
    지운 줄의 폭이 쌓이지 않게 줄 수의 몇 배를 넘으면 비운다. }
  // 생성자가 기억 장소를 만들기 전(조상 생성자의 글꼴 변경 등)이나 해제 뒤에도 불린다 — 그때는 그냥 잰다.
  if FWidthCache = nil then
  begin
    Exit(D2D.TextWidth(AText));
  end;

  var LSig := System.SysUtils.Format('%s|%d|%d|%d', [Font.Name, Font.Size, Byte(Font.Style), CurrentPPI]);
  if (LSig <> FWidthCacheSig) or (FWidthCache.Count > 4 * FLines.Count + 4096) then
  begin
    FWidthCache.Clear;
    FWidthCacheSig := LSig;
  end;

  if FWidthCache.TryGetValue(AText, Result) then
  begin
    Exit;
  end;

  Result := D2D.TextWidth(AText);
  FWidthCache.Add(AText, Result);
end;

function TCustomMemo.WrapLine(ALineIdx: Integer): TArray<TMemoRow>;
begin
  var LLine := FLines[ALineIdx];

  // D2D 없이 생성자 중 호출되면 단일행으로 돌려보냄
  if D2D = nil then
  begin
    var LRow: TMemoRow;
    LRow.Line := ALineIdx;
    LRow.StartCol := 0;
    LRow.Len := Length(LLine);
    Result := TArray<TMemoRow>.Create(LRow);
    Exit;
  end;

  D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
  var LMaxW := FLayoutWidth;   // RebuildLayout 이 잰 뷰포트 폭

  // 빠른 경로: 빈 줄 · 전체 폭이 들어오는 줄 · 뷰포트 폭 ≤ 0
  if (LLine = '') or (LMaxW <= 0) or (LineWidth(LLine) <= LMaxW) then
  begin
    var LRow: TMemoRow;
    LRow.Line := ALineIdx;
    LRow.StartCol := 0;
    LRow.Len := Length(LLine);
    Result := TArray<TMemoRow>.Create(LRow);
    Exit;
  end;

  { 주의: 접히는 줄의 결과를 글자로 기억한다. 글자 하나를 칠 때마다 모든 줄을 다시 배치하는데, 접히는 줄은
    줄마다 히트테스트를 여러 번 해서 긴 문서에서는 키 입력이 밀린다. 바뀌지 않은 줄은 기억한 것을 쓴다.
    폭·글꼴·배율이 달라지면 통째로 버린다. }
  var LSig := System.SysUtils.Format('%d|%s|%d|%d|%d', [LMaxW, Font.Name, Font.Size,
    Byte(Font.Style), CurrentPPI]);
  if LSig <> FWrapCacheSig then
  begin
    FWrapCache.Clear;
    FWrapCacheSig := LSig;
  end;

  var LCached: TArray<TMemoRow>;
  if FWrapCache.TryGetValue(LLine, LCached) then
  begin
    Result := Copy(LCached);
    for var I := 0 to High(Result) do
    begin
      Result[I].Line := ALineIdx;
    end;

    Exit;
  end;

  var LRows: TList<TMemoRow>;
  LRows := TList<TMemoRow>.Create;
  try
    var LStart := 0;
    while LStart < Length(LLine) do
    begin
      { 뷰포트 폭 이내에 들어오는 최대 글자 수. 주의: 한 글자씩 늘려 가며 매번 <b>문자열을
        잘라</b> 재면 긴 줄에서 레이아웃을 N 개 만들고, 이모지 중간을 갈라 재 폭이 실제와
        달라진다. 그래서 캔버스에 "이 X 에 오는 위치가 어디냐"고 한 번 묻는다. }
      var LRest := Copy(LLine, LStart + 1, Length(LLine) - LStart);
      var LCount := D2D.ColumnFromX(LRest, LMaxW);

      { 주의: 히트테스트는 <b>가장 가까운</b> 경계를 준다 — 글자 절반쯤 넘겨도 그 뒤를 가리킬
        수 있다. 줄바꿈은 "넘지 않는 최대"여야 하므로 넘었으면 한 글자 되돌린다. }
      if (LCount > 0) and (D2D.TextPrefixWidth(LRest, LCount) > LMaxW) then
      begin
        Dec(LCount);
      end;

      if LCount < 1 then
      begin
        LCount := 1;   // 최소 1글자 — 폭 초과해도 진행 보장(무한루프 방지)
      end;

      // 단어 경계(공백)에서 우선 분할 — 없으면 문자 단위 분할
      var LBreak := LCount;
      { 주의: 남은 글이 다 들어오면 자르지 않는다. 이 확인이 없을 때는 마지막 행에서도 마지막 공백을 찾아 잘라,
        넉넉히 들어오는 마지막 낱말이 홀로 다음 줄로 떨어졌다. }
      if (LCount < Length(LRest)) and (LRest[LCount + 1] = ' ') then
      begin
        { 낱말이 폭 끝에 꼭 맞게 끝나고 바로 뒤가 공백이면 그 공백까지 이 행에 둔다(앞 낱말로 되돌아가지 않는다). }
        LBreak := LCount + 1;
      end
      else
      if LCount < Length(LRest) then
      begin
        for var K := LCount downto 1 do
        begin
          if LLine[LStart + K] = ' ' then
          begin
            LBreak := K;
            Break;
          end;
        end;
      end;

      var LRow: TMemoRow;
      LRow.Line := ALineIdx;
      LRow.StartCol := LStart;
      LRow.Len := LBreak;
      LRows.Add(LRow);
      Inc(LStart, LBreak);   // LBreak >= 1 이므로 LStart 는 반드시 전진
    end;

    Result := LRows.ToArray;

    if FWrapCache.Count >= 4096 then
    begin
      FWrapCache.Clear;
    end;

    FWrapCache.AddOrSetValue(LLine, Copy(Result));
  finally
    LRows.Free;
  end;
end;

function TCustomMemo.ContentTextWidth: Integer;
begin
  Result := 0;

  { 주의: 재기 전용 캔버스라도 만들어서 잰다 — 형제 컨트롤(Vcl.ListView·Vcl.TreeView·Vcl.Bar)과 같은
    규칙이다. 여기서 0 을 돌려주면 그 값이 그대로 SetContentSize 로 가 <b>가로 스크롤
    범위가 0</b> 이 되는데, Paint 는 레이아웃을 다시 계산하지 않아 크기를 바꾸거나 글을
    고치기 전까지 그대로 남는다. }
  InitD2D;
  if D2D = nil then
  begin
    Exit;
  end;

  // FLines.Count = 0 인 경우 센티넬 행(Line=0)에 접근 금지 — 빈 메모는 폭 0
  if FLines.Count = 0 then
  begin
    Exit;
  end;

  D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
  for var LRow in FRows do
  begin
    var LStr := Copy(LineStr(LRow.Line), LRow.StartCol + 1, LRow.Len);
    var LW := LineWidth(LStr);
    if LW > Result then
    begin
      Result := LW;
    end;
  end;
end;

function TCustomMemo.IsEmptyText: Boolean;
begin
  Result := (FLines.Count = 0) or ((FLines.Count = 1) and (FLines[0] = ''));
end;

function TCustomMemo.LineStr(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FLines.Count) then
  begin
    Result := FLines[AIndex];
  end
  else
  begin
    Result := '';
  end;
end;

procedure TCustomMemo.LinesChanged;
begin
  // 재진입 방지 — OnChange 핸들러의 Lines 변경이 무한 재귀를 일으키지 않도록 가드.
  // 가드 중 들어온 호출은 즉시 종료한다.
  if FInLinesChanged then
  begin
    { 주의: 그냥 버리면 안 된다. OnChange 안에서 줄 수를 줄이는 코드(「N줄을 넘으면 첫 줄을 지운다」)가 흔한데,
      버리면 캐럿이 없는 줄을 가리킨 채 남아 다음 키 입력이 범위를 벗어난다. 표시해 두고 바깥 호출이 마저 맞춘다. }
    FLinesDirty := True;
    Exit;
  end;

  FInLinesChanged := True;
  try
    { 주의: 실행 취소 기록은 (줄, 열) 좌표를 들고 있다. 코드가 Lines 를 바꾸면(Clear, 대입, Add/Delete) 그 좌표는
      더 이상 맞지 않는다 — 남겨 두면 Ctrl+Z 가 없는 줄을 찾거나 엉뚱한 자리를 고친다. 메모 자신의 편집이 아니면 비운다. }
    var LOwnEdit := FOwnEdit;
    FOwnEdit := False;
    if not LOwnEdit then
    begin
      KeepEdit;
      FUndo.Clear;
      FRedo.Clear;
    end;

    // 모델 변경으로 무효해진 캐럿/선택을 새 줄 수에 맞춰 재클램프
    FCaret := ClampPos(FCaret);
    if FSelAnchor.Line >= 0 then
    begin
      FSelAnchor := ClampPos(FSelAnchor);
    end;

    RebuildLayout;
    Invalidate;
    DoChange;

    // OnChange 안에서 줄이 또 바뀌었다 — 캐럿과 배치를 한 번 더 맞춘다(이벤트는 다시 내지 않는다).
    if FLinesDirty then
    begin
      FLinesDirty := False;
      FUndo.Clear;
      FRedo.Clear;

      FCaret := ClampPos(FCaret);
      if FSelAnchor.Line >= 0 then
      begin
        FSelAnchor := ClampPos(FSelAnchor);
      end;

      RebuildLayout;
      Invalidate;
    end;
  finally
    FInLinesChanged := False;
    FOwnEdit := False;
  end;
end;

procedure TCustomMemo.DoChange;
begin
  FModified := True;

  Change;
end;

procedure TCustomMemo.Change;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TCustomMemo.ApplyScrollBars;
begin
  case FScrollStyle of
    ssVertical:
    begin
      ScrollBarVisible := sbvVertical;
    end;
    ssHorizontal:
    begin
      ScrollBarVisible := sbvHorizontal;
    end;
    ssBoth:
    begin
      ScrollBarVisible := sbvBoth;
    end;
  else
  begin
    ScrollBarVisible := sbvNone;
  end;
  end;

  // WordWrap=True 면 수평 스크롤 무의미 → 수평 성분 제거
  if FWordWrap and (ScrollBarVisible in [sbvHorizontal, sbvBoth]) then
  begin
    if ScrollBarVisible = sbvBoth then
    begin
      ScrollBarVisible := sbvVertical;
    end
    else
    begin
      ScrollBarVisible := sbvNone;
    end;
  end;
end;

procedure TCustomMemo.SetScrollStyle(AValue: System.UITypes.TScrollStyle);
begin
  if FScrollStyle <> AValue then
  begin
    FScrollStyle := AValue;
    ApplyScrollBars;
    Invalidate;
  end;
end;

function TCustomMemo.LineSpacingPx: Integer;
begin
  Result := MulDiv(FLineSpacing, CurrentPPI, 96);
end;

procedure TCustomMemo.SetLineSpacing(AValue: Integer);
begin
  AValue := Max(0, AValue);

  if FLineSpacing <> AValue then
  begin
    FLineSpacing := AValue;

    { 행 높이가 바뀌면 스크롤 범위와 시각행 배치가 함께 바뀐다 }
    ApplyScrollBars;
    RebuildLayout;
    Invalidate;
  end;
end;

procedure TCustomMemo.SetWordWrap(AValue: Boolean);
begin
  if FWordWrap <> AValue then
  begin
    FWordWrap := AValue;
    ApplyScrollBars;
    RebuildLayout;
    Invalidate;
  end;
end;

procedure TCustomMemo.SetAlignment(AValue: TAlignment);
begin
  if FAlignment <> AValue then
  begin
    FAlignment := AValue;

    { 레이아웃(행 나누기)은 정렬과 무관하다 — 미는 양만 달라지므로 다시 그리기만 하면 된다. }
    Invalidate;
  end;
end;

function TCustomMemo.AlignOffsetX(const AText: string): Integer;
begin
  Result := 0;

  { 왼쪽 정렬이 기본이자 대다수 경로다 — 여기서 곧바로 나가 재는 비용을 들이지 않는다. }
  if FAlignment = taLeftJustify then
  begin
    Exit;
  end;

  { 주의: 캔버스는 첫 페인트 전에 nil 이다(BeginD2DPaint 전). 그때는 잴 수 없으므로 왼쪽 기준. }
  if D2D = nil then
  begin
    Exit;
  end;

  D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
  var LFree := ScrollViewportRect.Width - D2D.TextWidth(AText);
  if LFree <= 0 then
  begin
    Exit;
  end;

  if FAlignment = taCenter then
  begin
    Result := LFree div 2;
  end
  else
  begin
    Result := LFree;
  end;
end;

function TCustomMemo.RowOriginX(ARowIdx: Integer): Integer;
begin
  Result := ScrollViewportRect.Left - ScrollLeft;

  if (FAlignment = taLeftJustify) or (ARowIdx < 0) or (ARowIdx > FRows.Count - 1) then
  begin
    Exit;
  end;

  var LRow := FRows[ARowIdx];
  Inc(Result, AlignOffsetX(Copy(LineStr(LRow.Line), LRow.StartCol + 1, LRow.Len)));
end;

procedure TCustomMemo.SetReadOnly(AValue: Boolean);
begin
  if FReadOnly <> AValue then
  begin
    FReadOnly := AValue;
    Invalidate;
  end;
end;

function TCustomMemo.ScrollViewportRect: TRect;
begin
  // 핸들 생성 전(생성자/스트리밍 중)에 ClientRect 를 읽으면 TWinControl.GetClientRect 가
  // Handle 을 강제 생성하고, Parent 가 아직 없으면 "Control has no parent window"(EInvalidOperation)
  // 가 발생한다. 핸들이 없으면 경계 기반 사각형으로 폴백한다(런타임엔 실제 ClientRect 사용).
  if HandleAllocated then
  begin
    Result := ClientRect;
  end
  else
  begin
    Result := Rect(0, 0, Width, Height);
  end;

  var LPadding := ContentPaddingPx;
  Inc(Result.Left, LPadding.Left + MulDiv(FLeftMargin, CurrentPPI, 96));
  Inc(Result.Top, LPadding.Top);
  Dec(Result.Right, LPadding.Right + MulDiv(FRightMargin, CurrentPPI, 96));
  Dec(Result.Bottom, LPadding.Bottom);
end;

function TCustomMemo.ContentPaddingPx: TRect;
begin
  var LLeft := CMemoPaddingX;
  var LTop := CMemoPaddingY;
  var LRight := CMemoPaddingX;
  var LBottom := CMemoPaddingY;

  // 조상 생성자 안·해제 중에는 아직(이미) 없다 — 그때는 기본값이다.
  if FContentPadding <> nil then
  begin
    LLeft := FContentPadding.Left;
    LTop := FContentPadding.Top;
    LRight := FContentPadding.Right;
    LBottom := FContentPadding.Bottom;

    { 속성을 손대지 않았으면 스타일시트의 padding 을 따른다(정하지 않은 변은 < 0 — 기본값 그대로). }
    if (LLeft = CMemoPaddingX) and (LTop = CMemoPaddingY) and (LRight = CMemoPaddingX) and (LBottom = CMemoPaddingY) then
    begin
      var LSheet := ResolvedStyle(ssNormal);
      if LSheet.PadLeft >= 0 then
      begin
        LLeft := LSheet.PadLeft;
      end;

      if LSheet.PadTop >= 0 then
      begin
        LTop := LSheet.PadTop;
      end;

      if LSheet.PadRight >= 0 then
      begin
        LRight := LSheet.PadRight;
      end;

      if LSheet.PadBottom >= 0 then
      begin
        LBottom := LSheet.PadBottom;
      end;
    end;
  end;

  Result.Left := MulDiv(Max(0, LLeft), CurrentPPI, 96);
  Result.Top := MulDiv(Max(0, LTop), CurrentPPI, 96);
  Result.Right := MulDiv(Max(0, LRight), CurrentPPI, 96);
  Result.Bottom := MulDiv(Max(0, LBottom), CurrentPPI, 96);
end;

function TCustomMemo.ScrollBarBoundsRect: TRect;
begin
  // 스크롤바는 텍스트 패딩과 무관하게 컨트롤 안쪽 가장자리(테두리 바로 안쪽)에 붙인다.
  if HandleAllocated then
  begin
    Result := ClientRect;
  end
  else
  begin
    Result := Rect(0, 0, Width, Height);
  end;

  var LInset := MulDiv(2, CurrentPPI, 96);
  InflateRect(Result, -LInset, -LInset);
end;

procedure TCustomMemo.Resize;
begin
  inherited;
  RebuildLayout;
  Invalidate;
end;

procedure TCustomMemo.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;
  RebuildLayout;
  Invalidate;
end;

// ---- Task 2: 좌표 변환 ----

function TCustomMemo.RowToY(ARow: Integer): Integer;
begin
  Result := ARow * LineHeight;
end;

function TCustomMemo.CaretToRow(const APos: TMemoPos): Integer;
begin
  Result := 0;
  for var I := 0 to FRows.Count - 1 do
  begin
    var LRow := FRows[I];
    if LRow.Line <> APos.Line then
    begin
      Continue;
    end;

    if (APos.Col >= LRow.StartCol) and (APos.Col <= LRow.StartCol + LRow.Len) then
    begin
      Exit(I);
    end;

    // 같은 논리줄의 마지막 후보(끝 오프셋 대비)
    Result := I;
  end;
end;

function TCustomMemo.CaretToPixel(const APos: TMemoPos): TPoint;
begin
  // 빈 모델 — 뷰포트 좌상단 반환
  if FLines.Count = 0 then
  begin
    var LVP0 := ScrollViewportRect;
    Result.X := LVP0.Left - ScrollLeft;
    Result.Y := LVP0.Top - ScrollTop;
    Exit;
  end;

  var LVP := ScrollViewportRect;
  var LRowIdx := CaretToRow(APos);
  var LRow := FRows[LRowIdx];
  D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
  var LPrefix := Copy(LineStr(APos.Line), LRow.StartCol + 1, APos.Col - LRow.StartCol);

  { 주의: 행 시작 X 는 정렬에 따라 행마다 다르다 — 렌더와 <b>같은 함수</b>에 물어야 캐럿이
    글자 위에 선다(따로 계산하면 가운데 정렬에서 둘이 어긋난다). }
  Result.X := RowOriginX(LRowIdx) + D2D.TextWidth(LPrefix);
  Result.Y := LVP.Top - ScrollTop + LRowIdx * LineHeight;
end;

function TCustomMemo.PixelToCaret(AX, AY: Integer): TMemoPos;
begin
  var LVP := ScrollViewportRect;

  // 빈 모델 — (0, 0) 반환
  if FLines.Count = 0 then
  begin
    Result.Line := 0;
    Result.Col := 0;
    Exit;
  end;

  var LLineH := LineHeight;
  var LRowIdx := (AY - LVP.Top + ScrollTop) div LLineH;
  if LRowIdx < 0 then
  begin
    LRowIdx := 0;
  end;

  if LRowIdx > FRows.Count - 1 then
  begin
    LRowIdx := FRows.Count - 1;
  end;

  var LRow := FRows[LRowIdx];
  Result.Line := LRow.Line;

  { 시각행 내 X → 열. 주의: 글자마다 접두 폭을 재면 클릭 한 번에 레이아웃을 N 개 만들고,
    서로게이트 페어 중간을 갈라 재 이모지에서 캐럿이 어긋난다. 그래서 캔버스가 DirectWrite 히트테스트 한 번으로 답한다(한 줄 에디트와 같은 길). }
  D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
  var LTargetX := AX - RowOriginX(LRowIdx);
  var LLine := LineStr(LRow.Line);
  var LRowText := Copy(LLine, LRow.StartCol + 1, LRow.Len);
  Result.Col := LRow.StartCol + D2D.ColumnFromX(LRowText, LTargetX);
end;

// ---- Task 2: 선택 정규화 ----

function TCustomMemo.HasSel: Boolean;
begin
  Result := (FSelAnchor.Line >= 0) and
            ((FSelAnchor.Line <> FCaret.Line) or (FSelAnchor.Col <> FCaret.Col));
end;

function TCustomMemo.PosToAbsolute(const APos: TMemoPos): Integer;
begin
  // 줄 길이 합 + 줄당 개행 1. 선택 비교/정렬용 단조 증가 값.
  Result := 0;
  for var I := 0 to APos.Line - 1 do
  begin
    Inc(Result, Length(LineStr(I)) + 1);
  end;

  Inc(Result, APos.Col);
end;

function TCustomMemo.NormSelLo: TMemoPos;
begin
  if PosToAbsolute(FSelAnchor) <= PosToAbsolute(FCaret) then
  begin
    Result := FSelAnchor;
  end
  else
  begin
    Result := FCaret;
  end;
end;

function TCustomMemo.NormSelHi: TMemoPos;
begin
  if PosToAbsolute(FSelAnchor) <= PosToAbsolute(FCaret) then
  begin
    Result := FCaret;
  end
  else
  begin
    Result := FSelAnchor;
  end;
end;

function TCustomMemo.AbsoluteToPos(AAbs: Integer): TMemoPos;
begin
  Result.Line := 0;
  Result.Col := 0;
  var LRem := AAbs;
  for var I := 0 to FLines.Count - 1 do
  begin
    var LLen := Length(FLines[I]) + 1;   // +1 = 개행
    if LRem <= LLen - 1 then
    begin
      Result.Line := I;
      Result.Col := LRem;
      Exit;
    end;

    Dec(LRem, LLen);
  end;

  // 범위 초과면 마지막 줄 끝
  if FLines.Count > 0 then
  begin
    Result.Line := FLines.Count - 1;
    Result.Col := Length(FLines[Result.Line]);
  end;
end;

// ---- Task 2: 캐럿 이동 ----

function TCustomMemo.ClampPos(const APos: TMemoPos): TMemoPos;
begin
  Result := APos;

  // 빈 모델은 (0, 0) 고정
  if FLines.Count = 0 then
  begin
    Result.Line := 0;
    Result.Col := 0;
    Exit;
  end;

  if Result.Line < 0 then
  begin
    Result.Line := 0;
  end;

  if Result.Line > FLines.Count - 1 then
  begin
    Result.Line := FLines.Count - 1;
  end;

  if Result.Col < 0 then
  begin
    Result.Col := 0;
  end;

  if Result.Col > Length(LineStr(Result.Line)) then
  begin
    Result.Col := Length(LineStr(Result.Line));
  end;
end;

function MakePos(ALine, ACol: Integer): TMemoPos;
begin
  Result.Line := ALine;
  Result.Col := ACol;
end;

function TCustomMemo.DesiredX: Integer;
begin
  if FDesiredX < 0 then
  begin
    FDesiredX := CaretToPixel(FCaret).X;
  end;

  Result := FDesiredX;
end;

function TCustomMemo.PrevWordPos(const APos: TMemoPos): TMemoPos;
begin
  Result := APos;
  if APos.Col = 0 then
  begin
    // 줄 맨 앞: 앞 줄의 끝
    if APos.Line > 0 then
    begin
      Dec(Result.Line);
      Result.Col := Length(LineStr(Result.Line));
    end;
    Exit;
  end;

  Result.Col := PrevWordStart(LineStr(APos.Line), APos.Col);
end;

function TCustomMemo.NextWordPos(const APos: TMemoPos): TMemoPos;
begin
  Result := APos;
  if APos.Col >= Length(LineStr(APos.Line)) then
  begin
    // 줄 끝: 다음 줄의 시작
    if APos.Line < FLines.Count - 1 then
    begin
      Inc(Result.Line);
      Result.Col := 0;
    end;
    Exit;
  end;

  Result.Col := NextWordStart(LineStr(APos.Line), APos.Col);
end;

procedure TCustomMemo.DeleteWord(AForward: Boolean);
begin
  if FReadOnly then
  begin
    Exit;
  end;

  if not HasSel then
  begin
    var LTarget := if AForward then NextWordPos(FCaret) else PrevWordPos(FCaret);
    if (LTarget.Line = FCaret.Line) and (LTarget.Col = FCaret.Col) then
    begin
      Exit;
    end;

    // 캐럿에서 낱말 시작까지를 고른 뒤 지운다 — 되돌리기 기록은 선택 삭제의 것을 쓴다.
    MoveCaret(LTarget, True);
  end;

  DeleteSelection;
end;

procedure TCustomMemo.MoveCaret(const ANew: TMemoPos; AExtend: Boolean);
begin
  if AExtend then
  begin
    if FSelAnchor.Line < 0 then
    begin
      FSelAnchor := FCaret;   // 선택 시작
    end;
  end
  else
  begin
    FSelAnchor.Line := -1;   // 선택 해제
  end;

  FCaret := ANew;
  FCaretOn := True;
  FTypingRun := False;   // 캐럿을 옮겼으면 이어 치기가 끊긴다
  if not FKeepX then
  begin
    FDesiredX := -1;   // 위·아래 이동이 아닌 이동은 기억한 가로 위치를 버린다
  end;
  EnsureCaretVisible;
  Invalidate;
end;

procedure TCustomMemo.EnsureCaretVisible;
begin
  // 배치 업데이트 중이면 레이아웃이 아직 갱신되지 않았으므로 스킵 — EndUpdate 후 호출부가 재실행
  if FLines.UpdateCount > 0 then
  begin
    Exit;
  end;

  // 빈 모델은 스크롤 조정 불필요
  if FLines.Count = 0 then
  begin
    Exit;
  end;

  var LVP := ScrollViewportRect;
  var LLineH := LineHeight;
  var LRowIdx := CaretToRow(FCaret);

  // 수직 스크롤
  var LRowTop := LRowIdx * LLineH;
  if LRowTop < ScrollTop then
  begin
    ScrollTop := LRowTop;
  end;

  if LRowTop + LLineH > ScrollTop + LVP.Height then
  begin
    ScrollTop := LRowTop + LLineH - LVP.Height;
  end;

  // 수평 스크롤 (WordWrap=False 시 유효)
  var LPix := CaretToPixel(FCaret);
  var LCaretX := LPix.X - (LVP.Left - ScrollLeft);   // 콘텐츠 기준 X
  if LCaretX < ScrollLeft then
  begin
    ScrollLeft := LCaretX;
  end;

  if LCaretX > ScrollLeft + LVP.Width then
  begin
    ScrollLeft := LCaretX - LVP.Width;
  end;
end;

// ---- Task 2: 키보드 내비 ----

function TCustomMemo.ArrowKeysMoveSelection: Boolean;
begin
  Result := True;
end;

function TCustomMemo.EditsWithKey(AKey: Word; AShift: TShiftState): Boolean;
begin
  Result := TextEditingKey(AKey, AShift, FReadOnly, True);
end;

procedure TCustomMemo.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;
  var LExtend := ssShift in Shift;
  var LNew := FCaret;
  var LKeepX := False;

  case Key of
    VK_RETURN:
      begin
        { WantReturns 를 끄면 Enter 는 남겨 둔다 — 창이 기본 단추로 돌린다. }
        if not FWantReturns and not (ssCtrl in Shift) then
        begin
          Exit;
        end;

        if not FReadOnly then
        begin
          InsertText(#13#10);
        end;
        Key := 0;
        Exit;
      end;
    VK_DELETE:
      begin
        if (ssShift in Shift) and not (ssCtrl in Shift) then   // Shift+Delete: 잘라내기
        begin
          if not FReadOnly then
          begin
            CutToClipboard;
          end;
        end
        else
        if not FReadOnly then
        begin
          if ssCtrl in Shift then
          begin
            DeleteWord(True);   // Ctrl+Delete: 다음 낱말 시작까지
          end
          else
          begin
            DeleteForward;
          end;
        end;
        Key := 0;
        Exit;
      end;
    VK_INSERT:
      begin
        // 옛 클립보드 키: Ctrl+Insert 복사, Shift+Insert 붙여넣기
        if (ssCtrl in Shift) and not (ssShift in Shift) then
        begin
          CopyToClipboard;
          Key := 0;
        end
        else
        if (ssShift in Shift) and not (ssCtrl in Shift) then
        begin
          if not FReadOnly then
          begin
            PasteFromClipboard;
          end;
          Key := 0;
        end;
        Exit;
      end;
    VK_TAB:
      begin
        // WantTabs 가 아니면 VCL 이 이미 포커스 이동으로 돌려 여기 오지 않는다. 와도 넣지 않는다.
        if not FWantTabs then
        begin
          Exit;
        end;

        { 탭 문자를 치는 메모에서도 Ctrl+Tab 은 다음 칸(Shift 와 함께면 앞 칸)이다 — 키보드로 나갈 길이 없으면 안 된다 }
        if ssCtrl in Shift then
        begin
          Key := 0;
          var LWindow := WindowControl;
          if Assigned(LWindow) and LeaveByKey then
          begin
            LWindow.FocusNext(ssShift in Shift);
          end;

          Exit;
        end;

        if not FReadOnly then
        begin
          InsertText(#9);
        end;
        Key := 0;
        Exit;
      end;
    Ord('A'):
      begin
        if (ssCtrl in Shift) and not (ssAlt in Shift) then   // AltGr(Ctrl+Alt) 글자는 단축키가 아니다
        begin
          SelectAll;
          Key := 0;
        end;
        Exit;
      end;
    Ord('C'):
      begin
        if (ssCtrl in Shift) and not (ssAlt in Shift) then   // AltGr(Ctrl+Alt) 글자는 단축키가 아니다
        begin
          CopyToClipboard;
          Key := 0;
        end;
        Exit;
      end;
    Ord('X'):
      begin
        if (ssCtrl in Shift) and not (ssAlt in Shift) then   // AltGr(Ctrl+Alt) 글자는 단축키가 아니다
        begin
          if not FReadOnly then
          begin
            CutToClipboard;
          end;
          Key := 0;
        end;
        Exit;
      end;
    Ord('V'):
      begin
        if (ssCtrl in Shift) and not (ssAlt in Shift) then   // AltGr(Ctrl+Alt) 글자는 단축키가 아니다
        begin
          if not FReadOnly then
          begin
            PasteFromClipboard;
          end;
          Key := 0;
        end;
        Exit;
      end;
    Ord('Z'):
      begin
        if (ssCtrl in Shift) and not (ssAlt in Shift) then   // AltGr(Ctrl+Alt) 글자는 단축키가 아니다
        begin
          if not FReadOnly then
          begin
            if ssShift in Shift then
            begin
              Redo;   // Ctrl+Shift+Z
            end
            else
            begin
              Undo;
            end;
          end;
          Key := 0;
        end;
        Exit;
      end;
    Ord('Y'):
      begin
        if (ssCtrl in Shift) and not (ssAlt in Shift) then   // AltGr(Ctrl+Alt) 글자는 단축키가 아니다
        begin
          if not FReadOnly then
          begin
            Redo;
          end;
          Key := 0;
        end;
        Exit;
      end;
    VK_LEFT:
      begin
        if ssCtrl in Shift then
        begin
          LNew := PrevWordPos(FCaret);   // Ctrl+←: 앞 낱말 시작
        end
        else
        if HasSel and (not (ssShift in Shift)) then
        begin
          LNew := NormSelLo;   // 선택이 있으면 시작으로 접는다
        end
        else
        if FCaret.Col > 0 then
        begin
          { 코드 유닛이 아니라 <b>글자 묶음</b> 단위로 옮긴다 — 이모지 한가운데에 서지 않는다. }
          LNew.Col := PrevTextPos(LineStr(FCaret.Line), FCaret.Col);
        end
        else
        if FCaret.Line > 0 then
        begin
          Dec(LNew.Line);
          LNew.Col := Length(LineStr(LNew.Line));
        end;
      end;
    VK_RIGHT:
      begin
        if ssCtrl in Shift then
        begin
          LNew := NextWordPos(FCaret);   // Ctrl+→: 다음 낱말 시작
        end
        else
        if HasSel and (not (ssShift in Shift)) then
        begin
          LNew := NormSelHi;   // 선택이 있으면 끝으로 접는다
        end
        else
        if FCaret.Col < Length(LineStr(FCaret.Line)) then
        begin
          LNew.Col := NextTextPos(LineStr(FCaret.Line), FCaret.Col);
        end
        else
        if FCaret.Line < FLines.Count - 1 then
        begin
          Inc(LNew.Line);
          LNew.Col := 0;
        end;
      end;
    VK_UP:
      begin
        var LR := CaretToRow(FCaret);
        if LR > 0 then
        begin
          LNew := PixelToCaret(
            DesiredX,
            ScrollViewportRect.Top + (LR - 1) * LineHeight - ScrollTop + LineHeight div 2
          );
          LKeepX := True;
        end;
      end;
    VK_DOWN:
      begin
        var LR := CaretToRow(FCaret);
        if LR < FRows.Count - 1 then
        begin
          LNew := PixelToCaret(
            DesiredX,
            ScrollViewportRect.Top + (LR + 1) * LineHeight - ScrollTop + LineHeight div 2
          );
          LKeepX := True;
        end;
      end;
    VK_HOME:
      begin
        if ssCtrl in Shift then
        begin
          LNew.Line := 0;   // Ctrl+Home: 문서 처음
          LNew.Col := 0;
        end
        else
        begin
          LNew.Col := FRows[CaretToRow(FCaret)].StartCol;   // 줄바꿈된 행의 처음
        end;
      end;
    VK_END:
      begin
        if (ssCtrl in Shift) and (FLines.Count > 0) then
        begin
          LNew.Line := FLines.Count - 1;   // Ctrl+End: 문서 끝
          LNew.Col := Length(LineStr(LNew.Line));
        end
        else
        begin
          var LEndRow := FRows[CaretToRow(FCaret)];
          LNew.Col := LEndRow.StartCol + LEndRow.Len;   // 줄바꿈된 행의 끝
        end;
      end;
    VK_PRIOR:
      begin
        var LRows := ScrollViewportRect.Height div LineHeight;
        var LR := CaretToRow(FCaret) - LRows;
        if LR < 0 then
        begin
          LR := 0;
        end;

        LNew := PixelToCaret(
          DesiredX,
          ScrollViewportRect.Top + LR * LineHeight - ScrollTop + LineHeight div 2
        );
        LKeepX := True;
      end;
    VK_NEXT:
      begin
        var LRows := ScrollViewportRect.Height div LineHeight;
        var LR := CaretToRow(FCaret) + LRows;
        if LR > FRows.Count - 1 then
        begin
          LR := FRows.Count - 1;
        end;

        LNew := PixelToCaret(
          DesiredX,
          ScrollViewportRect.Top + LR * LineHeight - ScrollTop + LineHeight div 2
        );
        LKeepX := True;
      end;
  else
    begin
      Exit;
    end;
  end;

  Key := 0;
  FKeepX := LKeepX;
  try
    MoveCaret(ClampPos(LNew), LExtend);
  finally
    FKeepX := False;
  end;
end;

// ---- Task 2: 마우스 hit-test/드래그 선택 + 포커스/캐럿 깜빡임 ----

procedure TCustomMemo.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;   // 스크롤바 처리
  if IsScrollDragging or IsScrollBarHit(AX, AY) then
  begin
    Exit;
  end;

  { 오른쪽 클릭 — 메뉴는 WM_CONTEXTMENU 에서 뜬다. 여기서는 <b>메뉴가 뜨기 전에</b>
    포커스와 캐럿을 정리한다. }
  if AButton = mbRight then
  begin
    if CanFocus and (not Focused) then
    begin
      SetFocus;
    end;

    { 주의: 선택 <b>밖</b>을 눌렀을 때만 캐럿을 옮긴다. 선택해 두고 오른쪽 클릭해 "복사"를
      고르는 것이 이 메뉴의 가장 흔한 쓰임이라, 그 선택을 지우면 메뉴가 무의미해진다. }
    var LHit := PosToAbsolute(PixelToCaret(AX, AY));
    if (LHit < PosToAbsolute(NormSelLo)) or (LHit > PosToAbsolute(NormSelHi)) then
    begin
      MoveCaret(PixelToCaret(AX, AY), False);
    end;

    Exit;
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if CanFocus then
  begin
    SetFocus;
  end;

  var LPos := PixelToCaret(AX, AY);

  { 트리플클릭: 더블클릭 직후(더블클릭 간격 안) 같은 줄을 다시 누르면 그 줄 전체(줄바꿈 포함)를 고른다. }
  if (FWordClickLine = LPos.Line) and (GetTickCount - FWordClickTick <= GetDoubleClickTime) then
  begin
    FWordClickLine := -1;
    FSelAnchor.Line := LPos.Line;
    FSelAnchor.Col := 0;
    if LPos.Line < FLines.Count - 1 then
    begin
      MoveCaret(MakePos(LPos.Line + 1, 0), True);
    end
    else
    begin
      MoveCaret(MakePos(LPos.Line, Length(LineStr(LPos.Line))), True);
    end;
    Exit;
  end;

  MoveCaret(LPos, ssShift in AShift);
  FMouseSel := True;
  FWordDrag := False;
  FLastMouseX := AX;
  FLastMouseY := AY;
  SetTimer(Handle, SELSCROLL_TIMER_ID, SELSCROLL_INTERVAL, nil);
end;

procedure TCustomMemo.WordBoundsAt(ALine, ACol: Integer; out AStart, AEnd: Integer);
begin
  var LText := LineStr(ALine);
  AStart := 0;
  AEnd := 0;
  if LText = '' then
  begin
    Exit;
  end;

  { 줄 끝을 눌렀으면 마지막 글자 쪽 }
  var LAt := EnsureRange(ACol, 0, Length(LText) - 1);
  var LKind := WordCharClass(LText[LAt + 1]);
  AStart := LAt;
  while (AStart > 0) and (WordCharClass(LText[AStart]) = LKind) do
  begin
    Dec(AStart);
  end;

  AEnd := LAt + 1;
  while (AEnd < Length(LText)) and (WordCharClass(LText[AEnd + 1]) = LKind) do
  begin
    Inc(AEnd);
  end;
end;

procedure TCustomMemo.SelScrollTick;
begin
  { 끌어서 고르는 중 마우스가 보이는 영역 밖에 머물면 그쪽으로 한 줄씩 넘기며 선택을 넓힌다 }
  if not FMouseSel then
  begin
    KillTimer(Handle, SELSCROLL_TIMER_ID);

    Exit;
  end;

  var LVP := ScrollViewportRect;
  if (FLastMouseY < LVP.Top) or (FLastMouseY >= LVP.Bottom) then
  begin
    var LOutside := FLastMouseY - LVP.Top;
    if FLastMouseY >= LVP.Bottom then
    begin
      LOutside := FLastMouseY - LVP.Bottom + 1;
    end;

    { 멀리 나갈수록 빨리 — 나간 거리만큼 줄을 더한다 }
    var LRows := 1 + Abs(LOutside) div System.Math.Max(1, LineHeight * 2);
    if LOutside < 0 then
    begin
      ScrollTop := System.Math.Max(0, ScrollTop - LRows * LineHeight);
    end
    else
    begin
      ScrollTop := ScrollTop + LRows * LineHeight;
    end;

    MoveCaret(PixelToCaret(FLastMouseX, FLastMouseY), True);
  end;
end;

procedure TCustomMemo.DoubleClick(X, Y: Single);
begin
  inherited;

  var LPos := PixelToCaret(Round(X), Round(Y));
  if LineStr(LPos.Line) = '' then
  begin
    Exit;
  end;

  { 같은 종류(공백·낱말·기호)가 이어지는 구간을 고른다. 줄 끝을 눌렀으면 마지막 글자 쪽. }
  var LStart := 0;
  var LEnd := 0;
  WordBoundsAt(LPos.Line, LPos.Col, LStart, LEnd);

  FSelAnchor.Line := LPos.Line;
  FSelAnchor.Col := LStart;
  MoveCaret(MakePos(LPos.Line, LEnd), True);

  { 더블클릭한 채 끌면 낱말 단위로 넓힌다(MouseMove) }
  FMouseSel := True;
  FWordDrag := True;
  FWordLoCol := LStart;
  FWordHiCol := LEnd;
  FLastMouseX := Round(X);
  FLastMouseY := Round(Y);
  SetTimer(Handle, SELSCROLL_TIMER_ID, SELSCROLL_INTERVAL, nil);

  FWordClickLine := LPos.Line;
  FWordClickTick := GetTickCount;
end;

procedure TCustomMemo.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if IsScrollDragging then
  begin
    Exit;
  end;

  if FMouseSel and (ssLeft in AShift) then
  begin
    FLastMouseX := AX;
    FLastMouseY := AY;
    var LHit := PixelToCaret(AX, AY);
    if FWordDrag then
    begin
      { 고른 낱말을 기준으로 마우스가 앞에 있으면 앞 낱말 시작까지, 뒤에 있으면 뒤 낱말 끝까지 }
      var LWordStart := 0;
      var LWordEnd := 0;
      WordBoundsAt(LHit.Line, LHit.Col, LWordStart, LWordEnd);
      if (LHit.Line < FWordClickLine) or ((LHit.Line = FWordClickLine) and (LHit.Col < FWordLoCol)) then
      begin
        FSelAnchor := MakePos(FWordClickLine, FWordHiCol);
        MoveCaret(MakePos(LHit.Line, LWordStart), True);
      end
      else
      begin
        FSelAnchor := MakePos(FWordClickLine, FWordLoCol);
        MoveCaret(MakePos(LHit.Line, LWordEnd), True);
      end;
    end
    else
    begin
      MoveCaret(LHit, True);
    end;
  end;
end;

procedure TCustomMemo.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if AButton = mbLeft then
  begin
    FMouseSel := False;
    FWordDrag := False;
    KillTimer(Handle, SELSCROLL_TIMER_ID);
  end;
end;

procedure TCustomMemo.RememberBefore;
begin
  if not FBeforeKept then
  begin
    FBeforeKept := True;
    FBeforeText := MessageText;
    FBeforeModified := FModified;
  end;
end;

procedure TCustomMemo.KeepEdit;
begin
  FBeforeKept := False;
  FBeforeText := '';
end;

function TCustomMemo.UndoEdit: Boolean;
begin
  if not FBeforeKept or IsLocked or (MessageText = FBeforeText) then
  begin
    Exit(inherited UndoEdit);
  end;

  Result := True;
  var LModified := FBeforeModified;
  SelectAll;
  if FBeforeText = '' then
  begin
    DeleteSelection;
  end
  else
  begin
    InsertText(FBeforeText);
  end;
  FModified := LModified;
end;

procedure TCustomMemo.DoEnter;
begin
  KeepEdit;

  inherited;

  FCaretOn := True;
  SetTimer(Handle, CARET_TIMER_ID, GetCaretBlinkTime, nil);
  Invalidate;
end;

function TCustomMemo.FinishEdit: Boolean;
begin
  { 조합 중인 글자는 아직 본문에 없다 }
  if HandleAllocated and (FImeComp <> '') then
  begin
    ImeComplete(Handle);
  end;

  Result := inherited FinishEdit;
end;

procedure TCustomMemo.DoExit;
begin
  inherited;

  { 주의: <b>떠나기 전에 조합을 확정한다</b> — 안 그러면 조합 중이던 글자가 사라진다
    (Vcl.Edit.DoExit 의 주의: 참조). 컨텍스트를 돌려주기 <b>전</b>이어야 한다. }
  if HandleAllocated and (FImeComp <> '') then
  begin
    ImeComplete(Handle);
  end;

  { 떼어낸 입력 컨텍스트를 반드시 돌려준다(Vcl.Edit 와 같은 사정). }
  ImeRestore(WindowHandle, FImeSavedContext);

  KillTimer(Handle, CARET_TIMER_ID);
  KillTimer(Handle, SELSCROLL_TIMER_ID);
  FMouseSel := False;
  FCaretOn := False;
  Invalidate;
end;

procedure TCustomMemo.WMTimer(var AMsg: TWMTimer);
begin
  if AMsg.TimerID = CARET_TIMER_ID then
  begin
    FCaretOn := not FCaretOn;
    Invalidate;
  end
  else
  if AMsg.TimerID = SELSCROLL_TIMER_ID then
  begin
    SelScrollTick;
  end
  else
  begin
    inherited;
  end;
end;

// ---- Paint (Task 1 확장 — Task 2 선택 배경 + 캐럿) ----

function TCustomMemo.DrawsLiteralText: Boolean;
begin
  Result := True;
end;

procedure TCustomMemo.DrawRowText(const AText: string; AX, AY: Integer;
  AColor: TColor; ALine, AStartCol: Integer);
begin
  D2D.DrawText(AText, AX, AY, AColor);
end;

function TCustomMemo.PaintsChosenColor: Boolean;
begin
  Result := True;
end;

function TCustomMemo.IsDefaultColor(AValue: TColor): Boolean;
begin
  Result := inherited IsDefaultColor(AValue) or (AValue = clWindow);
end;

procedure TCustomMemo.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  // a flat look keeps its corners square, except where this memo's own style asks for round ones
  var LSquare := BeginStyledCorners(ResolvedStyle(ssNormal).Radius);
  try
    PaintMemoD2D(ACanvas);
  finally
    EndStyledCorners(LSquare);
  end;
end;

procedure TCustomMemo.PaintMemoD2D(ACanvas: TD2DCanvas);
begin
  { 상태 산정 — 비활성 > 포커스 > 일반 }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end
  else
  if Focused then
  begin
    LState := ssFocus;
  end;

  var LStyle := ResolvedStyle(LState);

  // 배경 — 미지정 시 기존 리터럴(회귀 0)
  var LBg: TColor;
  ResolveStyleColor(LStyle.Bg, Theme('bg.input'), LBg);
  D2D.FillRect(ClientRect, LBg);

  // 테두리 — 전역 radius
  var LBorderColor: TColor;
  ResolveStyleColor(LStyle.BorderColor, Theme('input.border'), LBorderColor);

  { 주의: 오류 > 필수 > 보통 — 에디트·날짜 선택기와 같은 규칙을 한 곳(Vcl.InputStyle)에서 고른다.
    예전에는 필수가 검증에만 쓰이고 테두리에는 나타나지 않았다. }
  LBorderColor := InputMarkedBorderColor(LBorderColor, Enabled, FRequired, FErrorText <> '');

  { 주의: <b><c>Border.Visible</c> 을 본다.</b> 다른 상자(탭 시트·카드·패널) 안에 끼워 넣으면
    선이 겹쳐 보이므로 끌 수 있어야 한다.
    주의: <b>모양·반경은 이 컨트롤이 스스로 정한다</b>(전역 radius) — <c>Border</c> 에서는
      <b>표시 여부만</b> 본다. }
  if Border.Visible then
  begin
    var LRadius := ControlRadius(ResolvedStyle(ssNormal).Radius, CurrentPPI);
    if LRadius > 0 then
    begin
      D2D.DrawRoundRectOutline(ClientRect, LRadius, LBorderColor, 1.0, 1.0);
    end
    else
    begin
      D2D.DrawRect(ClientRect, LBorderColor, 1.0, 1.0);
    end;
  end;

  D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);

  var LVP := ScrollViewportRect;

  { 스타일시트가 여백을 바꾸면 알림 없이 뷰포트 폭만 달라진다 — 접은 줄을 그 폭으로 다시 배치한다.
    (속성·크기·배율이 바뀔 때는 이미 배치를 다시 했으므로 폭이 같아 지나간다.) }
  if FWordWrap and (LVP.Width <> FLayoutWidth) then
  begin
    RebuildLayout;
  end;

  var LLineH := LineHeight;

  D2D.PushClip(LVP);
  try
    var LScrollY := ScrollTop;
    var LScrollX := ScrollLeft;

    { 늘린 행에서 글자를 가운데로 내리는 양. 여백이 0 이면 0 이다 }
    var LTextDY := LineSpacingPx div 2;

    // 화면에 보이는 첫/끝 시각행
    var LFirst := LScrollY div LLineH;
    if LFirst < 0 then
    begin
      LFirst := 0;
    end;

    var LLast := (LScrollY + LVP.Height) div LLineH;
    if LLast > FRows.Count - 1 then
    begin
      LLast := FRows.Count - 1;
    end;

    { 본문 글자색 — 주의: <b>빈 줄 가드 밖</b>에서 해석한다. 캐럿도 이 색을 쓰는데, 캐럿은
      글자가 없을 때도 그려야 하기 때문이다(아래 참조). }
    var LFgColor: TColor;
    ResolveStyleColor(LStyle.Fg, Theme('input.fg'), LFgColor);

    // FLines.Count = 0 면 센티넬 행 스킵 — 빈 메모는 텍스트 없음
    if FLines.Count > 0 then
    begin
      { 선택/IME 하이라이트 배경 — 루프 밖에서 1회만 해석해 재사용
        (TCustomEdit::selection 과 같은 개념의 파트 재사용). }
      var LSelColor := ImeHighlightColor(LState, LBg);

      // 선택 정규화(루프 밖에서 1회 계산)
      var LHasSel := HasSel and (Focused or not FHideSelection);
      var LLo: TMemoPos;
      var LHi: TMemoPos;
      if LHasSel then
      begin
        LLo := NormSelLo;
        LHi := NormSelHi;
      end;

      for var I := LFirst to LLast do
      begin
        var LRow := FRows[I];
        var LStr := Copy(FLines[LRow.Line], LRow.StartCol + 1, LRow.Len);
        var LY := LVP.Top + I * LLineH - LScrollY;

        { 행 시작 X — 정렬을 반영한다. 캐럿(CaretToPixel)·히트테스트(PixelToCaret)와
          같은 함수를 쓰므로 셋이 언제나 같은 자리를 가리킨다. }
        var LRowX := RowOriginX(I);

        // 선택 배경 (DrawText 직전)
        if LHasSel and (LRow.Line >= LLo.Line) and (LRow.Line <= LHi.Line) then
        begin
          var LSelStart := LRow.StartCol;
          if LRow.Line = LLo.Line then
          begin
            LSelStart := Max(LRow.StartCol, LLo.Col);
          end;

          var LSelEnd := LRow.StartCol + LRow.Len;
          if LRow.Line = LHi.Line then
          begin
            LSelEnd := Min(LRow.StartCol + LRow.Len, LHi.Col);
          end;

          if LSelEnd > LSelStart then
          begin
            { 주의: 잘라 재면 커닝이 경계에서 끊겨 선택 배경이 글자와 1~2px 어긋난다 —
              캐럿(ColumnFromX)과 <b>같은 레이아웃</b>에 물어야 둘이 맞는다. }
            var LRowText := Copy(FLines[LRow.Line], LRow.StartCol + 1, LRow.Len);
            var LX1 := LRowX + Round(D2D.TextPrefixWidth(LRowText, LSelStart - LRow.StartCol));
            var LX2 := LRowX + Round(D2D.TextPrefixWidth(LRowText, LSelEnd - LRow.StartCol));
            D2D.FillRect(Rect(LX1, LY, LX2, LY + LLineH), LSelColor, 0.40);
          end;
        end;

        {
          주의: 여백을 위아래로 반씩 나눠 글자를 행 가운데에 둔다 — 전부 아래로 몰면
           글자가 윗줄에 붙어 보여 벌린 뜻이 없어진다.
          주의: <b>이 자리를 쓰는 곳이 둘이다</b> — 본문과 <b>IME 조합 글자</b>. 한쪽만
           내리면 한글을 조합하는 동안 그 글자만 행 위쪽에 떠 있다.
        }
        var LTextY := LY + LTextDY;

        { 조합 중인 글자는 캐럿 행의 본문 사이에 끼워 보인다. 주의: 캐럿 위치에 덧그리기만 하면 줄 중간에서 조합할 때
          뒤 글자와 같은 자리에 겹쳐 둘 다 읽을 수 없다 — 캐럿 뒤의 본문을 조합 글자 폭만큼 밀어 그린다. }
        if (FImeComp <> '') and
           (LRow.Line = FCaret.Line) and
           (FCaret.Col >= LRow.StartCol) and
           (FCaret.Col <= LRow.StartCol + LRow.Len) then
        begin
          var LSplit := FCaret.Col - LRow.StartCol;
          var LHead := Copy(LStr, 1, LSplit);
          var LTail := Copy(LStr, LSplit + 1, MaxInt);
          DrawRowText(LHead, LRowX, LTextY, LFgColor, LRow.Line, LRow.StartCol);
          if LTail <> '' then
          begin
            var LTailX := LRowX + Round(D2D.TextPrefixWidth(LStr, LSplit)) + Round(D2D.TextWidth(FImeComp));
            DrawRowText(LTail, LTailX, LTextY, LFgColor, LRow.Line, LRow.StartCol + LSplit);
          end;

          PaintImeComposition(LY, LTextY, LLineH, LSelColor, LFgColor);
        end
        else
        begin
          DrawRowText(LStr, LRowX, LTextY, LFgColor, LRow.Line, LRow.StartCol);
        end;
      end;

    end;

    { 주의: <b>빈 메모에서도 조합 글자를 그린다</b>. 위의 <c>if FLines.Count &gt; 0</c>
      <b>안</b>에서만 그리면 빈 메모에 첫 글자를 조합하는 동안은 그 블록에 닿지 않아, 확정되어
      <c>InsertText</c> 가 첫 줄을 만든 뒤에야 보인다.
      주의: <b>아래 캐럿과 같은 이유로 가드 밖에 둔다.</b> 그 가드의 뜻은 「<b>본문</b> 글자가 없으면 본문을 그리지 말라」이지 「입력 중인 글자도 그리지
      말라」가 아니다.
      주의: 빈 메모의 자리는 센티넬 행(0행)이다 — 본문 루프와 <b>같은 식</b>으로 잰다. }
    if (FLines.Count = 0) and (FImeComp <> '') and (FRows.Count > 0) then
    begin
      var LEmptyY := LVP.Top - LScrollY;
      PaintImeComposition(LEmptyY, LEmptyY + LTextDY, LLineH,
        ImeHighlightColor(LState, LBg), LFgColor);
    end;

    // 캐럿 렌더 (본문 루프 후, 포커스 && 깜빡임 on 일 때)
    // 주의: <b>글자 그리기 가드 밖에 둔다.</b> <c>if FLines.Count &gt; 0</c> 안에 두면
    // <b>빈 메모에는 캐럿이 아예 그려지지 않아</b>, 빈 칸으로 열리는 입력창이 포커스를 받고도
    // 커서가 없다. 그 가드의 뜻은 "글자가 없으면 <b>글자</b>를 그리지 말라" 이다.
    // 캐럿은 글자가 없을 때야말로 있어야 한다.
    // 주의: <c>FRows</c> 는 빈 메모에도 센티넬 행이 하나 있어(RebuildLayout) 언제나 1 이상이지만,
    // <c>CaretToPixel</c> 이 <c>FRows[..]</c> 를 읽으므로 가드는 남겨 둔다.
    { 주의: 비었을 때만 보이는 안내 문구. <b>캐럿보다 먼저</b> 그린다 — 캐럿이 안내 위에
      보여야 "여기에 치면 된다" 가 읽힌다.
      주의: 색은 <c>TEdit</c> 와 <b>같은 토큰</b>(<c>input.placeholder</c>)을 쓴다. 없는 키
        (예: <c>text.dim</c>)는 조용히 <c>bg</c> 로 떨어지므로(<c>ResolveColor</c> 끝)
        <b>흰 바탕에 흰 글씨</b>가 되어 안내가 그려지는데도 안 보인다.
        주의: 토큰 이름은 짐작하지 말고 이미 쓰이는 것을 따라갈 것. }
    { 주의: <b>조합 중에는 안내 문구를 그리지 않는다.</b> 빈 메모에 첫 글자를 조합하는 동안은
      본문이 아직 비어 있어(<c>IsEmptyText</c>) 안내 문구가 그대로 그려지는데, 그러면
      <b>조합 글자와 안내 문구가 한자리에 겹친다</b> — 위에서 빈 메모에도 조합 글자를
      그리게 한 뒤로 생기는 일이라 함께 막는다. }
    if (FPlaceholder <> '') and IsEmptyText and (FImeComp = '') then
    begin
      var LDim: TColor;
      ResolveStyleColor(ResolvedPartStyle('placeholder', LState).Fg, Theme('input.placeholder'), LDim);
      D2D.DrawText(FPlaceholder, LVP.Left - LScrollX + AlignOffsetX(FPlaceholder), LVP.Top, LDim);
    end;

    if (FRows.Count > 0) and Focused and FCaretOn then
    begin
      var LPix := CaretToPixel(FCaret);
      var LCaretW := MulDiv(1, CurrentPPI, 96) + 1;
      D2D.FillRect(Rect(LPix.X, LPix.Y, LPix.X + LCaretW, LPix.Y + LLineH), LFgColor);
    end;
  finally
    D2D.PopClip;
  end;

  PaintScrollBars(D2D);
end;

function TCustomMemo.ImeHighlightColor(AState: TControlStyleState; ABg: TColor): TColor;
begin
  ResolveStyleColor(ResolvedPartStyle('selection', AState).Bg, Theme('input.border.focus'), Result);

  { 주의: <c>UseTheme := False</c> 로 두면 라이브러리 공통 규칙(<c>ApplyNoTheme</c>)이
    <b>지정 없는 모든 파트의 배경</b>을 <c>Color</c> 로 메운다 — 선택 배경까지 바탕색과
    같아져 <b>선택한 글이 선택되지 않은 것처럼 보인다</b>. 배경색만 바꾸려던 것이
    선택 표시를 지우면 안 되므로, 둘이 같아지면 선택색만 테마로 되돌린다. }
  if Result = ABg then
  begin
    Result := Theme('input.border.focus');
  end;
end;

procedure TCustomMemo.PaintImeComposition(ALineTop, ATextY, ALineH: Integer;
  AHighlight, AFg: TColor);
begin
  var LCaretPix := CaretToPixel(FCaret);
  var LCompW := D2D.TextWidth(FImeComp);

  // 조합 중 배경 강조
  D2D.FillRect(
    Rect(LCaretPix.X, ALineTop, LCaretPix.X + LCompW, ALineTop + ALineH),
    AHighlight, 0.30);

  { 배경·밑줄은 행 전체에, 글자는 본문과 <b>같은 줄</b>에 }
  D2D.DrawText(FImeComp, LCaretPix.X, ATextY, AFg);

  // 밑줄 (1px DPI 스케일)
  var LUndH := Max(1, MulDiv(1, CurrentPPI, 96));
  D2D.FillRect(
    Rect(LCaretPix.X, ALineTop + ALineH - LUndH, LCaretPix.X + LCompW, ALineTop + ALineH),
    AFg);
end;

procedure TCustomMemo.SetPlaceholder(const AValue: string);
begin
  if FPlaceholder = AValue then
  begin
    Exit;
  end;

  FPlaceholder := AValue;

  // 비어 있을 때만 보이는 글이므로, 글이 있으면 다시 그릴 것이 없다.
  if IsEmptyText then
  begin
    Invalidate;
  end;
end;

// ---- Task 3: 내부 편집 헬퍼 ----

procedure TCustomMemo.DeleteRange(const ALo, AHi: TMemoPos);
begin
  // ALo..AHi 구간 삭제. 모델만 수정(undo 기록은 호출부). 캐럿=ALo, 선택 해제.
  if (ALo.Line = AHi.Line) and (ALo.Col = AHi.Col) then
  begin
    Exit;   // 빈 범위 — no-op
  end;

  if ALo.Line = AHi.Line then
  begin
    var LLine := FLines[ALo.Line];
    System.Delete(LLine, ALo.Col + 1, AHi.Col - ALo.Col);
    FLines[ALo.Line] := LLine;
  end
  else
  begin
    var LHead := Copy(LineStr(ALo.Line), 1, ALo.Col);
    var LTail := Copy(LineStr(AHi.Line), AHi.Col + 1, MaxInt);
    for var I := AHi.Line downto ALo.Line + 1 do
    begin
      FLines.Delete(I);
    end;
    FLines[ALo.Line] := LHead + LTail;
  end;

  FCaret := ALo;
  FSelAnchor.Line := -1;
end;

procedure TCustomMemo.InsertRaw(const APos: TMemoPos; const AStr: string; out AEnd: TMemoPos);
begin
  // APos 에 AStr(CRLF/CR/LF 포함 가능) 삽입. AEnd = 삽입 후 캐럿 위치.
  // undo 기록 없음 — 호출부가 BeginUpdate/EndUpdate 로 감싼다.
  var LNorm := AStr.Replace(#13#10, #10).Replace(#13, #10);
  var LParts := LNorm.Split([#10]);

  var LLine := FLines[APos.Line];
  var LHead := Copy(LLine, 1, APos.Col);
  var LTail := Copy(LLine, APos.Col + 1, MaxInt);

  if Length(LParts) <= 1 then
  begin
    FLines[APos.Line] := LHead + LNorm + LTail;
    AEnd.Line := APos.Line;
    AEnd.Col := APos.Col + Length(LNorm);
  end
  else
  begin
    FLines[APos.Line] := LHead + LParts[0];
    for var I := 1 to High(LParts) do
    begin
      FLines.Insert(APos.Line + I, LParts[I]);
    end;
    AEnd.Line := APos.Line + High(LParts);
    AEnd.Col := Length(LParts[High(LParts)]);
    FLines[AEnd.Line] := FLines[AEnd.Line] + LTail;
  end;
end;

function TCustomMemo.PosAfter(const AStart: TMemoPos; const AStr: string): TMemoPos;
begin
  // AStart 에 AStr 을 삽입했을 때의 끝 위치(순수 함수 — 모델 불변).
  if AStr = '' then
  begin
    Result := AStart;
    Exit;
  end;

  var LNorm := AStr.Replace(#13#10, #10).Replace(#13, #10);
  var LParts := LNorm.Split([#10]);

  if Length(LParts) <= 1 then
  begin
    Result.Line := AStart.Line;
    Result.Col := AStart.Col + Length(LNorm);
  end
  else
  begin
    Result.Line := AStart.Line + High(LParts);
    Result.Col := Length(LParts[High(LParts)]);
  end;
end;

// ---- Task 3: SelStart / SelLength / SelText 접근자 ----

function TCustomMemo.GetCaretPos: TPoint;
begin
  Result := Point(FCaret.Col, FCaret.Line);
end;

procedure TCustomMemo.SetCaretPos(const AValue: TPoint);
begin
  var LPos: TMemoPos;
  LPos.Line := AValue.Y;
  LPos.Col := AValue.X;

  { 범위 밖은 잘라 준다 — 호출자가 줄 길이를 다시 세지 않아도 되게. }
  FCaret := ClampPos(LPos);

  { 주의: 캐럿을 옮기면 선택을 푼다 — 옛 기준점을 남기면 「줄로 이동」 이 옛 기준점부터 그 줄까지를 고른 상태로 만들고,
    다음 글자 하나가 그 범위 전체를 덮어쓴다. 옮긴 자리가 보이게 굴린다. }
  FSelAnchor := FCaret;
  EnsureCaretVisible;
  Invalidate;
end;

function TCustomMemo.PosToTextOffset(const APos: TMemoPos): Integer;
begin
  { 이전 줄마다 개행이 2글자(CR+LF)이므로 PosToAbsolute 에 줄 수만큼 더한다 }
  Result := PosToAbsolute(APos) + APos.Line;
end;

function TCustomMemo.TextOffsetToPos(AOffset: Integer): TMemoPos;
begin
  Result.Line := 0;
  Result.Col := 0;
  var LRem := System.Math.Max(0, AOffset);
  for var I := 0 to FLines.Count - 1 do
  begin
    var LLen := Length(FLines[I]);
    if (LRem <= LLen) or (I = FLines.Count - 1) then
    begin
      Result.Line := I;
      Result.Col := System.Math.Min(LRem, LLen);
      Exit;
    end;

    { CR 과 LF 사이를 가리키면 다음 줄 머리로 본다 }
    LRem := System.Math.Max(0, LRem - (LLen + 2));
    if LRem = 0 then
    begin
      Result.Line := I + 1;
      Result.Col := 0;
      Exit;
    end;
  end;
end;

function TCustomMemo.GetSelStart: Integer;
begin
  if HasSel then
  begin
    Result := PosToTextOffset(NormSelLo);
  end
  else
  begin
    Result := PosToTextOffset(FCaret);
  end;
end;

procedure TCustomMemo.SetSelStart(AValue: Integer);
begin
  FCaret := ClampPos(TextOffsetToPos(AValue));
  FSelAnchor.Line := -1;
  EnsureCaretVisible;
  Invalidate;
end;

function TCustomMemo.GetSelLength: Integer;
begin
  if not HasSel then
  begin
    Result := 0;
    Exit;
  end;

  Result := PosToTextOffset(NormSelHi) - PosToTextOffset(NormSelLo);
end;

procedure TCustomMemo.SetSelLength(AValue: Integer);
begin
  var LStart := GetSelStart;
  if AValue <= 0 then
  begin
    FCaret := ClampPos(TextOffsetToPos(LStart));
    FSelAnchor.Line := -1;
    Invalidate;
    Exit;
  end;

  FSelAnchor := ClampPos(TextOffsetToPos(LStart));
  FCaret := ClampPos(TextOffsetToPos(LStart + AValue));
  Invalidate;
end;

function TCustomMemo.GetSelText: string;
begin
  Result := ChosenText;
end;

function TCustomMemo.ChosenText: string;
begin
  if not HasSel then
  begin
    Result := '';
    Exit;
  end;

  var LLo := NormSelLo;
  var LHi := NormSelHi;

  if LLo.Line = LHi.Line then
  begin
    Result := Copy(LineStr(LLo.Line), LLo.Col + 1, LHi.Col - LLo.Col);
    Exit;
  end;

  var LSB := TStringBuilder.Create;
  try
    LSB.Append(Copy(LineStr(LLo.Line), LLo.Col + 1, MaxInt));
    for var I := LLo.Line + 1 to LHi.Line - 1 do
    begin
      LSB.Append(#13#10).Append(LineStr(I));
    end;
    LSB.Append(#13#10).Append(Copy(LineStr(LHi.Line), 1, LHi.Col));
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

procedure TCustomMemo.SetSelText(const AStr: string);
begin
  ReplaceSelection(AStr);
end;

// ---- Task 3: 사용자 편집 진입점 (undo 기록 포함) ----

procedure TCustomMemo.DeleteSelection;
begin
  if IsLocked then
  begin
    Exit;
  end;

  if not HasSel then
  begin
    Exit;
  end;

  var LLo := NormSelLo;
  var LHi := NormSelHi;

  var LRec: TMemoUndoRec;
  LRec.Caret := FCaret;
  LRec.Anchor := FSelAnchor;
  LRec.InsertedText := '';
  LRec.DeletedText := ChosenText;
  LRec.DeletedAt := LLo;
  FUndo.Add(LRec);
  FRedo.Clear;

  RememberBefore;
  FOwnEdit := True;
  FLines.BeginUpdate;
  try
    DeleteRange(LLo, LHi);
  finally
    FLines.EndUpdate;
  end;

  EnsureCaretVisible;
end;

procedure TCustomMemo.InsertText(const AStr: string);
begin
  if IsLocked then
  begin
    Exit;
  end;

  // MaxLength 적용 — 0이면 무제한
  var LToInsert := AStr;
  case FCharCase of
    ecUpperCase: LToInsert := AnsiUpperCase(LToInsert);
    ecLowerCase: LToInsert := AnsiLowerCase(LToInsert);
  end;
  if FMaxLength > 0 then
  begin
    var LDocLen: Integer;
    if FLines.Count = 0 then
    begin
      LDocLen := 0;
    end
    else
    begin
      var LLastPos: TMemoPos;
      LLastPos.Line := FLines.Count - 1;
      LLastPos.Col := Length(LineStr(FLines.Count - 1));
      LDocLen := PosToAbsolute(LLastPos);
    end;

    var LSelLen := 0;
    if HasSel then
    begin
      LSelLen := PosToAbsolute(NormSelHi) - PosToAbsolute(NormSelLo);
    end;

    var LRoom := FMaxLength - (LDocLen - LSelLen);
    if LRoom <= 0 then
    begin
      Exit;
    end;

    if Length(LToInsert) > LRoom then
    begin
      LToInsert := Copy(LToInsert, 1, LRoom);

      // 두 단위 글자의 앞 반쪽이나 줄바꿈(CR+LF)의 CR 에서 잘렸으면 그것도 뺀다 — 반쪽만 남기지 않는다.
      if (LToInsert <> '') and
         (((LToInsert[Length(LToInsert)] >= #$D800) and (LToInsert[Length(LToInsert)] <= #$DBFF)) or
          (LToInsert[Length(LToInsert)] = #13)) then
      begin
        SetLength(LToInsert, Length(LToInsert) - 1);
      end;
    end;
  end;

  var LEnd: TMemoPos;
  var LHadSel := HasSel;
  RememberBefore;
  FOwnEdit := True;
  FLines.BeginUpdate;
  try
    if LHadSel then
    begin
      // 내부 EndUpdate는 카운터를 1로 줄임 — LinesChanged 미발화; EnsureCaretVisible도 UpdateCount>0 이라 no-op
      DeleteSelection;
    end;

    { 이어 치는 글자(줄바꿈 아님·선택 교체 아님)는 직전 입력 기록에 합친다 — Windows 는 한 번 되돌리면
      이어 친 글자를 한꺼번에 걷어낸다(글자마다 한 단계가 아니다). 캐럿이 그 기록의 끝에 있을 때만 합친다. }
    var LMerged := False;
    if FTypingRun and (not LHadSel) and (FUndo.Count > 0) and (Length(LToInsert) = 1) and
       (LToInsert <> #10) and (LToInsert <> #13) then
    begin
      var LLast := FUndo.Last;
      if (LLast.DeletedText = '') and (LLast.InsertedText <> '') then
      begin
        var LAfter := PosAfter(LLast.DeletedAt, LLast.InsertedText);
        if (LAfter.Line = FCaret.Line) and (LAfter.Col = FCaret.Col) then
        begin
          LLast.InsertedText := LLast.InsertedText + LToInsert;
          FUndo[FUndo.Count - 1] := LLast;
          LMerged := True;
        end;
      end;
    end;

    { 고른 글을 바꿔 쓴 것은 한 단계다 — 지운 기록에 넣은 글을 함께 적는다. }
    if LHadSel and (FUndo.Count > 0) then
    begin
      var LReplaced := FUndo.Last;
      LReplaced.InsertedText := LToInsert;
      FUndo[FUndo.Count - 1] := LReplaced;
      LMerged := True;
    end;

    if not LMerged then
    begin
      var LRec: TMemoUndoRec;
      LRec.Caret := FCaret;
      LRec.Anchor.Line := -1;
      LRec.Anchor.Col := 0;
      LRec.InsertedText := LToInsert;
      LRec.DeletedText := '';
      LRec.DeletedAt := FCaret;
      FUndo.Add(LRec);
    end;

    FTypingRun := (not LHadSel) and (Length(LToInsert) = 1) and (LToInsert <> #10) and (LToInsert <> #13);
    FRedo.Clear;

    // 빈 메모에 첫 입력 시 첫 줄 생성(UpdateCount>0 이라 LinesChanged 미발화)
    if FLines.Count = 0 then
    begin
      FLines.Add('');
    end;

    InsertRaw(FCaret, LToInsert, LEnd);
    FCaret := LEnd;
    FSelAnchor.Line := -1;
  finally
    FLines.EndUpdate;   // 1회만 LinesChanged → RebuildLayout + OnChange
  end;

  EnsureCaretVisible;   // UpdateCount=0 → 갱신된 레이아웃 기준으로 실행
end;

procedure TCustomMemo.DeleteBackward;
begin
  if FReadOnly then
  begin
    Exit;
  end;

  // 빈 모델 — no-op
  if FLines.Count = 0 then
  begin
    Exit;
  end;

  if HasSel then
  begin
    DeleteSelection;
    Exit;
  end;

  // 맨 앞 — no-op
  if (FCaret.Col = 0) and (FCaret.Line = 0) then
  begin
    Exit;
  end;

  var LLo: TMemoPos;
  var LHi: TMemoPos;
  var LDelText: string;

  if FCaret.Col > 0 then
  begin
    // 같은 줄 — 캐럿 앞 한 글자 삭제
    // 주의: 코드 유닛 하나가 아니라 <b>글자 묶음</b>을 지운다. 이모지는 UTF-16 2유닛이라
    //   하나만 지우면 반쪽이 남아 깨진 문자가 된다.
    LLo.Line := FCaret.Line;
    LLo.Col := PrevTextPos(LineStr(FCaret.Line), FCaret.Col);
    LHi := FCaret;
    LDelText := Copy(LineStr(FCaret.Line), LLo.Col + 1, FCaret.Col - LLo.Col);
  end
  else
  begin
    // 줄 시작 — 이전 줄과 병합(개행 문자 삭제)
    LLo.Line := FCaret.Line - 1;
    LLo.Col := Length(LineStr(FCaret.Line - 1));
    LHi := FCaret;
    LDelText := #10;
  end;

  var LRec: TMemoUndoRec;
  LRec.Caret := FCaret;
  LRec.Anchor := FSelAnchor;
  LRec.InsertedText := '';
  LRec.DeletedText := LDelText;
  LRec.DeletedAt := LLo;
  FUndo.Add(LRec);
  FRedo.Clear;

  RememberBefore;
  FOwnEdit := True;
  FLines.BeginUpdate;
  try
    DeleteRange(LLo, LHi);
  finally
    FLines.EndUpdate;
  end;

  EnsureCaretVisible;
end;

procedure TCustomMemo.DeleteForward;
begin
  if FReadOnly then
  begin
    Exit;
  end;

  // 빈 모델 — no-op
  if FLines.Count = 0 then
  begin
    Exit;
  end;

  if HasSel then
  begin
    DeleteSelection;
    Exit;
  end;

  // 마지막 줄 끝 — no-op
  if (FCaret.Line = FLines.Count - 1) and (FCaret.Col = Length(LineStr(FCaret.Line))) then
  begin
    Exit;
  end;

  var LLo := FCaret;
  var LHi: TMemoPos;
  var LDelText: string;

  if FCaret.Col < Length(LineStr(FCaret.Line)) then
  begin
    // 같은 줄 — 캐럿 위치 문자 삭제
    // 주의: 삭제 단위는 코드 유닛이 아니라 <b>글자 묶음</b>이다(이모지·결합 문자).
    LHi.Line := FCaret.Line;
    LHi.Col := NextTextPos(LineStr(FCaret.Line), FCaret.Col);
    LDelText := Copy(LineStr(FCaret.Line), FCaret.Col + 1, LHi.Col - FCaret.Col);
  end
  else
  begin
    // 줄 끝 — 다음 줄과 병합(개행 문자 삭제)
    LHi.Line := FCaret.Line + 1;
    LHi.Col := 0;
    LDelText := #10;
  end;

  var LRec: TMemoUndoRec;
  LRec.Caret := FCaret;
  LRec.Anchor := FSelAnchor;
  LRec.InsertedText := '';
  LRec.DeletedText := LDelText;
  LRec.DeletedAt := LLo;
  FUndo.Add(LRec);
  FRedo.Clear;

  RememberBefore;
  FOwnEdit := True;
  FLines.BeginUpdate;
  try
    DeleteRange(LLo, LHi);
  finally
    FLines.EndUpdate;
  end;

  EnsureCaretVisible;
end;

function TCustomMemo.GetErrorText: string;
begin
  Result := FErrorText;
end;

procedure TCustomMemo.SetErrorText(const AValue: string);
begin
  if FErrorText = AValue then
  begin
    Exit;
  end;

  FErrorText := AValue;

  { 사유를 힌트로도 걸어 둔다 — 테두리 색만으로는 무엇이 잘못됐는지 알 수 없다.
    주의: 앱의 힌트는 보관했다가 되돌린다(Vcl.Edit 와 같은 결함이 있었다). }
  if FErrorText <> '' then
  begin
    if not FHintSaved then
    begin
      FSavedHint := Hint;
      FSavedShowHint := ShowHint;
      FSavedParentShowHint := ParentShowHint;
      FHintSaved := True;
    end;

    Hint := FErrorText;
    ShowHint := True;
  end
  else
  if FHintSaved then
  begin
    Hint := FSavedHint;
    ShowHint := FSavedShowHint;
    ParentShowHint := FSavedParentShowHint;
    FHintSaved := False;
  end;

  Invalidate;
end;

procedure TCustomMemo.SetRequired(AValue: Boolean);
begin
  if FRequired <> AValue then
  begin
    FRequired := AValue;
    Invalidate;
  end;
end;

function TCustomMemo.ValidateInput(out AError: string): Boolean;
begin
  AError := '';

  if FRequired and (Trim(Text) = '') then
  begin
    var LName := TLabel.CaptionFor(Self);
    if LName = '' then
    begin
      LName := FPlaceholder;
    end;

    if LName = '' then
    begin
      LName := Name;
    end;

    AError := LName + ': ' + SLangDef('input.required', '필수 입력 항목입니다.');
  end;

  if (AError = '') and Assigned(FOnValidate) then
  begin
    FOnValidate(Self, AError);
  end;

  Result := AError = '';
end;

procedure TCustomMemo.SelectAll;
begin
  if FLines.Count = 0 then
  begin
    Exit;
  end;

  FSelAnchor.Line := 0;
  FSelAnchor.Col := 0;
  FCaret.Line := FLines.Count - 1;
  FCaret.Col := Length(LineStr(FCaret.Line));
  Invalidate;
end;

// ---- Task 3: 클립보드 ----

procedure TCustomMemo.CopyToClipboard;
begin
  if HasSel then
  begin
    Clipboard.AsText := ChosenText;
  end;
end;

procedure TCustomMemo.CutToClipboard;
begin
  if FReadOnly then
  begin
    Exit;
  end;

  if HasSel then
  begin
    CopyToClipboard;
    DeleteSelection;
  end;
end;

procedure TCustomMemo.PasteFromClipboard;
begin
  if FReadOnly then
  begin
    Exit;
  end;

  InsertText(Clipboard.AsText);
end;

function TCustomMemo.EditMenuCommands: TEditMenuCommands;
begin
  Result := [];

  if CanUndo and (not FReadOnly) then
  begin
    Include(Result, emcUndo);
  end;

  if HasSel then
  begin
    Include(Result, emcCopy);

    if not FReadOnly then
    begin
      Include(Result, emcCut);
      Include(Result, emcDelete);
    end;
  end;

  if (not FReadOnly) and Clipboard.HasFormat(CF_UNICODETEXT) then
  begin
    Include(Result, emcPaste);
  end;

  { 주의: 전체 텍스트를 만들어 비교하지 않는다 — 수만 줄짜리 메모에서 메뉴를 열 때마다
    전체를 한 문자열로 잇게 된다. 줄 수와 첫 줄만 보면 충분하다. }
  if (FLines.Count > 1) or (LineStr(0) <> '') then
  begin
    Include(Result, emcSelectAll);
  end;
end;

procedure TCustomMemo.ExecEditMenuCommand(ACommand: TEditMenuCommand);
begin
  { 메뉴가 떠 있는 동안 포커스를 잃었으므로 되찾는다 — 사용자는 메뉴를 고른 뒤
    이어서 입력하려 한다. }
  if CanFocus and (not Focused) then
  begin
    SetFocus;
  end;

  case ACommand of
    emcUndo:
      begin
        Undo;
      end;
    emcCut:
      begin
        CutToClipboard;
      end;
    emcCopy:
      begin
        CopyToClipboard;
      end;
    emcPaste:
      begin
        PasteFromClipboard;
      end;
    emcDelete:
      begin
        { 메모의 DeleteSelection 은 ReadOnly 검사와 되돌리기 기록을 스스로 한다
          (에디트의 동명 헬퍼와 다르다). }
        DeleteSelection;
      end;
    emcSelectAll:
      begin
        SelectAll;
      end;
  end;
end;

procedure TCustomMemo.ShowEditMenu(const AScreenPos: TPoint);
begin
  PopupEditMenu(AScreenPos, EditMenuCommands, ExecEditMenuCommand);
end;

procedure TCustomMemo.WMContextMenu(var AMsg: TWMContextMenu);
begin
  { 앱이 지정한 PopupMenu·OnContextPopup 이 먼저다. 처리했으면 Result 가 0 이 아니다. }
  inherited;

  if AMsg.Result <> 0 then
  begin
    Exit;
  end;

  if not FAutoPopupMenu then
  begin
    Exit;
  end;

  { 주의: 키보드(메뉴 키·Shift+F10)로 부르면 좌표가 -1 로 온다. 그때는 캐럿 아래에 띄운다. }
  var LPos := Point(AMsg.XPos, AMsg.YPos);
  if (AMsg.XPos = -1) and (AMsg.YPos = -1) then
  begin
    var LCaretPt := CaretToPixel(FCaret);
    LPos := ClientToScreen(Point(LCaretPt.X, LCaretPt.Y + LineHeight));
  end;

  ShowEditMenu(LPos);
  AMsg.Result := 1;
end;

// ---- Task 3: Undo / Redo ----

function TCustomMemo.CanUndo: Boolean;
begin
  Result := FUndo.Count > 0;
end;

function TCustomMemo.CanRedo: Boolean;
begin
  Result := FRedo.Count > 0;
end;

procedure TCustomMemo.EditUndo;
begin
  Undo;
end;

procedure TCustomMemo.EditRedo;
begin
  Redo;
end;

procedure TCustomMemo.Undo;
begin
  if FUndo.Count = 0 then
  begin
    Exit;
  end;

  FTypingRun := False;
  var LRec := FUndo.Last;
  FUndo.Delete(FUndo.Count - 1);

  RememberBefore;
  FOwnEdit := True;
  FLines.BeginUpdate;
  try
    // 삽입 취소 — 삽입된 범위를 삭제
    if LRec.InsertedText <> '' then
    begin
      var LHi := PosAfter(LRec.DeletedAt, LRec.InsertedText);
      DeleteRange(LRec.DeletedAt, LHi);
    end;

    // 삭제 취소 — 삭제된 텍스트를 재삽입
    if LRec.DeletedText <> '' then
    begin
      var LEnd: TMemoPos;
      InsertRaw(LRec.DeletedAt, LRec.DeletedText, LEnd);
    end;
  finally
    FLines.EndUpdate;
  end;

  FCaret := LRec.Caret;
  FSelAnchor := LRec.Anchor;
  FRedo.Add(LRec);
  EnsureCaretVisible;
  Invalidate;
end;

procedure TCustomMemo.Redo;
begin
  if FRedo.Count = 0 then
  begin
    Exit;
  end;

  FTypingRun := False;
  var LRec := FRedo.Last;
  FRedo.Delete(FRedo.Count - 1);

  RememberBefore;
  FOwnEdit := True;
  FLines.BeginUpdate;
  try
    // 삭제 재실행 — 재삽입된 텍스트를 다시 삭제
    if LRec.DeletedText <> '' then
    begin
      var LHi := PosAfter(LRec.DeletedAt, LRec.DeletedText);
      DeleteRange(LRec.DeletedAt, LHi);
    end;

    // 삽입 재실행 — 삽입 텍스트를 다시 삽입
    if LRec.InsertedText <> '' then
    begin
      var LEnd: TMemoPos;
      InsertRaw(LRec.DeletedAt, LRec.InsertedText, LEnd);
      FCaret := LEnd;
    end;
  finally
    FLines.EndUpdate;
  end;

  FSelAnchor.Line := -1;
  FUndo.Add(LRec);
  EnsureCaretVisible;
  Invalidate;
end;

// ---- Task 3: KeyPress ----

procedure TCustomMemo.KeyPress(var Key: Char);
begin
  inherited;
  if FReadOnly then
  begin
    Exit;
  end;

  // Backspace — DeleteBackward 로 처리
  if Key = #8 then
  begin
    DeleteBackward;
    Key := #0;
    Exit;
  end;

  // Ctrl+Backspace (#127): 앞 낱말 시작까지 지운다
  if Key = #127 then
  begin
    DeleteWord(False);
    Key := #0;
    Exit;
  end;

  // 그 외 제어문자(Enter=#13, Tab=#9 등)는 KeyDown 에서 처리
  if Ord(Key) < 32 then
  begin
    Key := #0;
    Exit;
  end;

  InsertText(Key);
  Key := #0;
end;

// ---- Task 5: IME 헬퍼 ----

/// <summary>IME 컨텍스트에서 AType 문자열(GCS_COMPSTR/GCS_RESULTSTR)을 읽어 반환합니다.</summary>
function TCustomMemo.GetImeStr(AType: DWORD): string;
begin
  Result := ImeGetString(Handle, AType);
end;

/// <summary>조합창·후보창 위치를 현재 캐럿 픽셀 좌표로 갱신합니다.</summary>
procedure TCustomMemo.UpdateImePosition;
begin
  var LPix := CaretToPixel(FCaret);
  ImeSetCompositionPos(Handle, Point(LPix.X, LPix.Y), LineHeight, ClientRect);
end;

procedure TCustomMemo.ApplyImeMode;
begin
  if not HandleAllocated or (FImeMode = imDontCare) then
  begin
    Exit;
  end;

  ImeApply(Handle, FImeMode, FImeSavedContext);
end;

procedure TCustomMemo.SetIme(AWindow: HWND);
begin
  ApplyImeMode;
end;

procedure TCustomMemo.ResetIme(AWindow: HWND);
begin
  ImeRestore(WindowHandle, FImeSavedContext);
end;

procedure TCustomMemo.SetImeMode(AValue: TImeMode);
begin
  if FImeMode = AValue then
  begin
    Exit;
  end;

  if HandleAllocated then
  begin
    ImeRestore(Handle, FImeSavedContext);
  end;

  FImeMode := AValue;

  if Focused then
  begin
    ApplyImeMode;
  end;
end;

procedure TCustomMemo.WMInputLangChange(var AMsg: TMessage);
begin
  inherited;

  if Focused then
  begin
    ApplyImeMode;
  end;
end;

// ---- Task 5: IME 메시지 핸들러 ----

procedure TCustomMemo.WMImeStartComposition(var AMsg: TMessage);
begin
  FImeComp := '';
  if HasSel then
  begin
    DeleteSelection;   // 조합 시작 시 선택 내용을 먼저 대체
  end;

  UpdateImePosition;
  AMsg.Result := 0;   // 기본 IME 조합 창 억제(인라인 직접 렌더링)
end;

procedure TCustomMemo.WMImeComposition(var AMsg: TMessage);
begin
  if (AMsg.LParam and GCS_RESULTSTR) <> 0 then   // 확정 문자열 삽입
  begin
    var LS := GetImeStr(GCS_RESULTSTR);
    FImeComp := '';
    if LS <> '' then
    begin
      InsertText(LS);
    end;
  end;

  if (AMsg.LParam and GCS_COMPSTR) <> 0 then      // 조합 중 문자열 갱신
  begin
    FImeComp := GetImeStr(GCS_COMPSTR);
    EnsureCaretVisible;
    UpdateImePosition;
  end;

  Invalidate;
  AMsg.Result := 0;
end;

procedure TCustomMemo.WMImeEndComposition(var AMsg: TMessage);
begin
  { 주의: <b>END 를 RESULTSTR 보다 먼저 보내는 입력기가 있다.</b> 그런 입력기에서
    <c>TCustomTextEditor</c> 는 여기서 미확정 임시 텍스트를 지워야 한다(그쪽은 조합 글자를
    문서에 진짜 넣어서, 안 지우면 뒤따르는 RESULTSTR 이 또 넣어 중복된다).

    <b>이 컨트롤에는 그 방어가 필요 없다</b> — <c>FImeComp</c> 는 <c>Paint</c> 에서만 쓰는
    <b>화면 겹침</b>이고 본문에는 들어가지 않는다. 본문은 RESULTSTR 이 InsertText 로
    한 번만 넣는다. 주의: TextEditor 의 가드를 여기 옮겨 오면 죽은 코드가 된다. }
  FImeComp := '';
  Invalidate;
  AMsg.Result := 0;
end;

procedure TCustomMemo.WMImeChar(var AMsg: TMessage);
begin
  // 확정 문자는 GCS_RESULTSTR 에서 이미 삽입 → WM_CHAR 중복 삽입 방지를 위해 소거
  AMsg.Result := 0;
end;

// ---- Task 5: 호환 shim (WndProc) ----

/// <summary>
///   소비처의 raw EM_* 메시지를 자체 스크롤/레이아웃 API 로 변환합니다.
///   EM_LINESCROLL, EM_SCROLLCARET, EM_GETLINECOUNT 를 흡수하고 나머지는 inherited 에 위임합니다.
/// </summary>
{ 마지막 자리다 — 자손이 선언한 message 메서드가 먼저이고, 거기서 inherited 로 넘긴 것이 여기로 온다 }
procedure TCustomMemo.DefaultHandler(var AMessage);
begin
  if not HandleEditMessage(Self, TMessage(AMessage)) then
    inherited DefaultHandler(AMessage);
end;

{ 끝에 줄바꿈을 붙이지 않는다 — Lines.Text 와 다른 점이고, Win32 에디트·VCL 의 Text 와 같다. }
function TCustomMemo.MessageText: string;
begin
  Result := '';
  if FLines.Count = 0 then
    Exit;
  var LSB := TStringBuilder.Create;
  try
    LSB.Append(FLines[0]);
    for var I := 1 to FLines.Count - 1 do
      LSB.Append(#13#10).Append(FLines[I]);
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

procedure TCustomMemo.SetMessageText(const AValue: string);
begin
  if MessageText = AValue then
    Exit;
  SetText(AValue);
  FModified := False;
end;

procedure TCustomMemo.SelectRange(AStart, AEnd: Integer);
begin
  FCaret := ClampPos(TextOffsetToPos(AEnd));
  FSelAnchor := ClampPos(TextOffsetToPos(AStart));
  if (FSelAnchor.Line = FCaret.Line) and (FSelAnchor.Col = FCaret.Col) then
    FSelAnchor.Line := -1;
  FCaretOn := True;
  FTypingRun := False;
  FDesiredX := -1;
  Invalidate;
end;

{ 읽기 전용은 사람의 입력만 막는다 — 프로그램은 SelText·EM_REPLACESEL 로 바꿀 수 있다(Win32 와 같다). }
procedure TCustomMemo.ReplaceSelection(const AText: string);
begin
  var LOuter := FByProgram;
  FByProgram := True;
  try
    { 앞서 친 글자와 한 단계로 합쳐지지 않게 }
    FTypingRun := False;
    if AText = '' then
      DeleteSelection
    else
      InsertText(AText);
    FTypingRun := False;
  finally
    FByProgram := LOuter;
  end;
end;

procedure TCustomMemo.ClearSelection;
begin
  DeleteSelection;
end;

function TCustomMemo.IsLocked: Boolean;
begin
  Result := FReadOnly and not FByProgram;
end;

procedure TCustomMemo.ClearUndo;
begin
  FUndo.Clear;
  FRedo.Clear;
  FTypingRun := False;
end;

{ 여러 줄에는 가리는 글자가 없다. }
function TCustomMemo.GetPasswordChar: Char;
begin
  Result := #0;
end;

procedure TCustomMemo.SetPasswordChar(AValue: Char);
begin
end;

procedure TCustomMemo.SetLeftMargin(AValue: Integer);
begin
  if FLeftMargin <> AValue then
  begin
    FLeftMargin := AValue;
    RebuildLayout;
    Invalidate;
  end;
end;

procedure TCustomMemo.SetRightMargin(AValue: Integer);
begin
  if FRightMargin <> AValue then
  begin
    FRightMargin := AValue;
    RebuildLayout;
    Invalidate;
  end;
end;

procedure TCustomMemo.SetContentPadding(const AValue: TPadding);
begin
  FContentPadding.Assign(AValue);
end;

procedure TCustomMemo.ContentPaddingChanged(ASender: TObject);
begin
  RebuildLayout;
  Invalidate;
end;

procedure TCustomMemo.SetHideSelection(AValue: Boolean);
begin
  if FHideSelection <> AValue then
  begin
    FHideSelection := AValue;
    Invalidate;
  end;
end;

function TCustomMemo.GetModified: Boolean;
begin
  Result := FModified;
end;

procedure TCustomMemo.SetModified(AValue: Boolean);
begin
  FModified := AValue;
end;

function TCustomMemo.GetMaxLength: Integer;
begin
  Result := FMaxLength;
end;

procedure TCustomMemo.SetMaxLength(AValue: Integer);
begin
  FMaxLength := AValue;
end;

function TCustomMemo.GetTextHint: string;
begin
  Result := FPlaceholder;
end;

procedure TCustomMemo.SetTextHint(const AValue: string);
begin
  SetPlaceholder(AValue);
end;

function TCustomMemo.GetMargins: TPoint;
begin
  Result := Point(MulDiv(FLeftMargin, CurrentPPI, 96), MulDiv(FRightMargin, CurrentPPI, 96));
end;

procedure TCustomMemo.SetMargins(ALeft, ARight: Integer);
begin
  LeftMargin := MulDiv(ALeft, 96, CurrentPPI);
  RightMargin := MulDiv(ARight, 96, CurrentPPI);
end;

function TCustomMemo.GetSelTextBuf(ABuffer: PChar; ABufSize: Integer): Integer;
begin
  if ABufSize <= 0 then
    Exit(0);
  var LChosen := Copy(SelText, 1, ABufSize - 1);
  Result := Length(LChosen);
  if Result > 0 then
    Move(PChar(LChosen)^, ABuffer^, Result * SizeOf(Char));
  ABuffer[Result] := #0;
end;

procedure TCustomMemo.SetSelTextBuf(ABuffer: PChar);
begin
  ReplaceSelection(string(ABuffer));
end;

function TCustomMemo.IsMultiLine: Boolean;
begin
  Result := True;
end;

function TCustomMemo.RowStart(ARow: Integer): Integer;
begin
  if (ARow < 0) or (ARow >= FRows.Count) then
    Exit(0);
  Result := PosToTextOffset(MakePos(FRows[ARow].Line, FRows[ARow].StartCol));
end;

function TCustomMemo.RowLength(ARow: Integer): Integer;
begin
  Result := if (ARow < 0) or (ARow >= FRows.Count) then 0 else FRows[ARow].Len;
end;

function TCustomMemo.RowText(ARow: Integer): string;
begin
  Result := if (ARow < 0) or (ARow >= FRows.Count) then ''
    else Copy(LineStr(FRows[ARow].Line), FRows[ARow].StartCol + 1, FRows[ARow].Len);
end;

{ 접힌 줄의 경계에 있는 자리는 뒤 행의 처음이다(Win32 와 같다) — 캐럿을 그릴 때(CaretToRow)는 앞 행의 끝으로 본다. }
function TCustomMemo.RowOfOffset(AOffset: Integer): Integer;
begin
  Result := CaretToRow(ClampPos(TextOffsetToPos(AOffset)));
  while (Result + 1 < FRows.Count) and (FRows[Result + 1].Line = FRows[Result].Line) and
    (RowStart(Result + 1) <= AOffset) do
    Inc(Result);
  { CR 과 LF 사이는 그 줄바꿈이 끝내는 행이다 }
  if (Result > 0) and (AOffset >= 0) and (RowStart(Result) > AOffset) then
    Dec(Result);
end;

function TCustomMemo.FirstVisible: Integer;
begin
  Result := ScrollTop div LineHeight;
end;

procedure TCustomMemo.ScrollRows(AColumns, ARows: Integer);
begin
  if ARows <> 0 then
    ScrollTop := ScrollTop + ARows * LineHeight;
  if AColumns <> 0 then
  begin
    InitD2D;
    ScrollLeft := ScrollLeft + AColumns * LineWidth('x');
  end;
  Invalidate;
end;

function TCustomMemo.RowsInView: Integer;
begin
  Result := Max(1, ScrollViewportRect.Height div LineHeight);
end;

procedure TCustomMemo.ScrollCaretIntoView;
begin
  EnsureCaretVisible;
  Invalidate;
end;

function TCustomMemo.OffsetToPoint(AOffset: Integer): TPoint;
begin
  InitD2D;
  Result := CaretToPixel(ClampPos(TextOffsetToPos(AOffset)));
end;

function TCustomMemo.PointToOffset(const APoint: TPoint): Integer;
begin
  InitD2D;
  Result := PosToTextOffset(PixelToCaret(APoint.X, APoint.Y));
end;

function TCustomMemo.TextArea: TRect;
begin
  Result := ScrollViewportRect;
end;

function TCustomMemo.UIARole: TUIARole;
begin
  Result := urEdit;
end;

function TCustomMemo.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCustomMemo.UIAValue: string;
begin
  Result := GetText;
end;

function TCustomMemo.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue, upScroll];
end;

function TCustomMemo.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomMemo.UIAInvoke;
begin
  // Invoke 패턴 미지원(Value 로 노출) — 무동작.
end;

function TCustomMemo.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomMemo.UIAToggle;
begin
  // Toggle 패턴 미지원(no-op).
end;

function TCustomMemo.UIAReadOnly: Boolean;
begin
  Result := FReadOnly;
end;

procedure TCustomMemo.UIASetValue(const AValue: string);
begin
  if not FReadOnly then
  begin
    Text := AValue;
  end;
end;

function TCustomMemo.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TCustomMemo.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TCustomMemo.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TCustomMemo.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TCustomMemo.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TCustomMemo.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TCustomMemo.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TCustomMemo.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TCustomMemo.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TCustomMemo.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TCustomMemo.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

{$REGION 'TMemo (IEditTarget)'}
function TCustomMemo.CanCut: Boolean;
begin
  Result := CanCopy and not FReadOnly;
end;

function TCustomMemo.CanCopy: Boolean;
begin
  Result := SelText <> '';
end;

function TCustomMemo.CanPaste: Boolean;
begin
  { 클립보드에 글자가 있는지까지 본다 — 없는데 단추가 켜져 있으면 눌러도 아무 일이 없다. }
  Result := not FReadOnly and Clipboard.HasFormat(CF_UNICODETEXT);
end;

function TCustomMemo.CanDelete: Boolean;
begin
  Result := (SelText <> '') and not FReadOnly;
end;

function TCustomMemo.CanSelectAll: Boolean;
begin
  Result := Text <> '';
end;

procedure TCustomMemo.EditCut;
begin
  CutToClipboard;
end;

procedure TCustomMemo.EditCopy;
begin
  CopyToClipboard;
end;

procedure TCustomMemo.EditPaste;
begin
  PasteFromClipboard;
end;

procedure TCustomMemo.EditDelete;
begin
  DeleteSelection;
end;

procedure TCustomMemo.EditSelectAll;
begin
  SelectAll;
end;
{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TMemo]);

end.
