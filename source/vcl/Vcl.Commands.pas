unit Vcl.Commands;

(* Commands: every feature of an application (and of the IDE) as an id that
  menus, tool bars, shortcuts, a command palette and other programs call.

  RegisterCommand('file.save', ...) gives a command:
  - its title, in the current language (a function: asked each time, so a
    language change needs nothing more)
  - a category, a shortcut text ('Ctrl+S'), an icon name
  - the JSON schema of its arguments (what a caller may pass)
  - its handler, which reads the arguments and sets a result
  - whether it can run now (Enabled, optional)
  - its owner (a package handle, say): UnregisterCommands(Owner) takes all
    of its commands away when the package goes

  ExecuteCommand('file.open', '{"path":"a.pas"}') runs one and gives its
  result as JSON; CommandsJson lists them all (id, title, category,
  shortcut, icon, enabled, schema): the one list menus, documentation, the
  IDE's other processes and AI agents read.

  Commands run on the thread that calls ExecuteCommand: a transport from
  another thread hands the call to the UI thread first. *)

interface

uses
  SysUtils, Classes, Variants, System.Generics.Collections, System.Json,
  System.Async,       { ICancellationToken · IAliveToken · TAsync.Run — 오래 걸리는 명령 }
  System.Value;       { IValue — 파라미터 있는 명령 }

resourcestring
  SCommandAsyncOnDisposedFailedFormat = '이미 해제된 명령의 비동기 실행이 실패했습니다 (%s: %s)';
  SCommandExecuteFailedFormat = '명령 실행 실패 — %s (%s: %s)';

type
  ECommandError = class(Exception);

  { one call: its arguments in, its result out }
  TCommandCall = class
  private
    FArgs: TJsonObject;
    FResult: Variant;
    FResultDoc: TJsonBaseObject;
    FFromOutside: Boolean;
    procedure SetResultDoc(AValue: TJsonBaseObject);
  public
    destructor Destroy; override;
    function ArgText(const AName: string; const ADefault: string = ''): string;
    function ArgInt(const AName: string; ADefault: Integer = 0): Integer;
    function HasArg(const AName: string): Boolean;
    { the arguments as a document (nil when none were given) }
    property Args: TJsonObject read FArgs;
    { another program called it (Vcl.CommandServer: a pipe, HTTP, an AI agent's tool), not this one's screen }
    property FromOutside: Boolean read FFromOutside;
    { what the command gives back: a value (a string, a number, a Boolean) ... }
    property Result: Variant read FResult write FResult;
    { ... or a document (JsonObjectOf / JsonArrayOf); the call owns it }
    property ResultDoc: TJsonBaseObject read FResultDoc write SetResultDoc;
  end;

  TCommandHandler = reference to procedure(ACall: TCommandCall);
  TCommandText = reference to function: string;
  TCommand = class;
  TCustomCommandManager = class;

  /// <summary>명령이 해제되기 직전에 그 명령을 묶어 둔 쪽에 알리는 콜백.</summary>
  /// <remarks>받는 쪽은 들고 있던 명령 참조를 끊는다. 여기서 명령의 다른 멤버를 읽지 않는다.</remarks>
  TCommandFreedEvent = procedure(ACommand: TCommand) of object;

  /// <summary>
  ///   명령 상태 갱신 콜백
  /// </summary>
  TCommandUpdateProc = reference to procedure(ACmd: TCommand);

  /// <summary>
  ///   오래 걸리는 명령의 본문. 워커 스레드에서 돈다.
  /// </summary>
  /// <remarks>
  ///   주의: <b>여기서 UI 를 만지지 말 것</b> — 워커 스레드다. 화면에 알릴 것은
  ///   <paramref name="AProgress"/> 로 보내고, 끝난 뒤의 갱신은
  ///   <see cref="TCommand.OnAsyncDone"/> 에서 한다(그쪽은 메인 스레드다).
  ///   <para><paramref name="ACancelled"/> 를 주기적으로 확인해 True 면 곧바로 빠져나온다 —
  ///   확인하지 않으면 '취소' 를 눌러도 끝까지 돈다.</para>
  /// </remarks>
  /// <param name="AProgress">0..100 을 보고할 대상. <c>nil</c> 일 수 있다.</param>
  /// <param name="ACancelled">취소 여부를 묻는 함수.</param>
  TCommandAsyncProc = reference to procedure(const AProgress: TProc<Integer>;
    const ACancelled: TFunc<Boolean>);

  /// <summary>
  ///   통합 명령. 메뉴/툴바/단축키에서 공유됩니다.
  /// </summary>
  TCommand = class
  private
    { the registry's: a title asked each time (the language may change), the JSON handler and schema, the owner }
    FTitle: TCommandText;
    FSchema: string;
    FHandler: TCommandHandler;
    FOwner: Pointer;
    FCaption: string;
    FCategory: string;
    FChecked: Boolean;
    FDescription: string;
    FDisabledHint: string;
    FEnabled: Boolean;
    FFinishesEdit: Boolean;
    FFreeObservers: TList<TCommandFreedEvent>;   { 해제 통지 — 쓸 때 만든다 }
    FGroupIndex: Integer;
    FHint: string;
    FIconName: string;
    FManager: TCustomCommandManager;   { 등록된 매니저 — 라디오 그룹 형제를 찾는 데 쓴다 }
    FDefaultShortcut: string;      { Add 가 받은 단축키 — 키맵에 없는 명령을 되돌릴 자리 }
    FHotkeyAllowed: Boolean;       { Add 의 ARegisterHotkey — 나중에 받은 키에도 단축키 액션을 만들지 }
    FName: string;
    FShim: TObject;  { TActionShim — 키맵 변경 시 ShortCut 갱신 대상 }
    FShortcut: string;
    FSecondaryShortcuts: string;
    FUseCount: Integer;
    FRunning: Boolean;
    FProgress: Integer;
    FCancelToken: ICancellationToken;
    FAlive: IAliveToken;   { 해제된 명령을 비동기 콜백이 건드리지 않게 하는 표식 }
    FOnExecuteAsync: TCommandAsyncProc;
    FOnAsyncDone: TCommandUpdateProc;
    FOnProgress: TCommandUpdateProc;
    FLastUsed: TDateTime;
    FTag: NativeInt;
    FVisible: Boolean;

    { 조건자 — 매 갱신마다 다시 평가된다. OnUpdate 와 <b>따로</b> 두는 이유는
      EnabledIf 와 VisibleIf 를 함께 걸었을 때 서로 덮어쓰지 않게 하기 위해서다. }
    FEnabledPredicate: TFunc<Boolean>;
    FContextPredicate: TFunc<Boolean>;
    FVisiblePredicate: TFunc<Boolean>;

    { 실행 중에만 유효한 호출자. 재진입(명령이 다른 명령을 부르는 경우)에 대비해
      Execute 가 진입 시 저장하고 빠져나올 때 되돌린다. }
    FInvoker: TObject;

    FOnExecute: TProc;
    FOnExecuteParam: TProc<IValue>;
    FOnExecuteSender: TProc<TObject>;
    FOnUpdate: TCommandUpdateProc;

    procedure SetChecked(AValue: Boolean);
    function GetCaption: string;
    procedure RunAsync(ASender: TObject);
  public
    constructor Create(const AName: string);
    destructor Destroy; override;

    /// <summary>
    ///   이 명령이 해제될 때 불릴 콜백을 등록한다. 명령 <b>객체</b>를 쥐고 있는 쪽(메뉴 항목 등)이
    ///   묶을 때 부른다.
    /// </summary>
    /// <remarks>
    ///   주의: 명령은 매니저가 소유해 <c>Remove</c> 한 번에 사라진다 — 쥐고 있던 쪽이 그 사실을 모르면
    ///   다음에 그릴 때 해제된 객체를 읽는다. 받는 쪽이 먼저 사라지면
    ///   <see cref="RemoveFreeObserver"/> 로 해지해야 한다. 같은 콜백을 두 번 등록하지 않는다.
    /// </remarks>
    /// <param name="AHandler">해제 직전에 불릴 콜백.</param>
    procedure AddFreeObserver(const AHandler: TCommandFreedEvent);
    /// <summary>
    ///   <see cref="AddFreeObserver"/> 로 등록한 콜백을 해지한다. 등록되지 않았으면 아무 일도 하지 않는다.
    /// </summary>
    /// <param name="AHandler">등록할 때 넘긴 콜백.</param>
    procedure RemoveFreeObserver(const AHandler: TCommandFreedEvent);

    /// <summary>
    ///   명령을 실행합니다. Enabled일 때만 동작합니다.
    /// </summary>
    procedure Execute; overload;
    /// <summary>
    ///   파라미터를 넘겨 실행합니다(예: 열 레코드 id). Enabled일 때만 동작합니다.
    /// </summary>
    /// <param name="AParam">이름-값 파라미터. nil 이면 무인자 실행과 같다.</param>
    /// <remarks>
    ///   주의: 핸들러는 <b>하나만</b> 돈다 — <see cref="OnExecuteParam"/> → <see cref="OnExecuteSender"/>
    ///   → <see cref="OnExecute"/> 순으로 <b>먼저 지정된 하나</b>만 실행된다. <c>Vcl.ControlEvents</c> 의
    ///   "둘 다 호출" 규칙을 여기서는 따르지 않는다: 알림 이벤트와 달리 명령은
    ///   <b>두 번 실행되면 그 자체가 버그</b>다 (저장이 두 번 일어난다).
    /// </remarks>
    procedure Execute(const AParam: IValue); overload;
    /// <summary>
    ///   <b>호출자를 밝히며</b> 실행합니다. 툴바 버튼·메뉴 항목처럼 같은 명령을 거는 곳이
    ///   여럿일 때, 핸들러가 어디서 눌렸는지 구분할 수 있게 합니다. Enabled일 때만 동작합니다.
    /// </summary>
    /// <param name="AParam">이름-값 파라미터. nil 이면 무인자 실행과 같다.</param>
    /// <param name="ASender">
    ///   실행을 일으킨 객체(툴바 아이템·메뉴 아이템 등). 실행하는 동안
    ///   <see cref="Invoker"/> 로 읽을 수 있고, <see cref="OnExecuteSender"/> 에 그대로 전달된다.
    /// </param>
    /// <remarks>
    ///   주의: 인자 없는 <c>Execute</c> 오버로드와 헷갈리지 않도록 파라미터를 함께 받는다 —
    ///   <c>Execute(nil, LItem)</c> 처럼 부른다.
    /// </remarks>
    procedure Execute(const AParam: IValue; ASender: TObject); overload;

    /// <summary>
    ///   상태를 다시 계산합니다 — 조건자를 평가한 뒤 <c>OnUpdate</c> 를 부릅니다.
    /// </summary>
    /// <remarks>
    ///   주의: 소비자(툴바·메뉴·액션)는 이것을 직접 부르지 않는다. 유휴 시간에
    ///   <see cref="TCommandManager"/> 가 전부 한 번씩 돌려 주므로, 그리는 쪽은
    ///   그냥 <c>Enabled</c>/<c>Visible</c> 을 읽으면 된다(그릴 때마다 조건자를
    ///   평가하면 매 프레임 비용이 된다).
    /// </remarks>
    procedure DoUpdate;

    /// <summary>활성 여부를 매번 계산합니다. nil 이면 고정값(<c>Enabled</c>)을 씁니다.</summary>
    property EnabledPredicate: TFunc<Boolean> read FEnabledPredicate write FEnabledPredicate;
    /// <summary>
    ///   화면의 맥락 조건(앞에 편집기가 있다, 디버거가 멈췄다 ...) — 메뉴·도구 단추·단축키가 본다.
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="EnabledPredicate"/> 와 다르다. 인자를 준 호출(열린 API 가 대상 파일을 이름으로 준다)은
    ///   자기 대상을 스스로 정하므로 이 조건을 보지 않는다 — 앞에 다른 탭이 있어도 그 파일에서 돈다.
    /// </remarks>
    property ContextPredicate: TFunc<Boolean> read FContextPredicate write FContextPredicate;
    /// <summary>표시 여부를 매번 계산합니다.</summary>
    property VisiblePredicate: TFunc<Boolean> read FVisiblePredicate write FVisiblePredicate;

    /// <summary>명령 분류(예: '파일', '편집'). 팔레트·단축키 설정 화면이 이것으로 묶습니다.</summary>
    /// <remarks>
    ///   주의: 명령이 수십 개를 넘으면 <b>분류 없이는 찾을 수 없다</b>. 비워 두면 분류 없는
    ///   묶음으로 들어간다.
    ///   <para>이름을 도트 네임스페이스(<c>file.save</c>)로 지었다면 앞머리를 그대로
    ///   쓰는 것이 자연스럽다 — 다만 <b>표시용</b>이므로 번역된 이름을 넣어도 된다.</para>
    /// </remarks>
    property Category: string read FCategory write FCategory;

    /// <summary>지금 실행할 수 <b>없는 이유</b>. 비활성일 때 툴팁·스크린 리더가 이것을 읽습니다.</summary>
    /// <remarks>
    ///   주의: <b>단추가 회색인데 왜인지 모르는 것</b>은 흔한 실패다. 여기에 한 줄을 적어 두면
    ///   그 자리에서 답이 된다 — "먼저 행을 선택하세요", "문서를 저장한 뒤에 할 수 있습니다".
    ///   <para>비어 있으면 종전과 같이 평범한 힌트만 나간다(무회귀).</para>
    ///   <para>조건에 따라 이유가 달라지면 <see cref="OnUpdate"/> 에서 갈아 끼운다 —
    ///   유휴마다 도는 자리가 이미 있으므로 조건자를 하나 더 두지 않는다.</para>
    /// </remarks>
    /// <example>
    ///   <code>
    ///   LCmd.EnabledPredicate := function: Boolean begin Result := Grid.SelectedCount &gt; 0; end;
    ///   LCmd.DisabledHint := '먼저 행을 선택하세요';
    ///   </code>
    /// </example>
    property DisabledHint: string read FDisabledHint write FDisabledHint;

    /// <summary>툴바·메뉴·명령 팔레트에 표시되는 명령 제목.</summary>
    property Caption: string read GetCaption write FCaption;
    /// <summary>
    ///   체크(토글) 상태. <see cref="GroupIndex"/> 가 0 이 아니면 <b>라디오</b>로 동작해,
    ///   True 로 바꾸는 순간 같은 그룹의 다른 명령이 모두 꺼집니다.
    /// </summary>
    property Checked: Boolean read FChecked write SetChecked;
    /// <summary>
    ///   라디오 그룹 번호. <b>0(기본)이면 배타가 아닌 단순 토글</b>입니다.
    /// </summary>
    /// <remarks>
    ///   보기 모드(목록/타일/상세)나 정렬 방향처럼 <b>여럿 중 하나만</b> 켜져야 하는 것을
    ///   명령으로 만들 때 쓴다. 배타는 <b>같은 매니저 안에서만</b> 적용된다 — 폼 스코프
    ///   명령이 전역 스코프의 같은 그룹 번호를 끄지 않는다(스코프가 다르면 남남이다).
    /// </remarks>
    property GroupIndex: Integer read FGroupIndex write FGroupIndex;
    /// <summary>
    ///   툴팁 내 구분선 아래 표시되는 상세 설명. 비어있으면 단일 행 툴팁.
    /// </summary>
    property Description: string read FDescription write FDescription;
    /// <summary>명령을 실행할 수 있는지 나타낸다. <see cref="EnabledPredicate"/> 가 있으면 갱신할 때 그 결과로 바뀐다.</summary>
    property Enabled: Boolean read FEnabled write FEnabled;
    /// <summary>
    ///   단축키·툴바·메뉴·리본으로 실행하기 전에 치던 칸을 확정하는가. 기본 True. 값이 될 수 없으면 실행하지 않는다.
    ///   값과 상관없는 명령(닫기, 도움말)과 치던 글을 다루거나 버리는 명령(굵게, 취소)은 끈다.
    /// </summary>
    property FinishesEdit: Boolean read FFinishesEdit write FFinishesEdit;
    /// <summary>
    ///   툴팁 텍스트. 비어있으면 Caption + Shortcut 조합.
    /// </summary>
    property Hint: string read FHint write FHint;
    /// <summary>연결된 툴바·메뉴에서 표시할 SVG 아이콘을 찾는 데 쓰는 이름.</summary>
    property IconName: string read FIconName write FIconName;
    /// <summary>매니저가 명령을 등록하고 찾을 때 쓰는 고유 키.</summary>
    property Name: string read FName;
    /// <summary>제목을 그때그때 돌려주는 함수(언어가 바뀌어도 따로 할 일이 없다). 있으면 <see cref="Caption"/> 이 이것을 쓴다.</summary>
    property Title: TCommandText read FTitle write FTitle;
    /// <summary>인자의 JSON 스키마(인자를 받지 않으면 빈 문자열).</summary>
    property Schema: string read FSchema write FSchema;
    /// <summary>
    ///   <see cref="ExecuteCommand"/> 가 부르는 본문: 인자(JSON)를 읽고 결과를 둔다. 없으면 <see cref="Execute"/> 가 돈다.
    /// </summary>
    property Handler: TCommandHandler read FHandler write FHandler;
    /// <summary>등록한 쪽(패키지 핸들 등). <see cref="UnregisterCommands"/> 가 이것으로 한꺼번에 내린다.</summary>
    property Owner: Pointer read FOwner write FOwner;
    /// <summary>이 명령을 가진 매니저(라디오 그룹 형제를 찾고 실행 전후를 알린다). 레지스트리 명령은 nil.</summary>
    property Manager: TCustomCommandManager read FManager write FManager;
    /// <summary>매니저가 단축키용으로 만든 VCL 액션. 명령이 해제될 때 함께 풀린다.</summary>
    property Shim: TObject read FShim write FShim;
    /// <summary>매니저의 Add 가 받은 단축키 — 키맵에 없는 명령을 되돌릴 자리.</summary>
    property DefaultShortcut: string read FDefaultShortcut write FDefaultShortcut;
    /// <summary>매니저의 Add 의 ARegisterHotkey — 나중에 받은 키에도 단축키 액션을 만들지.</summary>
    property HotkeyAllowed: Boolean read FHotkeyAllowed write FHotkeyAllowed;
    /// <summary>지금 실행할 수 있는지: <see cref="Enabled"/> 이고, 조건자가 있으면 그것도 참.</summary>
    function IsEnabled: Boolean;
    /// <summary>화면에서 지금 고를 수 있는지: <see cref="IsEnabled"/> 이고 맥락 조건도 참(메뉴·도구 단추·단축키).</summary>
    function IsAvailable: Boolean;
    /// <summary>툴팁·메뉴에 표시하고 단축키 조회에 쓰는 주 단축키 문자열.</summary>
    /// <remarks>주의: 이 값만 바꾸면 매니저가 이미 등록한 VCL 액션은 기존 키를 유지한다.</remarks>
    property Shortcut: string read FShortcut write FShortcut;

    /// <summary>보조 단축키 — 세미콜론으로 여럿을 적는다(<c>F2;Ctrl+R</c>).</summary>
    /// <remarks>
    ///   주의: 같은 명령에 두 키를 걸고 싶은 자리가 있다(<c>Ctrl+S</c> 와 <c>F2</c>). 주 단축키는
    ///   <see cref="Shortcut"/> 하나로 두어 <b>화면에 무엇을 적을지</b>가 흔들리지 않게 하고,
    ///   나머지는 여기에 모은다 — 툴팁·메뉴에는 주 단축키만 나온다.
    ///   <para>등록은 <see cref="TCommandManager.Add"/> 가 하지 않는다.
    ///   <see cref="TCommandManager.RegisterSecondary"/> 를 따로 부른다 — 이미 등록된
    ///   명령에 나중에 얹는 것이 보통이기 때문이다.</para>
    /// </remarks>
    property SecondaryShortcuts: string read FSecondaryShortcuts write FSecondaryShortcuts;

    /// <summary>이 명령이 실행된 횟수(이번 실행 중 누적).</summary>
    /// <remarks>주의: 명령 팔레트가 자주 쓰는 것을 위로 올릴 때 쓴다.</remarks>
    property UseCount: Integer read FUseCount;
    /// <summary>마지막으로 실행된 시각. 한 번도 실행하지 않았으면 0.</summary>
    property LastUsed: TDateTime read FLastUsed;

    /// <summary>오래 걸리는 본문. 지정하면 <see cref="Execute"/> 가 워커 스레드로 돌린다.</summary>
    /// <remarks>
    ///   주의: <b>지정하는 순간 그 명령은 비동기가 된다</b> — <c>Execute</c> 가 곧바로 돌아오고
    ///   본문은 뒤에서 돈다. 동기 핸들러(<see cref="OnExecute"/> 등)보다 <b>앞선다</b>.
    ///   <para>주의: <b>도는 동안 다시 실행되지 않는다</b>(<see cref="Running"/> 이 True 면
    ///   <c>Execute</c> 가 물러난다) — 저장이 두 번 걸리는 것을 막는다.</para>
    /// </remarks>
    property OnExecuteAsync: TCommandAsyncProc read FOnExecuteAsync write FOnExecuteAsync;
    /// <summary>비동기 본문이 끝난 뒤 <b>메인 스레드</b>에서 불린다(실패해도 불린다).</summary>
    property OnAsyncDone: TCommandUpdateProc read FOnAsyncDone write FOnAsyncDone;
    /// <summary>진행률이 바뀔 때 <b>메인 스레드</b>에서 불린다. <see cref="Progress"/> 를 읽는다.</summary>
    property OnProgress: TCommandUpdateProc read FOnProgress write FOnProgress;

    /// <summary>비동기 본문이 지금 도는 중인가.</summary>
    property Running: Boolean read FRunning;
    /// <summary>마지막으로 보고된 진행률(0..100).</summary>
    property Progress: Integer read FProgress;

    /// <summary>도는 중인 비동기 본문에 취소를 요청한다.</summary>
    /// <remarks>
    ///   주의: <b>즉시 멈추지 않는다</b> — 본문이 <c>ACancelled</c> 를 확인하는 자리에서 빠져나온다.
    ///   확인하지 않는 본문은 끝까지 돈다.
    /// </remarks>
    procedure Cancel;
    /// <summary>호출자 코드에서 명령에 붙여 둘 정수 값.</summary>
    property Tag: NativeInt read FTag write FTag;
    /// <summary>
    ///   표시 여부. False 면 이 명령에 묶인 툴바·메뉴 항목이 <b>사라집니다</b>.
    /// </summary>
    /// <remarks>권한이 없는 기능을 흐리게 두지 않고 감출 때 쓴다(TAction.Visible 과 같은 역할).</remarks>
    property Visible: Boolean read FVisible write FVisible;

    /// <summary>
    ///   실행을 일으킨 객체 — <b>실행하는 동안에만</b> 유효하고, 그 밖에서는 nil 입니다.
    /// </summary>
    /// <remarks>
    ///   <see cref="OnExecute"/> 처럼 인자를 받지 않는 기존 핸들러가 호출자를 알아야 할 때
    ///   쓴다(핸들러 시그니처를 바꾸지 않고 출처를 구분하는 길). 호출자를 넘기지 않은
    ///   <c>Execute</c> 로 실행되면 nil 이다.
    /// </remarks>
    property Invoker: TObject read FInvoker;

    /// <summary>비동기·파라미터·호출자 실행 핸들러가 모두 비어 있을 때 호출되는 무인자 실행 본문.</summary>
    property OnExecute: TProc read FOnExecute write FOnExecute;
    /// <summary>
    ///   파라미터를 받는 실행 본문. 지정하면 <see cref="OnExecute"/> 보다 우선한다.
    /// </summary>
    property OnExecuteParam: TProc<IValue> read FOnExecuteParam write FOnExecuteParam;
    /// <summary>
    ///   <b>호출자를 받는</b> 실행 본문. <see cref="OnExecuteParam"/> 보다는 뒤,
    ///   <see cref="OnExecute"/> 보다는 앞선다.
    /// </summary>
    /// <remarks>
    ///   같은 명령을 툴바·메뉴·컨텍스트 메뉴에 함께 걸고 출처에 따라 다르게 동작해야 할 때 쓴다.
    ///   <c>ASender</c> 는 <see cref="Execute(IValue;TObject)"/> 로 넘긴 객체이며,
    ///   호출자를 밝히지 않은 경로로 실행되면 nil 이다.
    /// </remarks>
    property OnExecuteSender: TProc<TObject> read FOnExecuteSender write FOnExecuteSender;
    /// <summary>활성·표시 조건자를 평가한 뒤 명령 객체를 넘겨 상태를 갱신하게 하는 콜백.</summary>
    property OnUpdate: TCommandUpdateProc read FOnUpdate write FOnUpdate;
  end;

  /// <summary>
  ///   이름으로 찾는 명령 모음의 바탕 — 명령이 자기 매니저에게 바라는 것(형제 목록, 실행 전후 알림)만 둔다.
  ///   단축키·키맵·유휴 갱신은 <c>Vcl.CommandManager.TCommandManager</c> 가 한다.
  /// </summary>
  TCustomCommandManager = class
  protected
    FItems: TObjectDictionary<string, TCommand>;
    FOnBeforeExecute: TCommandUpdateProc;
    FOnAfterExecute: TCommandUpdateProc;
  public
    /// <summary>이름 → 명령. 매니저가 소유한다.</summary>
    property Items: TObjectDictionary<string, TCommand> read FItems;
    /// <summary>명령이 실행되기 직전에 불린다.</summary>
    property OnBeforeExecute: TCommandUpdateProc read FOnBeforeExecute write FOnBeforeExecute;
    /// <summary>명령이 끝난 뒤(예외로 빠져나가도) 불린다.</summary>
    property OnAfterExecute: TCommandUpdateProc read FOnAfterExecute write FOnAfterExecute;
  end;


{ Register (or replace: the same id again) a command. }
var
  { where a command registered without a schema gets one (an application's API definitions: the IDE's IdeApiDefs,
    generated); nil: none }
  CommandSchemaFor: function(const AId: string): string = nil;

function RegisterCommand(const AId: string; const ATitle: TCommandText; const AHandler: TCommandHandler;
  const ACategory: string = ''; const AShortcut: string = ''; const AIcon: string = '';
  const ASchema: string = ''; AOwner: Pointer = nil): TCommand;
procedure UnregisterCommand(const AId: string);
{ every command AOwner registered }
procedure UnregisterCommands(AOwner: Pointer);
function FindCommand(const AId: string): TCommand;
function CommandIds: TArray<string>;

{ Run a command: AArgsJson an object ('' for none). The result as JSON
  ('null' when it set none). ECommandError: no such command, not enabled (no arguments: not available, its
  ContextPredicate asked too),
  arguments that are not an object, or what the handler raised. }
function ExecuteCommand(const AId: string; const AArgsJson: string = ''; AFromOutside: Boolean = False): string;
{ The message of the last command that failed ('' when the last one ran) - what a plugin cannot read from its exception }
function LastCommandError: string;
{ Told each command's id as ExecuteCommand runs it (after its checks, before its handler) - a menu, a key, a tool
  button and the open API all run commands through it. nil: no one told. }
procedure SetCommandRunObserver(const AObserver: TProc<string>);
{ Asked before a command another program called runs, and before one that such a command runs in its turn: why it may
  not ('' when it may), from its id and arguments (nil: none). The refusal is the ECommandError the caller gets. }
procedure SetOutsideGuard(const AGuard: TFunc<string, TJsonObject, string>);
{ The screen's context of every command by its id (an IDE's table: what each needs, asked of its state): True
  when the command can be picked now. Asked by TCommand.IsAvailable with the command's own ContextPredicate -
  it outlives a command registered again under the same id. nil: no one asked. }
procedure SetCommandContext(const AContext: TFunc<string, Boolean>);

{ The command whose shortcut is AShortcut ('Ctrl+S', any case), or nil. }
function CommandForShortcut(const AShortcut: string): TCommand;
{ A key as menus write it: Shift+Ctrl+Alt+<key> ('' for a key no shortcut uses).
  AKey: a virtual key; the modifiers as they are down. }
function KeyShortcutText(AKey: Word; AShift, ACtrl, AAlt: Boolean): string;
{ Run the command whose shortcut the key is: True when there is one. }
function RunKeyShortcut(AKey: Word; AShift, ACtrl, AAlt: Boolean): Boolean;
{ a menu item's, a button's: the command run when it can run now, else nothing. What shows it is drawn a moment
  later than what it stands for: held down, Ctrl+Z came once more than there was to undo }
procedure RunCommandFromScreen(const AId: string);
{ the command that runs came from outside the application (its API), not from the screen }
function InOutsideCommand: Boolean;

(* every command as JSON: [{"id", "title", "category", "shortcut", "icon",
  "enabled", "schema"}], by id *)
function CommandsJson: string;

type
  TCommandsListener = procedure;
{ Called when commands are registered or taken away (a menu built from them). }
procedure AddCommandsListener(AListener: TCommandsListener);
procedure RemoveCommandsListener(AListener: TCommandsListener);

implementation

uses
  System.Log,
  System.Lang;

var
  GCommands: TStringList;   // id -> TCommand, sorted
  GListeners: array of TCommandsListener;

procedure NotifyListeners;
begin
  for var Listener in Copy(GListeners) do
    Listener();
end;

procedure AddCommandsListener(AListener: TCommandsListener);
begin
  GListeners := GListeners + [AListener];
end;

procedure RemoveCommandsListener(AListener: TCommandsListener);
begin
  for var Index := High(GListeners) downto 0 do
    if @GListeners[Index] = @AListener then
      Delete(GListeners, Index, 1);
end;

{ TCommandCall }

destructor TCommandCall.Destroy;
begin
  FArgs.Free;
  FResultDoc.Free;
  inherited Destroy;
end;

procedure TCommandCall.SetResultDoc(AValue: TJsonBaseObject);
begin
  if AValue = FResultDoc then
    Exit;
  FResultDoc.Free;
  FResultDoc := AValue;
end;

function TCommandCall.HasArg(const AName: string): Boolean;
begin
  Result := Assigned(FArgs) and FArgs.Contains(AName) and not FArgs.Values[AName].IsNull;
end;

function TCommandCall.ArgText(const AName, ADefault: string): string;
begin
  Result := if HasArg(AName) then FArgs.S[AName] else ADefault;
end;

function TCommandCall.ArgInt(const AName: string; ADefault: Integer): Integer;
begin
  if not HasArg(AName) then
    Exit(ADefault);
  { 5 or 5.0: JSON has one kind of number; text that is not one: the default }
  var Number: Double;
  if TryStrToFloat(FArgs.S[AName], Number, TFormatSettings.Invariant) then
    Result := Round(Number)
  else
    Result := ADefault;
end;

{$REGION 'TCommand'}

constructor TCommand.Create(const AName: string);
begin
  inherited Create;

  { 주의: 해제되면 이 표식이 꺼지고, 아직 돌고 있던 비동기 명령의 콜백은 스스로 물러난다. }
  FAlive := TAsync.NewAliveToken;

  FName := AName;
  FEnabled := True;
  FFinishesEdit := True;
  FChecked := False;
  FVisible := True;
end;

function TCommand.GetCaption: string;
begin
  if Assigned(FTitle) then
  begin
    Exit(FTitle());
  end;

  Result := if FCaption <> '' then FCaption else FName;
end;

function TCommand.IsEnabled: Boolean;
begin
  Result := FEnabled and (not Assigned(FEnabledPredicate) or FEnabledPredicate());
end;

var
  GCommandContext: TFunc<string, Boolean>;

procedure SetCommandContext(const AContext: TFunc<string, Boolean>);
begin
  GCommandContext := AContext;
end;

function TCommand.IsAvailable: Boolean;
begin
  Result := IsEnabled and (not Assigned(FContextPredicate) or FContextPredicate()) and
    (not Assigned(GCommandContext) or GCommandContext(Name));
end;

procedure TCommand.SetChecked(AValue: Boolean);
begin
  if FChecked = AValue then
  begin
    Exit;
  end;

  FChecked := AValue;

  { GroupIndex 0 은 배타가 아닌 단순 토글 — 형제를 건드리지 않는다.
    끄는 방향(False)도 마찬가지다. 라디오는 "켜면 나머지가 꺼진다"만 강제하고,
    마지막 하나를 끄는 것은 막지 않는다(호출자가 정할 문제다). }
  if (FGroupIndex = 0) or not AValue or not Assigned(FManager) then
  begin
    Exit;
  end;

  for var LPair in FManager.Items do
  begin
    var LSibling := LPair.Value;
    if (LSibling <> Self) and (LSibling.FGroupIndex = FGroupIndex) then
    begin
      { 주의: 필드에 직접 대입한다 — 세터를 타면 서로를 끄며 재귀한다
        (TMenuItem.SetChecked 이 같은 이유로 같은 방식을 쓴다). }
      LSibling.FChecked := False;
    end;
  end;
end;

procedure TCommand.Cancel;
begin
  if Assigned(FCancelToken) then
  begin
    FCancelToken.Cancel;
  end;
end;

procedure TCommand.RunAsync(ASender: TObject);
begin
  FRunning := True;
  FProgress := 0;
  FCancelToken := TAsync.NewCancellationToken;

  var LBody := FOnExecuteAsync;
  var LToken := FCancelToken;
  var LSelf := Self;

  { 주의: <b>세 콜백이 모두 이 명령을 만진다</b>(진행률·완료·실패). 본문이 도는 동안
    명령 목록이 비워지면 셋 다 해제된 메모리를 건드린다 — 표식을 함께 캡처해
    들어올 때마다 확인한다. }
  var LAlive := FAlive;

  TAsync.Run(
    procedure
    begin
      LBody(
        { 진행률 — 워커에서 부르므로 메인으로 넘겨 알린다. }
        procedure(AValue: Integer)
        begin
          TAsync.Post(
            procedure
            begin
              if not LAlive.Alive then
              begin
                Exit;
              end;

              LSelf.FProgress := AValue;
              if Assigned(LSelf.FOnProgress) then
              begin
                LSelf.FOnProgress(LSelf);
              end;
            end);
        end,
        function: Boolean
        begin
          Result := LToken.IsCancelled;
        end);
    end,
    { 끝났을 때 — TAsync 가 메인 스레드에서 부른다. }
    procedure
    begin
      if not LAlive.Alive then
      begin
        Exit;
      end;

      LSelf.FRunning := False;
      LSelf.FCancelToken := nil;

      if Assigned(LSelf.FOnAsyncDone) then
      begin
        LSelf.FOnAsyncDone(LSelf);
      end;

      if Assigned(LSelf.FManager) and Assigned(LSelf.FManager.OnAfterExecute) then
      begin
        LSelf.FManager.OnAfterExecute(LSelf);
      end;
    end,
    { 실패해도 도는 중 표시는 반드시 걷는다 — 안 그러면 그 명령이 영영 잠긴다. }
    procedure(AError: Exception)
    begin
      { 주의: 실패 경로에서도 확인한다 — 오류 로그는 남기되 해제된 객체의 이름을 읽지 않는다. }
      if not LAlive.Alive then
      begin
        TLog.Instance.Error(SRes(@SCommandAsyncOnDisposedFailedFormat, [AError.ClassName, AError.Message]), 'CMD');
        Exit;
      end;

      LSelf.FRunning := False;
      LSelf.FCancelToken := nil;

      TLog.Instance.Error(SRes(@SCommandExecuteFailedFormat, [LSelf.FName, AError.ClassName, AError.Message]), 'CMD');

      if Assigned(LSelf.FOnAsyncDone) then
      begin
        LSelf.FOnAsyncDone(LSelf);
      end;
    end);
end;

procedure TCommand.DoUpdate;
begin
  if Assigned(FEnabledPredicate) then
  begin
    FEnabled := FEnabledPredicate();
  end;

  if Assigned(FVisiblePredicate) then
  begin
    FVisible := FVisiblePredicate();
  end;

  { 주의: <b>필드에서 바로 부르지 않는다 — 지역 변수로 받아 참조를 붙든 채 부른다.</b>
    핸들러 <b>안에서</b> 이 프로퍼티가 다시 대입되면(예: <c>TCommandItem</c> 의
    <c>Enabled</c> 세터가 <c>Apply</c> 를 불러 콜백을 새로 감싼다) 필드가 가리키던
    익명 메서드의 참조 카운트가 <b>0 이 되어 실행 도중에 해제된다</b>. 지역 변수가
    그 한 참조를 잡아 두면 돌아올 때까지 살아 있다.
    주의: 아래 <c>Execute</c> 도 같은 이유로 같은 모양이다. }
  var LOnUpdate := FOnUpdate;
  if Assigned(LOnUpdate) then
  begin
    LOnUpdate(Self);
  end;
end;

procedure TCommand.Execute;
begin
  Execute(nil);
end;

procedure TCommand.Execute(const AParam: IValue);
begin
  Execute(AParam, nil);
end;

procedure TCommand.Execute(const AParam: IValue; ASender: TObject);
begin
  if not FEnabled then
  begin
    Exit;
  end;

  { 호출자를 실행하는 동안만 노출한다. 명령 본문이 또 다른 명령을 부를 수 있으므로
    이전 값을 저장해 두고 반드시 되돌린다(예외로 빠져나가도 마찬가지). }
  { 주의: 도는 중이면 다시 시작하지 않는다 — 저장이 두 번 걸리는 것을 막는다. }
  if FRunning then
  begin
    Exit;
  end;

  { 주의: 쓰임새 통계 — 팔레트가 자주 쓰는 것을 위로 올린다. 실행이 실패해도 시도는 있었으므로
    본문보다 앞에서 센다. }
  Inc(FUseCount);
  FLastUsed := Now;

  if Assigned(FManager) and Assigned(FManager.OnBeforeExecute) then
  begin
    FManager.OnBeforeExecute(Self);
  end;

  { 주의: 비동기 본문이 있으면 그것이 이긴다 — 지정한 쪽이 의도한 실행 방식이다. }
  if Assigned(FOnExecuteAsync) then
  begin
    RunAsync(ASender);
    Exit;
  end;

  var LPrevInvoker := FInvoker;
  FInvoker := ASender;
  try
    { 주의: 지역 변수로 받아 부른다 — 본문이 이 명령의 핸들러를 갈아 끼우면 필드 참조만으로는
      <b>실행 도중에 해제</b>된다(<see cref="DoUpdate"/> 의 주석 참조). }

    { 파라미터 핸들러가 우선 — 하나만 돈다(중복 실행 방지). }
    var LOnParam := FOnExecuteParam;
    if Assigned(LOnParam) then
    begin
      LOnParam(AParam);

      Exit;
    end;

    var LOnSender := FOnExecuteSender;
    if Assigned(LOnSender) then
    begin
      LOnSender(ASender);

      Exit;
    end;

    var LOnExecute := FOnExecute;
    if Assigned(LOnExecute) then
    begin
      LOnExecute();
    end;
  finally
    FInvoker := LPrevInvoker;

    { 예외로 빠져나가도 불린다 — 관찰자는 시작과 끝의 짝을 셀 수 있어야 한다. }
    if Assigned(FManager) and Assigned(FManager.OnAfterExecute) then
    begin
      FManager.OnAfterExecute(Self);
    end;
  end;
end;

destructor TCommand.Destroy;
begin
  { 주의: 가장 먼저 끈다 — 돌고 있던 비동기 명령이 끝나며 부를 콜백이 이 객체를 만지지
    않게 한다. 취소는 협조적이라(IsCancelled 를 본문이 확인해야 한다) 지금 당장 멈추지
    않는다 — 그래서 "이미 없다"는 표식이 따로 필요하다. }
  if Assigned(FAlive) then
  begin
    FAlive.Alive := False;
  end;

  Cancel;

  // 이 명령을 참조하는 shim 의 링크를 끊고 shim 을 푼다 — 명령이 먼저 해제된 뒤(매니저 Destroy 의 FItems.Free)
  // shim(FOwner 소유라 매니저보다 오래 생존)의 DoExec 가 freed 명령을 Execute 하는 UAF 방지.
  // 주의: 링크만 끊고 두면 Remove 한 명령마다 단축키 액션이 소유자(폼)에 하나씩 쌓인다 — 확장을 싣고 내릴
  //   때마다 자란다. shim 이 먼저 죽었으면 그 소멸자가 FShim 을 비워 두므로 여기서는 산 것만 푼다.
  if Assigned(FShim) then
  begin
    var LShim := FShim;
    FShim := nil;
    LShim.Free;
  end;

  { 묶어 둔 쪽(메뉴 항목 등)에 알린다. 목록을 먼저 떼어 둔다 — 콜백이 해지를 불러도
    순회 중인 목록이 바뀌지 않게. }
  var LObservers := FFreeObservers;
  FFreeObservers := nil;
  if Assigned(LObservers) then
  begin
    try
      for var LHandler in LObservers.ToArray do
      begin
        LHandler(Self);
      end;
    finally
      LObservers.Free;
    end;
  end;

  inherited;
end;

procedure TCommand.AddFreeObserver(const AHandler: TCommandFreedEvent);
begin
  if not Assigned(AHandler) then
  begin
    Exit;
  end;

  if not Assigned(FFreeObservers) then
  begin
    FFreeObservers := TList<TCommandFreedEvent>.Create;
  end;

  FFreeObservers.Add(AHandler);
end;

procedure TCommand.RemoveFreeObserver(const AHandler: TCommandFreedEvent);
begin
  if Assigned(FFreeObservers) then
  begin
    FFreeObservers.Remove(AHandler);
  end;
end;

{$ENDREGION}


function RegisterCommand(const AId: string; const ATitle: TCommandText; const AHandler: TCommandHandler;
  const ACategory, AShortcut, AIcon, ASchema: string; AOwner: Pointer): TCommand;
begin
  if Trim(AId) = '' then
    raise ECommandError.Create('a command needs an id');
  var Index := GCommands.IndexOf(AId);
  if Index >= 0 then
  begin
    GCommands.Objects[Index].Free;
    GCommands.Delete(Index);
  end;
  Result := TCommand.Create(AId);
  Result.Title := ATitle;
  Result.Handler := AHandler;
  Result.Category := ACategory;
  Result.Shortcut := AShortcut;
  Result.IconName := AIcon;
  Result.Schema := if (ASchema = '') and Assigned(CommandSchemaFor) then CommandSchemaFor(AId) else ASchema;
  Result.Owner := AOwner;
  GCommands.AddObject(AId, Result);
  NotifyListeners;
end;

procedure UnregisterCommand(const AId: string);
begin
  var Index := GCommands.IndexOf(AId);
  if Index < 0 then
    Exit;
  GCommands.Objects[Index].Free;
  GCommands.Delete(Index);
  NotifyListeners;
end;

procedure UnregisterCommands(AOwner: Pointer);
begin
  var Removed := False;
  for var Index := GCommands.Count - 1 downto 0 do
    if TCommand(GCommands.Objects[Index]).Owner = AOwner then
    begin
      GCommands.Objects[Index].Free;
      GCommands.Delete(Index);
      Removed := True;
    end;
  if Removed then
    NotifyListeners;
end;

function FindCommand(const AId: string): TCommand;
begin
  var Index := GCommands.IndexOf(AId);
  Result := if Index >= 0 then TCommand(GCommands.Objects[Index]) else nil;
end;

function CommandIds: TArray<string>;
begin
  Result := nil;
  for var Index := 0 to GCommands.Count - 1 do
    Result := Result + [GCommands[Index]];
end;

var
  GCommandRunObserver: TProc<string>;
  GLastCommandError: string;
  GOutsideGuard: TFunc<string, TJsonObject, string>;
  { a command from outside is running: what it runs is from outside too }
  GInOutsideCommand: Boolean;

procedure SetOutsideGuard(const AGuard: TFunc<string, TJsonObject, string>);
begin
  GOutsideGuard := AGuard;
end;

procedure SetCommandRunObserver(const AObserver: TProc<string>);
begin
  GCommandRunObserver := AObserver;
end;

function RunCommand(const AId, AArgsJson: string; AFromOutside: Boolean): string; forward;

function InOutsideCommand: Boolean;
begin
  Result := GInOutsideCommand;
end;

function LastCommandError: string;
begin
  Result := GLastCommandError;
end;

function ExecuteCommand(const AId, AArgsJson: string; AFromOutside: Boolean): string;
begin
  GLastCommandError := '';
  try
    Result := RunCommand(AId, AArgsJson, AFromOutside);
  except
    on E: Exception do
    begin
      { a caller across a COM-rule boundary (a plugin) gets no message from an exception: it asks for this }
      GLastCommandError := if E.Message = '' then E.ClassName else E.Message;
      raise;
    end;
  end;
end;

function RunCommand(const AId, AArgsJson: string; AFromOutside: Boolean): string;
begin
  var Command := FindCommand(AId);
  if Command = nil then
    raise ECommandError.CreateFmt('no command "%s"', [AId]);
  { without arguments the call is the screen's (a menu, a key, a tool button): its context asked too }
  if not (if Trim(AArgsJson) = '' then Command.IsAvailable else Command.IsEnabled) then
    raise ECommandError.CreateFmt('the command "%s" cannot run now', [AId]);
  var WasOutside := GInOutsideCommand;
  var IsOutside := AFromOutside or WasOutside;
  var Call := TCommandCall.Create;
  try
    if Trim(AArgsJson) <> '' then
    begin
      Call.FArgs := ParseJsonObject(AArgsJson);
      if Call.FArgs = nil then
        raise ECommandError.CreateFmt('%s: the arguments are not a JSON object', [AId]);
    end;
    Call.FResult := Null;
    Call.FFromOutside := IsOutside;
    if IsOutside and Assigned(GOutsideGuard) then
    begin
      var Refusal := GOutsideGuard(AId, Call.FArgs);
      if Refusal <> '' then
        raise ECommandError.CreateFmt('%s: %s', [AId, Refusal]);
    end;
    GInOutsideCommand := IsOutside;
    if Assigned(GCommandRunObserver) then
      GCommandRunObserver(AId);
    try
      if Assigned(Command.Handler) then
        Command.Handler(Call)
      else
        Command.Execute;
    except
      on E: ECommandError do
        raise;
      on E: Exception do
        raise ECommandError.CreateFmt('%s: %s', [AId, E.Message]);
    end;
    Result := if Assigned(Call.FResultDoc) then Call.FResultDoc.ToJSON(True) else JsonValueText(Call.FResult);
  finally
    GInOutsideCommand := WasOutside;
    Call.Free;
  end;
end;

function CommandForShortcut(const AShortcut: string): TCommand;
begin
  if Trim(AShortcut) = '' then
    Exit(nil);
  for var Index := 0 to GCommands.Count - 1 do
    if SameText(TCommand(GCommands.Objects[Index]).Shortcut, AShortcut) then
      Exit(TCommand(GCommands.Objects[Index]));
  Result := nil;
end;

function KeyShortcutText(AKey: Word; AShift, ACtrl, AAlt: Boolean): string;
begin
  var Name := '';
  case AKey of
    $70..$7B: Name := 'F' + IntToStr(AKey - $70 + 1);       { VK_F1..VK_F12 }
    $0D: Name := 'Enter';
    $2E: Name := 'Del';
    $23: Name := 'End';
    Ord('0')..Ord('9'), Ord('A')..Ord('Z'): Name := Chr(AKey);
    { the moving and other named keys (Alt+Up, Shift+Ctrl+Space, Ctrl+Tab) }
    $09: Name := 'Tab';
    $1B: Name := 'Esc';
    $20: Name := 'Space';
    $21: Name := 'PgUp';
    $22: Name := 'PgDn';
    $24: Name := 'Home';
    $25: Name := 'Left';
    $26: Name := 'Up';
    $27: Name := 'Right';
    $28: Name := 'Down';
    $2D: Name := 'Ins';
    { the punctuation keys menus name: Ctrl+. (IDE Insight), Ctrl+/ (comment) }
    $BA: Name := ';';
    $BB: Name := '=';
    $BC: Name := ',';
    $BD: Name := '-';
    $BE: Name := '.';
    $BF: Name := '/';
  else
    Exit('');
  end;
  Result := '';
  if AShift then Result := Result + 'Shift+';
  if ACtrl then Result := Result + 'Ctrl+';
  if AAlt then Result := Result + 'Alt+';
  Result := Result + Name;
end;

function RunKeyShortcut(AKey: Word; AShift, ACtrl, AAlt: Boolean): Boolean;
begin
  var Command := CommandForShortcut(KeyShortcutText(AKey, AShift, ACtrl, AAlt));
  { as RunCommand asks of the screen's calls: only enabled, a key with nothing to do (Ctrl+Z on a form not changed)
    raised an error }
  Result := Assigned(Command) and Command.IsAvailable;
  if Result then
    ExecuteCommand(Command.Name);
end;

procedure RunCommandFromScreen(const AId: string);
begin
  var Command := FindCommand(AId);
  if not Assigned(Command) or Command.IsAvailable then
    ExecuteCommand(AId);
end;

function CommandsJson: string;
begin
  var List := TJsonArray.Create;
  try
    for var Index := 0 to GCommands.Count - 1 do
    begin
      var Command := TCommand(GCommands.Objects[Index]);
      List.Add(JsonObjectOf(['id', Command.Name, 'title', Command.Caption, 'category', Command.Category,
        'shortcut', Command.Shortcut, 'icon', Command.IconName, 'enabled', Command.IsEnabled,
        'schema', ParseJsonObject(Command.Schema)]));
    end;
    Result := List.ToJSON(True);
  finally
    List.Free;
  end;
end;

var
  CommandsResStrings: array[0..1] of TResStringItem;

initialization
  CommandsResStrings[0].Res := @SCommandAsyncOnDisposedFailedFormat; CommandsResStrings[0].Name := 'SCommandAsyncOnDisposedFailedFormat';
  CommandsResStrings[1].Res := @SCommandExecuteFailedFormat; CommandsResStrings[1].Name := 'SCommandExecuteFailedFormat';
  RegisterLangStrings('Vcl.Commands', CommandsResStrings);
  GCommands := TStringList.Create;
  GCommands.Sorted := True;
  GCommands.CaseSensitive := False;

finalization
  for var Index := 0 to GCommands.Count - 1 do
    GCommands.Objects[Index].Free;
  GCommands.Free;
  UnregisterLangStrings(CommandsResStrings);

end.
