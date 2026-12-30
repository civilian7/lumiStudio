unit Vcl.Edit;

// TCustomEdit — D2D 직접 렌더링 단일라인 에디트 추상 베이스. IAccessibleControl 을 구현해
//   에디트 패밀리 전체(TEdit/MaskEdit/SpinEdit/ButtonEdit 계열 등)에 UIA Value/Edit
//   시맨틱을 공통 제공한다(virtual 메서드 — 파생은 필요시 override 로 특수화).
// TEdit — TCustomEdit 의 구체 파생(추가 동작 없음).
// 캐럿/선택/클립보드/한글 IME 인라인 조합/가로 스크롤/MaxLength/ReadOnly/
// PasswordChar/Placeholder 지원. SC 공통 TCustomControl + TD2DCanvas + Theme 기반.

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.Imm,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Color,
  Vcl.StdCtrls,
  Vcl.Controls,
  Vcl.Ime,
  Vcl.Direct2D,
  Vcl.EditMenu,
  Vcl.ControlEvents,
  Vcl.InputStyle,
  Vcl.Style,
  System.Decimals,
  System.Async,          { IAliveToken — 예약한 콜백의 UAF 가드 }
  Vcl.BalloonTip,
  Vcl.Themes,
  Vcl.EditMessages,   { Win32 에디트의 메시지(EM_SETSEL …) }
  Vcl.EditTarget,     { IEditTarget — 바깥에서 표준 편집을 시킬 수 있게 }
  Vcl.UIAProvider,
  Vcl.UITypes;
{$ENDREGION}

type
  /// <summary>가상 키보드를 띄울 때 넘길 요구 사항.</summary>
  /// <remarks>
  ///   주의: 키보드 컴포넌트의 타입(레이아웃·언어 열거형)을 쓰지 않고 원시 값만 담는다.
  ///   그 타입들은 상위 패키지(FBControls.Widgets)에 있어서, 여기서 참조하면 하위
  ///   패키지가 상위를 끌어와 <b>패키지 계층이 뒤집힌다</b>(실제로 그렇게 만들었다가
  ///   "FBControls already contains unit 'System.Hangul'" 로 빌드가 깨졌다).
  /// </remarks>
  TVirtualKeyboardOptions = record
    /// <summary>입력 가능한 최대 문자 수. 0 이면 무제한.</summary>
    MaxLength: Integer;
    /// <summary>암호 문자. #0 이면 일반 표시.</summary>
    PasswordChar: Char;
    /// <summary>숫자만 받는 칸인지. 참이면 키보드가 숫자패드로 열린다.</summary>
    NumbersOnly: Boolean;
    /// <summary>키보드 창 폭(논리값). 0 이면 키보드 기본값.</summary>
    Width: Integer;
    /// <summary>키보드 창 높이(논리값). 0 이면 키보드 기본값.</summary>
    Height: Integer;
  end;

  /// <summary>가상 키보드를 모달로 띄워 문자열을 편집하는 함수.</summary>
  /// <returns>확정하면 True 이고 <paramref name="AText"/> 가 갱신된다. 취소면 False.</returns>
  TVirtualKeyboardShowProc = function(var AText: string;
    const AOptions: TVirtualKeyboardOptions): Boolean;

/// <summary>가상 키보드 구현을 등록한다. 키보드 유닛이 자기 <c>initialization</c> 에서 부른다.</summary>
/// <param name="AProc">모달 키보드를 띄우는 함수. nil 이면 등록을 해제한다.</param>
/// <remarks>
///   주의: <b>의존 방향을 뒤집기 위한 장치다.</b> 에디트(하위 패키지)가 키보드(상위 패키지)를
///   직접 부르면 상위 유닛이 하위 패키지로 딸려 들어와 패키지 구성이 깨진다.
///   대신 상위가 자기를 등록하고, 하위는 등록된 것이 있을 때만 쓴다.
///   등록이 없으면 <c>ShowKeyboard</c> 는 조용히 False 를 돌려준다.
/// </remarks>
procedure RegisterVirtualKeyboard(AProc: TVirtualKeyboardShowProc);

type
  /// <summary>가상 키보드를 언제 띄울지.</summary>
  TEditKeyboardMode = (
    /// <summary>쓰지 않는다(기본). 기존 동작 그대로.</summary>
    ekmNone,
    /// <summary>컨트롤 안 키보드 버튼을 눌렀을 때만 띄운다.</summary>
    ekmButton,
    /// <summary>포커스를 받으면 바로 띄운다(키오스크·터치 단말).</summary>
    ekmFocus
  );

  /// <summary>에디트가 <b>스스로 가져가는</b> 특수 키.</summary>
  /// <remarks>
  ///   주의: VCL 은 Enter·Esc 를 <b>폼의 기본/취소 단추</b>로 먼저 보낸다(<c>CM_DIALOGKEY</c>).
  ///   그래서 그 키들은 에디트의 <c>OnKeyDown</c> 에 <b>도착하지 않는다</b> — 핸들러를 걸어
  ///   두고도 아무 일이 일어나지 않아 원인을 찾기 어렵다(종목 코드칸의 Enter 가
  ///   추천 목록을 고르지 못하고 주문 단추로 갔다). 여기에 키를 넣으면 그 가로채기를 막고
  ///   <c>KeyDown</c> 까지 내려온다.
  /// </remarks>
  TEditSpecialKey = (
    /// <summary>Enter 를 에디트가 처리한다(폼의 기본 단추로 보내지 않는다).</summary>
    eskReturn,
    /// <summary>Esc 를 에디트가 처리한다(폼의 취소 단추로 보내지 않는다).</summary>
    eskEscape,
    /// <summary>Tab 을 에디트가 처리한다(폼의 다음 컨트롤로 보내지 않는다) — 칸 편집기처럼 Tab 이 「다음 칸」인 자리.</summary>
    eskTab
  );
  /// <summary>폼 대신 에디트가 직접 처리할 특수 키들(<see cref="TEditSpecialKey"/> 집합).</summary>
  TEditSpecialKeys = set of TEditSpecialKey;

  /// <summary>입력 칸의 <b>앞뒤 공백</b>을 언제·어디까지 다듬을지.</summary>
  /// <remarks>
  ///   주의: <b>다듬는 때는 <u>포커스를 잃을 때</u></b>다(<c>DoExit</c>). 치는 도중에 손대면
  ///   커서가 튀고, 공백 하나를 넣고 다음 글자를 치려던 사람의 입력을 가로챈다.
  ///   <para>주의: <b>왜 필요한가</b>: 붙여넣기·손입력으로 들어온 앞뒤 공백은 <b>보이지 않는데</b>
  ///   비교·검색·저장에서 다른 값이 된다. 「같은 걸 넣었는데 안 찾아진다」의 흔한 원인이고,
  ///   화면만 봐서는 영영 알 수 없다.</para>
  ///   <para>주의: 기본은 <c>etrNone</c> — 동작을 바꾸지 않는다. 공백이 <b>뜻을 갖는</b> 칸
  ///   (서식 문자열·구분자 입력)이 있으므로 켜는 것은 쓰는 쪽이 정한다.</para>
  /// </remarks>
  TEditTrim = (
    /// <summary>다듬지 않는다(기본). 친 그대로 둔다.</summary>
    etrNone,
    /// <summary>앞쪽 공백만 뗀다.</summary>
    etrLeft,
    /// <summary>뒤쪽 공백만 뗀다.</summary>
    etrRight,
    /// <summary>앞뒤 모두 뗀다.</summary>
    etrAll
  );

  /// <summary>
  ///   D2D 로 그리는 한 줄 편집기의 공통 베이스. 팔레트에 올라가는 것은 <see cref="TEdit"/> 이고,
  ///   파생(스핀·마스크·버튼 에디트·검색 상자)이 이 클래스를 나눠 씁니다.
  /// </summary>
  /// <remarks>
  ///   <para>IME 조합을 직접 다룹니다 — 확정 전 글자까지 보려면 <c>Text</c> 가 아니라
  ///   <c>TextWithComposition</c> 을 보십시오.</para>
  ///   <para>배경·글자색은 <b>테마</b>에서 옵니다. <c>Color</c> 나 <c>Font.Color</c> 를 정하면 그 색으로
  ///   그리고(델파이와 같다), 앱의 CSS 가 준 색이 있으면 그쪽이 이깁니다. <c>clWindow</c>·<c>clWindowText</c> 는
  ///   델파이의 기본값이라 정하지 않은 것으로 봅니다.</para>
  /// </remarks>
  TCustomEdit = class(TCustomControl, IAccessibleControl, IErrorState, IEditTarget, IEditMessageTarget, IUndoTarget, IValidatable)
  private
    type
      TEditUndoRec = record
        FBefore: string;
        FCaretBefore: Integer;
        FAnchorBefore: Integer;   { 고른 자리의 다른 끝 — 되돌리면 선택도 돌아온다. 없으면 -1 }
      end;
  protected
    { 주의: 큐에 예약한 코드가 이 컨트롤이 파괴된 뒤 실행될 수 있다 — 표식을 함께 넘겨
      (TAsync.PostAlive) 그때는 아무것도 만지지 않게 한다. }
    FAlive: IAliveToken;
    FText: string;
    FCaret: Integer;          // 캐럿 위치(0..Length(FText))
    FSelAnchor: Integer;      // 선택 앵커(-1=없음)
    FScrollX: Single;         // 가로 스크롤(px)
    FCaretOn: Boolean;        // 깜빡임 표시 상태
    FReadOnly: Boolean;
    FByProgram: Boolean;       { SelText·EM_REPLACESEL 이 바꾸는 중 — 읽기 전용이어도 된다 }
    FMaxLength: Integer;      // 0=무제한
    FAutoTab: Boolean;
    FPasswordChar: Char;      // #0=일반

    { 가상 키보드 }
    FKeyboardMode: TEditKeyboardMode;
    FKeyboardWidth: Integer;
    FKeyboardHeight: Integer;
    FKeyboardHover: Boolean;
    { 주의: 재진입 가드. ekmFocus 는 포커스를 받을 때 모달을 띄우는데, 모달이 닫히면 포커스가
      돌아오면서 다시 열린다 — 끝없이 열린다. }
    FKeyboardShowing: Boolean;
    FPlaceholder: string;
    { 생성자 사슬이 끝난 뒤의 안내문(AfterConstruction) — 이 값이면 .dfm 에 쓰지 않는다. }
    FDefaultPlaceholder: string;
    FRestoring: Boolean;
    FRuleError: string;       // SetRuleError 가 ErrorText 에 적은 것
    FErrorText: string;       // 비어 있지 않으면 오류 상태 — 테두리를 error 색으로 + 힌트로 사유 표시
    { 오류가 힌트를 덮어쓰는 동안 보관하는 앱의 원래 힌트 — 오류를 지우면 되돌린다. }
    FSavedHint: string;
    FSavedParentShowHint: Boolean;
    FSavedShowHint: Boolean;
    FHintSaved: Boolean;
    FRequired: Boolean;       // 필수 입력 — 테두리를 required.border 색으로
    FMinLength: Integer;      // 0=제한 없음. 비어 있지 않을 때만 본다
    FPattern: string;         // 정규식. 비어 있지 않을 때만 본다
    FPatternError: string;    // Pattern 위반 사유. 비우면 기본 문구
    FRule: string;            // 이름 붙은 규칙(System.ValidationRules). 비어 있지 않을 때만 본다
    FOnValidate: TValidateInputEvent;
    FStandalone: Boolean;     // 독립 사용 시 외곽선 그림
    FBorderLine: TBorderLineStyle;   // 외곽선 스타일(기본 blsSolid)
    FLineBefore: TBorderLineStyle;   // BorderStyle := bsNone 이 치운 것
    FOEMConvert: Boolean;     // 델파이 호환 — 값만 보관
    FMouseSel: Boolean;       // 마우스 드래그 선택 중
    FImeComp: string;         // 조합 중 문자열(GCS_COMPSTR)
    FLangKey: string;         // 다국어 키(설정 시 Placeholder 를 SLang 으로 채움)
    FLeftMargin: Integer;     // 텍스트 좌측 추가 여백(96DPI 논리값)
    FModified: Boolean;       // 사용자 편집 발생 여부
    { UIA 값 변경 통지의 직전 값 — 같은 값을 되풀이해 보내지 않기 위한 기준선.
      주의: Text 가 아니라 UIAValue 를 담는다(비밀번호 파생이 가린 값을 그대로 따른다). }
    FUIAValueLast: string;
    FRightMargin: Integer;    // 텍스트 우측 추가 여백(96DPI 논리값)
    FShowClearButton: Boolean;
    FSearchIcon: Boolean;
    FSpecialKeys: TEditSpecialKeys;   // 폼에 뺏기지 않고 직접 처리할 키(Enter·Esc)
    FTrim: TEditTrim;        // 포커스를 잃을 때 앞뒤 공백을 어디까지 뗄지
    FAutoPopupMenu: Boolean;   // PopupMenu 미지정 시 표준 편집 메뉴를 띄울지
    FClearHover: Boolean;      // 마우스가 지우기(X) 버튼 위에 있는지 — 배경 hover 효과용
    FMouseInside: Boolean;     // 마우스가 컨트롤 영역 안에 있는지 — 지우기 버튼 표시 조건용
    FBalloon: TBalloonTip;   // 필수 미입력 경고 말풍선(D2D 레이어드, 비침습)
    FCharCase: TEditCharCase;
    FNumbersOnly: Boolean;
    { 숫자만 받는 칸에 소수점이나 맨 앞의 부호를 친 자리. 그 자리에서 이어 친 숫자는 받지 않는다 }
    FRefused: Boolean;
    FRefusedText: string;
    FRefusedCaret: Integer;
    FUndoStack: TList<TEditUndoRec>;
    { UndoEdit 가 되돌릴 글. 사람이 고치기 시작할 때 적는다 }
    FBeforeText: string;
    FBeforeKept: Boolean;
    FBeforeModified: Boolean;
    FUserChanges: Integer;
    FRedoStack: TList<TEditUndoRec>;
    FLastUndoWasSingleChar: Boolean;
    FLastUndoCaretAfter: Integer;
    FAlignment: TAlignment;
    FAutoSelect: Boolean;
    FImeMode: TImeMode;
    /// imDisable 로 떼어낸 입력 컨텍스트(복원용). 0 이면 떼어낸 것이 없다.
    FImeSavedContext: HIMC;
    FHideSelection: Boolean;

    FOnChange: TNotifyEvent;
    FOnCompositionChange: TNotifyEvent;
    FOnSelect: TNotifyEvent;

    /// <summary>
    ///   IME 조합 중 문자열이 바뀔 때(그리고 조합이 끝날 때) 호출됩니다.
    ///   <see cref="OnCompositionChange"/> 를 발생시킵니다.
    /// </summary>
    /// <remarks>
    ///   주의: 파생 컨트롤은 <b>이벤트를 가로채지 말고 이 메서드를 override</b> 한다 —
    ///   공개 이벤트를 생성자에서 대입해 버리면 앱이 그 이벤트를 못 쓴다.
    ///   override 할 때 <c>inherited</c> 를 반드시 호출해 앱의 핸들러도 살린다.
    /// </remarks>
    procedure DoCompositionChange; virtual;
    /// <summary>더 칠 자리가 없는가 — <see cref="AutoTab"/> 이 묻는다.</summary>
    function IsFilled: Boolean; virtual;
    /// <summary>입력기가 조합하고 있는 글자. 없으면 빈 글.</summary>
    property Composition: string read FImeComp;

    function  GetImeComposing: Boolean;
    function  GetTextWithComposition: string;
    { 포커스가 없을 때 다른 꼴로 보이는 파생(괄호 음수 등)이 재정의한다 }
    function  ShownText: string; virtual;
    { 복사·잘라내기가 클립보드에 두는 글. 기본은 고른 글 그대로 }
    function  ClipboardText: string; virtual;
    { 글자색을 마지막에 조정한다(음수 색 등). 기본은 그대로 }
    procedure AdjustTextColor(AState: TControlStyleState; var AColor: TColor); virtual;
    { 클립보드에서 온 글을 넣는다. 숫자만 받는 칸은 다른 수가 될 글을 받지 않고 까닭을 알린다 }
    procedure PasteText(const AText: string); virtual;
    { 숫자만 받는 칸에 친 글자를 받지 않았는지 — 소수점과 부호, 그 뒤에 이어 친 숫자 }
    function  RefuseTyped(AChar: Char): Boolean;
    { 글 안의 자리가 놓이는 X(글의 시작에서). 글자를 칸에 맞춰 놓는 파생은 PosAtX, TextLeft, DrawShownText 와 함께 재정의한다 }
    function  MeasureUpTo(const AStr: string; ACount: Integer): Single; virtual;
    procedure DrawShownText(const AText: string; AX, AY: Single; const AColor: TColorArgb); virtual;
    /// <summary>
    ///   캐럿을 왼쪽으로 <b>한 글자</b> 옮긴 위치. 이모지(서로게이트 페어)와 결합 문자를
    ///   통째로 건너뛴다.
    /// </summary>
    /// <param name="APos">현재 캐럿 위치(0-based).</param>
    /// <returns>새 캐럿 위치. 이미 맨 앞이면 0.</returns>
    /// <remarks>
    ///   주의: <c>Dec(FCaret)</c> 로 UTF-16 <b>코드 유닛</b> 하나를 물러서면 이모지 한가운데에
    ///   캐럿이 선다. 그 상태에서 백스페이스를 누르면 <b>반쪽만 지워져</b> 깨진 문자가 남는다.
    /// </remarks>
    function  PrevCaretPos(APos: Integer): Integer;
    /// <summary>캐럿을 오른쪽으로 한 글자 옮긴 위치(<see cref="PrevCaretPos"/> 의 반대 방향).</summary>
    function  NextCaretPos(APos: Integer): Integer;
    function  DisplayText: string;       // 조합 문자열을 캐럿 위치에 끼운 표시용
    function  DisplayCaret: Integer;     // 표시용 문자열에서의 캐럿 위치
    function  EffectiveAlignment: TAlignment;
    function  TextLeft: Single; virtual; // 텍스트 시작 X(스크롤 반영)
    function  PosAtX(X: Single): Integer; virtual;
    function  SelLo: Integer;
    function  SelHi: Integer;
    function  HasSel: Boolean;
    { 고른 글을 지우기만 한다 — 실행 취소 기록과 알림은 부른 쪽의 몫이다 }
    procedure DeleteSelection; virtual;
    /// <summary>
    ///   <see cref="Text"/> 의 값. 보이는 글(<c>FText</c>)과 다른 편집기(마스크의 빈 칸)만 재정의한다 — 그때 캐럿과 선택은
    ///   보이는 글의 자리다.
    /// </summary>
    function  GetTextValue: string; virtual;
    /// <summary>값을 넣을 때 보일 글 — <see cref="GetTextValue"/> 의 반대.</summary>
    function  ShownTextOf(const AValue: string): string; virtual;
    /// <summary>값을 넣은 뒤 이어서 칠 자리.</summary>
    function  TypingEnd: Integer; virtual;
    /// <summary>선택이 없으면 캐럿에서 앞(뒤) 낱말 시작까지를 지웁니다. 선택이 있으면 선택을 지웁니다(Ctrl+Backspace/Delete).</summary>
    procedure DeleteWord(AForward: Boolean);
    procedure InsertStr(const AStr: string);
    procedure PushUndo(ALenInserted: Integer);
    { 사용자 동작(지우기 단추, 떠날 때 공백 다듬기)으로 글 전체를 바꾼다 — 실행 취소에 남기고, 수정 표시를 켜고,
      DoChange 를 거친다. 프로그램이 세우는 Text 대입(OnChange 만 내고 실행 취소를 비운다)과 가른다. }
    procedure ReplaceTextByUser(const AValue: string);
    function  ProcessChar(var AChar: Char; APos: Integer): Boolean; virtual;
    procedure Deselect;
    { IEditMessageTarget: the messages of Win32's edit control (Vcl.EditMessages) }
    function  MessageText: string; virtual;
    procedure SetMessageText(const AValue: string); virtual;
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
    function  RowCount: Integer;
    function  RowStart(ARow: Integer): Integer;
    function  RowLength(ARow: Integer): Integer;
    function  RowOfOffset(AOffset: Integer): Integer;
    procedure ScrollRows(AColumns, ARows: Integer);
    function  RowsInView: Integer;
    procedure PrepareMeasuring;
    procedure MoveCaret(ANew: Integer; AExtend: Boolean);
    procedure EnsureCaretVisible;
    procedure DoChange; virtual;
    { 칸이 스스로 찾은 잘못(범위, 식, 자릿수)을 ErrorText 에 적는다. 앱이 적어 둔 오류는 덮지 않는다 }
    procedure SetRuleError(const AError: string);
    procedure ClearRuleError;
    { 소리와 말풍선으로 까닭을 알린다. 손을 멈추게 하지 않는다 }
    procedure TellReason(const AText: string);
    property Balloon: TBalloonTip read FBalloon;
    property  RuleError: string read FRuleError;
    { Undo 나 Redo 가 글을 되돌리는 중 }
    property  Restoring: Boolean read FRestoring;
    { Delphi's: the text changed - fires OnChange. A ported edit overrides it. }
    procedure Change; virtual;
    { 화면의 글을 바꾸기만 한다 — 알리는 일은 부른 쪽의 몫이다 }
    procedure AssignText(const AValue: string);
    { 사람이 고치기 직전에 부른다: 이 칸에 온 뒤 처음이면 지금 글을 UndoEdit 가 되돌릴 글로 적어 둔다 }
    procedure RememberBefore; virtual;
    { 목록에서 고르기처럼 사람이 바꾸는데 Text 에 대입하는 곳을 감싼다 — 되돌릴 글을 잊지 않게 }
    procedure BeginUserChange;
    procedure EndUserChange;
    property BeforeKept: Boolean read FBeforeKept;
    property BeforeText: string read FBeforeText;
    { 프로그램이 Text 를 바꿨다. 사람의 편집(DoChange)과 달리 Modified 를 켜지 않는다 }
    procedure TextAssigned; virtual;
    procedure NotifyChange;
    procedure DoSelect; virtual;
    /// <summary>세로 중앙 정렬에 쓸 글자 줄 높이. 내용과 무관하며 0 을 돌려주지 않는다.</summary>
    /// <remarks>그리기와 IME 조합 위치가 <b>같은 값</b>을 쓰게 하는 것이 목적이다.</remarks>
    function  TextLineHeight: Integer;
    procedure UpdateImePosition;
    function  GetImeStr(AType: DWORD): string; virtual;
    function  GetSelStart: Integer;
    function  GetSelLength: Integer;
    procedure SetText(const AValue: string);
    procedure SetReadOnly(AValue: Boolean);
    procedure SetSelText(const AValue: string);
    procedure SetPlaceholder(const AValue: string);
    procedure SetSelStart(AValue: Integer);
    procedure SetSelLength(AValue: Integer);
    procedure SetLangKey(const AValue: string);
    procedure SetErrorText(const AValue: string);
    procedure ChangeRestored;
    { IErrorState — 세터는 이미 있으므로 게터만 더한다. }
    function  GetErrorText: string;
  public
    procedure DefaultHandler(var AMessage); override;
    /// <summary>치던 것을 값으로 확정한다(OnExit 없이). <see cref="TControl.FinishEdit"/> 참조.</summary>
    function FinishEdit: Boolean; override;
    /// <summary>이 칸에 온 뒤 고친 것을 고치기 전으로 되돌린다. <see cref="TControl.UndoEdit"/> 참조.</summary>
    function UndoEdit: Boolean; override;
    function TellWayBack(const AHint: string): Boolean; override;
    procedure KeepEdit; override;
    function ArrowsLeave: Boolean; override;
    /// <summary><see cref="SpecialKeys"/> 로 받은 Enter·Esc 를 아무도 쓰지 않았으면 폼에 돌려준다.</summary>
    function GivesKeyBack(AKey: Word): Boolean; override;
    function  EditsWithKey(AKey: Word; AShift: TShiftState): Boolean; override;
    /// <summary>
    ///   선언 규칙(<c>Required</c> → <c>MinLength</c> → <c>Pattern</c>)과 <c>OnValidate</c> 를 차례로
    ///   평가합니다(<c>IValidatable</c>). 오류 표시는 하지 않습니다 — 판정만.
    /// </summary>
    /// <param name="AError">실패 사유. 항목 이름이 앞에 붙은 완성 문장.</param>
    /// <returns>통과면 True.</returns>
    function  ValidateInput(out AError: string): Boolean; virtual;
  protected
    /// <summary>
    ///   델파이 <c>OEMConvert</c> — 값만 보관한다. 입력한 글자를 OEM 코드 페이지를 거쳐 되돌리는 옛 설정이고,
    ///   유니코드 입력 칸에는 대응이 없다.
    /// </summary>
    property OEMConvert: Boolean read FOEMConvert write FOEMConvert default False;
    /// <summary>고른 글 — <see cref="SelText"/> 와 <see cref="GetSelTextBuf"/> 가 읽는다. 파생이 재정의해 바꿔 줄 수 있다(델파이와 같다).</summary>
    /// <remarks>복사·잘라내기는 이것이 아니라 칸의 글을 그대로 쓴다.</remarks>
    function  GetSelText: string; virtual;
    procedure SetRequired(AValue: Boolean);
    /// <summary>검증 문구 앞에 붙일 항목 이름을 정한다. 라벨 → Placeholder → Name 순.</summary>
    function  ValidationDisplayName: string;
    procedure SetStandalone(AValue: Boolean);
    procedure SetBorderLine(const AValue: TBorderLineStyle);
    function  GetBorderStyle: TBorderStyle;
    procedure SetBorderStyle(const AValue: TBorderStyle);
    procedure SetLeftMargin(AValue: Integer);
    procedure SetRightMargin(AValue: Integer);
    procedure SetAlignment(AValue: TAlignment);
    procedure SetShowClearButton(AValue: Boolean);
    procedure SetSearchIcon(AValue: Boolean);
    procedure SetKeyboardMode(AValue: TEditKeyboardMode);
    { 이 칸을 가리키는 말풍선. 포커스를 옮기지 않고 AMilliseconds 뒤에 스스로 사라진다 }
    procedure ShowWarning(const AText: string; AMilliseconds: Integer);
    procedure HideRequiredWarning;
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure CMWantSpecialKey(var AMsg: TWMKey); message CM_WANTSPECIALKEY;
    procedure WMSetFocus(var AMsg: TWMSetFocus); message WM_SETFOCUS;
    procedure WMKillFocus(var AMsg: TWMKillFocus); message WM_KILLFOCUS;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoubleClick(X, Y: Single); override;
    { 두 번 누른 자리의 낱말을 고른다. 값 하나가 여러 낱말로 보이는 칸은 재정의한다 }
    procedure SelectWordAt(APos: Integer); virtual;
    procedure WMTimer(var AMsg: TWMTimer); message WM_TIMER;
    procedure WMSize(var AMsg: TWMSize); message WM_SIZE;
    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>사용자가 키보드 레이아웃을 바꾸면 모드를 다시 건다.</summary>
    /// <remarks>
    ///   주의: 이것이 없으면 한→영 전환 뒤 이 칸이 요구하던 상태를 잃는다(입력기가 바뀌면
    ///   변환 상태도 새 입력기의 것으로 갈아탄다).
    /// </remarks>
    procedure WMInputLangChange(var AMsg: TMessage); message WM_INPUTLANGCHANGE;
    procedure WMImeStartComposition(var AMsg: TMessage); message WM_IME_STARTCOMPOSITION;
    procedure WMImeComposition(var AMsg: TMessage); message WM_IME_COMPOSITION;
    procedure WMImeEndComposition(var AMsg: TMessage); message WM_IME_ENDCOMPOSITION;
    procedure WMImeChar(var AMsg: TMessage); message WM_IME_CHAR;
    procedure WMContextMenu(var AMsg: TWMContextMenu); message WM_CONTEXTMENU;

    /// <summary>지금 사용자가 내용을 고칠 수 있는지 — <b>편집 금지 판정의 단일 출처</b>.</summary>
    /// <remarks>
    ///   주의: 타이핑·붙여넣기·삭제·캐럿 표시·지우기 버튼·편집 메뉴가 모두 이 하나를 본다.
    ///   <c>ReadOnly</c> 말고도 "지금은 고칠 수 없다"는 상태를 갖는 파생이 여기만 override
    ///   하면 전부 따라온다(예: 목록에서 고르기만 하는 콤보). 각자 <c>ReadOnly</c> 를
    ///   따로 검사하게 두면 어느 한 경로가 빠져 <b>거기서만 편집이 되는</b> 구멍이 생긴다.
    /// </remarks>
    function  IsReadOnly: Boolean; virtual;

    /// <summary>표준 편집 메뉴에서 지금 활성화할 명령들.</summary>
    /// <remarks>
    ///   파생이 명령을 빼거나 더할 때 override 한다(예: 값 기반 편집기에서 붙여넣기 금지).
    /// </remarks>
    function  EditMenuCommands: TEditMenuCommands; virtual;
    /// <summary>표준 편집 메뉴에서 고른 명령을 실행한다.</summary>
    procedure ExecEditMenuCommand(ACommand: TEditMenuCommand); virtual;

    function  GetEditContentRect: TRect; virtual;   // 텍스트/캐럿 콘텐츠 영역 확장점
    /// <summary>지우기(X) 버튼의 사각형. 히트테스트·호버·렌더가 모두 이 하나를 쓴다.</summary>
    function  ClearButtonRect: TRect;
    /// <summary>
    ///   지우기(X) 버튼을 왼쪽에 배치할지 여부. 기본 False(우측).
    ///   값이 우측 정렬인 파생(TSpinEdit 등)이 True 를 반환해 X 가 숫자를 가리지 않게 한다.
    /// </summary>
    function  ClearButtonOnLeft: Boolean; virtual;
    /// <summary>가상 키보드 버튼을 지금 보여야 하는지.</summary>
    function  CanShowKeyboardButton: Boolean; virtual;
    /// <summary>가상 키보드 버튼의 사각형(지우기 버튼 왼쪽).</summary>
    function  KeyboardButtonRect: TRect;
    /// <summary>키보드 버튼이 콘텐츠 영역에서 가져가는 폭. 안 보이면 0.</summary>
    function  KeyboardButtonWidth: Integer;
    /// <summary>지우기 버튼을 표시할 조건(켜짐·텍스트 있음·읽기전용/비활성 아님).</summary>
    function  CanShowClearButton: Boolean; virtual;
    /// <summary>우측에 예약되는 컨트롤 고유 버튼 폭(px). 기본 0. 자체 우측 버튼이 있는
    /// 파생(ButtonEdit/SpinEdit 등)이 override 한다. 지우기 버튼은 이 영역 왼쪽에 배치된다.</summary>
    function  RightReservedWidth: Integer; virtual;
    /// <summary>
    ///   칸 전체를 칠하는 선택 배경(<see cref="SelectionFillsField"/>)의 <b>오른쪽 끝</b>.
    /// </summary>
    /// <remarks>
    ///   주의: <c>RightReservedWidth</c> 를 그대로 쓰면 안 된다 — 거기에는 <b>글자와 단추
    ///   사이의 여백</b>이 들어 있어, 그만큼 <b>안 칠해진 띠</b>가 남는다.
    ///   주의: 기본은 예약 폭 그대로다. 단추가 있는 파생이 <b>단추 폭만</b> 빼도록 재정의한다.
    /// </remarks>
    function  SelectionRightEdge: Integer; virtual;
    /// <summary>Standalone 외곽 테두리가 그려질 때, 오버레이(버튼 배경·구분선 등)가 테두리
    ///   선을 덮지 않도록 안쪽으로 들여야 할 픽셀 수(현재 DPI 기준 device px). 테두리 미표시
    ///   (Standalone=False)면 0 을 반환합니다.</summary>
    function  FrameInset: Integer;
    function ColorGoesOverStyle: Boolean; override;
    function IsDefaultColor(AValue: TColor): Boolean; override;
    function PaintsChosenText: Boolean; override;
    { 정해 준 Color·Font.Color 를 테마 색 자리에 넣는다 }
    procedure ApplyOwnColors(AState: TControlStyleState; var AStyle: TResolvedStyle);
    /// <summary>지금 그려질 외곽 테두리의 두께(device px). 테두리 미표시면 0.</summary>
    /// <remarks>
    ///   주의: <c>Paint</c> 와 <see cref="FrameInset"/> 이 <b>같은 값</b>을 보게 하는 단일 출처다.
    ///   포커스 테두리는 두껍기 때문에(1→2px), 인셋만 얇게 계산하면 버튼 배경이 테두리를
    ///   덮어 버린다.
    /// </remarks>
    function  FrameBorderWidth: Single;
    /// <summary>Standalone 외곽 테두리의 둥근 모서리 반지름(device px). 테두리 미표시거나
    ///   직사각형(radius 0)이면 0 을 반환합니다.</summary>
    function  FrameRadius: Integer;
    /// <summary>DoPaintD2D 의 끝(프레임이 닫히기 직전)에 호출됩니다. 서브클래스가 같은 D2D 세션 안에서
    ///   버튼·스핀 등 오버레이를 그릴 때 override 하세요. 기본 구현은 아무 동작도 하지 않습니다.</summary>
    procedure PaintOverlay(AD2D: TD2DCanvas); virtual;
    /// <summary>
    ///   선택 배경을 <b>글자 폭이 아니라 입력 칸 전체</b>에 칠할지. 기본 False.
    /// </summary>
    /// <remarks>
    ///   주의: 타이핑이 없는 컨트롤(목록 전용 콤보)을 위한 훅이다. 그런 컨트롤에서 선택은
    ///   '글자 일부를 골랐다'가 아니라 '이 칸이 지금 대상이다'라는 뜻이라, 윈도우도
    ///   칸 전체를 반전한다. 글자 폭만 칠하면 편집 가능한 칸처럼 보인다.
    /// </remarks>
    function  SelectionFillsField: Boolean; virtual;
    /// <summary>
    ///   칸에 기본 텍스트(플레이스홀더·선택·캐럿 포함)를 그릴지. 기본 True.
    /// </summary>
    /// <remarks>
    ///   주의: 칸 내용을 <b>그림으로</b> 보여 주는 컨트롤(색 견본·선모양 콤보 등)을 위한 훅이다.
    ///   False 를 돌려주면 <see cref="DoPaintD2D"/> 가 텍스트 구간을 통째로 건너뛰고
    ///   <see cref="PaintOverlay"/> 만 부른다 — 거기서 같은 D2D 세션으로 직접 그린다.
    ///   글자를 그린 뒤 덮는 방식은 덮는 사각형이 조금만 어긋나도 밑글자가 비어져 나온다.
    /// </remarks>
    function  PaintsText: Boolean; virtual;
    /// <summary>선택 영역 배경을 그릴지. 기본 <c>True</c>.</summary>
    /// <remarks>
    ///   주의: <b>타이핑이 없는 컨트롤에는 「고른 글자」라는 것이 없다.</b> 목록 전용 콤보는
    ///   값을 바꿀 때마다 <c>SelectAll</c> 을 하는데(캐럿·타입어헤드 때문에), 그 선택이
    ///   화면에 <b>파란 낱말</b>로 나타나 <b>사용자가 글자를 골라 놓은 것처럼</b> 보인다 —
    ///   고칠 수 없는 칸에서 그것은 뜻이 없다.
    ///   주의: <b>선택 자체를 없애지 않는다</b> — 캐럿 위치·타입어헤드가 그 값을 쓴다.
    ///   보이는 것만 끈다.
    /// </remarks>
    function  ShowsSelectionBg: Boolean; virtual;
    /// <summary>
    ///   <see cref="Text"/> 를 <c>.dfm</c> 에 쓸지. 기본은 비어 있지 않을 때만.
    /// </summary>
    /// <returns>쓸 것이면 True.</returns>
    /// <remarks>
    ///   글자가 다른 프로퍼티에서 나오는 파생(스핀의 <c>Value</c>, 고정 목록 콤보의 항목)은 False 로
    ///   재정의한다 — 같은 값을 두 번 쓰면 읽는 순서에 따라 한쪽이 다른 쪽을 덮는다.
    /// </remarks>
    function  IsTextStored: Boolean; virtual;
    /// <summary>
    ///   <see cref="Placeholder"/> 를 <c>.dfm</c> 에 쓸지 — 생성자가 세운 안내문이거나 <see cref="LangKey"/> 가
    ///   채우는 것이면 쓰지 않는다.
    /// </summary>
    /// <returns>쓸 것이면 True.</returns>
    /// <remarks>
    ///   주의: 안내문은 화면 문구다. 생성자가 넣은 것을 저장하면 저장한 언어의 글자가 <c>.dfm</c> 에 박혀
    ///   언어를 바꿔도 그대로 남는다.
    /// </remarks>
    function  IsPlaceholderStored: Boolean;
    procedure ApplyDensity(ADensity: TDensity); override;
    procedure ApplyLanguage; override;
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure CreateWnd; override;
    procedure DestroyWnd; override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure PaintEditD2D(ACanvas: TD2DCanvas);
    /// <summary>현재 <see cref="ImeMode"/> 를 창에 적용한다(포커스 진입·레이아웃 변경 시).</summary>
    procedure CommitVisibleComposition;
    { TrimMode 대로 앞뒤 공백을 다듬는다 }
    procedure TrimText;
    procedure ApplyImeMode;
    procedure SetImeMode(AValue: TImeMode);
    procedure SetIme(AWindow: HWND); overload; override;
    procedure ResetIme(AWindow: HWND); overload; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>글자 기준선(위에서 px) — 플랫폼 디자이너가 글자 줄을 맞출 때 쓴다. Paint 처럼 세로 가운데 줄의 것.</summary>
    function TextBaseline: Single; override;
    /// <summary>생성자 사슬이 끝난 뒤의 안내문을 기본값으로 적어 둔다 — <see cref="IsPlaceholderStored"/> 참조.</summary>
    procedure AfterConstruction; override;
    destructor Destroy; override;

    /// <summary>입력 칸의 제자리는 <c>Text</c> 다.</summary>
    function SetDisplayText(const AValue: string): Boolean; override;

    /// <summary>IME 조합이 진행 중인지. 조합 중에는 <see cref="Text"/> 에 아직 반영되지 않은
    ///   글자가 있습니다.</summary>
    property ImeComposing: Boolean read GetImeComposing;
    /// <summary>
    ///   진행 중인 IME 조합을 <b>취소하고 조합 문자열을 비운다.</b> 조합 도중 편집기를
    ///   숨기거나 재사용하기 직전에 부른다.
    /// </summary>
    /// <remarks>
    ///   주의: 부르지 않고 <c>Visible := False</c> 로 숨기면 <c>WM_IME_ENDCOMPOSITION</c> 이
    ///   오지 않아 조합 문자열이 남고, <b>재사용되는 편집기에서 다음 세션에 잔상으로
    ///   다시 그려진다</b>. 확정 텍스트가 필요하면 이 호출 <b>전에</b>
    ///   <c>TextWithComposition</c> 을 읽어 둘 것.
    /// </remarks>
    procedure CancelComposition;
    /// <summary>
    ///   확정 텍스트에 <b>진행 중인 IME 조합 문자열까지 얹은</b> 값. 화면에 보이는 그대로입니다.
    /// </summary>
    property TextWithComposition: string read GetTextWithComposition;

    /// <summary>가상 키보드를 지금 띄운다. <c>KeyboardMode</c> 와 무관하게 동작한다.</summary>
    /// <returns>Enter 로 확정해 <c>Text</c> 가 갱신되면 True.</returns>
    /// <remarks>
    ///   메뉴·툴바 버튼처럼 컨트롤 밖에서 열고 싶을 때 쓴다.
    ///   <c>ReadOnly</c>·비활성이거나 이미 떠 있으면 아무 일도 하지 않고 False 를 돌려준다.
    /// </remarks>
    function ShowKeyboard: Boolean;
    /// <summary>표준 편집 메뉴(잘라내기·복사·붙여넣기…)를 화면 좌표에 띄웁니다.</summary>
    /// <param name="AScreenPos">메뉴가 놓일 <b>화면</b> 좌표.</param>
    /// <remarks>
    ///   <c>AutoPopupMenu</c> 와 무관하게 동작합니다 — 툴바 버튼 등 컨트롤 밖에서
    ///   같은 메뉴를 열고 싶을 때 씁니다.
    /// </remarks>
    procedure ShowEditMenu(const AScreenPos: TPoint);
    /// <summary>
    ///   IME 조합 중 문자열이 바뀔 때 발생합니다. 조합이 끝날 때도 한 번 발생합니다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>OnChange</c> 의 의미는 일부러 바꾸지 않았다 — 조합 중에도 <c>OnChange</c> 를
    ///   발생시키면 모든 소비자(필터·검증·DB 반영)가 미확정 글자에 반응하게 된다.
    ///   조합에 반응해야 하는 쪽만 이 이벤트를 구독한다.
    /// </remarks>
    property OnCompositionChange: TNotifyEvent read FOnCompositionChange write FOnCompositionChange;

    /// <summary>텍스트·캐럿이 실제로 그려지는 영역(컨트롤 로컬 좌표).</summary>
    /// <remarks>
    ///   주의: 이 에디트를 <b>품고 있는 컨트롤</b>이 같은 자리에 글자를 그려야 할 때 쓴다
    ///   (예: TSearchBox 는 편집 중이 아닐 때 자기가 직접 그린다). 여백을 바깥에서
    ///   다시 계산하면 밀도·DPI·버튼 유무가 바뀔 때 조용히 어긋난다.
    /// </remarks>
    function ContentRect: TRect;
    { where the search icon is drawn (empty when SearchIcon is off) }
    function SearchIconRect: TRect;
    /// <summary>GetEditContentRect 의 테스트용 공개 래퍼.</summary>
    function TestContentRect: TRect;
    /// <summary>TextLeft 의 테스트용 공개 래퍼.</summary>
    function TestTextLeft: Single;

    /// <summary>
    ///   전체 텍스트를 지웁니다(SetText('') 와 동일). 값 기반 파생(TSpinEdit 등)은
    ///   "빈 문자열"이 유효한 상태가 아니므로 override 하여 기본값으로 되돌립니다.
    /// </summary>
    procedure Clear; virtual;
    /// <summary>전체 텍스트를 선택합니다.</summary>
    procedure SelectAll;
    /// <summary>선택 영역을 클립보드에 복사합니다. 선택이 없으면 아무 일도 하지 않습니다.</summary>
    procedure CopyToClipboard; virtual;
    /// <summary>
    ///   선택 영역을 잘라 클립보드에 넣습니다. <c>ReadOnly</c> 면 복사만 합니다.
    /// </summary>
    procedure CutToClipboard; virtual;
    /// <summary>
    ///   클립보드 텍스트를 캐럿 위치에 넣습니다. <c>ReadOnly</c> 면 아무 일도 하지 않습니다.
    /// </summary>
    /// <remarks>줄바꿈은 <c>MaxLength</c> 와 함께 잘려 들어갑니다.</remarks>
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

    /// <summary>고른 글을 지운다(VCL 과 같다). 고른 것이 없으면 아무것도 하지 않는다.</summary>
    procedure ClearSelection;
    /// <summary>고른 글을 <c>ABuffer</c> 에 담는다(끝의 #0 까지 <c>ABufSize</c> 자). 담은 글자 수를 돌려준다.</summary>
    function  GetSelTextBuf(ABuffer: PChar; ABufSize: Integer): Integer;
    procedure SetSelTextBuf(ABuffer: PChar);
    /// <summary><c>AStart</c> 에서 <c>AEnd</c> 까지 고른다. 캐럿은 <c>AEnd</c> 에 선다 — 앞쪽에 두려면 거꾸로 넣는다. 둘이 같으면 캐럿만 옮긴다(EM_SETSEL).</summary>
    procedure SelectRange(AStart, AEnd: Integer);
    /// <summary>고른 글을 <c>AText</c> 로 바꾼다. 고른 것이 없으면 캐럿 자리에 넣는다. 읽기 전용이어도 바꾸고, 되돌릴 수 있다(EM_REPLACESEL).</summary>
    procedure ReplaceSelection(const AText: string);
    /// <summary>보이는 첫 글자의 자리(EM_GETFIRSTVISIBLELINE).</summary>
    function  FirstVisible: Integer;
    /// <summary>캐럿이 보이게 굴린다(EM_SCROLLCARET).</summary>
    procedure ScrollCaretIntoView;
    /// <summary>글자 자리의 왼쪽 위 점, 컨트롤 기준(EM_POSFROMCHAR).</summary>
    function  OffsetToPoint(AOffset: Integer): TPoint;
    /// <summary>그 점에 가장 가까운 글자 자리(EM_CHARFROMPOS).</summary>
    function  PointToOffset(const APoint: TPoint): Integer;
    /// <summary>글이 보이는 영역, 컨트롤 기준(EM_GETRECT).</summary>
    function  TextArea: TRect;
    /// <summary>문자열을 한 문자씩 ProcessChar 필터를 통과시킨 뒤 현재 캐럿 위치에 삽입합니다. ReadOnly 시 무시. 붙여넣기·IME 확정·테스트의 공용 입력 경로.</summary>
    procedure InsertText(const AStr: string); virtual;
    /// <summary>편집 영역을 재계산합니다. D2D 자체 레이아웃이라 실제 동작은 캐럿 가시화 + 무효화이며, Win32 EM_SETRECT 호환용입니다.</summary>
    procedure UpdateEditRect;
    /// <summary>마지막 편집 동작을 취소합니다. 취소할 단계가 없으면 무동작.</summary>
    procedure Undo;
    /// <summary>취소된 동작을 다시 실행합니다. 다시 실행할 단계가 없으면 무동작.</summary>
    procedure Redo;
    /// <summary>Undo 가 가능하면 True.</summary>
    function  CanUndo: Boolean;
    /// <summary>Redo 가 가능하면 True.</summary>
    function  CanRedo: Boolean;
    /// <summary><see cref="Undo"/> 를 부른다(<c>IUndoTarget</c>).</summary>
    procedure EditUndo;
    /// <summary><see cref="Redo"/> 를 부른다(<c>IUndoTarget</c>).</summary>
    procedure EditRedo;
    /// <summary>Undo/Redo 스택을 모두 초기화합니다.</summary>
    procedure ClearUndo;

    /// <summary>필수 입력이 비어 있을 때 짧은 경고 말풍선을 표시합니다. 포커스 이탈이 아니라
    ///   제출(확인) 시점에 폼/다이얼로그가 명시적으로 호출하는 검증 API입니다.</summary>
    procedure ShowRequiredWarning;

    // IAccessibleControl — 에디트 패밀리(TEdit/MaskEdit/SpinEdit/ButtonEdit 계열 등)가 공통
    // 상속한다. virtual 이므로 파생이 역할·값·패턴을 필요시 override 로 특수화할 수 있다.
    function  UIARole: TUIARole; virtual;
    function  UIAName: string; virtual;
    function  UIAValue: string; virtual;
    function  UIAPatterns: TUIAPatterns; virtual;
    function  UIAEnabled: Boolean; virtual;
    procedure UIAInvoke; virtual;
    function  UIAToggleState: TUIAToggle; virtual;
    procedure UIAToggle; virtual;
    function  UIAReadOnly: Boolean; virtual;
    procedure UIASetValue(const AValue: string); virtual;
    function  UIAElements: TUIAElements; virtual;
    procedure UIAElementInvoke(const AId: Integer); virtual;
    procedure UIAElementSelect(const AId: Integer); virtual;
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean); virtual;
    function  UIASelected: Boolean; virtual;
    procedure UIASelectSelf; virtual;
    procedure UIAElementToggle(const AId: Integer); virtual;
    function  UIARange: TUIARange; virtual;
    procedure UIARangeSetValue(const AValue: Double); virtual;
    function  UIAExpanded: Boolean; virtual;
    procedure UIAExpandSelf(const AExpand: Boolean); virtual;

    /// <summary>선택 시작 위치(0-based 문자 인덱스). 설정 시 선택을 해제하고 캐럿을 이동합니다.</summary>
    property SelStart: Integer read GetSelStart write SetSelStart;
    /// <summary>선택 길이(문자 수). 0 이하면 선택을 해제하고, 양수면 SelStart 기준으로 선택을 확장합니다.</summary>
    property SelLength: Integer read GetSelLength write SetSelLength;
    /// <summary>현재 선택된 텍스트(선택 없으면 빈 문자열).</summary>
    /// <summary>고른 글. 값을 넣으면 고른 자리를 바꿔 쓴다(고른 것이 없으면 캐럿 자리에 넣는다).</summary>
    property SelText: string read GetSelText write SetSelText;
    /// <summary>현재 선택된 텍스트(SelText 별칭, Win32 TEdit 호환).</summary>
    property SelectedText: string read GetSelText;
    /// <summary>사용자 편집 발생 여부. 편집 시 True, SetText 로 텍스트 교체 시 False 로 초기화됩니다.
    ///   순수 런타임 상태라 public 으로 유지합니다.</summary>
    property Modified: Boolean read FModified write FModified;
    /// <summary>플레이스홀더 텍스트(Placeholder 별칭, Win32 TEdit 호환). Placeholder 와 같은 필드를
    ///   공유하므로 이중 스트리밍을 피하려고 public 으로 유지합니다.</summary>
    /// <remarks>
    ///   주의: <b><c>.dfm</c> 에는 이 이름을 쓸 수 없다 — <c>Placeholder</c> 를 쓴다.</b>
    ///   published 가 아니라 스트리밍이 찾지 못하는데, 증상이 「Property does not exist」가
    ///   아니라 <b>폼을 만드는 도중의 Access violation</b> 이라 어느 프로퍼티 때문인지
    ///   드러나지 않는다(프로퍼티를 하나씩 빼 보기 전에는 원인을 좁히기 어렵다).
    ///   코드에서 대입하는 것은 물론 된다.
    /// </remarks>
    property TextHint: string read FPlaceholder write SetPlaceholder;
  published
    property EnterAction;
    /// <summary>
    ///   편집 중인 텍스트. 대입하면 <see cref="Modified"/> 가 False 로 되돌아갑니다.
    /// </summary>
    /// <remarks>
    ///   주의: IME 조합 중에는 <b>확정된 부분까지만</b> 담깁니다. 보이는 그대로가 필요하면
    ///   <see cref="TextWithComposition"/> 을 보십시오.
    ///   <para>주의: 이 프로퍼티는 <c>TControl.Text</c> 를 <b>가린다</b> — SC 컨트롤에서는
    ///   드문 일이다(다른 컨트롤은 <c>CMTextChanged</c> 를 쓴다). 여기서 가리는 까닭은
    ///   <b>편집기라서</b>다: 캐럿·선택·되돌리기가
    ///   <c>FText</c> 를 <c>Delete</c>/<c>Insert</c> 로 <b>제자리에서</b> 고치는 자리가
    ///   스물 몇 곳이고, 그것들을 창 글자(<c>WM_SETTEXT</c>)로 돌리면 글자 하나를 칠
    ///   때마다 <c>CM_TEXTCHANGED</c> 가 되돌아와 편집 중인 캐럿·선택·되돌리기 기록을
    ///   덮어쓸 위험이 생긴다. 얻는 것(액션 캡션·<c>AddControl</c> 경로)은 편집기에
    ///   쓰이지 않는 것들이라 값이 비용을 넘지 못한다.</para>
    ///   <para>대가는 알고 두는 것이다: <c>TControl(X).Text</c> 로는 이 글자를 읽거나
    ///   쓸 수 없다. 반드시 <c>TCustomEdit.Text</c> 로 다룬다.</para>
    /// </remarks>
    property Text: string read GetTextValue write SetText stored IsTextStored;
    /// <summary>True 면 읽기 전용 — 캐럿과 선택·복사는 되지만 입력·붙여넣기가 막힙니다.</summary>
    property ReadOnly: Boolean read FReadOnly write SetReadOnly default False;
    /// <summary>입력 가능한 최대 글자 수. 0(기본)이면 제한 없음.</summary>
    property MaxLength: Integer read FMaxLength write FMaxLength default 0;
    /// <summary>
    ///   <c>MaxLength</c> 까지(마스크 칸은 틀을 다) 치면 Enter 없이 다음 입력 칸으로 간다. 기본은 False.
    /// </summary>
    /// <remarks>숫자와 영문을 친 때만이다. 한글은 마지막 글자가 조합 중인지 끝났는지 알 수 없어 넘어가지 않는다.</remarks>
    property AutoTab: Boolean read FAutoTab write FAutoTab default False;
    /// <summary>
    ///   비밀번호 가림 문자. <c>#0</c>(기본)이면 가리지 않습니다.
    /// </summary>
    /// <remarks>가려도 <see cref="Text"/> 는 원문을 그대로 돌려줍니다.</remarks>
    property PasswordChar: Char read FPasswordChar write SetPasswordChar default #0;
    /// <summary>비어 있을 때 흐린 글씨로 보여 줄 안내문. 포커스가 있어도 글을 치기 전까지 보입니다.</summary>
    property Placeholder: string read FPlaceholder write SetPlaceholder stored IsPlaceholderStored;
    /// <summary>
    ///   검증 실패 사유. 비어 있지 않으면 이 칸이 <b>오류 상태</b>가 되어 테두리가 오류색으로
    ///   바뀌고, 마우스를 올리면 이 문구가 힌트로 뜹니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>상태가 화면에 남는다</b>는 것이 요점입니다. <c>TValidator</c> 의 말풍선은 한 번
    ///   뜨고 사라져서, 사용자가 다른 칸을 보다가 돌아오면 <b>어느 칸이 문제였는지 알 수 없습니다</b>.
    ///   <para>지우는 것은 호출측 몫입니다 — 값이 고쳐졌다고 자동으로 비우지 않습니다.
    ///   대개 다시 검증할 때 통째로 비웠다가 실패한 칸에만 채웁니다.</para>
    ///   <para>주의: <see cref="Required"/> 와 함께 켜지면 <b>오류가 이깁니다</b> — 둘 다 테두리 색으로
    ///   말하는데, 지금 사용자가 알아야 할 것은 "필수"가 아니라 "무엇이 잘못됐는지"입니다.</para>
    /// </remarks>
    property ErrorText: string read FErrorText write SetErrorText;
    /// <summary>True 면 필수 입력 항목 — 테두리를 테마 토큰 'required.border' 색으로 표시합니다(값이 있어도, 포커스 중에도 유지 — 포커스는 두께로 보입니다).</summary>
    /// <remarks>
    ///   <c>TCustomForm.ValidateInputs</c> 가 저장 시점에 이 값을 읽어 빈 칸을 잡아냅니다.
    ///   문구의 항목 이름은 이 칸을 <c>FocusControl</c> 로 가리키는 <c>TLabel</c> 의 캡션에서
    ///   가져오고, 없으면 <c>Placeholder</c>, 그것도 없으면 컴포넌트 이름을 씁니다.
    /// </remarks>
    property Required: Boolean read FRequired write SetRequired default False;
    /// <summary>비어 있지 않을 때 요구하는 최소 글자 수. 0(기본)이면 검사하지 않습니다.</summary>
    /// <remarks>빈 값은 <see cref="Required"/> 의 몫입니다 — 선택 입력 칸에 이것만 두면 비워 둘 수 있습니다.</remarks>
    property MinLength: Integer read FMinLength write FMinLength default 0;
    /// <summary>비어 있지 않을 때 값이 맞아야 하는 정규식(전체 일치가 아니라 <b>포함</b> 판정 — 앵커 <c>^…$</c> 를 직접 쓰십시오).</summary>
    /// <remarks>주의: 식이 잘못됐으면 검증이 <b>실패</b>로 처리되고 사유에 식 오류를 담습니다 — 조용히 통과시키면 규칙이 죽은 줄 모릅니다.</remarks>
    property Pattern: string read FPattern write FPattern;
    /// <summary><see cref="Pattern"/> 위반 시 보일 사유. 비우면 「형식이 맞지 않습니다」.</summary>
    property PatternError: string read FPatternError write FPatternError;
    /// <summary>
    ///   이름 붙은 검증 규칙 — 기본 <c>email</c>·<c>url</c>·<c>digits</c>·<c>integer</c>·<c>number</c>, 업무 번호
    ///   (<c>bizno</c>·<c>resident</c>·<c>phone</c>…)는 <c>SCBusiness.Validate</c> 를 uses 하면 더해집니다.
    ///   범위는 <c>integer:1..100</c> 처럼 붙입니다.
    /// </summary>
    /// <remarks>빈 값은 판정하지 않습니다(<see cref="Required"/> 의 몫). 모르는 이름은 실패로 처리합니다.</remarks>
    property Rule: string read FRule write FRule;
    /// <summary>
    ///   앱 규칙. 선언 규칙(<c>Required</c>·<c>MinLength</c>·<c>Pattern</c>)을 통과한 뒤에 불립니다.
    ///   <c>AError</c> 를 채우면 실패입니다.
    /// </summary>
    property OnValidate: TValidateInputEvent read FOnValidate write FOnValidate;
    /// <summary>독립 사용 여부. True 면 자체 외곽선을 그립니다(컨테이너에 내장 시 False).</summary>
    property Standalone: Boolean read FStandalone write SetStandalone default True;
    /// <summary>텍스트 좌측 추가 여백(96DPI 기준 논리값). 화면에서는 현재 배율만큼 커집니다.</summary>
    property LeftMargin: Integer read FLeftMargin write SetLeftMargin default 0;
    /// <summary>텍스트 우측 추가 여백(96DPI 기준 논리값). 화면에서는 현재 배율만큼 커집니다.</summary>
    property RightMargin: Integer read FRightMargin write SetRightMargin default 0;
    /// <summary>다국어 키. 설정 시 SLang(키) 결과로 Placeholder 를 채우고, 언어 전환 시 자동 갱신됩니다.</summary>
    property LangKey: string read FLangKey write SetLangKey;
    /// <summary>입력 글자를 대문자·소문자로 강제할지. 기본은 그대로 둡니다.</summary>
    property CharCase: TEditCharCase read FCharCase write FCharCase default ecNormal;
    /// <summary>True 면 숫자만 입력받습니다. 우편번호·전화번호처럼 셈하지 않는 번호에 씁니다. 금액과 수량은 <c>TNumberEdit</c> 가
    ///   맞습니다.</summary>
    /// <remarks>붙여 넣은 번호의 구분 글자(010-1234-5678, 123-45-67890)와 천 단위 쉼표는 뗍니다. 떼면 다른 수가 되는
    ///   글(1234.50, -5)은 통째로 받지 않고 까닭을 말풍선으로 알립니다.</remarks>
    property NumbersOnly: Boolean read FNumbersOnly write FNumbersOnly default False;
    /// <summary>텍스트 정렬 방향. taLeftJustify(기본)/taRightJustify/taCenter. 전체 텍스트 폭이 콘텐츠 폭을 초과하면 좌정렬과 동일하게 동작(스크롤로 캐럿 추적).</summary>
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    /// <summary>포커스가 들어올 때 전체 텍스트를 고릅니다(기본 True). 마우스로 눌러 들어오면 누른 자리에 캐럿이 섭니다.</summary>
    property AutoSelect: Boolean read FAutoSelect write FAutoSelect default True;

    /// <summary>
    ///   포커스를 받을 때 맞출 입력기 상태. 기본 <c>imDontCare</c>(건드리지 않음).
    /// </summary>
    /// <remarks>
    ///   아이디·이메일처럼 조합 문자가 들어올 일이 없는 칸은 <c>imDisable</c>,
    ///   이름·주소처럼 모국어 입력이 자연스러운 칸은 <c>imOpen</c> 로 둡니다.
    ///
    ///   주의: <c>imOpen</c> 는 <b>CJK 입력기가 활성일 때만</b> 적용됩니다 — 영문 Windows 에서는
    ///   아무 일도 하지 않습니다(<see cref="Vcl.Ime"/> 참조).
    /// </remarks>
    property ImeMode: TImeMode read FImeMode write SetImeMode default imDontCare;
    /// <summary>True(기본)이면 포커스 없을 때 선택 영역을 숨깁니다.</summary>
    property HideSelection: Boolean read FHideSelection write FHideSelection default True;
    /// <summary>
    ///   외곽선 스타일(기본 blsSolid). Standalone=True 일 때만 그려집니다.
    ///   blsSolid 에서는 기존 실선 외곽선과 픽셀 동일하게 렌더링되며,
    ///   blsUnderline/blsFocusAccent 등으로 지정하면 공유 렌더러가 해당 스타일로 처리합니다.
    /// </summary>
    property BorderLine: TBorderLineStyle read FBorderLine write SetBorderLine default blsSolid;
    /// <summary>
    ///   델파이의 <c>BorderStyle</c> — 외곽선이 있는가(<c>bsSingle</c>, <c>bsNone</c>). <see cref="BorderLine"/> 의 다른
    ///   얼굴이라 폼 파일에는 그쪽만 쓴다. <c>bsNone</c> 이면 <c>blsNone</c>, <c>bsSingle</c> 이면 있던 선으로 돌아간다.
    /// </summary>
    property BorderStyle: TBorderStyle read GetBorderStyle write SetBorderStyle stored False;
    /// <summary>지우기(X) 버튼 표시 여부. True(기본)이고 텍스트가 있으며 ReadOnly/Disabled 가 아닐 때
    /// 우측(파생 컨트롤의 자체 버튼 왼쪽)에 X 를 렌더링하고 클릭 시 텍스트를 지웁니다.</summary>
    property ShowClearButton: Boolean read FShowClearButton write SetShowClearButton default True;
    /// <summary>a search field's magnifier at the left, the text after it (default False)</summary>
    property SearchIcon: Boolean read FSearchIcon write SetSearchIcon default False;
    /// <summary>
    ///   폼에 넘기지 않고 <b>에디트가 직접 처리할</b> 특수 키. 기본은 빈 집합(VCL 기본 동작).
    /// </summary>
    /// <remarks>
    ///   주의: <c>eskReturn</c> 을 넣으면 Enter 가 <b>폼의 기본 단추</b>(예: 주문·확인)로 가지 않고
    ///   <c>OnKeyDown</c> 으로 온다. 목록·자동완성을 띄우는 입력칸처럼 Enter 를 <b>자기가</b>
    ///   써야 하는 자리에 쓴다. 팝업이 떠 있는 동안만 Esc 를 가져가려면 열고 닫을 때
    ///   <c>eskEscape</c> 를 넣고 뺀다 — 늘 넣어 두면 대화상자를 Esc 로 닫지 못한다.
    ///   폼의 <c>KeyEntry</c> 가 켜져 있으면, <c>OnKeyDown</c> 이 키를 쓰지 않았을 때(<c>Key</c> 를 0 으로 두지
    ///   않았고 포커스도 옮기지 않았을 때) 폼이 여느 칸의 Enter·Esc 로 처리한다. 꺼져 있으면 거기서 끝난다.
    /// </remarks>
    property SpecialKeys: TEditSpecialKeys read FSpecialKeys write FSpecialKeys default [];
    /// <summary>포커스를 잃을 때 앞뒤 공백을 어디까지 뗄지. 기본 <c>etrNone</c>(떼지 않음).</summary>
    /// <remarks>
    ///   주의: <b>치는 도중에는 손대지 않는다</b> — 커서가 튀고, 공백을 넣고 다음 글자를 치려던
    ///   입력을 가로챈다. <c>DoExit</c> 에서 한 번만 다듬는다.
    ///   <para>주의: 값이 실제로 바뀌었을 때만 <c>Text</c> 에 쓴다 — <c>OnChange</c> 가
    ///   <b>포커스를 옮길 때마다</b> 헛되이 울리지 않게.</para>
    ///   <para>주의: 공백이 <b>뜻을 갖는</b> 칸(구분자·서식 문자열 입력)이 있으므로 기본은 꺼짐이다.</para>
    /// </remarks>
    property TrimMode: TEditTrim read FTrim write FTrim default etrNone;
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

    /// <summary>가상 키보드를 언제 띄울지. 기본 <c>ekmNone</c>(쓰지 않음).</summary>
    /// <remarks>
    ///   <para>물리 키보드가 없는 터치 단말·키오스크·POS 를 위한 것이다. 켜면
    ///   <see cref="TVirtualKeyboard"/> 를 모달로 띄우고, Enter 로 확정한 값만
    ///   <c>Text</c> 에 반영한다(ESC 로 닫으면 원래 값이 유지된다).</para>
    ///
    ///   <para>주의: <c>ReadOnly</c> 이거나 비활성이면 열지 않는다 — 키보드로는 편집할 수 있는데
    ///   직접 입력은 막히는 모순을 만들지 않기 위해서다.</para>
    /// </remarks>
    property KeyboardMode: TEditKeyboardMode read FKeyboardMode write SetKeyboardMode default ekmNone;
    /// <summary>가상 키보드 창의 폭(논리값). 0 이면 키보드 기본값.</summary>
    property KeyboardWidth: Integer read FKeyboardWidth write FKeyboardWidth default 0;
    /// <summary>가상 키보드 창의 높이(논리값). 0 이면 키보드 기본값.</summary>
    property KeyboardHeight: Integer read FKeyboardHeight write FKeyboardHeight default 0;
    /// <summary>
    ///   배경색. 정하지 않으면 테마의 것이고 폼 파일에 적히지 않는다.
    /// </summary>
    /// <remarks><c>Style</c>·CSS 와의 차례는 <see cref="TCustomControl.ChosenBackground"/> 에 있다.</remarks>
    property Color;
    /// <summary>텍스트 글꼴. <c>BeginD2DPaint</c> 의 <c>SetFont</c> 로 반영됩니다.</summary>
    property Font;
    /// <summary>
    ///   텍스트가 바뀔 때 발생합니다. 사용자 입력과 코드 대입 <b>모두</b>에서 옵니다.
    /// </summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary>선택 범위가 변경될 때 발생합니다.</summary>
    property OnSelect: TNotifyEvent read FOnSelect write FOnSelect;
    property OnKeyDown;
    property OnKeyPress;
    property OnEnter;
    property OnExit;
  end;

  /// <summary>
  ///   팔레트에 올라가는 한 줄 편집기. <see cref="TCustomEdit"/> 의 기능을 그대로 씁니다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TEdit = class(TCustomEdit)
  end;

/// <summary>사람이 친 수를 로캘의 표기로 읽습니다. 천 단위 구분 기호는 세 자리마다 있어야 합니다.</summary>
/// <param name="APlaces">받는 소수 자릿수. 끝의 0 은 세지 않습니다.</param>
/// <param name="AError">받을 수 없는 까닭.</param>
/// <returns>이 자릿수에 그대로 담기는 수이면 True. 반올림하지 않습니다.</returns>
function ReadTypedNumber(const AText: string; APlaces: Integer; out AValue: TDecimal; out AError: string): Boolean;
/// <summary>소수가 자릿수보다 많을 때 보이는 까닭.</summary>
function TooManyDecimals(APlaces: Integer): string;
/// <summary>수가 범위를 벗어났을 때 보이는 까닭. 정해지지 않은 쪽은 빈 글입니다.</summary>
function OutsideRange(const AMin, AMax: string): string;
/// <summary>칸이 담는 자릿수보다 많은 숫자를 쳤을 때 보이는 까닭.</summary>
function TooManyDigits(ADigits: Integer): string;

implementation

{$REGION 'uses'}
uses
  Vcl.Canvas,
  System.SysUtils,
  System.Math,
  System.RegularExpressions,
  Vcl.Clipbrd,
  Vcl.StyleBridge,
  System.Lang,
  Vcl.Svg,
  Vcl.Labels,         { TLabel.CaptionFor — 검증 문구의 항목 이름 }
  System.ValidationRules,
  Vcl.UIAutomation;   { UIA_ValueValuePropertyId — 값 변경 통지 }
{$ENDREGION}

var
  { 등록된 가상 키보드 구현. 상위 패키지가 링크되면 채워지고, 아니면 nil 로 남는다. }
  GVirtualKeyboardShow: TVirtualKeyboardShowProc = nil;

procedure RegisterVirtualKeyboard(AProc: TVirtualKeyboardShowProc);
begin
  GVirtualKeyboardShow := AProc;
end;

const
  CClearBtnW = 18;   // ShowClearButton 우측 X 버튼 폭(px)
  { the search icon's size (96 DPI pixels) }
  CSearchIconSize = 14;
  { 에디트가 태어나는 글자 크기(pt) — .dfm 으로 읽은 에디트가 쓰는 크기이기도 하다(ApplyDensity 참조). }
  CEditFontSize = 10;
  { 까닭을 말풍선으로 보이는 시간(ms) }
  CReasonTime = 4000;

{$REGION 'TCustomEdit'}
function TCustomEdit.ColorGoesOverStyle: Boolean;
begin
  Result := True;
end;

function TCustomEdit.SetDisplayText(const AValue: string): Boolean;
begin
  Text := AValue;
  Result := True;
end;

constructor TCustomEdit.Create(AOwner: TComponent);
begin
  FAlive := TAsync.NewAliveToken;
  inherited Create(AOwner);

  ControlStyle := ControlStyle + [csOpaque];
  TabStop := True;
  Width := 200;
  Height := ControlHeightFor(csMedium, ControlPPI);
  FCaret := 0;
  FSelAnchor := -1;
  FScrollX := 0;
  FCaretOn := True;
  GiveFontSize(CEditFontSize);
  BaseFontSize := Font.Size;   // 조상이 씨앗한 9 를 10 으로 갱신
  FStandalone := True;
  FBorderLine := blsSolid;
  FLineBefore := blsSolid;
  FMaxLength := 0;
  FPasswordChar := #0;
  FUndoStack := TList<TEditUndoRec>.Create;
  FRedoStack := TList<TEditUndoRec>.Create;
  FLastUndoCaretAfter := -1;
  FHideSelection := True;
  FShowClearButton := True;
  FImeMode := imDontCare;
  FAutoPopupMenu := True;
  FAutoSelect := True;

  { 가상 키보드 — 기본은 쓰지 않는다(기존 동작 유지). }
  FKeyboardMode := ekmNone;
  FKeyboardWidth := 0;
  FKeyboardHeight := 0;
end;

destructor TCustomEdit.Destroy;
begin
  FAlive.Alive := False;

  // 소유 객체를 inherited Destroy 이전에 해제: inherited 중 메시지 디스패치나 TAsync
  // 콜백이 이미 해제된 스택에 접근하는 use-after-free 방지
  FreeAndNil(FUndoStack);
  FreeAndNil(FRedoStack);
  FreeAndNil(FBalloon);

  { 포커스를 쥔 채 파괴되는 경우가 있다 — 그때도 컨텍스트는 돌려준다. }
  ImeRestore(WindowHandle, FImeSavedContext);

  inherited Destroy;
end;

procedure TCustomEdit.CreateParams(var AParams: TCreateParams);
begin
  inherited CreateParams(AParams);

  AParams.Style := AParams.Style or WS_TABSTOP;
end;

procedure TCustomEdit.CreateWnd;
begin
  inherited CreateWnd;

  SetTimer(Handle, 1, 500, nil);
end;

procedure TCustomEdit.DestroyWnd;
begin
  KillTimer(Handle, 1);
  HideRequiredWarning;

  { 창이 재생성될 수 있다(부모 변경 등) — 옛 핸들에 붙은 컨텍스트를 먼저 돌려준다. }
  ImeRestore(WindowHandle, FImeSavedContext);

  inherited DestroyWnd;
end;

procedure TCustomEdit.ApplyDensity(ADensity: TDensity);
begin
  inherited;

  var LSize := DensityToSize(ADensity);
  Height := ControlHeightFor(LSize, ControlPPI);

  { 주의: 현재 크기가 라이브러리가 정한 값과 다르면 개발자가 손댄 것이다. 비켜준다. }
  if Font.Size <> BaseFontSize then
  begin
    Exit;
  end;

  { compact 는 caption(12px=9pt), 나머지는 body(14px=10pt). 되돌릴 수도 있어야 하므로
    normal/relaxed 에서도 대입한다 — 기준값을 같이 갱신하므로 불변식은 유지된다. }
  var LScale := tsBody;
  if LSize = csSmall then
  begin
    LScale := tsCaption;
  end;

  { 토큰은 px, VCL Font.Size 는 pt. 96DPI 기준으로 환산한다(DPI 스케일은 VCL 몫). }
  { 주의: 줌만 곱한다 — pt→px 는 캔버스가 PPI 로 하므로 DPI 를 여기서 또 곱하면 두 배다.
    이 곱을 빠뜨리면 ApplyDensity 가 줌으로 커진 글꼴을 <b>원래 크기로 되돌린다</b>. }
  var LPt := Round(MulDiv(TypeScaleSize(LScale, 96), 72, 96) * ZoomFactor);

  { 주의: <b>디자인 중 전역 기본 밀도로는 글자를 바꾸지 않는다.</b> .dfm 으로 읽은 에디트는 전역 밀도를
    적용받지 않아(UpdateDensity) 생성자 크기로 뜬다 — 놓을 때만 줄이면 디자이너에서 9pt 로 보이던 것이
    다시 열면 10pt 가 되고, 그때부터 저장할 때마다 글꼴이 .dfm 에 박힌다. 밀도를 지정했으면 읽을 때도
    같은 길(Loaded)로 재현되므로 따른다. 지정을 거둘 때도 이 길로 와서 생성자 크기로 돌아간다. }
  if (csDesigning in ComponentState) and not DensityExplicit then
  begin
    LPt := Round(CEditFontSize * ZoomFactor);
  end;

  if Font.Size <> LPt then
  begin
    GiveFontSize(LPt);
    AdoptFontSizeAsDefault;
  end;
end;

function TCustomEdit.IsTextStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, Text = '');
end;

procedure TCustomEdit.AfterConstruction;
begin
  inherited;

  FDefaultPlaceholder := FPlaceholder;
end;

function TCustomEdit.IsPlaceholderStored: Boolean;
begin
  if FLangKey <> '' then
  begin
    Exit(csAncestor in ComponentState);
  end;

  Result := StoredUnlessDefault(Self, FPlaceholder = FDefaultPlaceholder);
end;

procedure TCustomEdit.ApplyLanguage;
begin
  inherited;
  if FLangKey <> '' then
  begin
    SetPlaceholder(SLang(FLangKey));
  end;
end;

procedure TCustomEdit.DoEnter;
begin
  KeepEdit;

  inherited;

  FCaretOn := True;
  Invalidate;
  { 주의: 미루지 않고 <b>여기서</b> 고른다 — SetFocus 뒤에 캐럿을 옮기거나 글자를 넣는 코드가 이긴다.
    마우스로 들어온 경우는 이어지는 MouseDown 이 선택을 풀고 누른 자리에 캐럿을 세운다(델파이와 같다). }
  if FAutoSelect then
  begin
    SelectAll;
  end;

  { 주의: 모달을 <b>지금</b> 띄우면 안 된다. 여기는 아직 포커스 전환 처리 중이라, 그 안에서
    다른 창을 모달로 띄우면 포커스가 어디로 갈지 VCL 이 보증하지 못한다.
    전환이 끝난 뒤로 미룬다. FKeyboardShowing 가드가 재진입(닫으면 포커스가 돌아와
    다시 열리는 것)을 막는다. }
  if (FKeyboardMode = ekmFocus) and (not IsReadOnly) and Enabled and (not FKeyboardShowing) then
  begin
    { 주의: 같은 유닛의 바로 위(761)는 PostAlive 를 쓰는데 여기만 Post 였다 — 가드를
      마련해 두고 <b>한 호출부에서 빠뜨린</b> 모양이다. 여기는 <b>포커스가 떠나는 길</b>이라
      예약과 실행 사이에 편집기가 사라지는 일이 실제로 일어난다(탭으로 옮기다 대화상자가
      닫히면 해제된 뒤에 이 코드가 돈다). 그때 Focused 를 읽는 순간 AV 다. }
    TAsync.PostAlive(FAlive,
      procedure
      begin
        if Focused and (FKeyboardMode = ekmFocus) then
        begin
          ShowKeyboard;
        end;
      end);
  end;
end;

procedure TCustomEdit.DoExit;
begin
  inherited;

  // Logical focus has already moved. Keep the visible composition in this edit before releasing the IME.
  CommitVisibleComposition;

  { 주의: 떼어낸 입력 컨텍스트를 반드시 돌려준다 — 안 그러면 이 창이 다시 쓰일 때
    입력기가 영영 죽어 있다(Vcl.Ime 의 remarks 참조). }
  ImeRestore(WindowHandle, FImeSavedContext);

  FMouseSel := False;
  FRefused := False;

  { 주의: <b>떠날 때 앞으로 되돌린다</b> — 윈도 표준 <c>TEdit</c> 이 그렇게 한다.
    긴 경로를 편집하다 다른 칸으로 옮기면 <b>끝만 보이는 칸</b>이 남아,
    목록을 훑을 때 어느 것이 무엇인지 알 수 없다. }
  FScrollX := 0;

  { 주의: <b>앞뒤 공백은 <u>여기서</u> 다듬는다</b> — 치는 도중에 손대면 커서가 튀고, 공백을
    넣고 다음 글자를 치려던 입력을 가로챈다. 떠날 때 한 번이면 충분하다.
    주의: <b>바뀐 때만 쓴다</b>: 무조건 <c>Text :=</c> 하면 포커스를 옮길 때마다 <c>OnChange</c> 가
      헛되이 울고, 그 핸들러가 「고쳐졌다」 표시를 켜는 앱에서는 <b>건드리지도 않은 문서가
      수정됨이 된다</b>. }
  TrimText;

  Invalidate;
  { 필수 입력 검증은 포커스 이탈에서 하지 않는다 — 취소/X/ESC 로 닫을 때도 오발동하기 때문.
    검증은 제출(확인) 시점에 ShowRequiredWarning 을 명시 호출해 수행한다. 빈 필수 표시는 테두리색으로. }
end;

function TCustomEdit.FinishEdit: Boolean;
begin
  { 조합 중인 글자는 아직 Text 에 없다. 두면 이름의 마지막 글자가 빠진 값이 들어간다 }
  CommitVisibleComposition;

  { 손대지 않은 칸의 공백까지 다듬으면 툴바를 눌렀을 뿐인데 레코드가 편집 상태가 된다 }
  if FBeforeKept or not Vcl.Base.Controls.FinishingInPlace then
  begin
    TrimText;
  end;

  Result := inherited FinishEdit;
end;

procedure TCustomEdit.RememberBefore;
begin
  if not FBeforeKept then
  begin
    FBeforeKept := True;
    FBeforeText := FText;
    FBeforeModified := FModified;
  end;
end;

procedure TCustomEdit.KeepEdit;
begin
  FBeforeKept := False;
end;

procedure TCustomEdit.BeginUserChange;
begin
  RememberBefore;
  Inc(FUserChanges);
end;

procedure TCustomEdit.EndUserChange;
begin
  Dec(FUserChanges);
end;

function TCustomEdit.UndoEdit: Boolean;
begin
  if not FBeforeKept or IsReadOnly or (FText = FBeforeText) then
  begin
    Exit(inherited UndoEdit);
  end;

  Result := True;
  var LModified := FBeforeModified;
  ReplaceTextByUser(FBeforeText);
  FModified := LModified;
  SelectAll;
end;

function TCustomEdit.TellWayBack(const AHint: string): Boolean;
begin
  var LReason := FRuleError;
  if LReason = '' then
  begin
    InputUnread(LReason);
  end;

  Result := (LReason <> '') and HandleAllocated;
  if Result then
  begin
    ShowWarning(LReason + ' ' + AHint, CReasonTime);
  end;
end;

function TCustomEdit.ArrowsLeave: Boolean;
begin
  Result := not IsMultiLine;
end;

function TCustomEdit.GivesKeyBack(AKey: Word): Boolean;
begin
  Result := not IsMultiLine and (((AKey = VK_RETURN) and (eskReturn in FSpecialKeys)) or
    ((AKey = VK_ESCAPE) and (eskEscape in FSpecialKeys)));
end;

procedure TCustomEdit.TrimText;
begin
  if FTrim <> etrNone then
  begin
    var LText := Text;
    var LNew := LText;

    case FTrim of
      etrLeft:
        begin
          LNew := LText.TrimLeft;
        end;

      etrRight:
        begin
          LNew := LText.TrimRight;
        end;

      etrAll:
        begin
          LNew := LText.Trim;
        end;
    end;

    { 주의: Text 대입은 DoChange 를 거치지 않고 수정 표시와 실행 취소를 지운다 — 그 길로 다듬으면 바인딩된 값은
      공백이 붙은 채 남고, 「저장할까요?」 를 묻지 않으며, Ctrl+Z 도 비어 있다. 사용자의 입력을 다듬는 것이므로
      사용자 편집과 같은 길로 바꾼다. }
    if LNew <> LText then
    begin
      ReplaceTextByUser(LNew);
    end;
  end;
end;

procedure TCustomEdit.ShowRequiredWarning;
begin
  ShowWarning(SLangDef('input.required', '필수 입력 항목입니다.'), 1800);
end;

procedure TCustomEdit.ShowWarning(const AText: string; AMilliseconds: Integer);
var
  LTopLeft: TPoint;
  LScreenRect: TRect;
begin
  if FBalloon = nil then
  begin
    FBalloon := TBalloonTip.Create;
  end;

  { 컨트롤 클라이언트 영역을 스크린 좌표 사각형으로 변환 — 말풍선 꼭지점이
    컨트롤 하단 중앙을 가리키도록 앵커로 사용한다. }
  LTopLeft := ClientToScreen(Point(0, 0));
  LScreenRect := Rect(LTopLeft.X, LTopLeft.Y, LTopLeft.X + Width, LTopLeft.Y + Height);
  { 말풍선이 자체 타이머로 자동으로 사라짐 — 포커스/입력 흐름에 영향 없음 }
  FBalloon.Show(LScreenRect, AText, AMilliseconds);
end;

procedure TCustomEdit.HideRequiredWarning;
begin
  if FBalloon <> nil then
  begin
    FBalloon.Hide;
  end;
end;

function TCustomEdit.GetEditContentRect: TRect;
begin
  // 좌우 여백은 밀도를 따른다(ControlPadding 은 이미 device px 를 반환하므로 다시 스케일하지 않는다).
  // embedded(그리드 셀 등) 모드는 셀 렌더와 맞추기 위해 좁은 패딩(논리 4px) 유지.
  var LPad := ControlPadding(DensityToSize(ResolvedDensity), CurrentPPI);
  if not FStandalone then
  begin
    LPad := MulDiv(4, CurrentPPI, 96);
  end;

  var LClearW := MulDiv(CClearBtnW, CurrentPPI, 96);
  { 주의: LeftMargin·RightMargin 은 .dfm 에 저장되는 96DPI 논리값이다 — VCL 이 올려 주지 않으므로 여기서 올린다. }
  var LPadLeft := LPad;
  var LPadRight := LPad;
  if FStandalone then
  begin
    { 스타일시트의 padding 좌우 — 위아래는 글이 세로 가운데에 놓이므로 쓰지 않는다 }
    var LSheet := ResolvedStyle(ssNormal);
    if LSheet.PadLeft >= 0 then
      LPadLeft := MulDiv(LSheet.PadLeft, CurrentPPI, 96);
    if LSheet.PadRight >= 0 then
      LPadRight := MulDiv(LSheet.PadRight, CurrentPPI, 96);
  end;

  Result := Rect(LPadLeft + MulDiv(FLeftMargin, CurrentPPI, 96), 0,
    Width - LPadRight - MulDiv(FRightMargin, CurrentPPI, 96) - RightReservedWidth, Height);

  { the search icon's room at the left: the text starts after it }
  if FSearchIcon then
  begin
    Result.Left := SearchIconRect.Right + MulDiv(6, CurrentPPI, 96) + MulDiv(FLeftMargin, CurrentPPI, 96);
  end;

  // 지우기 버튼이 차지한 쪽에서 콘텐츠 영역을 줄인다(버튼 위로 텍스트가 흐르지 않도록).
  if CanShowClearButton then
  begin
    if ClearButtonOnLeft then
    begin
      Inc(Result.Left, LClearW);
    end
    else
    begin
      Dec(Result.Right, LClearW);
    end;
  end;

  { 키보드 버튼도 같은 이유로 자기 몫을 가져간다. 지우기 버튼과 <b>겹치지 않게</b>
    항상 그 왼쪽이다(KeyboardButtonRect 참조). }
  Dec(Result.Right, KeyboardButtonWidth);
end;

function TCustomEdit.FrameBorderWidth: Single;
begin
  Result := 0;
  if not FStandalone then
  begin
    Exit;
  end;

  { 상태 산정은 Paint 와 같은 순서다 — 비활성 > 포커스 > 일반. }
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

  { 테마 스타일이 두께를 명시하면 그 값, 아니면 상태별 표준 두께(Vcl.InputStyle)를 쓴다.
    주의: 색은 hover 로 섞이지만 두께는 섞지 않으므로 여기서 hover 보정은 필요 없다. }
  var LVisual := ResolveInputVisual(
    InputStateOf(Enabled, Focused, FMouseInside), FRequired);

  Result := PickFloat(ResolvedStyle(LState).BorderWidth,
    LVisual.BorderWidth * CurrentPPI / 96);
end;

function TCustomEdit.IsDefaultColor(AValue: TColor): Boolean;
begin
  Result := inherited IsDefaultColor(AValue) or (AValue = clWindow);
end;

function TCustomEdit.PaintsChosenText: Boolean;
begin
  { ApplyOwnColors 가 한다 }
  Result := False;
end;

procedure TCustomEdit.ApplyOwnColors(AState: TControlStyleState; var AStyle: TResolvedStyle);
begin
  { 다른 컨트롤 안에 든 편집 칸(값 목록·검색 상자)의 색은 그 컨트롤의 CSS·테마가 정한다. }
  if not FStandalone then
  begin
    Exit;
  end;

  var LOwnColor: TColor;
  var LOwnBg := ChosenBackground(AState, LOwnColor);
  if LOwnBg then
  begin
    AStyle.Bg := LOwnColor;
  end;

  if ChosenTextColor(AState, LOwnColor) then
  begin
    AStyle.Fg := LOwnColor;
  end
  else
  if LOwnBg then
  begin
    KeepTextReadable(AStyle, AStyle.Bg);
  end;
end;

function TCustomEdit.FrameInset: Integer;
begin
  { 주의: 지금 그려지는 두께를 그대로 쓴다. ssNormal 의 두께(1px)로 고정하면
    포커스로 테두리가 2px 이 될 때 버튼 배경이 그 1px 을 덮는다(고DPI 에서도 같다 —
    1.5px 테두리에 인셋 1px). }
  Result := Ceil(FrameBorderWidth);
end;

function TCustomEdit.FrameRadius: Integer;
begin
  Result := 0;
  if not FStandalone then
  begin
    Exit;
  end;

  // 전역 설정(radius.md)을 따른다 — 테두리·버튼 모서리 일관 (device px)
  Result := ControlRadius(ResolvedStyle(ssNormal).Radius, CurrentPPI);
end;

function TCustomEdit.ContentRect: TRect;
begin
  Result := GetEditContentRect;
end;

function TCustomEdit.TestContentRect: TRect;
begin
  Result := GetEditContentRect;
end;

function TCustomEdit.TestTextLeft: Single;
begin
  Result := TextLeft;
end;

function TCustomEdit.ShownText: string;
begin
  if FPasswordChar <> #0 then
  begin
    Result := StringOfChar(FPasswordChar, Length(FText));
  end
  else
  begin
    Result := FText;
  end;
end;

function TCustomEdit.DisplayText: string;
begin
  var LShown := ShownText;
  { 고칠 수 없는 칸에는 조합하는 글자가 들어가지 않는다 }
  if (FImeComp = '') or IsReadOnly then
  begin
    Result := LShown;
  end
  else
  begin
    Result := Copy(LShown, 1, FCaret) + FImeComp + Copy(LShown, FCaret + 1, MaxInt);
  end;
end;

function TCustomEdit.DisplayCaret: Integer;
begin
  Result := FCaret + (if IsReadOnly then 0 else Length(FImeComp));
end;

function TCustomEdit.MeasureUpTo(const AStr: string; ACount: Integer): Single;
begin
  if (D2D = nil) or (ACount <= 0) then
  begin
    Result := 0;
    Exit;
  end;

  { 주의: DirectWrite 에 "이 위치의 X 가 어디냐"고 묻는다 — 문자열을 잘라
    <c>TextWidth(Copy(AStr, 1, ACount))</c> 로 재면 세 가지가 틀린다.
      ① <b>커닝이 경계에서 끊긴다</b> — 부분의 합이 전체와 다르다(비례 글꼴에서 캐럿이 밀린다).
      ② <b>글자 묶음을 반으로 가른다</b> — 이모지(서로게이트 페어)·결합 문자·합자의
         중간에서 잘라 재면 실제 글리프 경계와 맞지 않는다.
      ③ 호출마다 잘린 문자열로 레이아웃을 새로 만든다(캐럿이 움직일 때마다).
    <c>HitTestTextPosition</c> 은 <b>온전한 문자열 하나</b>의 레이아웃에 묻는 것이라 셋 다 없다.
    주의: 덤으로 <c>PosAtX</c>(X→위치)와 <b>같은 레이아웃</b>을 쓰게 되어 두 방향이 서로 맞는다 —
    한쪽만 히트테스트를 쓰면 왕복이 어긋날 수 있다. }
  { 주의: 계산은 캔버스에 있다 — 메모·뷰어와 같은 구현을 쓰게 두는 것이 요점이다.
    여기서 따로 재면 같은 문자열의 캐럿이 컨트롤마다 다른 자리에 선다. }
  Result := D2D.TextPrefixWidth(AStr, ACount);
end;

procedure TCustomEdit.DrawShownText(const AText: string; AX, AY: Single; const AColor: TColorArgb);
begin
  D2D.DrawText(AText, AX, AY, AColor);
end;

function TCustomEdit.PrevCaretPos(APos: Integer): Integer;
begin
  { 판정은 Vcl.Controls 의 공용 함수에 둔다 — 같은 규칙을 Vcl.Memo 도 쓴다(두 벌 금지). }
  Result := PrevTextPos(FText, APos);
end;

function TCustomEdit.NextCaretPos(APos: Integer): Integer;
begin
  Result := NextTextPos(FText, APos);
end;

function TCustomEdit.EffectiveAlignment: TAlignment;
begin
  { text-align: 속성(Alignment)을 정하지 않았을 때(기본 왼쪽)만 스타일시트가 이긴다 }
  Result := FAlignment;
  if FAlignment <> taLeftJustify then
  begin
    Exit;
  end;

  case ResolvedStyle(ssNormal).TextAlign of
    1: Result := taCenter;
    2: Result := taRightJustify;
  end;
end;

function TCustomEdit.TextLeft: Single;
begin
  var LCR := GetEditContentRect;
  var LAlign := EffectiveAlignment;
  // 좌정렬: 기존 식 그대로(회귀 0)
  if LAlign = taLeftJustify then
  begin
    Result := LCR.Left - FScrollX;
    Exit;
  end;

  var LVisW := Single(LCR.Width);
  // 전체 텍스트 폭 측정
  var LTotalW := MeasureUpTo(ShownText, Length(ShownText));
  // 긴 텍스트(폭 초과)이면 좌정렬과 동일하게 동작(스크롤로 캐럿 추적)
  if LTotalW > LVisW then
  begin
    Result := LCR.Left - FScrollX;
    Exit;
  end;

  if LAlign = taRightJustify then
  begin
    Result := LCR.Right - LTotalW - FScrollX;
  end
  else
  begin
    // taCenter
    Result := LCR.Left + (LVisW - LTotalW) / 2 - FScrollX;
  end;
end;

function TCustomEdit.PosAtX(X: Single): Integer;
begin
  var LShown := ShownText;
  var LLen := Length(LShown);
  var LTarget := X - TextLeft;   // 텍스트 시작 기준
  Result := LLen;

  if (LLen = 0) or (LTarget <= 0) then
  begin
    Result := 0;
    Exit;
  end;

  { DirectWrite 히트테스트 한 번으로 구한다 — 문자마다 MeasureUpTo 를 두 번씩 부르면
    O(n) 레이아웃 생성 + O(n²) 문자열 복사가 난다. 반환값은 0-based 삽입 위치이고
    trailing 보정이 이미 되어 있다(호출자가 다시 더하면 안 됨) — PosAtX 규약과 동일. }
  if D2D <> nil then
  begin
    Result := EnsureRange(D2D.ColumnFromX(LShown, LTarget), 0, LLen);
    Exit;
  end;

  // D2D 미준비(첫 페인트 전 등) — 접두 측정 폴백
  for var I := 0 to LLen - 1 do
  begin
    var Lw1 := MeasureUpTo(LShown, I);
    var Lw2 := MeasureUpTo(LShown, I + 1);
    if LTarget < (Lw1 + Lw2) / 2 then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

function TCustomEdit.SelLo: Integer;
begin
  if FSelAnchor < 0 then
  begin
    Result := FCaret;
  end
  else
  begin
    Result := System.Math.Min(FSelAnchor, FCaret);
  end;
end;

function TCustomEdit.SelHi: Integer;
begin
  if FSelAnchor < 0 then
  begin
    Result := FCaret;
  end
  else
  begin
    Result := System.Math.Max(FSelAnchor, FCaret);
  end;
end;

function TCustomEdit.HasSel: Boolean;
begin
  Result := (FSelAnchor >= 0) and (FSelAnchor <> FCaret);
end;

procedure TCustomEdit.Deselect;
begin
  FSelAnchor := -1;
end;

{ ---- Win32 에디트의 메시지 ---- }

{ 마지막 자리다 — 자손이 선언한 message 메서드가 먼저이고, 거기서 inherited 로 넘긴 것이 여기로 온다 }
procedure TCustomEdit.DefaultHandler(var AMessage);
begin
  if not HandleEditMessage(Self, TMessage(AMessage)) then
    inherited DefaultHandler(AMessage);
end;

{ 가린 값은 다른 스레드·프로세스가 보낸 메시지에는 내주지 않는다. }
function TCustomEdit.MessageText: string;
begin
  Result := if (FPasswordChar <> #0) and InSendMessage then '' else Text;
end;

{ Win32 는 글을 바꾸면 알리고(EN_CHANGE), 바뀜 표시는 내린다. }
procedure TCustomEdit.SetMessageText(const AValue: string);
begin
  if FText = ShownTextOf(AValue) then
    Exit;
  AssignText(AValue);
  DoChange;
  FModified := False;
end;

procedure TCustomEdit.SelectRange(AStart, AEnd: Integer);
begin
  var LPrevStart := GetSelStart;
  var LPrevLen := GetSelLength;
  FCaret := EnsureRange(AEnd, 0, Length(FText));
  FSelAnchor := EnsureRange(AStart, 0, Length(FText));
  if FSelAnchor = FCaret then
    Deselect;
  FCaretOn := True;
  EnsureCaretVisible;
  Invalidate;
  if (GetSelStart <> LPrevStart) or (GetSelLength <> LPrevLen) then
    DoSelect;
end;

{ 읽기 전용은 사람의 입력만 막는다 — 프로그램은 SelText·EM_REPLACESEL 로 바꿀 수 있다(Win32 와 같다). }
procedure TCustomEdit.ReplaceSelection(const AText: string);
begin
  var LOuter := FByProgram;
  FByProgram := True;
  try
    { 앞서 친 글자와 한 단계로 합쳐지지 않게 }
    FLastUndoWasSingleChar := False;
    if AText = '' then
      EditDelete
    else
      InsertText(AText);
    FLastUndoWasSingleChar := False;
  finally
    FByProgram := LOuter;
  end;
end;

procedure TCustomEdit.SetSelText(const AValue: string);
begin
  ReplaceSelection(AValue);
end;

procedure TCustomEdit.ClearSelection;
begin
  EditDelete;
end;

function TCustomEdit.GetPasswordChar: Char;
begin
  Result := FPasswordChar;
end;

function TCustomEdit.GetModified: Boolean;
begin
  Result := FModified;
end;

procedure TCustomEdit.SetModified(AValue: Boolean);
begin
  FModified := AValue;
end;

function TCustomEdit.GetMaxLength: Integer;
begin
  Result := FMaxLength;
end;

procedure TCustomEdit.SetMaxLength(AValue: Integer);
begin
  FMaxLength := AValue;
end;

function TCustomEdit.GetTextHint: string;
begin
  Result := FPlaceholder;
end;

procedure TCustomEdit.SetTextHint(const AValue: string);
begin
  SetPlaceholder(AValue);
end;

function TCustomEdit.GetMargins: TPoint;
begin
  Result := Point(MulDiv(FLeftMargin, CurrentPPI, 96), MulDiv(FRightMargin, CurrentPPI, 96));
end;

procedure TCustomEdit.SetMargins(ALeft, ARight: Integer);
begin
  LeftMargin := MulDiv(ALeft, 96, CurrentPPI);
  RightMargin := MulDiv(ARight, 96, CurrentPPI);
end;

function TCustomEdit.GetSelTextBuf(ABuffer: PChar; ABufSize: Integer): Integer;
begin
  if ABufSize <= 0 then
    Exit(0);
  var LChosen := Copy(SelText, 1, ABufSize - 1);
  Result := Length(LChosen);
  if Result > 0 then
    Move(PChar(LChosen)^, ABuffer^, Result * SizeOf(Char));
  ABuffer[Result] := #0;
end;

procedure TCustomEdit.SetSelTextBuf(ABuffer: PChar);
begin
  ReplaceSelection(string(ABuffer));
end;

function TCustomEdit.IsMultiLine: Boolean;
begin
  Result := False;
end;

function TCustomEdit.RowCount: Integer;
begin
  Result := 1;
end;

function TCustomEdit.RowStart(ARow: Integer): Integer;
begin
  Result := 0;
end;

function TCustomEdit.RowLength(ARow: Integer): Integer;
begin
  Result := Length(FText);
end;

function TCustomEdit.RowOfOffset(AOffset: Integer): Integer;
begin
  Result := 0;
end;

function TCustomEdit.FirstVisible: Integer;
begin
  Result := if FScrollX <= 0 then 0 else PointToOffset(GetEditContentRect.TopLeft);
end;

procedure TCustomEdit.ScrollRows(AColumns, ARows: Integer);
begin
  { 한 줄이다 }
end;

function TCustomEdit.RowsInView: Integer;
begin
  Result := 1;
end;

procedure TCustomEdit.ScrollCaretIntoView;
begin
  EnsureCaretVisible;
  Invalidate;
end;

procedure TCustomEdit.PrepareMeasuring;
begin
  InitD2D;
  if D2D <> nil then
    D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
end;

function TCustomEdit.OffsetToPoint(AOffset: Integer): TPoint;
begin
  PrepareMeasuring;
  Result := Point(Round(TextLeft + MeasureUpTo(ShownText, AOffset)), (Height - TextLineHeight) div 2);
end;

function TCustomEdit.PointToOffset(const APoint: TPoint): Integer;
begin
  PrepareMeasuring;
  Result := EnsureRange(PosAtX(APoint.X), 0, Length(FText));
end;

function TCustomEdit.TextArea: TRect;
begin
  Result := GetEditContentRect;
end;

function TCustomEdit.GetTextValue: string;
begin
  Result := FText;
end;

function TCustomEdit.ShownTextOf(const AValue: string): string;
begin
  Result := AValue;
end;

function TCustomEdit.TypingEnd: Integer;
begin
  Result := Length(FText);
end;

procedure TCustomEdit.DeleteSelection;
begin
  if not HasSel then
  begin
    Exit;
  end;

  var LLo := SelLo;
  var LHi := SelHi;
  Delete(FText, LLo + 1, LHi - LLo);
  FCaret := LLo;
  Deselect;
end;

procedure TCustomEdit.InsertStr(const AStr: string);
begin
  if IsReadOnly or (AStr = '') then
  begin
    Exit;
  end;

  // 꽉 찬 칸에 선택도 없으면 들어갈 자리가 없다 — 빈 실행 취소 단계를 쌓지 않는다.
  if (FMaxLength > 0) and not HasSel and (Length(FText) >= FMaxLength) then
  begin
    Exit;
  end;

  { 선택을 바꿔 쓰는 입력은 앞의 한 글자 입력과 합치지 않는다 — 합치면 그 중간 상태로 되돌릴 수 없다. }
  if HasSel then
  begin
    PushUndo(0);
    DeleteSelection;
  end
  else
  begin
    PushUndo(Length(AStr));
  end;

  var LStr := AStr;
  // 한 줄 에디터: 개행 제거
  LStr := StringReplace(LStr, #13#10, ' ', [rfReplaceAll]);
  LStr := StringReplace(LStr, #10, ' ', [rfReplaceAll]);
  LStr := StringReplace(LStr, #13, ' ', [rfReplaceAll]);
  if FMaxLength > 0 then
  begin
    var LRoom := FMaxLength - Length(FText);
    if LRoom <= 0 then
    begin
      Exit;
    end;

    if Length(LStr) > LRoom then
    begin
      LStr := Copy(LStr, 1, LRoom);

      // 이모지 같은 두 단위 글자의 앞 반쪽에서 잘렸으면 그 반쪽도 뺀다 — 짝 없는 반쪽은 깨진 글자다.
      if (LStr <> '') and (LStr[Length(LStr)] >= #$D800) and (LStr[Length(LStr)] <= #$DBFF) then
      begin
        SetLength(LStr, Length(LStr) - 1);
      end;
    end;
  end;

  Insert(LStr, FText, FCaret + 1);
  Inc(FCaret, Length(LStr));
  Deselect;
  EnsureCaretVisible;
  DoChange;
  Invalidate;
end;

function TCustomEdit.ProcessChar(var AChar: Char; APos: Integer): Boolean;
begin
  if FNumbersOnly and not CharInSet(AChar, ['0'..'9']) then
  begin
    Exit(False);
  end;

  case FCharCase of
    ecUpperCase: AChar := UpCase(AChar);
    ecLowerCase: AChar := LowerCase(string(AChar))[1];
  end;

  Result := True;
end;

procedure TCustomEdit.InsertText(const AStr: string);
begin
  if IsReadOnly then
  begin
    Exit;
  end;

  var LBuf := '';
  for var I := 1 to Length(AStr) do
  begin
    var LCh := AStr[I];
    if ProcessChar(LCh, FCaret + Length(LBuf)) then
    begin
      LBuf := LBuf + LCh;
    end;
  end;

  if LBuf <> '' then
  begin
    InsertStr(LBuf);
  end;
end;

procedure TCustomEdit.MoveCaret(ANew: Integer; AExtend: Boolean);
begin
  var LPrevStart := GetSelStart;
  var LPrevLen := GetSelLength;
  ANew := EnsureRange(ANew, 0, Length(FText));
  if AExtend then
  begin
    if FSelAnchor < 0 then
    begin
      FSelAnchor := FCaret;
    end;
  end
  else
  begin
    Deselect;
  end;

  FCaret := ANew;
  FCaretOn := True;
  EnsureCaretVisible;
  Invalidate;
  if (GetSelStart <> LPrevStart) or (GetSelLength <> LPrevLen) then
  begin
    DoSelect;
  end;
end;

procedure TCustomEdit.EnsureCaretVisible;
begin
  if D2D = nil then
  begin
    Exit;
  end;

  var LDisp := DisplayText;
  var LCaretW := MeasureUpTo(LDisp, DisplayCaret);
  var LVisW := GetEditContentRect.Width;
  // 캐럿이 오른쪽으로 벗어나면 스크롤 증가
  if LCaretW - FScrollX > LVisW then
  begin
    FScrollX := LCaretW - LVisW;
  end;

  // 왼쪽으로 벗어나면 감소
  if LCaretW - FScrollX < 0 then
  begin
    FScrollX := LCaretW;
  end;

  // 전체가 가시폭보다 짧으면 스크롤 불필요
  var LTotal := MeasureUpTo(LDisp, Length(LDisp));
  if LTotal <= LVisW then
  begin
    FScrollX := 0;
  end;

  if FScrollX < 0 then
  begin
    FScrollX := 0;
  end;
end;

procedure TCustomEdit.DoChange;
begin
  FModified := True;
  NotifyChange;
end;

procedure TCustomEdit.NotifyChange;
begin
  { 주의: <b>값이 바뀐 것을 보조기술에 알린다.</b> 글자를 지우거나 붙여넣어도 <b>포커스는
    그대로</b>라, 이것을 보내지 않으면 스크린리더는 아무 일도 없었다고 여긴다.
    에이전트도 자기가 넣은 값이 들어갔는지 확인할 방법이 없다.
    주의: <b>여기가 텍스트 변경의 단일 관문</b>이라 에디트 패밀리 전체가 한 번에 얻는다.
    주의: <see cref="UIAValue"/> 를 쓰는 것이 요점 — <c>TPasswordEdit</c> 처럼 값을
    가려야 하는 파생이 그것을 재정의해 두었으므로 <b>가린 값이 그대로 반영된다</b>.
    Text 를 직접 보내면 비밀번호가 새어 나간다. }
  var LValue := UIAValue;
  if FUIAValueLast <> LValue then
  begin
    NotifyUIAProperty(UIA_ValueValuePropertyId, FUIAValueLast, LValue);
    FUIAValueLast := LValue;
  end;

  Change;
end;

procedure TCustomEdit.Change;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TCustomEdit.DoSelect;
begin
  if Assigned(FOnSelect) then
  begin
    FOnSelect(Self);
  end;
end;

procedure TCustomEdit.SelectAll;
begin
  FSelAnchor := 0;
  FCaret := Length(FText);
  EnsureCaretVisible;
  Invalidate;
  DoSelect;
end;

procedure TCustomEdit.CopyToClipboard;
begin
  if HasSel and (FPasswordChar = #0) then
  begin
    Clipboard.AsText := ClipboardText;
  end;
end;

function TCustomEdit.ClipboardText: string;
begin
  Result := Copy(FText, SelLo + 1, SelHi - SelLo);
end;

procedure TCustomEdit.AdjustTextColor(AState: TControlStyleState; var AColor: TColor);
begin
end;

procedure TCustomEdit.CutToClipboard;
begin
  if IsReadOnly then
  begin
    Exit;
  end;

  if HasSel and (FPasswordChar = #0) then
  begin
    CopyToClipboard;
    PushUndo(0);
    DeleteSelection;
    EnsureCaretVisible;
    DoChange;
    Invalidate;
  end;
end;

procedure TCustomEdit.PasteFromClipboard;
begin
  if not IsReadOnly and Clipboard.HasFormat(CF_UNICODETEXT) then
  begin
    PasteText(Clipboard.AsText);
  end;
end;

{ 숫자만 받는 칸에 넣을 숫자. 구분 글자를 떼면 다른 수가 되는 글이면 False.
  수로 읽히면 그 수가 소수도 부호도 없을 때만 받는다: 1,234 와 1234.00 은 1234, 1234.50 과 -5 는 아니다. 수로 읽히지
  않으면 번호로 본다: 숫자 사이의 -, 점, 빗금, 괄호, 공백을 뗀다. 짧은 것(12-5, 1.2.5)은 번호인지 알 수 없어 받지 않는다. }
function DigitsOf(const AText: string; out ADigits: string): Boolean;
const
  CShortestCode = 6;    { 우편번호 135-080 }
begin
  ADigits := '';
  var LText := AText.Trim;
  var LPlain := LText <> '';
  for var LChar in LText do
  begin
    if CharInSet(LChar, ['0'..'9']) then
    begin
      ADigits := ADigits + LChar;
    end
    else
    begin
      LPlain := False;
    end;
  end;

  if LPlain then
  begin
    Exit(True);
  end;

  { 1E5 는 수로 읽히지만 여기서는 번호가 아니다 }
  for var LChar in LText do
  begin
    if CharInSet(LChar, ['A'..'Z', 'a'..'z']) then
    begin
      Exit(False);
    end;
  end;

  var LNumber: TDecimal;
  if TDecimal.TryParse(LText, LNumber, FormatSettings) then
  begin
    Result := (LNumber.Decimals = 0) and not LNumber.IsNegative;
    ADigits := LNumber.ToText(0, '.');

    Exit;
  end;

  if (Length(ADigits) < CShortestCode) or not CharInSet(LText[Length(LText)], ['0'..'9']) or
    not CharInSet(LText[1], ['0'..'9', '(']) then
  begin
    Exit(False);
  end;

  for var LChar in LText do
  begin
    if not CharInSet(LChar, ['0'..'9', '-', '.', '/', '(', ')', ' ', #$A0]) then
    begin
      Exit(False);
    end;
  end;

  { 점 하나는 소수점이다 — 다른 구분 글자와 섞여 있어도 }
  Result := LText.CountChar('.') <> 1;
end;

procedure TCustomEdit.PasteText(const AText: string);
begin
  if not FNumbersOnly or IsReadOnly or (AText.Trim = '') then
  begin
    InsertText(AText);

    Exit;
  end;

  var LDigits: string;
  if not DigitsOf(AText, LDigits) then
  begin
    TellReason(SLangDef('input.rule.digits', '숫자만 입력하십시오.'));

    Exit;
  end;

  { 넘친 숫자를 버리면 다른 번호가 된다 }
  if (FMaxLength > 0) and (Length(FText) - Abs(GetSelLength) + Length(LDigits) > FMaxLength) then
  begin
    TellReason(Format(SLangDef('input.digits', '숫자는 %d자리까지 입력하십시오.'), [FMaxLength]));

    Exit;
  end;

  InsertText(LDigits);
end;

function TCustomEdit.RefuseTyped(AChar: Char): Boolean;
begin
  Result := False;
  if IsReadOnly then
  begin
    Exit;
  end;

  if CharInSet(AChar, ['0'..'9']) then
  begin
    { 1234.50 을 1234 로도 123450 으로도 만들지 않는다 — 소수점을 친 자리에서 멈춘다 }
    Result := FRefused and (FText = FRefusedText) and (FCaret = FRefusedCaret);
    FRefused := Result;
    if Result then
    begin
      MessageBeep(MB_ICONWARNING);
    end;

    Exit;
  end;

  var LAtStart := if HasSel then GetSelStart = 0 else FCaret = 0;
  var LPoint := (AChar = '.') or (AChar = FormatSettings.DecimalSeparator);
  if (LPoint and not LAtStart) or (LAtStart and (AChar = '-')) then
  begin
    FRefused := True;
    FRefusedText := FText;
    FRefusedCaret := FCaret;
    TellReason(SLangDef('input.rule.digits', '숫자만 입력하십시오.'));

    Exit(True);
  end;
end;

function TCustomEdit.IsReadOnly: Boolean;
begin
  Result := FReadOnly and not FByProgram;
end;

function TCustomEdit.EditMenuCommands: TEditMenuCommands;
begin
  Result := [];

  if CanUndo and (not IsReadOnly) then
  begin
    Include(Result, emcUndo);
  end;

  { 주의: 암호 칸에서는 복사·잘라내기를 주지 않는다 — 화면에서 가려 놓은 값을 메뉴 한 번으로
    클립보드에 꺼낼 수 있으면 가린 의미가 없다(Win32 에디트도 같은 규칙이다). }
  if HasSel and (FPasswordChar = #0) then
  begin
    Include(Result, emcCopy);

    if not IsReadOnly then
    begin
      Include(Result, emcCut);
    end;
  end;

  { 삭제는 클립보드를 거치지 않으므로 암호 칸에서도 허용한다. }
  if HasSel and (not IsReadOnly) then
  begin
    Include(Result, emcDelete);
  end;

  if (not IsReadOnly) and Clipboard.HasFormat(CF_UNICODETEXT) then
  begin
    Include(Result, emcPaste);
  end;

  if FText <> '' then
  begin
    Include(Result, emcSelectAll);
  end;
end;

procedure TCustomEdit.ExecEditMenuCommand(ACommand: TEditMenuCommand);
begin
  { 메뉴가 떠 있는 동안 포커스를 잃었으므로 되찾는다 — 선택 영역은 포커스가 있어야
    보이고(HideSelection), 사용자는 메뉴를 고른 뒤 이어서 입력하려 한다. }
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
        { 주의: Delete 키가 선택 위에서 하는 일과 <b>똑같은 순서</b>여야 한다 — DeleteSelection
          은 모델만 건드리는 헬퍼라, 여기서 되돌리기 기록과 알림을 빠뜨리면 메뉴로 지운
          것만 되돌릴 수 없는 칸이 된다. }
        if (not IsReadOnly) and HasSel then
        begin
          PushUndo(0);
          DeleteSelection;
          EnsureCaretVisible;
          DoChange;
          Invalidate;
        end;
      end;
    emcSelectAll:
      begin
        SelectAll;
      end;
  end;
end;

procedure TCustomEdit.ShowEditMenu(const AScreenPos: TPoint);
begin
  PopupEditMenu(AScreenPos, EditMenuCommands, ExecEditMenuCommand);
end;

procedure TCustomEdit.WMContextMenu(var AMsg: TWMContextMenu);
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

  { 주의: 키보드(메뉴 키·Shift+F10)로 부르면 좌표가 -1 로 온다. 마우스 위치가 아니라
    <b>편집 영역 왼쪽 아래</b>에 띄운다 — 커서가 있는 곳이 사용자가 보고 있는 곳이다. }
  var LPos := Point(AMsg.XPos, AMsg.YPos);
  if (AMsg.XPos = -1) and (AMsg.YPos = -1) then
  begin
    var LRect := GetEditContentRect;
    LPos := ClientToScreen(Point(LRect.Left, LRect.Bottom));
  end;

  ShowEditMenu(LPos);
  AMsg.Result := 1;
end;

procedure TCustomEdit.DeleteWord(AForward: Boolean);
begin
  if IsReadOnly then
  begin
    Exit;
  end;

  CommitVisibleComposition;
  if not HasSel then
  begin
    // 암호 상자는 낱말 경계를 드러내지 않는다 — 한 글자씩(Windows 도 그렇다)
    var LTarget: Integer;
    if FPasswordChar <> #0 then
    begin
      LTarget := if AForward then NextCaretPos(FCaret) else PrevCaretPos(FCaret);
    end
    else
    begin
      LTarget := if AForward then NextWordStart(FText, FCaret) else PrevWordStart(FText, FCaret);
    end;

    if LTarget = FCaret then
    begin
      Exit;
    end;

    MoveCaret(LTarget, True);
  end;

  PushUndo(0);
  DeleteSelection;
  EnsureCaretVisible;
  DoChange;
  Invalidate;
end;

function TCustomEdit.EditsWithKey(AKey: Word; AShift: TShiftState): Boolean;
begin
  Result := TextEditingKey(AKey, AShift, IsReadOnly, False);
end;

procedure TCustomEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);   // OnKeyDown 발생(호스트가 Enter/Esc 등 처리)

  if FreedInEvent then
  begin
    Exit;
  end;

  // If Windows delivers a normal editing key during composition, work on the text shown at the caret.
  if (Key in [VK_LEFT, VK_RIGHT, VK_HOME, VK_END, VK_DELETE]) and not IsReadOnly then
    CommitVisibleComposition;

  var LExtend := ssShift in Shift;
  { 주의: AltGr 은 Ctrl+Alt 로 온다. Alt 를 빼지 않으면 AltGr+A(ą) 같은 글자가 단축키로도 먹혀,
    전체 선택이 돈 뒤에 그 글자가 내용을 덮는다. }
  if (ssCtrl in Shift) and not (ssAlt in Shift) then
  begin
    case Key of
      Ord('A'):
        begin
          SelectAll;
          Key := 0;
          Exit;
        end;
      Ord('C'):
        begin
          CopyToClipboard;
          Key := 0;
          Exit;
        end;
      Ord('X'):
        begin
          CutToClipboard;
          Key := 0;
          Exit;
        end;
      Ord('V'):
        begin
          PasteFromClipboard;
          Key := 0;
          Exit;
        end;
      Ord('Z'):
        begin
          if ssShift in Shift then
          begin
            Redo;   // Ctrl+Shift+Z
          end
          else
          begin
            Undo;
          end;
          Key := 0;
          Exit;
        end;
      Ord('Y'):
        begin
          Redo;
          Key := 0;
          Exit;
        end;
    end;
  end;

  case Key of
    VK_LEFT:
      begin
        { 코드 유닛이 아니라 <b>글자 묶음</b> 단위로 옮긴다 — 이모지 한가운데에 서지 않는다.
          Ctrl 이면 낱말 단위(암호 상자는 낱말 경계를 드러내지 않으니 한 글자씩). }
        if (ssCtrl in Shift) and (FPasswordChar = #0) then
        begin
          MoveCaret(PrevWordStart(FText, FCaret), LExtend);
        end
        else
        if HasSel and (not LExtend) then
        begin
          MoveCaret(SelLo, False);   // 선택이 있으면 시작으로 접는다
        end
        else
        begin
          MoveCaret(PrevCaretPos(FCaret), LExtend);
        end;
        Key := 0;
      end;
    VK_RIGHT:
      begin
        if (ssCtrl in Shift) and (FPasswordChar = #0) then
        begin
          MoveCaret(NextWordStart(FText, FCaret), LExtend);
        end
        else
        if HasSel and (not LExtend) then
        begin
          MoveCaret(SelHi, False);   // 선택이 있으면 끝으로 접는다
        end
        else
        begin
          MoveCaret(NextCaretPos(FCaret), LExtend);
        end;
        Key := 0;
      end;
    VK_HOME:
      begin
        MoveCaret(0, LExtend);
        Key := 0;
      end;
    VK_END:
      begin
        MoveCaret(Length(FText), LExtend);
        Key := 0;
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
          PasteFromClipboard;
          Key := 0;
        end;
      end;
    VK_DELETE:
      begin
        if IsReadOnly then
        begin
          Exit;
        end;

        if (ssShift in Shift) and not (ssCtrl in Shift) then
        begin
          CutToClipboard;   // Shift+Delete
          Key := 0;
          Exit;
        end;

        if ssCtrl in Shift then
        begin
          DeleteWord(True);   // Ctrl+Delete: 다음 낱말 시작까지
          Key := 0;
          Exit;
        end;

        if HasSel then
        begin
          PushUndo(0);
          DeleteSelection;
        end
        else
        if FCaret < Length(FText) then
        begin
          PushUndo(0);
          { 오른쪽 글자 묶음을 통째로 지운다 — 이모지를 반쪽만 남기지 않는다. }
          Delete(FText, FCaret + 1, NextCaretPos(FCaret) - FCaret);
        end
        else
        begin
          // 지울 것이 없다(맨 끝) — 값이 그대로이니 「바뀌었다」고 알리지 않는다.
          Key := 0;
          Exit;
        end;

        EnsureCaretVisible;
        DoChange;
        Invalidate;
        Key := 0;
      end;
  end;
end;

procedure TCustomEdit.KeyPress(var Key: Char);
begin
  { 주의: 조상을 먼저 부른다 — OnKeyPress 는 거기서 나간다. 빠뜨리면 앱의 처리기가 한 번도 불리지 않는다
    (태그 입력의 구분 문자, 검색 상자의 Enter/Esc 처리가 그렇게 죽어 있었다). 처리기가 글자를 삼키면 #0 이 온다. }
  inherited KeyPress(Key);
  if FreedInEvent then
  begin
    Exit;
  end;

  if Key = #0 then
  begin
    Exit;
  end;

  { Backspace·Esc 를 누르면 다시 친다는 뜻이다 }
  FRefused := FRefused and (Key >= #32);

  if Key = #8 then   // Backspace
  begin
    if not IsReadOnly then
    begin
      CommitVisibleComposition;
      if HasSel then
      begin
        PushUndo(0);
        DeleteSelection;
      end
      else
      if FCaret > 0 then
      begin
        PushUndo(0);
        { 왼쪽 글자 묶음을 통째로 지운다 — <c>Delete(FText, FCaret, 1)</c> + <c>Dec(FCaret)</c> 은
          이모지(UTF-16 2유닛)의 <b>반쪽만</b> 지워 깨진 문자를 남겼다. }
        var LNewPos := PrevCaretPos(FCaret);
        Delete(FText, LNewPos + 1, FCaret - LNewPos);
        FCaret := LNewPos;
      end
      else
      begin
        // 지울 것이 없다(맨 앞) — 값이 그대로이니 「바뀌었다」고 알리지 않는다.
        Key := #0;
        Exit;
      end;

      EnsureCaretVisible;
      DoChange;
      Invalidate;
    end;

    Key := #0;
    Exit;
  end;

  // #127 은 Ctrl+Backspace 가 보내는 제어 문자다 — 앞 낱말 시작까지 지운다.
  if Key = #127 then
  begin
    DeleteWord(False);
    Key := #0;
    Exit;
  end;

  if Key >= #32 then
  begin
    if FNumbersOnly and RefuseTyped(Key) then
    begin
      Key := #0;

      Exit;
    end;

    var LBefore := FText;
    InsertText(Key);
    Key := #0;
    if FAutoTab and (FText <> LBefore) and IsFilled then
    begin
      LeaveFull;
    end;

    Exit;
  end;

  Key := #0;   // 나머지 제어문자는 비프 방지용으로 소거
end;

procedure TCustomEdit.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  AMsg.Result := DLGC_WANTARROWS or DLGC_WANTCHARS;
end;

procedure TCustomEdit.CMWantSpecialKey(var AMsg: TWMKey);
begin
  inherited;

  { 주의: 0 이 아니면 VCL 이 <c>CM_DIALOGKEY</c> 로 넘기는 것을 그만두고 키를 그대로 흘려보낸다
    (<c>TWinControl.CNKeyDown</c>). 그래야 Enter·Esc 가 <c>KeyDown</c> 까지 내려온다. }
  case AMsg.CharCode of
    VK_RETURN:
      begin
        if eskReturn in FSpecialKeys then
        begin
          AMsg.Result := 1;
        end;
      end;

    VK_ESCAPE:
      begin
        if eskEscape in FSpecialKeys then
        begin
          AMsg.Result := 1;
        end;
      end;

    VK_TAB:
      begin
        if eskTab in FSpecialKeys then
        begin
          AMsg.Result := 1;
        end;
      end;
  end;
end;

procedure TCustomEdit.WMSetFocus(var AMsg: TWMSetFocus);
begin
  inherited;

  FCaretOn := True;
  Invalidate;
end;

procedure TCustomEdit.WMKillFocus(var AMsg: TWMKillFocus);
begin
  inherited;

  FMouseSel := False;
  Invalidate;
end;

procedure TCustomEdit.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton in [mbLeft, mbRight]) and not IsReadOnly then
    CommitVisibleComposition;

  if (AButton = mbLeft) and CanShowClearButton then
  begin
    if System.Types.PtInRect(ClearButtonRect, Point(AX, AY)) then
    begin
      Clear;
      Exit;
    end;
  end;

  { 주의: 지우기 버튼보다 <b>뒤에</b> 검사한다 — 두 버튼이 겹치지 않게 잡아 두었지만,
    겹치는 배치로 바뀌더라도 파괴적인 쪽(지우기)이 우선권을 갖는 편이 안전하다. }
  if (AButton = mbLeft) and CanShowKeyboardButton then
  begin
    if System.Types.PtInRect(KeyboardButtonRect, Point(AX, AY)) then
    begin
      ShowKeyboard;
      Exit;
    end;
  end;

  inherited;

  if FreedInEvent then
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
    var LHit := PosAtX(AX);
    if (LHit < SelLo) or (LHit > SelHi) then
    begin
      Deselect;
      FSelAnchor := LHit;
      FCaret := LHit;
      FCaretOn := True;
      EnsureCaretVisible;
      Invalidate;
    end;

    Exit;
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if not Focused then
  begin
    SetFocus;
  end;

  var LPos := PosAtX(AX);
  if ssShift in AShift then
  begin
    MoveCaret(LPos, True);
  end
  else
  begin
    Deselect;
    FSelAnchor := LPos;
    FCaret := LPos;
    FCaretOn := True;
    EnsureCaretVisible;
    Invalidate;
  end;

  FMouseSel := True;
  MouseCapture := True;
end;

procedure TCustomEdit.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  // 지우기(X) 버튼 hover 상태 갱신 — 변경 시에만 재그림
  var LNewHover := CanShowClearButton and System.Types.PtInRect(ClearButtonRect, Point(AX, AY));
  if LNewHover <> FClearHover then
  begin
    FClearHover := LNewHover;
    Invalidate;
  end;

  var LNewKbHover := CanShowKeyboardButton and
    System.Types.PtInRect(KeyboardButtonRect, Point(AX, AY));
  if LNewKbHover <> FKeyboardHover then
  begin
    FKeyboardHover := LNewKbHover;
    Invalidate;
  end;

  if FMouseSel then
  begin
    FCaret := PosAtX(AX);
    EnsureCaretVisible;
    Invalidate;
  end;
end;

procedure TCustomEdit.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  MouseCapture := False;
  FMouseSel := False;

  // 앵커와 캐럿이 같으면 선택 해제(단순 클릭)
  if FSelAnchor = FCaret then
  begin
    Deselect;
  end;
end;

{ 창 없는 컨트롤에는 WM_LBUTTONDBLCLK 이 오지 않고 이 메서드가 불린다. }
procedure TCustomEdit.DoubleClick(X, Y: Single);
begin
  SelectWordAt(PosAtX(X));
  { 두 번째 누름(MouseDown)이 시작한 끌기 — 조금만 움직여도 고른 낱말이 풀린다 }
  FMouseSel := False;

  inherited;
end;

procedure TCustomEdit.SelectWordAt(APos: Integer);
begin
  // 단어 선택 — 같은 종류(공백·낱말·기호)가 이어지는 구간(윈도우 에디트와 같다)
  var LLen := Length(FText);
  if LLen = 0 then
  begin
    Exit;
  end;

  { 암호는 낱말의 경계를 드러내지 않는다 }
  if ShownText <> FText then
  begin
    SelectAll;

    Exit;
  end;

  var LAt := EnsureRange(APos, 0, LLen - 1);
  var LKind := WordCharClass(FText[LAt + 1]);
  var LStart := LAt;
  while (LStart > 0) and (WordCharClass(FText[LStart]) = LKind) do
  begin
    Dec(LStart);
  end;

  var LEnd := LAt + 1;
  while (LEnd < LLen) and (WordCharClass(FText[LEnd + 1]) = LKind) do
  begin
    Inc(LEnd);
  end;

  SelectRange(LStart, LEnd);
end;

procedure TCustomEdit.WMTimer(var AMsg: TWMTimer);
begin
  if Focused then
  begin
    FCaretOn := not FCaretOn;
    Invalidate;
  end;
end;

procedure TCustomEdit.WMSize(var AMsg: TWMSize);
begin
  inherited;

  EnsureCaretVisible;
  Invalidate;
end;

procedure TCustomEdit.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;

  // 마우스가 컨트롤에 들어오면 지우기(X) 버튼 표시 갱신
  if not FMouseInside then
  begin
    FMouseInside := True;
    ChangeVisualState(ssHover);
    Invalidate;
  end;
end;

procedure TCustomEdit.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  // 마우스가 컨트롤을 벗어나면 hover 해제 + 지우기 버튼 표시 갱신(포커스 없으면 숨김)
  if FMouseInside or FClearHover then
  begin
    FMouseInside := False;
    FClearHover := False;
    ChangeVisualState(ssNormal);
    Invalidate;
  end;
end;

procedure TCustomEdit.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  // a flat look keeps its corners square, except where this edit's own style (a border-radius in a style sheet) asks for
  // round ones
  var LSquare := BeginStyledCorners(ResolvedStyle(ssNormal).Radius);
  try
    PaintEditD2D(ACanvas);
  finally
    EndStyledCorners(LSquare);
  end;
end;

procedure TCustomEdit.PaintEditD2D(ACanvas: TD2DCanvas);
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
  ApplyOwnColors(LState, LStyle);

  { 외형 — 코너 반지름은 전역 설정(radius.md)을 따른다(모든 에디터 동일). device px }
  var LRadius := ControlRadius(LStyle.Radius, CurrentPPI);
  { embedded(비-standalone) 모드는 컨테이너를 사각으로 꽉 채운다 — 라운드 없음 }
  if not FStandalone then
  begin
    LRadius := 0;
  end;

  { 상태(보통·호버·포커스·비활성) + 필수 여부 → 색·두께. 규칙은 Vcl.InputStyle 이 소유한다.
    포커스를 두께로 표현하므로 필수 색이 포커스 중에도 유지된다(리뷰 62). }
  var LVisual := ResolveInputVisual(
    InputStateOf(Enabled, Focused, FMouseInside), FRequired);

  { hover 전환 — 색이 서서히 넘어가게 한다. 포커스·비활성 상태는 hover 와 무관하게
    색이 정해지므로 그때는 섞지 않는다(섞으면 포커스 색이 흐려진다). }
  var LHoverT := HoverAlpha;
  if (LHoverT > 0) and (LHoverT < 1) and Enabled and not Focused then
  begin
    var LVisualNormal := ResolveInputVisual(InputStateOf(True, False, False), FRequired);
    var LVisualHover := ResolveInputVisual(InputStateOf(True, False, True), FRequired);

    LVisual.BgColor := BlendPartColor(LVisualNormal.BgColor, LVisualHover.BgColor, LHoverT);
    LVisual.BorderColor := BlendPartColor(LVisualNormal.BorderColor, LVisualHover.BorderColor, LHoverT);
    LVisual.TextColor := BlendPartColor(LVisualNormal.TextColor, LVisualHover.TextColor, LHoverT);
  end;

  { 테두리 두께는 FrameBorderWidth 가 단일 출처다 — 오버레이 인셋(FrameInset)이 같은
    값을 보게 하려는 것이다. 여기서 따로 계산하면 둘이 조용히 어긋난다. }
  var LBorderWidth := FrameBorderWidth;

  { 배경 — 직사각형(기존)이면 FillRect, radius 지정 시에만 FillRoundRect }
  var LBg: TColor;
  if ResolveStyleColor(LStyle.Bg, LVisual.BgColor, LBg) then
  begin
    if LRadius > 0 then
    begin
      { 코너 삼각형을 부모색으로 메움 — 둥근모서리 바깥 흰 점 아티팩트 방지 }
      D2D.FillRect(ClientRect, ParentBgColor);
      D2D.FillRoundRect(ClientRect, LRadius, LBg);
    end
    else
    begin
      D2D.FillRect(ClientRect, LBg);
    end;
  end;

  { 테두리 — 상태 규칙은 Vcl.InputStyle 이 단일 출처다(호버·비활성 포함).
    필수는 색으로, 포커스는 두께로 표현해 둘이 공존한다 — 포커스가 필수 표시를 덮어쓰면
    필수 항목을 입력하는 순간 강조가 사라진다. }
  if FStandalone then
  begin
    var LBorderColor: TColor;
    if ResolveStyleColor(LStyle.BorderColor, LVisual.BorderColor, LBorderColor) then
    begin
      { 주의: 오류 상태가 <b>모든 것을 이긴다</b> — 필수·호버·포커스 색보다 우선이다.
        지금 사용자가 알아야 할 것은 "필수 항목이다"가 아니라 "값이 잘못됐다"이기 때문이다.
        (포커스는 색이 아니라 <b>두께</b>로 표현되므로 오류 색과 공존한다.)
        고르는 곳은 <c>InputMarkedBorderColor</c> 하나다 — 메모·날짜 선택기와 같은 규칙.
        필수도 다시 넘긴다: 시트가 테두리색을 정해 둔 칸에서도 필수 표시가 남는다. }
      LBorderColor := InputMarkedBorderColor(LBorderColor, Enabled, FRequired, FErrorText <> '');

      RenderBorderStyle(D2D, ClientRect, FBorderLine, LBorderColor, LBorderWidth, LRadius,
        CurrentPPI, Focused, 1.0);
    end;
  end;

  { 폰트 오버라이드 — 스타일이 폰트를 지정한 경우에만(미지정이면 기존 Font 유지) }
  if (LStyle.FontName <> '') or (LStyle.FontSize >= 0) or LStyle.FontStyleSet then
  begin
    var LFontStyle := Font.Style;
    if LStyle.FontStyleSet then
    begin
      LFontStyle := LStyle.FontStyle;
    end;

    D2D.SetFont(
      PickStr(LStyle.FontName, Font.Name),
      PickInt(LStyle.FontSize, Font.Size),
      fsBold in LFontStyle,
      fsItalic in LFontStyle);
  end;

  { 주의: 칸 내용을 <b>직접 그리는</b> 컨트롤(색·선모양 콤보 등)은 여기서 아무 것도 쓰지 않는다.
    글자를 먼저 그린 뒤 덮는 방법도 있지만, 그러면 덮는 사각형이 조금만 어긋나도 밑글자가
    비어져 나온다. 아예 건너뛰고 PaintOverlay 에서 같은 D2D 세션으로 그린다. }
  if not PaintsText then
  begin
    { 오버레이(드롭다운 버튼 등)는 그대로 그린다 — 칸 <b>내용</b>만 대신 그리는 것이다.
      지우기·가상자판 버튼은 건너뛴다. 글자가 없는 칸에서 지울 것이 없다. }
    PaintOverlay(D2D);

    Exit;
  end;

  var LDisp := DisplayText;
  var LCR := GetEditContentRect;
  D2D.PushClip(Rect(LCR.Left - 1, 0, LCR.Right + 1, Height));

  { 포커스가 있어도 글을 치기 전까지는 보인다. 델파이는 포커스를 받으면 지워, 무엇을 넣는 칸인지 알 수 없게 된다 }
  var LShowsHint := (LDisp = '') and (FPlaceholder <> '');
  if LShowsHint then
  begin
    { placeholder 색 — 부분(part) 스타일. 미설정이면 기존과 동일한 토큰으로 폴백. }
    var LPlaceholderColor: TColor;
    ResolveStyleColor(ResolvedPartStyle('placeholder', LState).Fg, Theme('input.placeholder'), LPlaceholderColor);
    D2D.DrawText(FPlaceholder, LCR.Left, (Height - D2D.TextHeight(FPlaceholder)) div 2, LPlaceholderColor);
  end;

  { 포커스가 있으면 안내문 위에 캐럿을 그린다 }
  if (not LShowsHint) or Focused then
  begin
    { 텍스트 높이 기준으로 세로 중앙 정렬 — 선택/IME/캐럿 모두 이 높이에 맞춘다.
      (고정 여백 방식은 작은 높이의 에디트에서 캐럿이 쪼그라드는 문제가 있었다.) }
    { 주의: 글자 높이는 <b>내용과 무관</b>해야 한다. 문자열마다 재면 입력할 때마다 세로 위치가
      흔들리고, IME 조합 위치와도 어긋난다. TextLineHeight 하나만 쓴다 — IME 쪽도 같은
      것을 부른다. }
    var LTextH := TextLineHeight;
    var LTextY := (Height - LTextH) div 2;

    { 선택/조합 강조 배경 색 — 부분(part) 스타일. 선택 영역과 IME 조합 밑줄이 같은 색을
      서로 다른 alpha 로 함께 쓴다(원래도 같은 토큰이었다). }
    var LSelectionColor: TColor;
    ResolveStyleColor(ResolvedPartStyle('selection', LState).Bg, Theme('input.border.focus'), LSelectionColor);

    { 주의: <b>목록 전용 칸은 <u>고른 글자가 없어도</u> 칠한다.</b> 여기서 선택은 「글자 일부를
      골랐다」가 아니라 <b>「이 칸이 지금 대상이다」</b>라는 뜻인데, 그 컨트롤은 타이핑이
      없어 <c>HasSel</c> 이 거짓일 때가 많다 — <c>HasSel</c> 만 보면 <c>SelectionFillsField</c> 를
      켜도 <b>칠이 한 번도 안 걸린다</b>.
      주의: 포커스가 없으면 여전히 안 칠한다 — 창에 콤보가 여럿이면 전부 물들어 버린다. }
    var LFillWhole := SelectionFillsField and Focused;

    { 선택 영역 배경 — HideSelection=True(기본) 면 포커스 없을 때 숨김 }
    if ShowsSelectionBg and (HasSel or LFillWhole) and (FImeComp = '') and
       (Focused or not FHideSelection) then
    begin
      var LX1 := Round(TextLeft + MeasureUpTo(LDisp, SelLo));
      var LX2 := Round(TextLeft + MeasureUpTo(LDisp, SelHi));

      { 목록 전용 콤보 등 — 글자 폭이 아니라 칸 전체를 반전한다(SelectionFillsField). }
      if SelectionFillsField then
      begin
        { 주의: <b>세로도 채운다 — 글자 줄 높이가 아니라 <u>테두리 안쪽 전체</u>다.</b>
          가로만 칸 폭으로 늘리고 세로는 글자 높이 그대로면 칸 안에 <b>띠
          하나가 뜬</b> 모양이 된다. 「이 칸이 지금 대상이다」를
          뜻하려면 칸이 통째로 물들어야 한다 — 윈도우의 목록 콤보가 그렇게 한다.
          주의: <b>드롭다운 단추는 뺀다</b>(<c>RightReservedWidth</c>) — 그 자리는 <b>누를 것</b>
          이지 고른 값이 아니다. 덮으면 단추가 선택의 일부처럼 보인다.
          주의: <b>둥근 모서리를 따라간다</b> — 각진 사각형으로 칠하면 모서리에서 테두리 밖으로
          삐져나온다. 안쪽으로 물러난 만큼 반지름도 줄인다. }
        var LInset := MulDiv(2, CurrentPPI, 96);
        var LFill := Rect(LInset, LInset,
          SelectionRightEdge - LInset, Height - LInset);

        D2D.FillRoundRect(LFill, Max(FrameRadius - LInset, 0), LSelectionColor, 0.40);
      end
      else
      begin
        D2D.FillRect(Rect(LX1, LTextY, LX2, LTextY + LTextH), LSelectionColor, 0.40);
      end;
    end;

    { IME 조합 중 — 밑줄 대신 선택된 형태(배경 강조)로 표시 (텍스트 전에 그린다) }
    if FImeComp <> '' then
    begin
      var LU1 := Round(TextLeft + MeasureUpTo(LDisp, FCaret));
      var LU2 := Round(TextLeft + MeasureUpTo(LDisp, FCaret + Length(FImeComp)));
      D2D.FillRect(Rect(LU1, LTextY, LU2, LTextY + LTextH), LSelectionColor, 0.40);
    end;

    { 텍스트 색 — transparent 면 텍스트/캐럿 미출력 }
    var LFgColor: TColor;
    if ResolveStyleColor(LStyle.Fg, Theme('input.fg'), LFgColor) then
    begin
      AdjustTextColor(LState, LFgColor);

      // Draw the same literal text used for caret and selection positions, including ampersands.
      DrawShownText(LDisp, TextLeft, LTextY, TColorArgb.FromColor(LFgColor));

      { 캐럿 — 텍스트 높이만큼, 세로 중앙 }
      { 읽기 전용이어도 캐럿은 보인다(윈도우 에디트) — 고르기 전용 콤보처럼 칸을 고칠 수 없는 쪽만 숨긴다 }
      if Focused and FCaretOn and ((not IsReadOnly) or ReadOnly) then
      begin
        var LCx := Round(TextLeft + MeasureUpTo(LDisp, DisplayCaret));
        D2D.FillRect(Rect(LCx, LTextY, LCx + 2, LTextY + LTextH), PickColor(LStyle.CaretColor, LFgColor));
      end;
    end;
  end;

  D2D.PopClip;

  { the search icon, in the secondary text color }
  if FSearchIcon and SvgIcons.Contains('search') then
  begin
    var LIconRect := SearchIconRect;
    SvgIcons.Draw('search', D2D, LIconRect.Left, LIconRect.Top, LIconRect.Width, Theme('text.secondary'));
  end;

  { X 지우기 버튼 렌더 — 반투명 원 배경 + X 글리프. 마우스 hover 시 배경이 진해진다. }
  if CanShowClearButton then
  begin
    var LBtnRect := ClearButtonRect;

    // 반투명 원 배경 — hover 시 더 진하게
    var LCircleCX := (LBtnRect.Left + LBtnRect.Right) div 2;
    var LCircleCY := (LBtnRect.Top + LBtnRect.Bottom) div 2;
    var LCircleR := MulDiv(8, CurrentPPI, 96);   // 96DPI 논리 반지름 8(지름 16)
    var LBgAlpha: Single := 0.10;
    if FClearHover then
    begin
      LBgAlpha := 0.45;
    end;

    { 지우기 버튼 원 배경/아이콘 색 — 부분(part) 스타일. }
    var LClearPartStyle := ResolvedPartStyle('clearbutton', LState);
    var LClearBgColor: TColor;
    ResolveStyleColor(LClearPartStyle.Bg, Theme('text.secondary'), LClearBgColor);
    D2D.FillCircle(LCircleCX, LCircleCY, LCircleR, LClearBgColor, LBgAlpha);

    // X 글리프 — hover 시 더 선명
    var LXAlpha: Single := 0.7;
    if FClearHover then
    begin
      LXAlpha := 1.0;
    end;

    var LFgColor: TColor;
    if ResolveStyleColor(LClearPartStyle.Fg, Theme('input.fg'), LFgColor) then
    begin
      if SvgIcons.Contains('close') then
      begin
        // 96DPI 논리 크기 12를 현재 DPI 로 스케일
        var LIconSize := MulDiv(12, CurrentPPI, 96);
        var LIconX := (LBtnRect.Left + LBtnRect.Right - LIconSize) div 2;
        var LIconY := (LBtnRect.Top + LBtnRect.Bottom - LIconSize) div 2;
        SvgIcons.Draw('close', D2D, LIconX, LIconY, LIconSize, LFgColor, LXAlpha);
      end
      else
      begin
        { close 아이콘 미등록 시 캔버스 헬퍼로 X 대체(96DPI 기준 폭 8) }
        var LCX := (LBtnRect.Left + LBtnRect.Right) div 2;
        var LCY := (LBtnRect.Top + LBtnRect.Bottom) div 2;
        D2D.DrawClose(LCX, LCY, MulDiv(8, CurrentPPI, 96), LFgColor, LXAlpha, 1.5);
      end;
    end;
  end;

  { 가상 키보드 버튼 — 지우기 버튼과 같은 결(반투명 원 배경 + 글리프)로 그린다. }
  if CanShowKeyboardButton then
  begin
    var LKbRect := KeyboardButtonRect;
    var LKbCX := (LKbRect.Left + LKbRect.Right) div 2;
    var LKbCY := (LKbRect.Top + LKbRect.Bottom) div 2;

    var LKbBgAlpha: Single := 0.10;
    var LKbAlpha: Single := 0.7;
    if FKeyboardHover then
    begin
      LKbBgAlpha := 0.45;
      LKbAlpha := 1.0;
    end;

    var LKbPartStyle := ResolvedPartStyle('clearbutton', LState);
    var LKbBgColor: TColor;
    ResolveStyleColor(LKbPartStyle.Bg, Theme('text.secondary'), LKbBgColor);
    D2D.FillCircle(LKbCX, LKbCY, MulDiv(8, CurrentPPI, 96), LKbBgColor, LKbBgAlpha);

    var LKbFgColor: TColor;
    if ResolveStyleColor(LKbPartStyle.Fg, Theme('input.fg'), LKbFgColor) then
    begin
      if SvgIcons.Contains('keyboard') then
      begin
        var LIconSize := MulDiv(12, CurrentPPI, 96);
        SvgIcons.Draw('keyboard', D2D, (LKbRect.Left + LKbRect.Right - LIconSize) div 2,
          (LKbRect.Top + LKbRect.Bottom - LIconSize) div 2, LIconSize, LKbFgColor, LKbAlpha);
      end
      else
      begin
        { 주의: 아이콘이 등록돼 있지 않다 — 지우기 버튼도 같은 폴백을 갖고 있다.
          자판 모양(테두리 + 키 점 한 줄 + 스페이스바)을 사각형만으로 그린다.
          정수 사각형 오버로드만 쓰는 것은 의도다 — 이 크기(12px 남짓)에서는 부동소수
          좌표가 반픽셀에 걸려 흐려진다. }
        var LDot := Max(1, MulDiv(1, CurrentPPI, 96));
        var LW := MulDiv(12, CurrentPPI, 96);
        var LH := MulDiv(9, CurrentPPI, 96);
        var LBox := Rect(LKbCX - LW div 2, LKbCY - LH div 2, LKbCX + LW div 2, LKbCY + LH div 2);

        { 테두리 — 네 변을 얇은 사각형으로 }
        D2D.FillRect(Rect(LBox.Left, LBox.Top, LBox.Right, LBox.Top + LDot), LKbFgColor, LKbAlpha);
        D2D.FillRect(Rect(LBox.Left, LBox.Bottom - LDot, LBox.Right, LBox.Bottom), LKbFgColor, LKbAlpha);
        D2D.FillRect(Rect(LBox.Left, LBox.Top, LBox.Left + LDot, LBox.Bottom), LKbFgColor, LKbAlpha);
        D2D.FillRect(Rect(LBox.Right - LDot, LBox.Top, LBox.Right, LBox.Bottom), LKbFgColor, LKbAlpha);

        { 키 점 — 위쪽 한 줄 }
        var LStepX := Max(LDot * 2, (LBox.Width - LDot * 4) div 3);
        for var I := 0 to 2 do
        begin
          var LDx := LBox.Left + LDot * 2 + LStepX * I;
          D2D.FillRect(Rect(LDx, LBox.Top + LDot * 2, LDx + LDot, LBox.Top + LDot * 3),
            LKbFgColor, LKbAlpha);
        end;

        { 스페이스바 — 아래쪽 가운데 가로줄 }
        D2D.FillRect(Rect(LBox.Left + LDot * 3, LBox.Bottom - LDot * 3,
          LBox.Right - LDot * 3, LBox.Bottom - LDot * 2), LKbFgColor, LKbAlpha);
      end;
    end;
  end;

  // 서브클래스 오버레이 — 같은 D2D 세션에서 버튼/스핀을 그릴 수 있도록 EndDraw 직전에 호출
  PaintOverlay(D2D);
end;

function TCustomEdit.SelectionFillsField: Boolean;
begin
  Result := False;
end;

function TCustomEdit.PaintsText: Boolean;
begin
  Result := True;
end;

procedure TCustomEdit.PaintOverlay(AD2D: TD2DCanvas);
begin
  // 기본 구현: 아무 동작도 하지 않음. 서브클래스에서 override 해 오버레이 렌더링 구현
end;

{$REGION 'IME'}
procedure TCustomEdit.ApplyImeMode;
begin
  if not HandleAllocated or (FImeMode = imDontCare) then
  begin
    Exit;
  end;

  ImeApply(Handle, FImeMode, FImeSavedContext);
end;

procedure TCustomEdit.SetIme(AWindow: HWND);
begin
  ApplyImeMode;
end;

procedure TCustomEdit.ResetIme(AWindow: HWND);
begin
  ImeRestore(WindowHandle, FImeSavedContext);
end;

procedure TCustomEdit.SetImeMode(AValue: TImeMode);
begin
  if FImeMode = AValue then
  begin
    Exit;
  end;

  { 모드를 바꾸기 전에 이전 모드가 떼어낸 것을 되돌린다. }
  if HandleAllocated then
  begin
    ImeRestore(Handle, FImeSavedContext);
  end;

  FImeMode := AValue;

  { 지금 포커스를 쥐고 있으면 즉시 반영한다 — 다음 포커스까지 기다릴 이유가 없다. }
  if Focused then
  begin
    ApplyImeMode;
  end;
end;

procedure TCustomEdit.WMInputLangChange(var AMsg: TMessage);
begin
  inherited;

  if Focused then
  begin
    ApplyImeMode;
  end;
end;

function TCustomEdit.GetImeStr(AType: DWORD): string;
begin
  Result := ImeGetString(Handle, AType);
end;

function TCustomEdit.TextBaseline: Single;
begin
  { 주의: 재기 전용 캔버스로 잰다 — 설계 중에는 핸들·D2D 가 아직 없을 수 있다. 글꼴은 Font(스타일이 글꼴을
    따로 정하지 않은 보통 경우). }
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

    { Paint 와 같은 식: 줄 높이(올림)를 정수로 가운데에 놓는다. }
    Result := (Height - Ceil(LLineHeight)) div 2 + LBaseline;
  finally
    LD2D.Free;
  end;
end;

function TCustomEdit.TextLineHeight: Integer;
begin
  { 주의: D2D 는 첫 칠 전에는 없다. 그리고 IME 메시지는 칠하기 밖에서 온다 —
    즉 이 경로에서 D2D 가 nil 인 것은 예외가 아니라 <b>정상적인 상태</b>다.
    그때 0 을 쓰면 조합 위치가 (Height-0)/2 = 컨트롤 한가운데가 되어
    실제 글자가 그려지는 자리보다 아래로 내려간다. 조합이 확정되는 순간 우리 글자가
    제자리에 그려지면서 <b>글자가 위로 튀는</b> 것처럼 보인다.
    nil 검사로 AV 만 막고 0 을 흘려보내면 기능이 조용히 어긋난다 — 대체값을 줘야 한다. }

  { 먼저 캔버스를 확보한다 — 그러면 그리기와 <b>같은 엔진으로</b> 재게 되어
    아래 GDI 대체값에 기대지 않아도 된다. }
  InitD2D;

  if D2D <> nil then
  begin
    Result := D2D.TextHeight('가');
    if Result > 0 then
    begin
      Exit;
    end;
  end;

  { D2D 가 아직 없을 때의 대체값 — 같은 글꼴로 GDI 로 잰다. 0 을 돌려주지 않는 것이 요점. }
  Canvas.Font := Font;
  Result := Canvas.TextHeight('가');
  if Result <= 0 then
  begin
    Result := Abs(Font.Height);
  end;
end;

procedure TCustomEdit.UpdateImePosition;
begin
  { 주의: 그리기와 <b>같은</b> 높이를 써야 한다. 두 곳이 각자 재면 조합 중과 확정 후의
    세로 위치가 어긋나고, 그 차이가 곧 "글자가 튄다"로 보인다. }
  var LLineH := TextLineHeight;

  var LCx := Round(TextLeft + MeasureUpTo(ShownText, FCaret));
  ImeSetCompositionPos(Handle, Point(LCx, (Height - LLineH) div 2), LLineH, ClientRect);
end;

function TCustomEdit.GetImeComposing: Boolean;
begin
  Result := FImeComp <> '';
end;

function TCustomEdit.GetTextWithComposition: string;
begin
  { DisplayText 가 이미 '조합 문자열을 캐럿 위치에 끼운 표시용' 문자열을 만든다 —
    화면과 어긋나지 않도록 같은 것을 쓴다. }
  Result := DisplayText;
end;

function TCustomEdit.IsFilled: Boolean;
begin
  Result := (FMaxLength > 0) and (Length(FText) >= FMaxLength) and (FCaret = Length(FText));
end;

procedure TCustomEdit.DoCompositionChange;
begin
  if Assigned(FOnCompositionChange) then
  begin
    FOnCompositionChange(Self);
  end;
end;

procedure TCustomEdit.CommitVisibleComposition;
begin
  if FImeComp = '' then
    Exit;
  var Composition := FImeComp;
  CancelComposition;
  InsertText(Composition);
end;

procedure TCustomEdit.CancelComposition;
begin
  { 주의: HandleAllocated 를 먼저 묻는다 — Handle 을 읽는 것만으로 <b>창이 만들어진다</b>.
    아직 Parent 가 없으면 거기서 EInvalidOperation 으로 죽는다. }
  if HandleAllocated then
  begin
    ImeCancel(Handle);
  end;

  if FImeComp = '' then
  begin
    Exit;
  end;

  FImeComp := '';
  Invalidate;
  DoCompositionChange;
end;

procedure TCustomEdit.WMImeStartComposition(var AMsg: TMessage);
begin
  FImeComp := '';

  { 주의: 조합이 시작되면 선택한 글자를 지우고 그 자리에 쓴다. 이것은 <b>편집</b>이다 — 읽기 전용이면 하지 않고
    (목록 전용 콤보에서 한글 키 한 번에 값이 비었다), 되돌릴 수 있게 기록하고, 값이 바뀌었음을 알린다. }
  if HasSel and not IsReadOnly then
  begin
    PushUndo(0);
    DeleteSelection;   // 조합 시작 시 선택 내용 대체
    DoChange;
  end;

  UpdateImePosition;
  AMsg.Result := 0;    // 기본 조합 창 억제(인라인 직접 렌더링)
end;

procedure TCustomEdit.WMImeComposition(var AMsg: TMessage);
begin
  { 주의: 한글은 앞 글자의 확정과 다음 글자의 조합이 <b>한 메시지</b>로 온다. 둘 다 먼저 읽어 둔다 — 넣은 글자의
    OnChange 가 모달 루프(콤보의 목록)를 열면 그것이 닫힐 때까지 돌아오지 않아, 다음 글자가 보이지도 걸러지지도 않는다.
    돌아온 뒤의 조합은 그 사이 온 메시지들의 것이므로 여기서 옛것으로 되돌리지 않는다. }
  var LComposing := '';
  if (AMsg.LParam and GCS_COMPSTR) <> 0 then
  begin
    LComposing := GetImeStr(GCS_COMPSTR);
  end;

  if (AMsg.LParam and GCS_RESULTSTR) <> 0 then   // 확정 문자열 삽입
  begin
    var LS := GetImeStr(GCS_RESULTSTR);
    FImeComp := LComposing;
    if LS <> '' then
    begin
      InsertText(LS);
    end;
  end;

  if (AMsg.LParam and GCS_COMPSTR) <> 0 then      // 조합 중 문자열 갱신
  begin
    if (AMsg.LParam and GCS_RESULTSTR) = 0 then
    begin
      FImeComp := LComposing;
    end;

    EnsureCaretVisible;
    UpdateImePosition;
  end;

  Invalidate;

  { 조합 글자가 바뀌었음을 알린다 — 검색 강조처럼 '보이는 대로' 반응해야 하는 소비자용.
    OnChange 는 여기서 발생시키지 않는다(미확정 글자에 필터·검증이 반응하면 안 된다). }
  DoCompositionChange;

  AMsg.Result := 0;
end;

procedure TCustomEdit.WMImeEndComposition(var AMsg: TMessage);
begin
  { 주의: <b>END 를 RESULTSTR 보다 먼저 보내는 입력기가 있다.</b> 그런 입력기에서
    <c>TCustomTextEditor</c> 는 여기서 미확정 임시 텍스트를 지워야 한다 — 그쪽은 조합 글자를
    <b>문서에 진짜 넣기</b> 때문에, 안 지우면 뒤따르는 RESULTSTR 이 결과를 또 넣어 중복된다.

    <b>이 컨트롤에는 그 방어가 필요 없다</b> — <c>FImeComp</c> 는 <c>DisplayText</c> 가
    표시용 문자열을 만들 때만 끼우는 <b>화면 겹침</b>이고 <c>FText</c> 에는 들어가지 않는다.
    그래서 END 가 먼저 와도 여기서 지우는 것은 겹침뿐이고, 본문은 RESULTSTR 이 InsertText 로
    <b>한 번만</b> 넣는다.

    주의: TextEditor 를 보고 여기에도 같은 가드를 옮겨 오지 말 것 — 죽은 코드가 된다. }
  FImeComp := '';
  Invalidate;

  { 조합이 끝났음도 알린다 — 구독자가 조합 잔상을 지우고 확정 텍스트로 맞출 수 있게. }
  DoCompositionChange;

  AMsg.Result := 0;
end;

procedure TCustomEdit.WMImeChar(var AMsg: TMessage);
begin
  // 확정 문자는 GCS_RESULTSTR 에서 이미 삽입 → WM_CHAR 중복 생성 방지를 위해 소거
  AMsg.Result := 0;
end;
{$ENDREGION}

procedure TCustomEdit.SetText(const AValue: string);
begin
  if FText = ShownTextOf(AValue) then
  begin
    Exit;
  end;

  AssignText(AValue);
  TextAssigned;
end;

procedure TCustomEdit.TextAssigned;
begin
  { 폼을 읽는 중의 값은 바뀐 것이 아니라 처음 값이다 }
  if [csLoading, csDestroying] * ComponentState = [] then
  begin
    NotifyChange;
  end;
end;

procedure TCustomEdit.AssignText(const AValue: string);
begin
  { 프로그램이 넣은 글은 되돌릴 것이 아니라 새 출발점이다 }
  if FUserChanges = 0 then
  begin
    KeepEdit;
  end;

  FText := ShownTextOf(AValue);

  { 주의: <b>포커스가 없으면 캐럿을 <u>앞</u>에 둔다</b>.
    프로그램이 세운 값은 <b>앞부터</b> 보여야 한다 — 긴 경로가 <c>…\bin\demo-out</c> 처럼
    <b>끝만 보이면</b> 어느 폴더인지 알 수 없다.
    주의: <b><c>FScrollX := 0</c> 만으로는 안 된다</b> — 바로 다음 <c>EnsureCaretVisible</c> 가
      캐럿(끝)을 보이려고 <b>다시 끝으로 민다</b>. 캐럿 자체를 옆으로 옮겨야 한다.
    주의: <b>포커스가 있으면 끝이다</b> — 사람이 그 칸에서 일하는 중이라 이어
      써 넣는 편이 자연스럽다. }
  if Focused then
  begin
    FCaret := TypingEnd;
  end
  else
  begin
    FCaret := 0;
  end;

  Deselect;
  FScrollX := 0;
  FModified := False;
  ClearUndo;
  EnsureCaretVisible;
  Invalidate;
end;

procedure TCustomEdit.SetReadOnly(AValue: Boolean);
begin
  if FReadOnly <> AValue then
  begin
    FReadOnly := AValue;
    Invalidate;
  end;
end;

procedure TCustomEdit.SetPasswordChar(AValue: Char);
begin
  if FPasswordChar <> AValue then
  begin
    FPasswordChar := AValue;
    Invalidate;
  end;
end;

procedure TCustomEdit.SetPlaceholder(const AValue: string);
begin
  if FPlaceholder <> AValue then
  begin
    FPlaceholder := AValue;
    Invalidate;
  end;
end;

function TCustomEdit.GetSelStart: Integer;
begin
  Result := SelLo;
end;

procedure TCustomEdit.SetSelStart(AValue: Integer);
begin
  var LPrevStart := GetSelStart;
  FCaret := EnsureRange(AValue, 0, Length(FText));
  Deselect;
  EnsureCaretVisible;
  Invalidate;
  if GetSelStart <> LPrevStart then
  begin
    DoSelect;
  end;
end;

function TCustomEdit.GetSelLength: Integer;
begin
  Result := SelHi - SelLo;
end;

procedure TCustomEdit.SetSelLength(AValue: Integer);
begin
  var LPrevStart := GetSelStart;
  var LPrevLen := GetSelLength;
  if AValue <= 0 then
  begin
    Deselect;
  end
  else
  begin
    FSelAnchor := SelLo;
    FCaret := EnsureRange(FSelAnchor + AValue, 0, Length(FText));
  end;

  EnsureCaretVisible;
  Invalidate;
  if (GetSelStart <> LPrevStart) or (GetSelLength <> LPrevLen) then
  begin
    DoSelect;
  end;
end;

function TCustomEdit.GetSelText: string;
begin
  if HasSel then
  begin
    Result := Copy(FText, SelLo + 1, SelHi - SelLo);
  end
  else
  begin
    Result := '';
  end;
end;

procedure TCustomEdit.Clear;
begin
  { 사용자 제스처(X 버튼 등) 경로 — 실행 취소에 남긴다. SetText 로 지우면 실행 취소 기록까지 사라져, 실수로 누른 X 를
    되돌릴 길이 없다. }
  ReplaceTextByUser('');
end;

procedure TCustomEdit.UpdateEditRect;
begin
  // D2D 자체 레이아웃 — Win32 EM_SETRECT 불필요. 호환용.
  EnsureCaretVisible;
  Invalidate;
end;

procedure TCustomEdit.ReplaceTextByUser(const AValue: string);
begin
  var LShown := ShownTextOf(AValue);
  if FText = LShown then
  begin
    Exit;
  end;

  PushUndo(Length(LShown));
  FText := LShown;
  FCaret := if AValue = '' then TypingEnd else EnsureRange(FCaret, 0, Length(FText));
  Deselect;
  FModified := True;
  EnsureCaretVisible;
  Invalidate;
  DoChange;
end;

procedure TCustomEdit.PushUndo(ALenInserted: Integer);
var
  LRec: TEditUndoRec;
begin
  RememberBefore;

  // 연속 단일문자 병합: 직전이 단일문자 그룹이고 이번도 단일문자이고 캐럿이 연속이면 skip
  if (ALenInserted = 1) and FLastUndoWasSingleChar and (FCaret = FLastUndoCaretAfter) then
  begin
    // 한계: 삽입 전 FCaret 기준 추정값이며, 단일문자 삽입(캐럿 +1) 전제에서만 정확하다.
    FLastUndoCaretAfter := FCaret + 1;
    Exit;
  end;

  LRec.FBefore := FText;
  LRec.FCaretBefore := FCaret;
  LRec.FAnchorBefore := FSelAnchor;
  FUndoStack.Add(LRec);

  if FUndoStack.Count > 100 then
  begin
    FUndoStack.Delete(0);
  end;

  FRedoStack.Clear;

  if ALenInserted = 1 then
  begin
    FLastUndoWasSingleChar := True;
    FLastUndoCaretAfter := FCaret + 1;
  end
  else
  begin
    FLastUndoWasSingleChar := False;
    FLastUndoCaretAfter := -1;
  end;
end;

function TCustomEdit.CanUndo: Boolean;
begin
  Result := FUndoStack.Count > 0;
end;

function TCustomEdit.CanRedo: Boolean;
begin
  Result := FRedoStack.Count > 0;
end;

procedure TCustomEdit.ClearUndo;
begin
  FUndoStack.Clear;
  FRedoStack.Clear;
  FLastUndoWasSingleChar := False;
  FLastUndoCaretAfter := -1;
end;

procedure TCustomEdit.Undo;
var
  LCurrent: TEditUndoRec;
  LPrev: TEditUndoRec;
begin
  // 읽기 전용 칸은 값을 바꾸지 않는다 — 단축키도 메뉴와 같다.
  if FReadOnly or (FUndoStack.Count = 0) then
  begin
    Exit;
  end;

  RememberBefore;

  LCurrent.FBefore := FText;
  LCurrent.FCaretBefore := FCaret;
  LCurrent.FAnchorBefore := FSelAnchor;
  FRedoStack.Add(LCurrent);

  LPrev := FUndoStack[FUndoStack.Count - 1];
  FUndoStack.Delete(FUndoStack.Count - 1);

  FText := LPrev.FBefore;
  FCaret := EnsureRange(LPrev.FCaretBefore, 0, Length(FText));
  FLastUndoWasSingleChar := False;
  FLastUndoCaretAfter := -1;
  FSelAnchor := Min(LPrev.FAnchorBefore, Length(FText));
  EnsureCaretVisible;
  Invalidate;
  ChangeRestored;
end;

procedure TCustomEdit.EditUndo;
begin
  Undo;
end;

procedure TCustomEdit.EditRedo;
begin
  Redo;
end;

procedure TCustomEdit.Redo;
var
  LCurrent: TEditUndoRec;
  LNext: TEditUndoRec;
begin
  if FReadOnly or (FRedoStack.Count = 0) then
  begin
    Exit;
  end;

  RememberBefore;

  LCurrent.FBefore := FText;
  LCurrent.FCaretBefore := FCaret;
  LCurrent.FAnchorBefore := FSelAnchor;
  FUndoStack.Add(LCurrent);

  LNext := FRedoStack[FRedoStack.Count - 1];
  FRedoStack.Delete(FRedoStack.Count - 1);

  FText := LNext.FBefore;
  FCaret := EnsureRange(LNext.FCaretBefore, 0, Length(FText));
  FLastUndoWasSingleChar := False;
  FLastUndoCaretAfter := -1;
  FSelAnchor := Min(LNext.FAnchorBefore, Length(FText));
  EnsureCaretVisible;
  Invalidate;
  ChangeRestored;
end;

procedure TCustomEdit.SetLangKey(const AValue: string);
begin
  FLangKey := AValue;
  if FLangKey <> '' then
  begin
    SetPlaceholder(SLang(FLangKey));
  end;
end;

procedure TCustomEdit.ChangeRestored;
begin
  { OnChange 의 처리기가 이 칸을 없앨 수 있다 }
  var LAlive := FAlive;
  FRestoring := True;
  try
    DoChange;
  finally
    if LAlive.Alive then
    begin
      FRestoring := False;
    end;
  end;
end;

procedure TCustomEdit.SetRuleError(const AError: string);
begin
  var LOurs := (ErrorText = '') or (ErrorText = FRuleError);
  FRuleError := AError;
  if LOurs then
  begin
    ErrorText := AError;
  end;
end;

procedure TCustomEdit.ClearRuleError;
begin
  if FRuleError = '' then
  begin
    Exit;
  end;

  if ErrorText = FRuleError then
  begin
    ErrorText := '';
  end;

  FRuleError := '';
end;

procedure TCustomEdit.TellReason(const AText: string);
begin
  MessageBeep(MB_ICONWARNING);
  if HandleAllocated then
  begin
    ShowWarning(AText, CReasonTime);
  end;
end;

function TooManyDecimals(APlaces: Integer): string;
begin
  Result := if APlaces <= 0 then SLangDef('input.whole', '정수로 입력하십시오.')
    else Format(SLangDef('input.decimals', '소수는 %d자리까지 입력하십시오.'), [APlaces]);
end;

function OutsideRange(const AMin, AMax: string): string;
begin
  if (AMin <> '') and (AMax <> '') then
  begin
    Result := Format(SLangDef('input.range', '%s 이상 %s 이하로 입력하십시오.'), [AMin, AMax]);
  end
  else
  if AMin <> '' then
  begin
    Result := Format(SLangDef('input.range.min', '%s 이상으로 입력하십시오.'), [AMin]);
  end
  else
  begin
    Result := Format(SLangDef('input.range.max', '%s 이하로 입력하십시오.'), [AMax]);
  end;
end;

function TooManyDigits(ADigits: Integer): string;
begin
  Result := Format(SLangDef('input.digits', '숫자는 %d자리까지 입력하십시오.'), [ADigits]);
end;

function ReadTypedNumber(const AText: string; APlaces: Integer; out AValue: TDecimal; out AError: string): Boolean;
begin
  AError := '';

  { 다 치지 않은 '12.' 은 12 다 }
  var LText := AText.Trim;
  if LText.EndsWith(FormatSettings.DecimalSeparator) then
  begin
    LText := LText.Substring(0, Length(LText) - 1);
  end;

  if not TDecimal.TryParse(LText, AValue, FormatSettings) then
  begin
    AError := SLangDef('input.pattern', '형식이 맞지 않습니다.');
  end
  else
  if AValue.Decimals > APlaces then
  begin
    AError := TooManyDecimals(APlaces);
  end;

  Result := AError = '';
end;

function TCustomEdit.GetErrorText: string;
begin
  Result := FErrorText;
end;

procedure TCustomEdit.SetErrorText(const AValue: string);
begin
  if FErrorText = AValue then
  begin
    Exit;
  end;

  FErrorText := AValue;

  { 사유를 힌트로도 보여 준다 — 좁은 칸에서는 테두리 색만으로 무엇이 잘못됐는지 알 수 없다.
    주의: 앱의 힌트는 <b>보관했다가 되돌린다</b>. 덮어쓰기만 하면 한 번 검증에 걸린 칸은
    고친 뒤에도 마우스를 올리면 옛 사유가 뜬다. }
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

function TCustomEdit.ValidationDisplayName: string;
begin
  { 이 칸을 가리키는 라벨이 이름의 원본이다 — 화면에 보이는 그 글자가 사용자가 아는 이름이다. }
  Result := TLabel.CaptionFor(Self);

  if Result = '' then
  begin
    Result := FPlaceholder;
  end;

  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCustomEdit.ValidateInput(out AError: string): Boolean;

  function WithName(const AMessage: string): string;
  begin
    var LName := ValidationDisplayName;
    if LName = '' then
    begin
      Result := AMessage;
    end
    else
    begin
      Result := LName + ': ' + AMessage;
    end;
  end;

begin
  AError := '';

  if FRequired and (Trim(Text) = '') then
  begin
    AError := WithName(SLangDef('input.required', '필수 입력 항목입니다.'));
  end
  else
  if (FMinLength > 0) and (Text <> '') and (Length(Text) < FMinLength) then
  begin
    AError := WithName(Format(SLangDef('input.minlength', '%d자 이상 입력하십시오.'), [FMinLength]));
  end
  else
  if (FPattern <> '') and (Text <> '') then
  begin
    try
      if not TRegEx.IsMatch(Text, FPattern) then
      begin
        if FPatternError <> '' then
        begin
          AError := WithName(FPatternError);
        end
        else
        begin
          AError := WithName(SLangDef('input.pattern', '형식이 맞지 않습니다.'));
        end;
      end;
    except
      on E: Exception do
      begin
        { 주의: 식이 틀린 것은 앱의 결함이다 — 조용히 통과시키면 규칙이 죽은 줄 모른다. }
        AError := WithName(Format(SLangDef('input.pattern.invalid', '검증 식이 잘못됐습니다 (%s)'), [E.Message]));
      end;
    end;
  end;

  if (AError = '') and (FRule <> '') then
  begin
    var LRuleError: string;
    if not TValidationRules.Check(FRule, Text, LRuleError) then
    begin
      AError := WithName(LRuleError);
    end;
  end;

  if (AError = '') and Assigned(FOnValidate) then
  begin
    FOnValidate(Self, AError);
  end;

  Result := AError = '';
end;

procedure TCustomEdit.SetRequired(AValue: Boolean);
begin
  if FRequired <> AValue then
  begin
    FRequired := AValue;
    Invalidate;
  end;
end;

procedure TCustomEdit.SetStandalone(AValue: Boolean);
begin
  if FStandalone <> AValue then
  begin
    FStandalone := AValue;
    Invalidate;
  end;
end;

procedure TCustomEdit.SetBorderLine(const AValue: TBorderLineStyle);
begin
  if FBorderLine <> AValue then
  begin
    if FBorderLine <> blsNone then
      FLineBefore := FBorderLine;
    FBorderLine := AValue;
    Invalidate;
  end;
end;

function TCustomEdit.GetBorderStyle: TBorderStyle;
begin
  Result := if FBorderLine = blsNone then bsNone else bsSingle;
end;

procedure TCustomEdit.SetBorderStyle(const AValue: TBorderStyle);
begin
  if AValue <> GetBorderStyle then
    BorderLine := if AValue = bsNone then blsNone else FLineBefore;
end;

procedure TCustomEdit.SetLeftMargin(AValue: Integer);
begin
  if FLeftMargin <> AValue then
  begin
    FLeftMargin := AValue;
    EnsureCaretVisible;
    Invalidate;
  end;
end;

procedure TCustomEdit.SetRightMargin(AValue: Integer);
begin
  if FRightMargin <> AValue then
  begin
    FRightMargin := AValue;
    EnsureCaretVisible;
    Invalidate;
  end;
end;

procedure TCustomEdit.SetAlignment(AValue: TAlignment);
begin
  if FAlignment <> AValue then
  begin
    FAlignment := AValue;
    Invalidate;
  end;
end;

procedure TCustomEdit.SetSearchIcon(AValue: Boolean);
begin
  if FSearchIcon <> AValue then
  begin
    FSearchIcon := AValue;
    Invalidate;
  end;
end;

function TCustomEdit.SearchIconRect: TRect;
begin
  Result := TRect.Empty;
  if not FSearchIcon then
  begin
    Exit;
  end;

  var LPad := ControlPadding(DensityToSize(ResolvedDensity), CurrentPPI);
  if not FStandalone then
  begin
    LPad := MulDiv(4, CurrentPPI, 96);
  end;

  var LSize := MulDiv(CSearchIconSize, CurrentPPI, 96);
  var LTop := (Height - LSize) div 2;
  Result := Rect(LPad, LTop, LPad + LSize, LTop + LSize);
end;

procedure TCustomEdit.SetShowClearButton(AValue: Boolean);
begin
  if FShowClearButton <> AValue then
  begin
    FShowClearButton := AValue;
    Invalidate;
  end;
end;

function TCustomEdit.CanShowClearButton: Boolean;
begin
  // 켜짐·텍스트 있음·읽기전용/비활성 아님 + 포커스 보유 또는 마우스 오버일 때만 표시
  Result := FShowClearButton and (Text <> '') and (not IsReadOnly) and Enabled and (Focused or FMouseInside);
end;

function TCustomEdit.ShowsSelectionBg: Boolean;
begin
  Result := True;
end;

function TCustomEdit.SelectionRightEdge: Integer;
begin
  Result := Width - RightReservedWidth;
end;

function TCustomEdit.RightReservedWidth: Integer;
begin
  Result := 0;
end;

function TCustomEdit.ClearButtonOnLeft: Boolean;
begin
  // 기본은 우측(텍스트가 좌측 정렬이므로 오른쪽 끝이 비어 있다).
  Result := False;
end;

function TCustomEdit.CanShowKeyboardButton: Boolean;
begin
  { 지우기 버튼과 달리 <b>텍스트가 없어도</b> 보여야 한다 — 빈 칸에 입력하려고 누르는
    버튼이기 때문이다. 대신 편집할 수 없는 상태에서는 감춘다. }
  Result := (FKeyboardMode = ekmButton) and (not IsReadOnly) and Enabled and
            (Focused or FMouseInside);
end;

function TCustomEdit.KeyboardButtonWidth: Integer;
begin
  Result := 0;
  if CanShowKeyboardButton then
  begin
    Result := MulDiv(CClearBtnW, CurrentPPI, 96);
  end;
end;

function TCustomEdit.KeyboardButtonRect: TRect;
begin
  var LGap := MulDiv(2, CurrentPPI, 96);
  var LW := MulDiv(CClearBtnW, CurrentPPI, 96);

  { 주의: 가장 오른쪽에 둔다. 지우기 버튼은 텍스트가 있을 때만 나타났다 사라지지만 키보드
    버튼은 계속 보이므로, <b>움직이지 않는 쪽</b>을 바깥에 두어야 눌러야 할 자리가
    고정된다. 지우기 버튼이 그 안쪽으로 들어온다(ClearButtonRect 참조). }
  var LRight := Width - LGap - MulDiv(FRightMargin, CurrentPPI, 96) - RightReservedWidth;
  Result := Rect(LRight - LW, 0, LRight, Height);
end;

function TCustomEdit.ShowKeyboard: Boolean;
begin
  Result := False;
  if IsReadOnly or (not Enabled) or FKeyboardShowing then
  begin
    Exit;
  end;

  { 주의: 키보드 유닛이 링크되지 않았으면 아무 일도 하지 않는다. FBControls.Widgets 를
    쓰지 않는 앱에서도 이 프로퍼티가 컴파일은 되지만 동작하지 않는다는 뜻이다 —
    조용히 아무 일도 안 하는 편이, 없는 패키지를 끌어와 계층을 뒤집는 것보다 낫다. }
  if not Assigned(GVirtualKeyboardShow) then
  begin
    Exit;
  end;

  var LText := FText;

  { 에디트의 제약을 그대로 옮긴다 — 키보드로는 넘겨 넣을 수 있는데 직접 입력은
    막히는 식으로 두 경로가 어긋나면 안 된다. }
  var LOpt: TVirtualKeyboardOptions;
  LOpt.MaxLength := FMaxLength;
  LOpt.PasswordChar := FPasswordChar;
  LOpt.NumbersOnly := FNumbersOnly;
  LOpt.Width := FKeyboardWidth;
  LOpt.Height := FKeyboardHeight;

  FKeyboardShowing := True;
  try
    Result := GVirtualKeyboardShow(LText, LOpt);
  finally
    FKeyboardShowing := False;
  end;

  if not Result then
  begin
    Exit;   { ESC 취소 — 원래 값을 유지한다 }
  end;

  if LText <> FText then
  begin
    Text := LText;
    FModified := True;
  end;

  { 확정 후에는 캐럿을 끝으로 두고 포커스를 돌려준다 — 이어서 타이핑하는 흐름이 자연스럽다. }
  MoveCaret(Length(FText), False);
  if CanFocus then
  begin
    SetFocus;
  end;
end;

procedure TCustomEdit.SetKeyboardMode(AValue: TEditKeyboardMode);
begin
  if FKeyboardMode <> AValue then
  begin
    FKeyboardMode := AValue;
    Invalidate;   { 버튼이 생기거나 사라지므로 콘텐츠 폭도 달라진다 }
  end;
end;

function TCustomEdit.ClearButtonRect: TRect;
begin
  var LGap := MulDiv(2, CurrentPPI, 96);   // 가장자리/버튼과의 작은 여백(96DPI 논리 2px)
  var LClearW := MulDiv(CClearBtnW, CurrentPPI, 96);

  if ClearButtonOnLeft then
  begin
    // 좌측 배치 — 값이 우측 정렬인 컨트롤(스핀에디트 등)에서 X 가 숫자를 가리지 않게 한다.
    var LLeft := LGap + MulDiv(FLeftMargin, CurrentPPI, 96);
    Exit(Rect(LLeft, 0, LLeft + LClearW, Height));
  end;

  // 우측 예약 버튼(RightReservedWidth) 또는 컨트롤 가장자리에 바짝 붙인다.
  // 키보드 버튼이 있으면 그 안쪽(왼쪽)으로 들어간다 — 키보드 버튼이 바깥이다.
  var LRight := Width - LGap - MulDiv(FRightMargin, CurrentPPI, 96) - RightReservedWidth - KeyboardButtonWidth;
  Result := Rect(LRight - LClearW, 0, LRight, Height);
end;

// IAccessibleControl — 에디트 패밀리 공통 기본 구현. 파생(TPasswordEdit 등)이 필요시 override.
function TCustomEdit.UIARole: TUIARole;
begin
  Result := urEdit;
end;

function TCustomEdit.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCustomEdit.UIAValue: string;
begin
  // PasswordChar 설정 시 렌더는 마스킹되므로(ShownText 참조) UIA 값도 평문을 노출하지 않는다.
  if FPasswordChar <> #0 then
  begin
    Result := StringOfChar(FPasswordChar, Length(Text));
  end
  else
  begin
    Result := Text;
  end;
end;

function TCustomEdit.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue];
end;

function TCustomEdit.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomEdit.UIAInvoke;
begin
  // 에디트는 Invoke 패턴 미지원 — 무동작.
end;

function TCustomEdit.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomEdit.UIAToggle;
begin
  // 에디트는 Toggle 패턴 미지원 — 무동작.
end;

function TCustomEdit.UIAReadOnly: Boolean;
begin
  Result := ReadOnly;
end;

procedure TCustomEdit.UIASetValue(const AValue: string);
begin
  if ReadOnly then
  begin
    Exit;
  end;

  if Text = AValue then
  begin
    Exit;
  end;

  { 사용자 입력의 대체 경로다 — 사람이 친 것과 같이 DoChange 를 거친다(수정 표시, 콤보의 필터, DB 필드 반영). }
  AssignText(AValue);
  DoChange;
end;

function TCustomEdit.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TCustomEdit.UIAElementInvoke(const AId: Integer);
begin
  // 단일요소 — 내부 요소 없음.
end;

procedure TCustomEdit.UIAElementSelect(const AId: Integer);
begin
  // 단일요소 — 내부 요소 없음.
end;

procedure TCustomEdit.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TCustomEdit.UIASelected: Boolean;
begin
  // 선택 항목형 컨트롤 아님.
  Result := False;
end;

procedure TCustomEdit.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TCustomEdit.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TCustomEdit.UIARange: TUIARange;
begin
  // 에디트 계열은 RangeValue 패턴 미지원(Value 패턴 사용) — 기본값(전부 0) 반환.
  // 숫자 범위를 갖는 파생(TSpinEdit 등)이 필요 시 override.
  Result := Default(TUIARange);
end;

procedure TCustomEdit.UIARangeSetValue(const AValue: Double);
begin
  // 에디트 계열은 RangeValue 패턴 미지원 — 무동작.
end;

function TCustomEdit.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op). 드롭다운을 갖는 파생(TComboEdit 등)이 필요 시 override.
  Result := False;
end;

procedure TCustomEdit.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;
{$ENDREGION}

{$REGION 'TCustomEdit (IEditTarget)'}
function TCustomEdit.CanCut: Boolean;
begin
  Result := CanCopy and not FReadOnly;
end;

function TCustomEdit.CanCopy: Boolean;
begin
  Result := SelText <> '';
end;

function TCustomEdit.CanPaste: Boolean;
begin
  { 클립보드에 글자가 있는지까지 본다 — 없는데 단추가 켜져 있으면 눌러도 아무 일이 없다. }
  Result := not FReadOnly and Clipboard.HasFormat(CF_UNICODETEXT);
end;

function TCustomEdit.CanDelete: Boolean;
begin
  Result := (SelText <> '') and not FReadOnly;
end;

function TCustomEdit.CanSelectAll: Boolean;
begin
  Result := FText <> '';
end;

procedure TCustomEdit.EditCut;
begin
  CutToClipboard;
end;

procedure TCustomEdit.EditCopy;
begin
  CopyToClipboard;
end;

procedure TCustomEdit.EditPaste;
begin
  PasteFromClipboard;
end;

procedure TCustomEdit.EditDelete;
begin
  { 주의: DeleteSelection 만 부르면 안 된다 — 그것은 글만 지우는 내부 단계라, 실행 취소 기록·OnChange·다시 그리기가
    모두 빠진다(툴바의 「삭제」로 지운 값을 데이터 연결 칸이 모르고, 실행 취소도 안 된다). 잘라내기와 같은 순서를 밟는다. }
  if IsReadOnly or not HasSel then
  begin
    Exit;
  end;

  PushUndo(0);
  DeleteSelection;
  EnsureCaretVisible;
  DoChange;
  Invalidate;
end;

procedure TCustomEdit.EditSelectAll;
begin
  SelectAll;
end;
{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TEdit]);

end.
