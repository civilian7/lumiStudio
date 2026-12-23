{ 마크다운 <b>원문</b>을 다루는 코드 편집기.

  주의: <b>위지윅 편집기(<c>TMarkdownEditor</c>)와 짝이지 그 일부가 아니다.</b> 저쪽은
  WebView2 가 그리는 페이지라 「줄과 칸」이 없고, 이쪽은 글자 격자다 — 접기·울타리 인식·
  줄 색·표 맞추기·화살표 선 그리기는 전부 격자가 있어야 뜻이 서는 일이라 이쪽에 있다.

  주의: <b>서식 갈래(<c>TMarkdownFormat</c>)만 저쪽 것을 쓴다.</b> 같은 명령(굵게·제목·목록)이
  두 화면에서 같은 뜻이어야 하는데, 갈래를 두 벌로 두면 반드시 어긋난다.

  주의: <b>설정을 스스로 읽지 않는다.</b> 강조 여부와 제목 색은 <c>SyntaxHighlight</c>·
  <c>HeadingColor</c> 로 <b>받는다</b> — 컴포넌트가 특정 앱의 설정 저장소를 알면 그 앱
  바깥에서는 쓸 수 없다. }
unit Vcl.TextEditor.MarkdownSource;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.UITypes,
  Vcl.Graphics,
  Vcl.TextEditor,                     { TCustomTextEditor — AssignEditorSettings 의 인자 }
  Vcl.TextEditor.Types,               { TTextEditorCustomLineColorsEvent }
  Vcl.TextEditor.MarkdownScan,        { 원문 훑기 — 제목·울타리·접을 구간 }
  Vcl.TextEditor.BoxDraw,             { TLineDir — 화살표로 선을 그릴 때의 방향 }
  Vcl.TextEditor.CodeEditor,
  { 주의: <b>위지윅 유닛을 더 이상 들지 않는다</b>(2026-09-12). 서식 갈래 하나 때문에
    <c>Vcl.MarkdownEditor</c> 를 들었는데, 그 유닛에는 웹 번들이 통째로 박혀 있어(2.1MB)
    <b>소스 편집기만 쓰는 프로그램까지</b> 그것을 지고 다녔다. 갈래는 여전히 위지윅과
    <b>같은 것</b>이다 — 이제 둘 다 이 유닛을 본다. }
  Vcl.MarkdownTypes;                { TMarkdownFormat — 위지윅과 <b>같은</b> 서식 갈래 }
{$ENDREGION}

const
  /// <summary>마크다운 제목의 가장 깊은 단계.</summary>
  MD_HEADING_LEVELS = 6;

type
  /// <summary>접기 명령의 갈래.</summary>
  TMdFoldAction = (
    /// <summary>커서가 든 구역을 접는다.</summary>
    mdfaCollapse,
    /// <summary>커서가 든 구역을 편다.</summary>
    mdfaExpand,
    /// <summary>모두 접는다.</summary>
    mdfaCollapseAll,
    /// <summary>모두 편다.</summary>
    mdfaExpandAll,
    /// <summary>제목 <c>ALevel</c> 까지 접는다 — 그보다 깊은 것은 그대로 둔다.</summary>
    mdfaToLevel
  );

  /// <summary>제목 단계별 색 — 인덱스 1~6.</summary>
  TMdHeadingColors = array[1..MD_HEADING_LEVELS] of TColor;

  /// <summary>마크다운 원문을 다루는 코드 편집기.</summary>
  /// <remarks>유닛 머리말 참조.</remarks>
  TMarkdownSourceEditor = class(TCodeEditor)
  private
    /// <summary>화살표로 선을 긋는 모드인가.</summary>
    FBoxDrawing: Boolean;
    /// <summary>선을 긋는 <b>중</b>인가 — 제가 만든 캐럿 이동에 제가 걸리지 않게 한다.</summary>
    FBoxDrawBusy: Boolean;
    /// <summary>캐럿이 든 울타리 블록의 여는 줄(밖이면 -1) — 블록을 드나들 때만 감춤을 다시 묻는다.</summary>
    FCaretFenceOpen: Integer;
    FDefaultFenceLanguage: string;
    /// <summary>줄마다 「울타리 코드 블록 안인가」.</summary>
    FFenceLines: TArray<Boolean>;
    /// <summary>줄마다 울타리 블록 안에서 맡은 자리 — <see cref="FFenceLines"/> 와 같은 걸음에 만든다.</summary>
    FFenceRoles: TArray<TMdFenceRole>;
    /// <summary><see cref="FFenceLines"/> 를 만들 때 본 원문 — 그대로면 다시 훑지 않는다.</summary>
    FFenceText: string;
    /// <summary>앞머리가 차지한 줄 수(<see cref="MdFrontMatterEnd"/>). 0 = 없음.</summary>
    FFrontMatterEnd: Integer;
    FHeadingColors: TMdHeadingColors;
    /// <summary><see cref="CanFold"/>·<see cref="HasHeadings"/> 의 답(0 = 모름, 1 = 아니다, 2 = 그렇다).</summary>
    /// <remarks>주의: 0 을 「모름」으로 둔다 — 필드는 0 으로 시작하므로 생성자에서 따로 세울 일이 없다.</remarks>
    FProbeFold: Integer;
    FProbeHead: Integer;
    /// <summary>위 두 답을 낼 때 본 원문 — 달라지면 둘 다 모름으로 돌린다.</summary>
    FProbeText: string;
    /// <summary>우리가 걸기 <b>전</b>에 있던 줄 색 콜백 — 반드시 이어 부른다.</summary>
    FOrigLineColors: TTextEditorCustomLineColorsEvent;
    /// <summary>줄마다 「밑줄식 제목이면 그 단계」(아니면 0).</summary>
    FSetextLines: TArray<Byte>;
    FSyntaxHighlight: Boolean;
    /// <summary>할 일 상자를 눌러 토글한 때(GetTickCount). 0 = 없음 — 이어지는 겹클릭을 삼키는 데 쓴다.</summary>
    FTaskClickTick: Cardinal;

    FOnBlocksRescanned: TNotifyEvent;
    FOnBoxDrawingChanged: TNotifyEvent;
    function  BoxDrawCharAt(ALine, ACol: Integer): Char;
    function  GetHeadingColor(ALevel: Integer): TColor;
    procedure BoxDrawAddLine(ALastLine: Integer);
    procedure BoxDrawCell(ALine, ACol: Integer; ADir: TLineDir; AAdd: Boolean);
    procedure HandleLineColors(const ASender: TObject; const ALine: Integer;
      var AUseColors: Boolean; var AForeground: TColor; var ABackground: TColor);
    procedure SetHeadingColor(ALevel: Integer; AValue: TColor);
    procedure SetSyntaxHighlight(AValue: Boolean);
    /// <summary>원문이 바뀌었으면 <see cref="CanFold"/>·<see cref="HasHeadings"/> 의 기억을 버린다.</summary>
    procedure SyncProbeText;
  protected
    /// <summary>선 그리기 모드에서 화살표와 <c>Esc</c> 를 가로챈다.</summary>
    /// <remarks>
    ///   주의: <c>Shift</c> 를 함께 누르면 <b>지운다</b>. <c>Ctrl</c>·<c>Alt</c> 가 섞이면 넘긴다 —
    ///   낱말 단위 이동 같은 편집기의 것을 빼앗지 않는다.
    /// </remarks>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    /// <summary>[SC] 할 일 상자를 누른 뒤 이어진 겹클릭은 삼킨다 — 낱말 고르기가 옛 캐럿 자리에서 일어난다.</summary>
    procedure DblClick; override;
    /// <summary>[SC] 캐럿이 울타리 블록을 드나들면 감춤을 다시 묻게 한다.</summary>
    /// <remarks>주의: 실시간 미리보기는 캐럿이 블록 <b>어디에</b> 있든 울타리 줄을 펼친다 — 코어의 드러내기는 캐럿 줄·선택 줄만 알아서
    ///   그 둘 밖의 울타리 줄을 다시 그려 주지 않는다.</remarks>
    procedure DoCaretMoved; override;
    /// <summary>[SC] 펼치지 않은 할 일 줄의 상자 글리프를 누르면 캐럿을 옮기지 않고 상자를 토글한다.</summary>
    /// <remarks>주의: 캐럿 이동보다 <b>먼저</b> 가로챈다 — 캐럿이 들어가면 그 줄이 원문으로 펼쳐져 누른 상자가 사라진다.</remarks>
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>[SC] 겉모양을 옮겨 온다 — 조상 것에 더해 제목 단계 색과 문법 색 켬.</summary>
    /// <param name="ASource">본뜰 편집기.</param>
    /// <remarks>블록 구조(울타리·앞머리·밑줄식 제목)는 글에서 나오므로 옮기지 않는다 — 묶은 뒤
    ///   <see cref="RebuildFenceLines"/> 로 훑는다(앱이 타자가 멈출 때 부르는 그 자리).</remarks>
    procedure AssignEditorSettings(const ASource: TCustomTextEditor); override;

    /// <summary>박스 표의 세로 테두리를 맞춘다.</summary>
    /// <returns>한 줄이라도 바뀌었으면 True.</returns>
    /// <remarks>
    ///   주의: 맞출 범위는 <see cref="BoxTableRange"/> 가 정한다(고른 것, 없으면 커서가 든 울타리 블록).
    ///   주의: <b>보고 있던 자리를 그대로 되돌린다</b> — 박스 표는 줄이 길어, 커서가 마지막 줄 끝으로
    ///   가면 편집기가 화면을 가로로 끌고 간다.
    /// </remarks>
    function  AlignBoxTable: Boolean;
    /// <summary>접기 명령을 실행한다.</summary>
    /// <param name="AAction">무엇을 할 것인가.</param>
    /// <param name="ALevel"><c>mdfaToLevel</c> 일 때 접을 제목 단계.</param>
    /// <returns>실행했으면 True. 접기가 꺼져 있으면 False.</returns>
    function  ApplyFold(AAction: TMdFoldAction; ALevel: Integer = 0): Boolean;
    /// <summary>고른 글(또는 고른 줄들)에 마크다운 서식을 매긴다.</summary>
    /// <param name="AFormat">매길 서식. <see cref="FormatSupported"/> 가 False 면 아무 일도 하지 않는다.</param>
    /// <returns>원문이 바뀌었으면 True.</returns>
    /// <remarks>
    ///   주의: 인라인 표식(굵게·기울임·취소선·코드)은 <b>토글</b>이다 — 이미 감싸여 있으면 벗긴다.
    ///   주의: 제목은 같은 단계를 다시 주면 본문으로 돌아간다(위지윅 쪽 토글과 같은 규칙).
    /// </remarks>
    function  ApplyFormat(AFormat: TMarkdownFormat): Boolean;
    /// <summary>지금 자리에서 <see cref="AlignBoxTable"/> 가 할 일이 있는가.</summary>
    /// <remarks>주의: <b>명령이 쓰는 그 판정을 그대로 쓴다</b> — 잠금과 동작이 같은 것을 보아야
    ///   「켜져 있는데 아무 일도 없다」가 구조적으로 사라진다.</remarks>
    function  CanAlignBoxTable: Boolean;
    /// <summary>접을 구간이 하나라도 있고 접기가 켜져 있는가.</summary>
    function  CanFold: Boolean;
    /// <summary>커서가 든 <b>울타리 코드 블록</b>의 안쪽 범위(울타리 줄은 뺀다).</summary>
    /// <param name="AFirst">첫 줄(0부터).</param>
    /// <param name="ALast">마지막 줄(포함).</param>
    /// <returns>블록 안이고 안쪽이 세 줄 이상이면 True.</returns>
    /// <summary>[SC] 그 줄이 든 울타리 코드 블록의 범위(여닫는 울타리 줄 포함).</summary>
    /// <param name="ALine">0-based 줄.</param>
    /// <param name="AOpen">여는 울타리 줄.</param>
    /// <param name="AClose">닫는 울타리 줄. 닫히지 않은 블록이면 블록의 마지막 줄.</param>
    /// <returns>코드 블록 안이면 True. 밖이거나 범위 밖이면 False(두 값은 -1).</returns>
    /// <remarks>주의: <see cref="RebuildFenceLines"/> 가 마지막으로 훑은 원문 기준이다(<see cref="IsCodeBlockLine"/> 과 같다).</remarks>
    function  FenceBlockAt(ALine: Integer; out AOpen, AClose: Integer): Boolean;
    function  FenceBlockRange(out AFirst, ALast: Integer): Boolean;
    /// <summary>[SC] 그 줄이 울타리 블록 안에서 맡은 자리.</summary>
    /// <param name="ALine">0-based 줄.</param>
    /// <returns>여는 줄·내용·닫는 줄. 블록 밖이거나 범위 밖이면 <c>mfrNone</c>.</returns>
    function  FenceRole(ALine: Integer): TMdFenceRole;
    /// <summary>그 서식을 <b>원문 화면에서</b> 매길 수 있는가.</summary>
    /// <param name="AFormat">볼 서식.</param>
    /// <returns>매길 수 있으면 True.</returns>
    /// <remarks>주의: <b>여기가 유일한 명단이다</b> — 잠금과 실행이 같은 것을 보아야 「눌리는데
    ///   아무 일도 안 하는」 항목이 생기지 않는다.</remarks>
    class function FormatSupported(AFormat: TMarkdownFormat): Boolean;
    /// <summary>다음(또는 이전) 제목 줄로 간다.</summary>
    /// <param name="ANext">True 면 아래쪽, False 면 위쪽.</param>
    /// <returns>옮겼으면 True.</returns>
    /// <remarks>주의: <b>커서가 앉은 제목 줄 자신은 「이전」이 아니다</b> — 그것으로 가면 글쇠를
    ///   눌러도 아무 일이 없는 것처럼 보인다.</remarks>
    function  GoToHeading(ANext: Boolean): Boolean;
    /// <summary>제목이 하나라도 있는가.</summary>
    function  HasHeadings: Boolean;
    /// <summary>지금 원문의 제목 목록.</summary>
    /// <returns>제목들(줄 번호는 0부터). 없으면 빈 배열.</returns>
    /// <remarks>주의: <b>목차 <u>화면</u>은 만들지 않는다</b> — 트리로 세울지 목록으로 세울지는
    ///   쓰는 쪽의 몫이다. 컴포넌트는 <b>무엇이 있는지</b>까지만 답한다.</remarks>
    function  Headings: TMdHeadings;
    /// <summary>빈 마크다운 표를 넣는다.</summary>
    /// <param name="ARows">줄 수(제목 줄 포함).</param>
    /// <param name="ACols">칸 수.</param>
    /// <returns>넣었으면 True.</returns>
    /// <remarks>주의: 표 바로 위에 글이 붙어 있으면 마크다운이 그 표를 문단의 일부로 읽으므로,
    ///   필요하면 빈 줄을 먼저 둔다.</remarks>
    function  InsertTable(ARows, ACols: Integer): Boolean;
    /// <summary>그 줄이 울타리 코드 블록 안(여닫는 울타리 줄 포함)인가.</summary>
    /// <param name="ALine">0-based 줄.</param>
    /// <returns>코드 블록 안이면 True. 범위 밖이면 False.</returns>
    /// <remarks>주의: <see cref="RebuildFenceLines"/> 가 타자가 멈출 때 다시 훑는다 — 그 사이에는 한 박자 낡은
    ///   답이다.</remarks>
    function  IsCodeBlockLine(ALine: Integer): Boolean;
    /// <summary>그 줄이 문서 머리의 YAML 앞머리(여닫는 <c>---</c> 포함)인가.</summary>
    /// <param name="ALine">0-based 줄.</param>
    /// <returns>앞머리 안이면 True. 범위 밖이면 False.</returns>
    function  IsFrontMatterLine(ALine: Integer): Boolean;
    /// <summary>자동 완성 팝업을 <b>지금</b> 띄운다 — 띄울 수 있었는지 알려 준다.</summary>
    /// <returns>자동 완성이 켜져 있어 시도했으면 True.</returns>
    /// <remarks>
    ///   주의: <b>조상의 <c>ShowCompletion</c> 이 실제로 띄운다</b> — 여기서는 <b>포커스</b>를 챙기고
    ///   꺼져 있는지만 가른다. 조상 것은 <c>procedure</c> 라 「띄웠는가」를 알려 주지 않는데,
    ///   부르는 쪽(메뉴)은 못 띄웠으면 그렇다고 말해야 한다 — 조용히 물러나면 사용자는
    ///   「글쇠가 먹통」으로 겪는다.
    /// </remarks>
    function  TryShowCompletion: Boolean;
    /// <summary>선 그리기 모드를 켜거나 끈다.</summary>
    /// <returns>켠 뒤의 상태.</returns>
    function  ToggleBoxDrawing: Boolean;
    /// <summary>[SC] 할 일 줄(<c>- [ ]</c>·<c>- [x]</c>)의 상자를 토글한다 — 원문을 한 글자 고친다.</summary>
    /// <param name="ALine">0-based 줄.</param>
    /// <returns>할 일 줄이라 고쳤으면 True. 읽기 전용·범위 밖·할 일이 아니면 False.</returns>
    /// <remarks>주의: 되돌리기 한 걸음으로 남고 <c>OnChange</c> 가 간다. 캐럿은 원래 자리에 둔다(선택은 풀린다) —
    ///   캐럿을 그 줄로 옮기면 실시간 미리보기가 그 줄을 원문으로 펼쳐 누른 상자가 사라진다.
    ///   주의: 인용(<c>&gt;</c>) 안의 할 일도 본다. 상자 안이 <c>x</c>/<c>X</c> 면 빈칸으로, 빈칸이면 <c>x</c> 로.</remarks>
    function  ToggleTask(ALine: Integer): Boolean;
    /// <summary>고른 글을 <paramref name="AMark"/> 로 감싼다. 이미 감싸여 있으면 벗긴다.</summary>
    /// <param name="AMark">앞뒤에 붙일 표식(<c>**</c>·<c>`</c> 등).</param>
    /// <returns>원문이 바뀌었으면 True.</returns>
    function  WrapSelection(const AMark: string): Boolean;

    /// <summary>화살표 한 번 — 지금 칸과 가는 칸에 선을 긋고 캐럿을 옮긴다.</summary>
    /// <param name="ADir">가는 쪽.</param>
    /// <param name="AErase">True 면 긋는 대신 지운다.</param>
    /// <returns>이 키를 <b>우리가 처리했으면</b> True(범위 밖이라 삼킨 경우도 True).</returns>
    /// <remarks>
    ///   주의: <b>두 칸을 함께 고친다</b> — 오른쪽으로 가면 지금 칸은 「오른쪽으로 이어짐」, 가는 칸은
    ///   「왼쪽으로 이어짐」이 된다. 선분 하나가 두 칸에 걸쳐 있기 때문이다.
    ///   주의: <b>아래로 나가려 하면 빈 줄을 하나 만든다</b> — 거기서 멈추면 모드를 끄고·줄을 만들고·
    ///   다시 켜서·제자리를 찾아가야 해서 흐름이 끊긴다.
    /// </remarks>
    function  BoxDrawStep(ADir: TLineDir; AErase: Boolean): Boolean;
    /// <summary>선을 그릴 수 있는 줄 범위.</summary>
    /// <param name="AFirst">첫 줄.</param>
    /// <param name="ALast">마지막 줄.</param>
    /// <returns>그릴 곳이 있으면 True.</returns>
    /// <remarks>주의: <b>코드 블록으로 가두지 않는다</b> — 이 편집기는 <c>.txt</c>·<c>.log</c> 처럼
    ///   울타리가 아예 없는 파일도 여는데, 정작 글자로 표를 그릴 일이 많은 쪽이 그쪽이다.</remarks>
    function  BoxDrawRange(out AFirst, ALast: Integer): Boolean;
    /// <summary>박스 표를 맞출 줄 범위.</summary>
    /// <param name="AFirst">첫 줄.</param>
    /// <param name="ALast">마지막 줄.</param>
    /// <returns>맞출 범위가 있으면 True.</returns>
    function  BoxTableRange(out AFirst, ALast: Integer): Boolean;
    /// <summary>고른 것을 풀어 캐럿만 남긴다.</summary>
    /// <remarks>주의: <c>SelectedText</c> 로 써넣은 글은 <b>고른 채로</b> 남는다 — 그대로 두면
    ///   다음 입력이 그것을 지우며 시작한다.</remarks>
    procedure CollapseSelection;
    /// <summary>울타리·밑줄식 제목·접을 구간을 다시 훑는다.</summary>
    /// <remarks>주의: 원문이 그대로면 아무 일도 하지 않는다 — 타자가 멈출 때마다 불리는 함수다.</remarks>
    procedure RebuildFenceLines;
    /// <summary>접을 구간을 편집기에 다시 실어 준다.</summary>
    /// <remarks>주의: 접기 설정을 켠 직후에도 불러야 그때 구간이 생긴다.</remarks>
    procedure RebuildFoldRanges;
    /// <summary><paramref name="AFirst"/>~<paramref name="ALast"/> 줄을 갈아 끼운다.</summary>
    /// <param name="AFirst">첫 줄.</param>
    /// <param name="ALast">마지막 줄(포함).</param>
    /// <param name="ANewLines">넣을 줄들.</param>
    /// <remarks>주의: <b>선택으로 갈아 끼운다</b> — <c>Lines[]</c> 에 직접 쓰면 되돌리기 이력에 남지
    ///   않아 Ctrl+Z 가 그 줄만 건너뛴다. 주의: 되돌리기 <b>한 걸음</b>으로 남는다(묶음으로 감싼다).</remarks>
    procedure ReplaceLines(AFirst, ALast: Integer; const ANewLines: TArray<string>);
    /// <summary>밑줄식(Setext) 제목 줄이면 그 단계(1·2), 아니면 0.</summary>
    /// <param name="ALine">0-based 줄. 주의: 밑줄 줄 자신은 0 이다 — 밑줄 줄인지는 <c>SetextLevel(ALine - 1) &gt; 0</c>.</param>
    /// <returns>제목 단계. 범위 밖이면 0.</returns>
    function  SetextLevel(ALine: Integer): Integer;
    /// <summary><paramref name="ALine"/> 아래가 밑줄식 제목 표기면 빈 줄로 갈라 놓는다.</summary>
    /// <param name="ALine">방금 글을 넣은 줄.</param>
    /// <remarks>
    ///   주의: <b>구분선이 제목의 밑줄로 바뀌는 것을 막는다.</b> CommonMark 에서 <c>---</c>·<c>===</c>
    ///   는 <b>바로 윗줄이 보통 글이면</b> 구분선이 아니라 그 줄을 제목으로 만드는 밑줄이다 —
    ///   구분선 바로 위의 빈 줄에 무언가를 넣는 순간 넣은 글이 조용히 <c>h2</c> 가 된다.
    /// </remarks>
    procedure SplitSetextUnderline(ALine: Integer);
    /// <summary>선 그리기 모드를 끈다(꺼져 있으면 아무 일도 하지 않는다).</summary>
    procedure StopBoxDrawing;

    /// <summary>지금 화살표로 선을 긋는 모드인가.</summary>
    property BoxDrawing: Boolean read FBoxDrawing;
    /// <summary>제목 단계 <paramref name="ALevel"/>(1~6)을 그릴 색.</summary>
    /// <remarks>주의: 밑줄식 제목에도 <b>같은 색</b>을 쓴다 — 표기가 다르다고 색까지 다르면
    ///   그것은 또 다른 거짓말이다.</remarks>
    property HeadingColor[ALevel: Integer]: TColor read GetHeadingColor write SetHeadingColor;
  published
    /// <summary>「코드 블록」 서식(<c>mdfCodeBlock</c>)이 여는 울타리에 적을 언어 이름. 기본 빈 문자열(적지 않음).</summary>
    /// <remarks>예: <c>'text'</c> 면 <c>```text</c> 로 연다 — 언어 없는 울타리는 린트(MD040)가 경고한다.</remarks>
    property DefaultFenceLanguage: string read FDefaultFenceLanguage write FDefaultFenceLanguage;
    /// <summary>밑줄식 제목을 제목 색으로 그릴 것인가.</summary>
    /// <remarks>주의: 강조 정의(하이라이터)는 줄 하나만 보므로 밑줄식 제목을 잡지 못한다 — 그것을
    ///   메우는 스위치다. 하이라이터를 끄는 자리에서 이것도 함께 끈다.</remarks>
    property SyntaxHighlight: Boolean read FSyntaxHighlight write SetSyntaxHighlight default True;

    /// <summary>[SC] <see cref="RebuildFenceLines"/> 가 원문이 바뀐 것을 보고 블록 구조를 다시 훑었다.</summary>
    /// <remarks>타자가 멈춘 뒤 한 번 온다 — 줄에 매달린 것(그림 미리보기 칸)을 다시 놓을 자리다.</remarks>
    property OnBlocksRescanned: TNotifyEvent read FOnBlocksRescanned write FOnBlocksRescanned;
    /// <summary>선 그리기 모드가 켜지거나 꺼졌다.</summary>
    property OnBoxDrawingChanged: TNotifyEvent read FOnBoxDrawingChanged write FOnBoxDrawingChanged;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Winapi.Windows,       { VK_LEFT 등 }
  Vcl.WinControls,         { [SC] mbLeft — System.UITypes 의 것은 범위 열거라 이름만으로는 못 부른다 }
  Vcl.TextEditor.BoxTable,  { ExpandTabs·AlignBoxTableLines }
  Vcl.Themes;              { BlendColor — 코드 블록 배경을 테마에서 뽑는다 }
{$ENDREGION}

const
  /// <summary>코드 블록 배경을 본문 색 쪽으로 당기는 정도.</summary>
  /// <remarks>주의: <b>상수 회색을 박지 않는다</b> — 어두운 테마에서 코드 블록만 허옇게 뜬다.</remarks>
  CODE_BLOCK_TINT = 0.06;

type
  /// <summary>줄 맨 앞에 붙은 마크다운 표식의 갈래.</summary>
  TMdLinePrefix = (
    mlpNone,
    mlpHeading,
    mlpQuote,
    mlpBullet,
    mlpOrdered,
    mlpTask
  );

{ 이 서식이 <b>제목</b>이면 그 수준(본문은 0), 제목이 아니면 -1. }
function HeadingLevelOfFormat(AFormat: TMarkdownFormat): Integer;
begin
  case AFormat of
    mdfParagraph: Result := 0;
    mdfH1: Result := 1;
    mdfH2: Result := 2;
    mdfH3: Result := 3;
    mdfH4: Result := 4;
    mdfH5: Result := 5;
    mdfH6: Result := 6;
  else
    Result := -1;
  end;
end;

{ 줄 맨 앞의 <c>#</c> 개수(제목이 아니면 0). }
function HeadingLevelOfLine(const ALine: string): Integer;
begin
  Result := 0;

  var LText := ALine.TrimLeft;

  while (Result < Length(LText)) and (LText[Result + 1] = '#') do
  begin
    Inc(Result);
  end;

  { <c>#</c> 뒤에 공백이 없으면 제목이 아니다(<c>#태그</c> 같은 글자). }
  if (Result = 0) or (Result > MD_HEADING_LEVELS) or
    ((Result < Length(LText)) and (LText[Result + 1] <> ' ')) then
  begin
    Result := 0;
  end;
end;

{ 줄 맨 앞에 붙은 표식의 갈래. }
function LinePrefixOf(const ALine: string): TMdLinePrefix;
begin
  var LText := ALine.TrimLeft;

  if HeadingLevelOfLine(ALine) > 0 then
  begin
    Exit(mlpHeading);
  end;

  if LText.StartsWith('>') then
  begin
    Exit(mlpQuote);
  end;

  { 주의: <b>할 일 목록을 글머리표보다 먼저 본다</b> — <c>- [ ] </c> 는 <c>- </c> 로 시작하므로,
    순서를 뒤집으면 할 일이 늘 글머리표로 읽혀 토글이 한쪽으로만 돈다. }
  if LText.StartsWith('- [ ] ') or LText.StartsWith('- [x] ') or LText.StartsWith('- [X] ') then
  begin
    Exit(mlpTask);
  end;

  if LText.StartsWith('- ') or LText.StartsWith('* ') or LText.StartsWith('+ ') then
  begin
    Exit(mlpBullet);
  end;

  var LDigits := 0;

  while (LDigits < Length(LText)) and CharInSet(LText[LDigits + 1], ['0'..'9']) do
  begin
    Inc(LDigits);
  end;

  if (LDigits > 0) and (LDigits + 1 < Length(LText)) and
    (LText[LDigits + 1] = '.') and (LText[LDigits + 2] = ' ') then
  begin
    Exit(mlpOrdered);
  end;

  Result := mlpNone;
end;

{ 줄에서 표식을 걷어 낸 알맹이. 주의: 표식을 <b>바꾸는</b> 것이지 덧붙이는 것이 아니므로,
  무엇을 붙이든 먼저 이것을 거친다. }
function StripLinePrefix(const ALine: string): string;
begin
  Result := ALine.TrimLeft;

  case LinePrefixOf(ALine) of
    mlpHeading:
    begin
      Result := Copy(Result, HeadingLevelOfLine(ALine) + 1, MaxInt).TrimLeft;
    end;
    mlpQuote:
    begin
      Result := Copy(Result, 2, MaxInt).TrimLeft;
    end;
    mlpTask:
    begin
      Result := Copy(Result, Length('- [ ] ') + 1, MaxInt);
    end;
    mlpBullet:
    begin
      Result := Copy(Result, 3, MaxInt);
    end;
    mlpOrdered:
    begin
      var LDot := Pos('.', Result);

      Result := Copy(Result, LDot + 2, MaxInt);
    end;
  end;
end;

{$REGION 'TMarkdownSourceEditor'}

{ [SC] 할 일 줄이면 상자 안 글자의 자리(1 기반), 아니면 0. 인용 표시(>) 뒤의 할 일도 본다.
  주의: 「- [ ]」 다음은 공백이거나 줄 끝이어야 한다 — 「- [x]y」 는 링크 참조처럼 읽히는 글이다. }
function TaskBoxCharOf(const AText: string): Integer;
begin
  Result := 0;

  var LPos := 1;

  while True do
  begin
    while (LPos <= Length(AText)) and (AText[LPos] = ' ') do
    begin
      Inc(LPos);
    end;

    if (LPos > Length(AText)) or (AText[LPos] <> '>') then
    begin
      Break;
    end;

    Inc(LPos);
  end;

  if (LPos + 4 > Length(AText)) or not CharInSet(AText[LPos], ['-', '*', '+']) or (AText[LPos + 1] <> ' ') or
    (AText[LPos + 2] <> '[') or (AText[LPos + 4] <> ']') or not CharInSet(AText[LPos + 3], [' ', 'x', 'X']) then
  begin
    Exit;
  end;

  if (LPos + 5 <= Length(AText)) and (AText[LPos + 5] <> ' ') then
  begin
    Exit;
  end;

  Result := LPos + 3;
end;

constructor TMarkdownSourceEditor.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  { 주의: <b>강조 정의를 편집기끼리 나눠 쓴다.</b> 마크다운 정의는 <c>MultiHighlighter</c> 라
    코드블록용 하위 정의 35개를 함께 엮어 <b>한 벌에 31ms</b> 다(실측 2026-09-16) — 탭마다
    똑같은 것을 되지으면 열두 탭이 0.37초다.
    주의: <b>여기서 켜는 까닭</b>: 마크다운 편집기는 <b>한 테마</b>를 쓰는 문서 탭에 쓰인다.
      색이 정의에 얹히므로 공유하면 색도 공유되는데, 이 쓰임에서는 그것이 오히려 맞다
      (지금은 탭마다 같은 색을 다시 입히고 있다). 편집기마다 색을 달리 주는 화면이
      생기면 그때 이 줄을 다시 본다 — <c>ShareDefinitions</c> 의 설명 참조. }
  ShareDefinitions := True;

  FSyntaxHighlight := True;
  FCaretFenceOpen := -1;

  for var I := 1 to MD_HEADING_LEVELS do
  begin
    FHeadingColors[I] := TColors.SysNone;
  end;

  { 주의: <b>조상이 걸어 둔 것을 뺏지 않고 <u>앞에 얹는다</u></b> — <c>TCodeEditor</c> 자신이
    같은 자리에 줄 데코레이션을 걸어 두었다(그쪽도 같은 방식으로 얹었다). 덮어쓰면 그것이
    조용히 죽는다. }
  FOrigLineColors := OnCustomLineColors;
  OnCustomLineColors := HandleLineColors;
end;

procedure TMarkdownSourceEditor.AssignEditorSettings(const ASource: TCustomTextEditor);
begin
  inherited AssignEditorSettings(ASource);

  if not (ASource is TMarkdownSourceEditor) or (ASource = Self) then
  begin
    Exit;
  end;

  var LSource := TMarkdownSourceEditor(ASource);

  FHeadingColors := LSource.FHeadingColors;
  SyntaxHighlight := LSource.SyntaxHighlight;
  Invalidate;
end;

function TMarkdownSourceEditor.AlignBoxTable: Boolean;
begin
  Result := False;

  var LFirst := 0;
  var LLast := 0;

  if not BoxTableRange(LFirst, LLast) then
  begin
    Exit;
  end;

  var LLines: TArray<string> := nil;

  { 주의: 탭은 먼저 편다 — 한 글자가 여러 칸을 차지해 폭을 재는 쪽이 틀리므로, 탭이 섞인 줄은
    맞춰도 테두리가 엉뚱한 자리에 선다. 편집기가 쓰는 탭 간격 그대로 편다. }
  var LExpanded := False;

  for var I := LFirst to LLast do
  begin
    var LSource := Lines[I];
    var LFlat := ExpandTabs(LSource, Tabs.Width);

    if LFlat <> LSource then
    begin
      LExpanded := True;
    end;

    LLines := LLines + [LFlat];
  end;

  var LChanged := False;
  LLines := AlignBoxTableLines(LLines, LChanged);

  { 탭을 편 것만으로도 바뀐 것이다 — 그대로 두면 다음에 또 어긋난다. }
  if not LChanged and not LExpanded then
  begin
    Exit;
  end;

  { 주의: <b>보고 있던 자리를 그대로 되돌린다.</b> <c>ReplaceLines</c> 는 커서를 <b>마지막 줄
    끝</b>에 두는데 — 표식을 붙인 뒤 이어서 치는 명령에는 그것이 맞다 — 박스 표는 줄이 길어
    그 끝이 화면 밖이다. 편집기가 커서를 보이려고 <b>가로로 끌고 간다</b>.
    주의: 커서만 되돌려서는 모자란다: 가로 스크롤은 그 사이에 이미 움직였고, 커서를 제자리에
    돌려놓아도 화면이 따라 돌아온다는 보장이 없다. 그래서 <b>세 값을 함께</b> 적어 둔다. }
  var LKeepPos := TextPosition;
  var LKeepTop := TopLine;
  var LKeepLeft := HorizontalScrollPosition;

  ReplaceLines(LFirst, LLast, LLines);

  { 줄이 바뀌었으니 글자 자리는 새 줄 길이 안으로 접는다. }
  if LKeepPos.Line < Lines.Count then
  begin
    var LMax := Length(Lines[LKeepPos.Line]) + 1;

    if LKeepPos.Char > LMax then
    begin
      LKeepPos.Char := LMax;
    end;

    TextPosition := LKeepPos;
  end;

  TopLine := LKeepTop;
  HorizontalScrollPosition := LKeepLeft;

  if CanFocus then
  begin
    SetFocus;
  end;

  Result := True;
end;

function TMarkdownSourceEditor.ApplyFold(AAction: TMdFoldAction; ALevel: Integer): Boolean;
begin
  Result := False;

  if not CodeFolding.Visible then
  begin
    Exit;
  end;

  case AAction of
    mdfaCollapse:
    begin
      FoldingCollapseLine;
    end;
    mdfaExpand:
    begin
      FoldingExpandLine;
    end;
    mdfaCollapseAll:
    begin
      CollapseAll;
    end;
    mdfaExpandAll:
    begin
      ExpandAll;
    end;
    mdfaToLevel:
    begin
      { 주의: <b>먼저 전부 편다</b> — 그러지 않으면 이미 접힌 깊은 구역이 그대로 남아, 「제목 1까지」가
        「제목 1까지 <b>추가로</b> 접기」가 된다. 사용자가 기대하는 것은 <b>그 상태로 만들기</b>다.
        주의: <c>CollapseAllByLevel</c> 이 아니라 <c>CollapseD2DFoldsByLevel</c> 을 쓴다 — 그쪽은 훑는
        범위에서 처음 만난 fold 를 0 으로 두는 <b>상대</b> 셈이라, 문서가 코드 블록이나 <c>##</c>
        로 시작하면 기준이 통째로 밀린다. }
      ExpandAll;
      CollapseD2DFoldsByLevel(ALevel);
    end;
  end;

  if CanFocus then
  begin
    SetFocus;
  end;

  Result := True;
end;

function TMarkdownSourceEditor.ApplyFormat(AFormat: TMarkdownFormat): Boolean;
begin
  Result := False;

  if not FormatSupported(AFormat) then
  begin
    Exit;
  end;

  var LPos := TextPosition;

  if (LPos.Line < 0) or (LPos.Line >= Lines.Count) then
  begin
    Exit;
  end;

  { 넣기 <b>전</b>에 이 줄이 비어 있었는지 기억한다 — 밑줄로 바뀔 수 있는 것은 그 경우뿐이다.
    아래 갈래들이 끝나는 자리마다 <see cref="SplitSetextUnderline"/> 을 부른다. }
  var LWasBlank := Lines[LPos.Line].Trim = '';
  var LGuardLine := LPos.Line;

  { 주의: <b>링크만 모양이 다르다</b> — 앞뒤가 같은 표식이 아니라 <c>[이름](주소)</c> 다. 그래서
    <see cref="WrapSelection"/> 을 쓰지 않고 여기서 직접 넣는다.
    주의: <b>주소를 묻지 않는다.</b> 모달을 띄우면 글을 쓰다 손이 끊기고, 「원문 화면은 표식을
    붙이면 그만인 곳」이라는 이 함수의 전제와도 어긋난다 — 대신 <b>커서를 칠 자리에</b> 놓는다
    (VS Code·Typora 가 같은 방식이다).
    주의: <b>토글로 벗기지 않는다</b> — 굵게·기울임과 달리 <c>[a](b)</c> 를 되돌리려면 괄호 안팎을
    갈라 읽어야 하고, 그것은 표식 붙이기가 아니라 파서의 일이다. }
  if AFormat = mdfLink then
  begin
    var LSel := SelectedText;

    if LSel = '' then
    begin
      { 고른 것이 없으면 빈 껍데기를 넣고 <b>대괄호 안</b>에 선다 — 이름부터 친다. }
      var LEmpty := TextPosition;

      InsertText('[]()');

      LEmpty.Char := LEmpty.Char + 1;
      TextPosition := LEmpty;
    end
    else
    begin
      { 주의: <b>바꾸기 <u>전에</u> 선택의 시작을 잡아 둔다</b> — 바꾸고 나면 커서가 어디에 서는지가
        컴포넌트의 몫이라 기댈 수 없다. 시작 위치는 우리가 넣는 글자와 함께 셈이 맞는다.
        주의: 여러 줄을 고른 경우에는 시작 줄에서만 셈이 맞는다 — 링크 이름에 줄바꿈을 넣는 것은
        마크다운에서 뜻이 없으므로 그 경우는 커서를 옮기지 않는다. }
      var LStart := SelectionStartPosition;
      var LMultiLine := LSel.Contains(#10) or LSel.Contains(#13);

      SelectedText := '[' + LSel + ']()';

      if not LMultiLine then
      begin
        { <c>[</c> + 고른 글 + <c>](</c> 다음이 주소 자리다. }
        LStart.Char := LStart.Char + Length(LSel) + 3;
        TextPosition := LStart;
      end;

      { 주의: 주소를 바로 쳐야 하는 자리다 — 선택이 남아 있으면 첫 글자가 링크 이름을 지운다. }
      CollapseSelection;
    end;

    if LWasBlank then
    begin
      SplitSetextUnderline(LGuardLine);
    end;

    if CanFocus then
    begin
      SetFocus;
    end;

    Exit(True);
  end;

  { ── 인라인 표식 — 고른 글을 감싼다 ── }
  var LMark := '';

  case AFormat of
    mdfBold:
    begin
      LMark := '**';
    end;
    mdfItalic:
    begin
      LMark := '*';
    end;
    mdfStrike:
    begin
      LMark := '~~';
    end;
    mdfCode:
    begin
      LMark := '`';
    end;
  end;

  if LMark <> '' then
  begin
    Result := WrapSelection(LMark);

    if Result and LWasBlank then
    begin
      SplitSetextUnderline(LGuardLine);
    end;

    if Result and CanFocus then
    begin
      SetFocus;
    end;

    Exit;
  end;

  { ── 블록 — 줄 사이에 통째로 끼운다 ── }
  if AFormat = mdfHorizontalRule then
  begin
    var LRule := sLineBreak + '---' + sLineBreak;

    if LPos.Char > 1 then
    begin
      LRule := sLineBreak + LRule;
    end;

    InsertText(LRule);

    if CanFocus then
    begin
      SetFocus;
    end;

    Exit(True);
  end;

  if AFormat = mdfCodeBlock then
  begin
    var LFence := '```' + FDefaultFenceLanguage + sLineBreak + SelectedText + sLineBreak + '```' + sLineBreak;

    if LPos.Char > 1 then
    begin
      LFence := sLineBreak + LFence;
    end;

    SelectedText := LFence;

    if CanFocus then
    begin
      SetFocus;
    end;

    Exit(True);
  end;

  { ── 줄머리 표식 — 고른 줄 전부에 붙이거나 뗀다 ── }
  var LFirst := LPos.Line;
  var LLast := LPos.Line;

  if SelectionAvailable then
  begin
    LFirst := Min(SelectionStartPosition.Line, SelectionEndPosition.Line);
    LLast := Max(SelectionStartPosition.Line, SelectionEndPosition.Line);
  end;

  if (LFirst < 0) or (LLast >= Lines.Count) then
  begin
    Exit;
  end;

  var LLines: TArray<string> := nil;
  var LChanged := False;
  var LOrder := 0;

  for var LIndex := LFirst to LLast do
  begin
    var LLine := Lines[LIndex];
    var LBody := StripLinePrefix(LLine);
    var LNew := LBody;

    Inc(LOrder);

    case AFormat of
      mdfParagraph,
      mdfH1, mdfH2, mdfH3, mdfH4, mdfH5, mdfH6:
      begin
        var LWanted := HeadingLevelOfFormat(AFormat);

        { 주의: 같은 수준을 다시 주면 본문으로 — 위지윅 쪽 토글과 같은 규칙이라야 두 화면이 갈리지 않는다. }
        if (LWanted > 0) and (LWanted = HeadingLevelOfLine(LLine)) then
        begin
          LWanted := 0;
        end;

        if LWanted > 0 then
        begin
          LNew := StringOfChar('#', LWanted) + ' ' + LBody;
        end;
      end;
      mdfQuote:
      begin
        if LinePrefixOf(LLine) <> mlpQuote then
        begin
          LNew := '> ' + LBody;
        end;
      end;
      mdfBulletList:
      begin
        if LinePrefixOf(LLine) <> mlpBullet then
        begin
          LNew := '- ' + LBody;
        end;
      end;
      mdfTaskList:
      begin
        if LinePrefixOf(LLine) <> mlpTask then
        begin
          LNew := '- [ ] ' + LBody;
        end;
      end;
      mdfOrderedList:
      begin
        if LinePrefixOf(LLine) <> mlpOrdered then
        begin
          LNew := IntToStr(LOrder) + '. ' + LBody;
        end;
      end;
    end;

    if LNew <> LLine then
    begin
      LChanged := True;
    end;

    LLines := LLines + [LNew];
  end;

  if not LChanged then
  begin
    Exit;
  end;

  ReplaceLines(LFirst, LLast, LLines);

  if CanFocus then
  begin
    SetFocus;
  end;

  Result := True;
end;

procedure TMarkdownSourceEditor.BoxDrawAddLine(ALastLine: Integer);
begin
  if (ALastLine < 0) or (ALastLine >= Lines.Count) then
  begin
    Exit;
  end;

  var LText := Lines[ALastLine];

  var LStart := TextPosition;
  LStart.Line := ALastLine;
  LStart.Char := 1;

  var LEnd := TextPosition;
  LEnd.Line := ALastLine;
  LEnd.Char := Length(LText) + 1;

  { 주의: 빈 줄이면 범위가 비어 끼워 넣기가 된다 — 캐럿을 먼저 그 줄로(<see cref="BoxDrawCell"/> 참조). }
  TextPosition := LStart;
  SelectionStartPosition := LStart;
  SelectionEndPosition := LEnd;
  SelectedText := LText + sLineBreak;
end;

procedure TMarkdownSourceEditor.BoxDrawCell(ALine, ACol: Integer; ADir: TLineDir; AAdd: Boolean);
begin
  if (ALine < 0) or (ALine >= Lines.Count) or (ACol < 0) then
  begin
    Exit;
  end;

  var LText := Lines[ALine];

  { 주의: <b>되읽은 뒤 <u>이웃이 받쳐 주는 것만</u> 남기고 시작한다.</b> <c>─</c> 는 「좌우 둘 다」로
    읽히므로 — 한쪽만 그은 칸을 나타낼 글자가 유니코드에 없다 — 그대로 두면 오른쪽으로 긋고
    아래로 꺾을 때 <c>┌</c> 가 아니라 <c>┬</c> 가 서고, <b>지우기가 되돌아오지 않는다</b>. }
  var LDirs := SupportedDirs(LineDirsOf(CharAtColumn(LText, ACol)),
    BoxDrawCharAt(ALine, ACol - 1), BoxDrawCharAt(ALine, ACol + 1),
    BoxDrawCharAt(ALine - 1, ACol), BoxDrawCharAt(ALine + 1, ACol));

  if AAdd then
  begin
    Include(LDirs, ADir);
  end
  else
  begin
    Exclude(LDirs, ADir);
  end;

  var LNew := PutAtColumn(LText, ACol, LineCharOf(LDirs));

  if LNew = LText then
  begin
    Exit;
  end;

  { 주의: 선택 범위로 바꿔 넣는다 — <c>Lines[]</c> 에 바로 대입하면 <b>실행 취소가 남지 않는다</b>. }
  var LStart := TextPosition;
  LStart.Line := ALine;
  LStart.Char := 1;

  var LEnd := TextPosition;
  LEnd.Line := ALine;
  LEnd.Char := Length(LText) + 1;

  { 주의: <b>캐럿을 그 줄로 먼저 옮긴다.</b> 빈 줄이면 범위가 <b>비어</b>(1~1) 있어서
    <c>SelectedText</c> 가 바꿔치기가 아니라 <b>지금 캐럿 자리에 끼워 넣기</b>가 된다 —
    글자가 <b>윗줄 끝에 가서 붙는다</b>. }
  TextPosition := LStart;
  SelectionStartPosition := LStart;
  SelectionEndPosition := LEnd;
  SelectedText := LNew;
end;

function TMarkdownSourceEditor.BoxDrawCharAt(ALine, ACol: Integer): Char;
begin
  Result := ' ';

  if (ALine >= 0) and (ALine < Lines.Count) and (ACol >= 0) then
  begin
    Result := CharAtColumn(Lines[ALine], ACol);
  end;
end;

function TMarkdownSourceEditor.BoxDrawRange(out AFirst, ALast: Integer): Boolean;
begin
  AFirst := 0;
  ALast := 0;

  Result := Lines.Count > 0;

  if not Result then
  begin
    Exit;
  end;

  AFirst := 0;
  ALast := Lines.Count - 1;
end;

function TMarkdownSourceEditor.BoxDrawStep(ADir: TLineDir; AErase: Boolean): Boolean;
begin
  Result := False;

  var LFirst := 0;
  var LLast := 0;

  if not BoxDrawRange(LFirst, LLast) then
  begin
    Exit;
  end;

  var LPos := TextPosition;

  if (LPos.Line < LFirst) or (LPos.Line > LLast) then
  begin
    Exit;
  end;

  var LCol := ColumnOfCharIndex(Lines[LPos.Line], LPos.Char);
  var LToLine := LPos.Line;
  var LToCol := LCol;

  case ADir of
    sldLeft:
      Dec(LToCol);
    sldRight:
      Inc(LToCol);
    sldUp:
      Dec(LToLine);
  else
    Inc(LToLine);
  end;

  if LToCol < 0 then
  begin
    Exit(True);
  end;

  { 주의: <b>아래로 나가려 하면 빈 줄을 하나 더 만든다.</b> 그리다 보면 자리가 모자라는 것이
    예사인데, 거기서 멈추면 <b>모드를 끄고 · 줄을 만들고 · 다시 켜서 · 제자리를 찾아가야</b>
    한다 — 흐름이 그 자리에서 끊긴다.
    주의: <b>아래쪽만</b> 늘린다. 위로 늘리면 그림 전체가 한 칸 내려가고, 지금 그리던 자리도
    함께 밀린다. }
  var LGrow := (ADir = sldDown) and (LToLine > LLast) and not AErase;

  if not LGrow and ((LToLine < LFirst) or (LToLine > LLast)) then
  begin
    Exit(True);   { 범위 밖 — 삼키되 아무 일도 하지 않는다 }
  end;

  { 주의: <b>여기서 커서가 움직여도 모드를 끄지 않는다.</b> 글자를 써넣으면 캐럿이 따라 움직여
    캐럿 변경 통지가 도는데, 그때 판정을 다시 하면 <b>제가 만든 움직임에 제가 걸려</b>
    한 칸 긋고 풀린다. }
  FBoxDrawBusy := True;
  try
    { 주의: 두 줄을 고칠 수 있으므로 <b>한 덩이</b>로 묶는다 — 실행 취소 한 번에 되돌아간다. }
    BeginUndoBlock;
    try
      if LGrow then
      begin
        BoxDrawAddLine(LLast);
      end;

      BoxDrawCell(LPos.Line, LCol, ADir, not AErase);
      BoxDrawCell(LToLine, LToCol, OppositeDir(ADir), not AErase);
    finally
      EndUndoBlock;
    end;

    { 주의: <b>고른 것을 반드시 푼다.</b> <c>SelectedText</c> 로 써넣으면 그 글이 <b>고른 채로</b>
      남는다. 그대로 두면 다음 화살표가 그 선택을 지우며 시작해 그림이 무너진다. }
    CollapseSelection;

    var LNext := TextPosition;
    LNext.Line := LToLine;
    LNext.Char := CharIndexAtColumn(Lines[LToLine], LToCol);
    TextPosition := LNext;
  finally
    FBoxDrawBusy := False;
  end;

  Result := True;
end;

function TMarkdownSourceEditor.BoxTableRange(out AFirst, ALast: Integer): Boolean;
begin
  AFirst := 0;
  ALast := 0;

  { 주의: 고른 것이 있으면 그것이 범위다 — 사용자가 직접 가리킨 것보다 나은 추측은 없다. }
  if SelectionAvailable then
  begin
    AFirst := Min(SelectionStartPosition.Line, SelectionEndPosition.Line);
    ALast := Max(SelectionStartPosition.Line, SelectionEndPosition.Line);

    Result := (AFirst >= 0) and (ALast < Lines.Count) and (ALast > AFirst);

    Exit;
  end;

  { 주의: 고른 것이 없으면 <b>커서가 든 울타리 블록</b>이다. 박스 표는 거의 언제나 코드 블록
    안에 있고(그래야 뷰어가 고정폭으로 그린다), 그 경계가 곧 표의 경계다.
    주의: 문서 전체로 넓히지 않는다 — 문서 어딘가의 마크다운 표까지 함께 흔들린다. }
  Result := FenceBlockRange(AFirst, ALast);
end;

function TMarkdownSourceEditor.CanAlignBoxTable: Boolean;
begin
  var LFirst := 0;
  var LLast := 0;

  Result := BoxTableRange(LFirst, LLast);
end;

procedure TMarkdownSourceEditor.SyncProbeText;
begin
  { 주의: <b>원문으로 기억한다</b>(2026-09-23 LumiMD 코드 검토). 이 둘은 메뉴 잠금 때문에 <b>유휴마다</b>
    불리는데 매번 문서 전체를 훑었다. 원문을 잇는 값(<c>Text</c>)과 견주는 값은 그대로 치르지만,
    무거운 쪽은 줄마다 자르고 고르는 훑기다.
    주의: 바뀜 통지(<c>DoChange</c>)로 가르지 않는다 — <c>SelectedText</c> 로 갈아 끼우는 길은 그것을
      부르지 않아(<see cref="ReplaceLines"/> 주석) 낡은 답이 남는다. 글자 그 자체가 열쇠다. }
  var LText := Text;

  if LText <> FProbeText then
  begin
    FProbeText := LText;
    FProbeFold := 0;
    FProbeHead := 0;
  end;
end;

function TMarkdownSourceEditor.CanFold: Boolean;
begin
  if not CodeFolding.Visible then
  begin
    Exit(False);
  end;

  SyncProbeText;

  if FProbeFold = 0 then
  begin
    FProbeFold := 1 + Ord(Length(MdScanFoldRanges(FProbeText)) > 0);
  end;

  Result := FProbeFold = 2;
end;

procedure TMarkdownSourceEditor.CollapseSelection;
begin
  var LPos := TextPosition;

  SelectionStartPosition := LPos;
  SelectionEndPosition := LPos;
end;

procedure TMarkdownSourceEditor.DblClick;
begin
  // [SC] 상자를 누른 두 번째 누름이다 — 조상에 넘기면 엉뚱한 자리(옛 캐럿)의 낱말을 고른다.
  if (FTaskClickTick <> 0) and (GetTickCount - FTaskClickTick <= GetDoubleClickTime) then
  begin
    Exit;
  end;

  inherited DblClick;
end;

procedure TMarkdownSourceEditor.DoCaretMoved;
begin
  inherited DoCaretMoved;

  // [SC] 감춤을 쓰지 않으면 묻지 않는다 — 캐럿이 움직일 때마다 도는 자리다.
  if not Assigned(OnConcealEx) then
  begin
    Exit;
  end;

  var LOpen := -1;
  var LClose: Integer;

  if not FenceBlockAt(TextPosition.Line, LOpen, LClose) then
  begin
    LOpen := -1;
  end;

  if LOpen <> FCaretFenceOpen then
  begin
    FCaretFenceOpen := LOpen;
    ConcealChanged;
  end;
end;

function TMarkdownSourceEditor.FenceBlockAt(ALine: Integer; out AOpen, AClose: Integer): Boolean;
begin
  AOpen := -1;
  AClose := -1;

  if FenceRole(ALine) = mfrNone then
  begin
    Exit(False);
  end;

  AOpen := ALine;

  while (AOpen > 0) and (FFenceRoles[AOpen] <> mfrOpen) do
  begin
    Dec(AOpen);
  end;

  AClose := ALine;

  // 주의: 여는 줄에서 시작하면 그 줄 자신에서 멈추면 안 된다 — 닫는 줄은 반드시 그 아래다.
  while (AClose < High(FFenceRoles)) and (FFenceRoles[AClose] <> mfrClose) and
    (FFenceRoles[AClose + 1] <> mfrNone) and (FFenceRoles[AClose + 1] <> mfrOpen) do
  begin
    Inc(AClose);
  end;

  Result := True;
end;

function TMarkdownSourceEditor.FenceBlockRange(out AFirst, ALast: Integer): Boolean;
begin
  Result := False;
  AFirst := 0;
  ALast := 0;

  var LCaret := TextPosition.Line;

  if (LCaret < 0) or (LCaret >= Lines.Count) then
  begin
    Exit(False);
  end;

  { 위로 올라가며 여는 울타리를 찾는다. }
  var LOpen := -1;

  for var I := LCaret downto 0 do
  begin
    if MdIsFenceLine(Lines[I]) then
    begin
      LOpen := I;

      Break;
    end;
  end;

  if LOpen < 0 then
  begin
    Exit(False);
  end;

  { 아래로 내려가며 닫는 울타리를 찾는다. }
  var LClose := -1;

  for var I := LOpen + 1 to Lines.Count - 1 do
  begin
    if MdIsFenceLine(Lines[I]) then
    begin
      LClose := I;

      Break;
    end;
  end;

  if (LClose < 0) or (LClose - LOpen < 3) then
  begin
    Exit(False);
  end;

  { 울타리 줄 자체는 뺀다 — 그것은 표가 아니다. }
  AFirst := LOpen + 1;
  ALast := LClose - 1;

  Result := True;
end;

function TMarkdownSourceEditor.FenceRole(ALine: Integer): TMdFenceRole;
begin
  Result := mfrNone;

  if (ALine >= 0) and (ALine <= High(FFenceRoles)) then
  begin
    Result := FFenceRoles[ALine];
  end;
end;

class function TMarkdownSourceEditor.FormatSupported(AFormat: TMarkdownFormat): Boolean;
begin
  Result := AFormat in [mdfBold, mdfItalic, mdfStrike, mdfCode, mdfLink,
    mdfParagraph, mdfH1, mdfH2, mdfH3, mdfH4, mdfH5, mdfH6,
    mdfBulletList, mdfOrderedList, mdfTaskList,
    mdfQuote, mdfCodeBlock, mdfHorizontalRule];
end;

function TMarkdownSourceEditor.GetHeadingColor(ALevel: Integer): TColor;
begin
  if (ALevel < 1) or (ALevel > MD_HEADING_LEVELS) then
  begin
    Exit(TColors.SysNone);
  end;

  Result := FHeadingColors[ALevel];
end;

function TMarkdownSourceEditor.GoToHeading(ANext: Boolean): Boolean;
begin
  Result := False;

  var LHeadings := MdScanHeadings(Text);

  if Length(LHeadings) = 0 then
  begin
    Exit;
  end;

  var LCaret := TextPosition.Line;
  var LTarget := -1;

  if ANext then
  begin
    for var I := Low(LHeadings) to High(LHeadings) do
    begin
      if LHeadings[I].Line > LCaret then
      begin
        LTarget := LHeadings[I].Line;

        Break;
      end;
    end;
  end
  else
  begin
    { 주의: <b>커서가 앉은 제목 줄 자신은 「이전」이 아니다</b> — 그것으로 가면 글쇠를 눌러도
      아무 일이 없는 것처럼 보인다. 그보다 <b>위</b>의 마지막 제목을 찾는다. }
    for var I := High(LHeadings) downto Low(LHeadings) do
    begin
      if LHeadings[I].Line < LCaret then
      begin
        LTarget := LHeadings[I].Line;

        Break;
      end;
    end;
  end;

  if LTarget < 0 then
  begin
    Exit;
  end;

  var LPos := TextPosition;

  LPos.Line := LTarget;
  LPos.Char := 0;

  TextPosition := LPos;
  GoToLineAndSetPosition(LTarget, 0);

  { 주의: 그 절의 시작을 보러 가는 것이다 — 화면 아래 끝에 걸리면 옮긴 뜻이 없다.
    주의: <c>TopLine</c> 은 1부터, <c>TextPosition.Line</c> 은 0부터다. 그리고 <b>화면 행</b>이다 — 줄 바꿈·접기·
      숨김 범위가 위에 있으면 줄 + 1 이 아니다. }
  var LTop := LPos;
  LTop.Char := 1;
  TopLine := TextToViewPosition(LTop).Row;

  if CanFocus then
  begin
    SetFocus;
  end;

  Result := True;
end;

procedure TMarkdownSourceEditor.HandleLineColors(const ASender: TObject; const ALine: Integer;
  var AUseColors: Boolean; var AForeground: TColor; var ABackground: TColor);
begin
  { 주의: 조상이 걸어 둔 것을 <b>먼저</b> 부른다 — 덮어쓰면 <c>TCodeEditor</c> 의 줄 데코레이션이
    조용히 죽는다(이벤트를 가로챌 땐 반드시 체인한다). }
  if Assigned(FOrigLineColors) then
  begin
    FOrigLineColors(ASender, ALine, AUseColors, AForeground, ABackground);
  end;

  if ALine < 0 then
  begin
    Exit;
  end;

  { 주의: <b>밑줄식 제목</b> — 강조 정의는 줄 하나만 보므로 이것을 못 잡는다(다음 줄을 봐야 안다).
    잡지 않으면 미리보기에서는 큰 제목인데 원문에서는 아무 표시도 없어, 두 화면이 서로 다른
    것을 말한다. }
  if (ALine <= High(FSetextLines)) and (FSetextLines[ALine] > 0) and FSyntaxHighlight then
  begin
    var LColor := GetHeadingColor(FSetextLines[ALine]);

    if LColor <> TColors.SysNone then
    begin
      AUseColors := True;
      AForeground := LColor;
    end;
  end;

  if (ALine > High(FFenceLines)) or not FFenceLines[ALine] then
  begin
    Exit;
  end;

  AUseColors := True;

  { 주의: <b>편집기의 제 배경에서 뽑는다</b> — 상수 회색을 박으면 어두운 테마에서 코드 블록만
    허옇게 뜬다. 본문 색 쪽으로 아주 조금 당겨 「같은 종이에 살짝 눌린 자리」로 보이게 한다. }
  ABackground := BlendColor(Colors.EditorBackground, Colors.EditorForeground, CODE_BLOCK_TINT);
end;

function TMarkdownSourceEditor.HasHeadings: Boolean;
begin
  SyncProbeText;

  if FProbeHead = 0 then
  begin
    FProbeHead := 1 + Ord(Length(MdScanHeadings(FProbeText)) > 0);
  end;

  Result := FProbeHead = 2;
end;

function TMarkdownSourceEditor.Headings: TMdHeadings;
begin
  Result := MdScanHeadings(Text);
end;

function TMarkdownSourceEditor.InsertTable(ARows, ACols: Integer): Boolean;
begin
  Result := False;

  if (ARows < 1) or (ACols < 1) then
  begin
    Exit;
  end;

  { 빈 칸 한 줄과 구분선 한 줄을 만들어 둔다 — 본문 줄은 빈 칸 줄을 되풀이한다.
    주의: 타입을 적는다 — 글자 하나짜리 리터럴은 <c>Char</c> 로 추론된다. }
  var LEmpty: string := '|';
  var LDelim: string := '|';

  for var I := 1 to ACols do
  begin
    LEmpty := LEmpty + '   |';
    LDelim := LDelim + ' --- |';
  end;

  var LText := LEmpty + sLineBreak + LDelim + sLineBreak;

  for var I := 2 to ARows do
  begin
    LText := LText + LEmpty + sLineBreak;
  end;

  { 주의: <b>줄 한가운데면 줄부터 바꾼다</b> — 표는 줄 맨 앞에서 시작해야 표로 읽힌다.
    주의: 앞줄이 비어 있지 않으면 빈 줄을 하나 둔다 — 마크다운은 표 바로 위에 글이 붙어 있으면
    그 표를 문단의 일부로 읽어 <b>표로 렌더하지 않는다</b>. }
  var LPos := TextPosition;

  if LPos.Char > 1 then
  begin
    LText := sLineBreak + sLineBreak + LText;
  end
  else
  if (LPos.Line > 0) and (Trim(Lines[LPos.Line - 1]) <> '') then
  begin
    LText := sLineBreak + LText;
  end;

  InsertText(LText);

  if CanFocus then
  begin
    SetFocus;
  end;

  Result := True;
end;

function TMarkdownSourceEditor.IsCodeBlockLine(ALine: Integer): Boolean;
begin
  Result := (ALine >= 0) and (ALine <= High(FFenceLines)) and FFenceLines[ALine];
end;

function TMarkdownSourceEditor.IsFrontMatterLine(ALine: Integer): Boolean;
begin
  Result := (ALine >= 0) and (ALine < FFrontMatterEnd);
end;

procedure TMarkdownSourceEditor.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  if FBoxDrawing and (AKey in [VK_LEFT, VK_RIGHT, VK_UP, VK_DOWN]) and
    (AShift * [ssCtrl, ssAlt] = []) then
  begin
    var LDir := sldLeft;

    case AKey of
      VK_RIGHT:
        LDir := sldRight;
      VK_UP:
        LDir := sldUp;
      VK_DOWN:
        LDir := sldDown;
    end;

    if BoxDrawStep(LDir, ssShift in AShift) then
    begin
      AKey := 0;
    end;

    Exit;
  end;

  { Esc 로 빠진다 — 감긴 모드에서 나가는 길은 <b>손이 먼저 아는 키</b>여야 한다. }
  if FBoxDrawing and (AKey = VK_ESCAPE) and (AShift = []) then
  begin
    AKey := 0;
    StopBoxDrawing;

    Exit;
  end;

  inherited KeyDown(AKey, AShift);
end;

procedure TMarkdownSourceEditor.MouseDown(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer);
begin
  if (AButton = mbLeft) and (AShift * [ssShift, ssCtrl, ssAlt] = []) and not ReadOnly then
  begin
    var LLine: Integer;
    var LSpan: TTextEditorConcealSpan;

    // 주의: 상자 글리프가 그 줄의 할 일 표기(- [ ])를 대신한 것일 때만 — 다른 대체 글자(•)는 그냥 누름이다.
    if ConcealReplacementAt(X, Y, LLine, LSpan) and (TaskBoxCharOf(Lines[LLine]) - 3 = LSpan.Start) then
    begin
      if CanFocus then
      begin
        SetFocus;
      end;

      // 겹클릭의 두 번째 누름은 삼키기만 한다 — 또 토글하면 제자리로 돌아간다.
      if not (ssDouble in AShift) then
      begin
        ToggleTask(LLine);
        FTaskClickTick := GetTickCount;
      end;

      Exit;
    end;
  end;

  FTaskClickTick := 0;
  inherited MouseDown(AButton, AShift, X, Y);
end;

procedure TMarkdownSourceEditor.RebuildFenceLines;
begin
  var LText := Text;

  { 글자가 그대로면 다시 훑지 않는다 — 이 함수는 타자가 멈출 때마다 불린다. }
  if LText = FFenceText then
  begin
    Exit;
  end;

  FFenceText := LText;
  // [SC] 갈래까지 한 번에 훑고 「블록 안인가」는 거기서 뽑는다 — 같은 원문을 두 번 훑지 않는다.
  FFenceRoles := MdScanFenceRoles(LText);
  SetLength(FFenceLines, Length(FFenceRoles));

  for var I := 0 to High(FFenceRoles) do
  begin
    FFenceLines[I] := FFenceRoles[I] <> mfrNone;
  end;

  { 주의: 밑줄식 제목도 같은 걸음에 훑는다 — 둘 다 <b>다음 줄을 봐야</b> 아는 것이라 강조 정의로는
    못 하고, 원문이 바뀌는 시점도 똑같다(두 번 훑을 이유가 없다). }
  FSetextLines := MdScanSetextLines(LText);
  FFrontMatterEnd := MdFrontMatterEnd(LText);

  { 접을 구간도 같은 원문 변화에 반응한다. }
  RebuildFoldRanges;

  { 배경이 그려지는 자리가 바뀌었다 — 다시 그리게 한다.
    주의: conceal 캐시도 버린다 — 줄 글은 그대로인데 울타리 안팎이 바뀌어 감출 것이 달라질 수 있다. }
  ConcealChanged;

  if Assigned(FOnBlocksRescanned) then
  begin
    FOnBlocksRescanned(Self);
  end;
end;

procedure TMarkdownSourceEditor.RebuildFoldRanges;
begin
  ClearD2DFoldRanges;

  if CodeFolding.Visible then
  begin
    { 주의: 편집기가 든 줄 수를 기준으로 자른다 — 우리가 훑은 것은 <c>FFenceText</c> 이고, 그
      사이에 편집기가 한 글자 더 받았을 수 있다. }
    var LMax := Lines.Count - 1;

    for var LRange in MdScanFoldRanges(FFenceText) do
    begin
      if LRange.ToLine <= LMax then
      begin
        AddD2DFoldRange(LRange.FromLine, LRange.ToLine, '', LRange.Level);
      end;
    end;
  end;

  RebuildD2DFoldCache;
end;

procedure TMarkdownSourceEditor.ReplaceLines(AFirst, ALast: Integer; const ANewLines: TArray<string>);
begin
  var LStart := TextPosition;
  LStart.Line := AFirst;
  LStart.Char := 1;

  var LEnd := TextPosition;
  LEnd.Line := ALast;
  LEnd.Char := Length(Lines[ALast]) + 1;

  { 주의: 한 번에 잇는다 — 한 줄씩 덧붙이면 줄 수의 제곱으로 자란다(표·절 옮기기는 수백 줄이다). }
  var LText := string.Join(sLineBreak, ANewLines);

  { 주의: <b>되돌리기 묶음으로 감싼다</b> — <c>SelectedText :=</c> 는 「지우기」와 「넣기」를 <b>따로</b>
    쌓고 둘 다 묶음 번호가 0 이라, <c>DoUndo</c> 가 첫 항목(넣기)만 되돌리고 멈춘다. 그러면 Ctrl+Z
    한 번에 갈아 끼운 줄들이 <b>빈 채로</b> 남고, 한 번 더 눌러야 원문이 돌아온다(실측 2026-09-28
    프로브 — 묶기 전 「aaa||ccc」, 묶은 뒤 「aaa|bbb|ccc」). 절 옮기기·표 고치기·AI 편집이 모두 이 길이다.
    주의: 부르는 쪽이 이미 묶음 안이어도 된다 — 안쪽 BeginBlock 은 번호를 새로 받지 않고 개수만 센다. }
  BeginUndoBlock;
  try
    SelectionStartPosition := LStart;
    SelectionEndPosition := LEnd;
    SelectedText := LText;

    { 커서를 마지막 줄 끝에 둔다 — 표식을 붙인 뒤 이어서 치는 것이 자연스럽다. }
    var LCaret := TextPosition;
    LCaret.Line := AFirst + High(ANewLines);
    LCaret.Char := Length(ANewLines[High(ANewLines)]) + 1;
    TextPosition := LCaret;

    CollapseSelection;
  finally
    EndUndoBlock;
  end;

  { 주의: <b>강조 범위를 다시 훑는다 — 이것이 없으면 코드 블록 색이 무너진다.</b>
    (사용자 신고 2026-09-13: 「목차에서 섹션을 드래그로 이동시키면 소스 에디터의 코드블록
    하일라이팅이 무너진다」)

    주의: <b>까닭</b>: 강조기는 줄마다 <b>다음 줄이 시작할 상태</b>(<c>Lines.Ranges</c>)를 들고
    간다 — <c>```</c> 안인지 밖인지 같은 것이다. 한 글자씩 치는 길에는 컴포넌트가 그 뒤를
    이어 훑지만, 여기처럼 <c>SelectedText</c> 로 <b>여러 줄을 통째로</b> 갈아 끼우는 길은
    그 재스캔을 타지 않는다. 그래서 옮겨 온 블록 <b>다음</b>부터 「코드 블록 안」이라는
    낡은 상태가 이어져, 본문이 코드 색으로 칠해지거나 그 반대가 된다.

    주의: <b>왜 문서 전체인가</b>: 부분 재스캔(<c>ScanHighlighterRangesFrom</c>)은
    <c>strict private</c> 라 닿지 않는다. 여러 줄을 옮기는 일은 자주 하는 동작이 아니므로
    값을 치를 만하다 — 컴포넌트 자신도 텍스트를 통째로 바꿀 때 같은 것을 부른다. }
  RescanHighlighterRanges;

  { 주의: 재스캔은 <b>상태만</b> 고친다 — 화면은 스스로 다시 그리지 않는다. }
  Invalidate;

  { 주의: <b>바뀌었다고 알린다 — 이것이 없으면 「수정됨」이 서지 않는다.</b>
    (사용자 신고 2026-09-13: 「블럭이 이동되면 변경된 것으로 상태가 바뀌어야함」)

    주의: <b>까닭</b>: <c>SelectedText := …</c> 는 글자를 실제로 갈아 끼우면서도
    <c>DoChange</c> 도 <c>Modified</c> 도 <b>세우지 않는다</b>(실측 2026-09-13,
    <c>TCustomTextEditor.SetSelectedText</c> 본문에 그 둘이 하나도 없다). 키를 치는 길에는
    명령 처리기가 따로 <c>DoChange</c> 를 부르므로 드러나지 않다가, 이렇게 <b>코드로</b>
    고치는 길에서만 통지가 사라진다 — 문서는 바뀌었는데 탭 제목에 별표가 없고, 저장하지
    않고 닫아도 <b>묻지 않는다</b>. 잃는 것이 글이므로 가장 값비싼 종류의 침묵이다.

    주의: <b>둘 다</b> 세운다: <c>Modified</c> 는 편집기 자신의 상태이고, <c>DoChange</c> 는
    바깥(<c>OnChange</c> → 탭 → 문서)으로 흐르는 신호다. 하나만 하면 둘 중 한쪽만 안다. }
  Modified := True;

  DoChange;
end;

procedure TMarkdownSourceEditor.SetHeadingColor(ALevel: Integer; AValue: TColor);
begin
  if (ALevel < 1) or (ALevel > MD_HEADING_LEVELS) or (FHeadingColors[ALevel] = AValue) then
  begin
    Exit;
  end;

  FHeadingColors[ALevel] := AValue;

  Invalidate;
end;

procedure TMarkdownSourceEditor.SetSyntaxHighlight(AValue: Boolean);
begin
  if FSyntaxHighlight = AValue then
  begin
    Exit;
  end;

  FSyntaxHighlight := AValue;

  Invalidate;
end;

function TMarkdownSourceEditor.SetextLevel(ALine: Integer): Integer;
begin
  Result := 0;

  if (ALine < 0) or (ALine > High(FSetextLines)) or (FSetextLines[ALine] = 0) then
  begin
    Exit;
  end;

  { 주의: FSetextLines 는 제목 줄과 그 밑줄 줄에 <b>같은 단계</b>를 넣는다(줄 색이 한 제목으로 칠해지게).
    여기서는 밑줄 줄을 0 으로 갈라 낸다 — 그래야 「밑줄 줄인가」를 <c>SetextLevel(ALine - 1) &gt; 0</c>
    으로 물을 수 있고, 밑줄 줄을 제목으로 칠하거나 가로줄로 읽는 일이 없다. }
  var LLevel: Integer;
  if (ALine > 0) and (FSetextLines[ALine - 1] > 0) and (ALine < Lines.Count) and
    MdIsSetextUnderline(Lines[ALine], LLevel) then
  begin
    Exit;
  end;

  Result := FSetextLines[ALine];
end;

procedure TMarkdownSourceEditor.SplitSetextUnderline(ALine: Integer);
begin
  if (ALine < 0) or (ALine + 1 >= Lines.Count) then
  begin
    Exit;
  end;

  var LLevel: Integer;

  if not MdIsSetextUnderline(Lines[ALine + 1], LLevel) then
  begin
    Exit;
  end;

  if Lines[ALine].Trim = '' then
  begin
    Exit;
  end;

  { 캐럿보다 <b>아래</b>에 넣으므로 캐럿은 그대로다 — 위에서 맞춰 둔 자리가 흐트러지지 않는다. }
  Lines.Insert(ALine + 1, '');
end;

procedure TMarkdownSourceEditor.StopBoxDrawing;
begin
  if not FBoxDrawing then
  begin
    Exit;
  end;

  FBoxDrawing := False;

  if Assigned(FOnBoxDrawingChanged) then
  begin
    FOnBoxDrawingChanged(Self);
  end;
end;

function TMarkdownSourceEditor.TryShowCompletion: Boolean;
begin
  Result := CompletionProposal.Active;

  if not Result then
  begin
    Exit;
  end;

  { 주의: 팝업은 <b>캐럿 자리</b>에 뜨고 키를 편집기에서 받는다 — 포커스가 다른 데 있으면
    떴다가 곧바로 사라진다(메뉴로 부르면 늘 그 상태다). }
  if CanFocus and not Focused then
  begin
    SetFocus;
  end;

  ShowCompletion;
end;

function TMarkdownSourceEditor.ToggleBoxDrawing: Boolean;
begin
  if FBoxDrawing then
  begin
    StopBoxDrawing;

    Exit(False);
  end;

  var LFirst := 0;
  var LLast := 0;

  Result := BoxDrawRange(LFirst, LLast);

  if not Result then
  begin
    Exit;
  end;

  FBoxDrawing := True;

  if Assigned(FOnBoxDrawingChanged) then
  begin
    FOnBoxDrawingChanged(Self);
  end;
end;

function TMarkdownSourceEditor.ToggleTask(ALine: Integer): Boolean;
begin
  Result := False;

  if ReadOnly or (ALine < 0) or (ALine >= Lines.Count) then
  begin
    Exit;
  end;

  var LBox := TaskBoxCharOf(Lines[ALine]);

  if LBox = 0 then
  begin
    Exit;
  end;

  var LNew := 'x';

  if Lines[ALine][LBox] <> ' ' then
  begin
    LNew := ' ';
  end;

  var LCaret := TextPosition;
  var LStart := TextPosition;
  LStart.Line := ALine;
  LStart.Char := LBox;
  var LEnd := LStart;
  LEnd.Char := LBox + 1;

  // 주의: 묶음으로 감싼다 — SelectedText 는 지우기·넣기를 따로 쌓아 Ctrl+Z 한 번에 상자가 빈 채로 남는다(ReplaceLines 와 같은 까닭).
  BeginUndoBlock;
  try
    SelectionStartPosition := LStart;
    SelectionEndPosition := LEnd;
    SelectedText := LNew;
    TextPosition := LCaret;
    CollapseSelection;
  finally
    EndUndoBlock;
  end;

  // 주의: SelectedText 는 Modified·DoChange 를 세우지 않는다 — 안 세우면 탭에 「수정됨」이 서지 않는다(ReplaceLines 참조).
  Modified := True;
  DoChange;

  Result := True;
end;

function TMarkdownSourceEditor.WrapSelection(const AMark: string): Boolean;
begin
  Result := False;

  var LText := SelectedText;

  { 고른 것이 없으면 표식만 넣고 그 사이에 커서를 둔다 — 「이제 여기에 치면 된다」가 된다. }
  if LText = '' then
  begin
    var LPos := TextPosition;

    InsertText(AMark + AMark);

    LPos.Char := LPos.Char + Length(AMark);
    TextPosition := LPos;

    Exit(True);
  end;

  { 이미 감싸여 있으면 벗긴다(토글). }
  if (Length(LText) >= 2 * Length(AMark)) and LText.StartsWith(AMark) and LText.EndsWith(AMark) then
  begin
    SelectedText := Copy(LText, Length(AMark) + 1, Length(LText) - 2 * Length(AMark));

    CollapseSelection;

    Exit(True);
  end;

  SelectedText := AMark + LText + AMark;

  CollapseSelection;

  Result := True;
end;

{$ENDREGION}

end.
