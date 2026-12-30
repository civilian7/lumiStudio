unit Vcl.Grid;

interface

{$REGION 'uses'}
uses
  Vcl.Bar,
  Vcl.ControlCommands,
  Vcl.ActionTargets,
  Vcl.Style,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.D2D1,
  System.SysUtils,
  System.Classes,
  System.Decimals,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Types,
  System.Math,
  System.UITypes,
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.WinForms,
  Vcl.Menus,
  Vcl.StdCtrls,
  Vcl.Clipbrd,
  Vcl.Dialogs,
  System.IOUtils,
  Vcl.Controls,
  Vcl.Canvas,
  Vcl.ComboBox,
  System.DataBinding,
  Vcl.DateTimePicker,
  Vcl.Direct2D,
  Vcl.GridChangeTracker,
  Vcl.GridFilterBuilder,
  Vcl.GridSelection,
  Vcl.GridStyleRules,
  Vcl.GridUndo,
  Vcl.HintWindow,
  Vcl.ScrollBarRenderer,
  Vcl.Mask,
  Vcl.Memo,
  Vcl.Printers,
  Vcl.PropertyTypes,
  Vcl.EditTarget,     { IEditTarget }
  Vcl.UIAProvider,
  Data.Export.Types;
{$ENDREGION}

resourcestring
  /// <summary>ekImage 셀의 파일 선택 대화상자 필터.</summary>
  SGridImageFilter = '이미지 파일|*.bmp;*.png;*.jpg;*.jpeg;*.gif;*.ico|모든 파일|*.*';
  SGridFilterRebuildFormat = '필터 재구성 — 조건 %d개, 전체 %d행 중 %d행 통과';
  SGridFilterTreeRootNotGroup = '필터 트리 JSON 최상위가 그룹이 아닙니다 — 기존 트리를 유지합니다';
  SGridLookupKeyFieldNotFoundFormat = '룩업 키 필드를 찾지 못했습니다: "%s" (컬럼 %d)';
  SGridLookupDisplayFieldFallbackFormat = '룩업 표시 필드를 찾지 못해 키 필드를 씁니다: "%s"';
  SGridLookupListTruncatedFormat = '룩업 목록이 %d 행을 넘어 잘랐습니다 (컬럼 %d)';
  SGridLookupListEmptyFormat = '룩업 목록이 비었습니다 — 소스가 아직 열리지 않았을 수 있습니다 (컬럼 %d, 키 "%s")';
  SGridLookupListStoppedFormat = '룩업 목록이 %d 행 중 %d 행만 읽고 멈췄습니다 — dsEdit/dsInsert 중 커서 이동 거부로 추정 (컬럼 %d)';
  SGridPasteCellsChangedFormat = '붙여넣기 — %d개 셀 변경';
  SGridFilterCommitFormat = '필터 확정 col=%d accept=%s text="%s"';
  SGridFilterInputFormat = '필터 입력 col=%d text="%s"';
  SGridColorCountMismatch = 'GRID_COLOR_COUNT 가 TGridColors 멤버 수와 다릅니다';
  SGridPasteOverflowDroppedFormat = '붙여넣기: 행이 모자라 %d 줄을 버렸습니다 (OnPasteOverflow 로 받아 처리할 수 있습니다)';

const
  /// <summary>
  ///   NULL 마커 — SCQueryResult.NULL_MARKER(FBDb)와 동일 값을 유지한다.
  ///   그리드를 FBDb 에서 독립시키기 위해 값을 직접 정의(값 변경 시 양쪽 동기 필요).
  /// </summary>
  NullMarker = #1'NULL';
  WM_GRID_SHOWEDITOR = WM_USER + 100;
  /// <summary>
  ///   필터 행 편집 시작을 <b>MouseDown 이 끝난 뒤로</b> 미루는 내부 메시지.
  ///   WParam = 컬럼 인덱스. (즉시 열면 그리드의 SetFocus 에 포커스를 도로 빼앗긴다)
  /// </summary>
  CM_SCGRID_FILTEREDIT = WM_USER + 101;

  /// <summary>
  ///   <c>TGridColors</c> 의 멤버 수. 멤버가 전부 <c>TColor</c> 라 배열처럼 훑어
  ///   '앱이 바꾼 멤버' 를 판별하는 데 쓴다(멤버마다 손으로 22줄 쓰지 않기 위해).
  ///   멤버를 추가하면 이 값도 같이 늘린다 — 구현부 <c>initialization</c> 의
  ///   <c>Assert</c> 가 안 맞으면 잡는다.
  /// </summary>
  GRID_COLOR_COUNT = 23;

  /// <summary>채우기 핸들 한 변의 길이(96DPI 논리값). 실제 크기는 현재 DPI 로 스케일한다.</summary>
  FILL_HANDLE_SIZE_96 = 7;

  /// <summary>가로 스크롤 화살표 한 번의 이동량(px). 기존 휠·키보드 이동과 같은 폭이다.</summary>
  HSCROLL_STEP_96 = 40;

  /// <summary>디테일 펼침 토글 한 변(96DPI 논리값).</summary>
  DETAIL_TOGGLE_SIZE_96 = 12;

type
  TCustomGrid = class;

  /// <summary>누른 마우스가 그리드에서 하고 있는 일 — 없음, 칸 고르기, 열 폭·행 높이 조절, 열·행 옮기기.</summary>
  TGridPointerAction = (gpaNone, gpaSelectCells, gpaSizeColumn, gpaSizeRow, gpaMoveColumn, gpaMoveRow);

  /// <summary>
  ///   행 번호 목록 — 넣은 순서를 지키면서 <c>Contains</c> 는 해시로 답합니다(선택된 행 집합).
  /// </summary>
  /// <remarks>
  ///   주의: 전체 선택(Ctrl+A) 뒤에는 행 수만큼 들어 있다. <c>TList.Contains</c> 는 선형이라, 행을
  ///   그릴 때마다·복사할 때 행마다 물으면 O(행 × 선택) 이 된다. 추가·삭제는 <c>TList</c> 의
  ///   가상 <c>Notify</c> 로 개수표를 함께 맞추므로 호출하는 쪽은 <c>TList</c> 그대로 쓴다.
  /// </remarks>
  TGridRowList = class(TList<Integer>)
  private
    FCounts: TDictionary<Integer, Integer>;
  protected
    procedure Notify(const AItem: Integer; AAction: TCollectionNotification); override;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>행이 목록에 있는지 — O(1).</summary>
    function  Contains(const AValue: Integer): Boolean; reintroduce;
  end;

  /// <summary>그리드가 셀 내용을 어디서 가져올지.</summary>
  /// <summary>
  ///   필터 드롭다운에 실을 값 목록을 <b>앱이 공급</b>하는 이벤트.
  /// </summary>
  /// <remarks>
  ///   주의: 가상 모드에서 그리드가 스스로 모으면 <c>OnGetCellText</c> 를 <b>행 수만큼</b>
  ///   부른다 — 100만 행이면 필터 화살표 한 번에 화면이 멈춘다. 데이터를 들고 있는
  ///   쪽(앱·서버)이 <c>DISTINCT</c> 로 뽑아 주는 편이 언제나 싸다.
  ///   <para><c>AHandled := True</c> 로 두면 그리드는 자체 수집을 <b>하지 않는다</b>.</para>
  /// </remarks>
  TGridFilterValuesEvent = procedure(ASender: TObject; ACol: Integer;
    AValues: TStrings; var AHandled: Boolean) of object;
  /// <summary>
  ///   붙여넣기가 <b>행이 모자라 잘렸을 때</b> 발생합니다.
  /// </summary>
  /// <remarks>
  ///   주의: 말없이 자르면 사용자는 <b>붙여넣은 줄 알고 지나간다</b>. 100줄을 붙였는데 20줄만
  ///   들어가도 화면상 티가 나지 않는다 — 나머지 80줄이 어디 갔는지 알 방법이 없다.
  ///   <para><c>AAddRows := True</c> 로 두면 그리드가 모자란 만큼 행을 <b>더 만들어</b>
  ///   마저 붙인다(내부 모드에서만 가능하다).</para>
  /// </remarks>
  TGridPasteOverflowEvent = procedure(ASender: TObject; ADroppedLines: Integer;
    var AAddRows: Boolean) of object;

  /// <summary>붙여넣은 값이 들어가지 못한 셀과 그 까닭.</summary>
  TGridRefusedCell = record
    Col: Integer;
    /// <summary>데이터 행.</summary>
    DataRow: Integer;
    /// <summary>붙여넣을 때 화면에 보이던 행(0부터).</summary>
    ViewRow: Integer;
    /// <summary>붙이려던 글.</summary>
    Text: string;
    Reason: string;
  end;

  /// <summary>붙여넣은 값 가운데 들어가지 못한 것이 있다. 나머지는 이미 들어갔다(<see cref="Changed"/>).</summary>
  EGridPasteRefused = class(Exception)
  private
    FCells: TArray<TGridRefusedCell>;
    FChanged: Integer;
    FDroppedLines: Integer;
  public
    constructor Create(const AMessage: string; const ACells: TArray<TGridRefusedCell>; AChanged, ADroppedLines: Integer);

    /// <summary>값이 들어가지 못한 셀. 셀의 값은 그대로다.</summary>
    property Cells: TArray<TGridRefusedCell> read FCells;
    /// <summary>값이 바뀐 셀 수.</summary>
    property Changed: Integer read FChanged;
    /// <summary>붙일 행이 없어 버린 줄 수. 데이터 그리드만 센다.</summary>
    property DroppedLines: Integer read FDroppedLines;
  end;

  /// <summary>데이터 그리드가 여러 행을 저장하지 않았거나, 저장하다 실패해 모두 되돌렸다. 바뀐 행은 없다.</summary>
  EGridRowsNotSaved = class(EGridPasteRefused)
  private
    FViewRow: Integer;
  public
    constructor Create(const AMessage: string; const ACells: TArray<TGridRefusedCell>; ADroppedLines, AViewRow: Integer);

    /// <summary>저장하지 못한 행 — 시작할 때 화면에 보이던 행(0부터). 어느 한 행의 탓이 아니면 -1.</summary>
    property ViewRow: Integer read FViewRow;
  end;

  /// <summary>여러 셀에 한꺼번에 쓸 때의 셀 하나.</summary>
  TGridCellWrite = record
    Col: Integer;
    /// <summary>데이터 행.</summary>
    DataRow: Integer;
    /// <summary>쓰기 시작할 때 화면에 보이던 행(0부터).</summary>
    ViewRow: Integer;
    /// <summary>붙이려던 글.</summary>
    Text: string;
    /// <summary>셀에 둘 값. 룩업 열이면 코드다.</summary>
    Value: string;
  end;

  /// <summary>
  ///   데이터 그리드가 여러 행을 고쳐 저장하기 전에 묻는다. 처리기가 있으면 확인 창은 뜨지 않는다.
  /// </summary>
  /// <param name="ARowCount">값이 바뀌는 행 수.</param>
  /// <param name="ARefused">값을 받지 못해 바꾸지 않을 셀과 그 까닭.</param>
  /// <param name="ADroppedLines">행이 모자라 붙이지 못하는 줄 수.</param>
  /// <param name="ASave">True 로 두면 저장한다. 처음 값은 False 이고, False 면 아무것도 바꾸지 않는다.</param>
  TGridConfirmSaveRowsEvent = procedure(ASender: TObject; ARowCount: Integer; const ARefused: TArray<TGridRefusedCell>;
    ADroppedLines: Integer; var ASave: Boolean) of object;

  /// <summary>셀 값을 어디서 가져올지.</summary>
  TGridDataMode = (
    /// <summary>그리드 내부 배열에 담아 둔다(기본). <c>Cells[]</c> 로 넣고 읽는다.</summary>
    gdmInternal,
    /// <summary>
    ///   그릴 때마다 <c>OnGetCellText</c> 로 묻는다. 큰 데이터를 복사 없이 보여 줄 때 쓴다.
    /// </summary>
    gdmVirtual
  );

  /// <summary>정렬 방향.</summary>
  TSortOrder = (
    /// <summary>정렬하지 않음.</summary>
    soNone,
    /// <summary>오름차순.</summary>
    soAscending,
    /// <summary>내림차순.</summary>
    soDescending
  );

  /// <summary>컬럼이 담는 값의 종류. 정렬 비교·기본 정렬(맞춤)·편집기 선택에 쓰인다.</summary>
  TColumnType = (
    /// <summary>문자열(기본). 사전순으로 비교한다.</summary>
    ctText,
    /// <summary>숫자. 값으로 비교하고 오른쪽 정렬한다.</summary>
    ctNumber,
    /// <summary>날짜·시각.</summary>
    ctDate,
    /// <summary>이진 데이터. 텍스트로 그리지 않는다.</summary>
    ctBlob,
    /// <summary>참/거짓. 체크 표시로 그린다.</summary>
    ctBoolean
  );

  /// <summary>체크박스 셀을 언제 눌러 바꿀 수 있는지.</summary>
  /// <remarks>
  ///   주의: <b>고르기용 체크박스는 「편집」이 아니다.</b> 조회 전용 그리드에 선택용 체크를
  ///   두는 것은 아주 흔한데, 토글이 편집 경로에 묶여 있으면 <c>goReadOnly</c> 를 켜는
  ///   순간 함께 죽는다 — 게다가 <b>머리글 마스터 체크는 살아 있어서</b> 전체 선택은
  ///   되는데 개별 행만 조용히 안 먹는 상태가 된다(원인을 찾기 어려운 모양이다).
  /// </remarks>
  TGridCheckMode = (
    cmEdit,     /// 편집 경로를 따른다(기본). goReadOnly 면 바뀌지 않는다
    cmAlways,   /// 조회 전용 그리드에서도 클릭하면 바뀐다
    cmNever     /// 보여 주기만 한다
  );

  /// <summary>머리글 글자를 어디에 맞출지.</summary>
  TGridTitleAlign = (
    gtaAuto,     /// 컬럼 Alignment 를 따라간다(기본)
    gtaLeft,
    gtaCenter,
    gtaRight
  );

  /// <summary>이 컬럼의 셀을 <b>몇 번 눌러</b> 편집을 시작할지.</summary>
  /// <remarks>
  ///   그리드 전체의 <c>AutoEdit</c> 를 컬럼 하나가 덮어쓴다. 비고처럼 자주 고치는 열은
  ///   한 번에 열리고, 코드처럼 실수로 열리면 안 되는 열은 두 번 눌러야 열리게 둘 수 있다.
  /// </remarks>
  TGridEditTrigger = (
    etDefault,   /// 그리드의 AutoEdit 를 따른다(기본)
    etClick,     /// 한 번 눌러 편집
    etDblClick   /// 두 번 눌러 편집(더블클릭·Enter·F2)
  );

  /// <summary>이 컬럼의 셀을 <b>값이 같은 이웃 행끼리 자동으로 세로 병합</b>할지.</summary>
  /// <remarks>
  ///   부서·팀처럼 정렬하면 같은 값이 잇달아 나오는 열에 쓴다. 병합은 <b>화면 순서</b>
  ///   기준이라 정렬·필터를 바꾸면 따라 바뀐다.
  ///   <para><c>amEqualWithinLeft</c> 는 계층 병합이다 — 팀 열이 부서 열 안에서만 합쳐지게
  ///   하려면 팀 열을 이것으로 둔다. 같은 팀 이름이 다른 부서에 있어도 부서 경계를 넘어
  ///   합쳐지지 않는다.</para>
  /// </remarks>
  TGridAutoMerge = (
    amNone,             /// 병합하지 않는다(기본)
    amEqual,            /// 위 행과 값이 같으면 병합
    amEqualWithinLeft   /// 위 행과 값이 같고, 왼쪽의 자동 병합 열도 그 두 행에서 합쳐져 있을 때만
  );

  /// <summary>
  ///   셀 편집기 종류
  /// </summary>
  TEditorKind = (
    ekText,       // 기본 텍스트 (TGridTextEdit)
    ekCombo,      // 드롭다운 콤보박스 (PickList + 자유 입력)
    ekDropDown,   // 드롭다운 전용 (PickList에서만 선택)
    ekCheckBox,   // YES/빈값 토글 (에디터 없이 즉시 전환)
    ekSpin,       // 숫자 스핀(Min/Max/Increment, ▲▼)
    ekDate,       // 날짜 + 달력 드롭다운(TDateTimePicker)
    ekProgress,   // 진행바(표시 전용, 읽기전용)
    ekButton,     // 셀 버튼(클릭 시 OnCellButtonClick)
    ekMemo,       // 멀티라인 드롭다운 에디터 (TMemo 인플레이스)
    ekImage       // 이미지(셀 값=파일 경로, 표시 전용·읽기전용)
  );

  /// <summary>
  ///   NULL 셀 표시 스타일
  /// </summary>
  TNullStyle = (
    nsNone,       // 빈 셀로 표시 (기존)
    nsText,       // <NULL> 텍스트만 (NullFont 색상)
    nsHighlight   // 빨간 배경 + <NULL> 텍스트
  );

  /// <summary>
  ///   셀 병합 범위
  /// </summary>
  TMergeRange = record
    Col: Integer;       // 앵커 컬럼
    Row: Integer;       // 앵커 행 (visual)
    ColSpan: Integer;   // >= 1
    RowSpan: Integer;   // >= 1
  end;

  /// <summary>
  ///   <b>96DPI 논리 단위</b>로 계산한 인쇄 배치 — 공용 인쇄 인프라(<c>Vcl.Printers</c>)용.
  /// </summary>
  /// <remarks>
  ///   주의: D2D 캔버스는 프린터 해상도로 만들되 DPI 를 알고 있어 <b>확대를 스스로 하므로</b>,
  ///   여기서는 화면에 그릴 때와 같은 논리 좌표만 다루면 된다 — 폰트를 대상 PPI 로
  ///   환산하던 계산이 통째로 사라진다.
  /// </remarks>
  TGridPrintLayoutF = record
    /// <summary>인쇄 대상(보이는) 컬럼 인덱스.</summary>
    VisCols: TArray<Integer>;
    /// <summary>각 컬럼의 인쇄 폭(논리 단위, 페이지 폭에 비례 배분).</summary>
    ColWidths: TArray<Single>;
    RowH: Single;
    HeaderH: Single;
    FooterH: Single;
    TitleH: Single;
    /// <summary>여백을 뺀 인쇄 영역(논리 단위).</summary>
    Content: TRectF;
    RowsPerPage: Integer;
    TotalPages: Integer;
  end;

  /// <summary>푸터에 표시할 집계 함수.</summary>
  TFooterFunction = (
    /// <summary>집계하지 않음(기본).</summary>
    ffNone,
    /// <summary>행 개수.</summary>
    ffCount,
    /// <summary>합계.</summary>
    ffSum,
    /// <summary>평균.</summary>
    ffAverage,
    /// <summary>최댓값.</summary>
    ffMax,
    /// <summary>최솟값.</summary>
    ffMin
  );

  /// <summary>칸이 보이는 필드의 값이 무엇인지.</summary>
  TGridValueKind = (
    /// <summary>수도 날짜도 아니다 — 칸의 글이 곧 값이다.</summary>
    gvkText,
    /// <summary>수나 날짜의 필드인데 비어 있다(Null).</summary>
    gvkEmpty,
    /// <summary>정수, 금액, 십진수.</summary>
    gvkDecimal,
    /// <summary>실수.</summary>
    gvkReal,
    /// <summary>날짜.</summary>
    gvkDate
  );

  /// <summary>칸이 보이는 필드의 값. 칸의 글은 서식에 맞춰 반올림되어 있어 셈에 쓸 수 없다.</summary>
  TGridCellValue = record
    Kind: TGridValueKind;
    /// <summary><c>gvkDecimal</c> 의 값.</summary>
    Exact: TDecimal;
    /// <summary><c>gvkReal</c> 의 값, 또는 <c>gvkDate</c> 의 <c>TDateTime</c>.</summary>
    Real: Double;
    /// <summary>서식을 입힌 글. 비어 있으면 빈 글.</summary>
    /// <param name="AFormat"><c>FormatFloat</c> 나 <c>FormatDateTime</c> 의 서식.</param>
    function  Format(const AFormat: string): string;
    /// <summary>서식 없는 글: 수는 구분 기호 없이, 실수는 유효 숫자 15자리까지, 날짜는 <c>yyyy-mm-dd hh:nn:ss</c>.</summary>
    /// <param name="ADecimalPoint">소수점. 파일에는 점, 클립보드에는 이 PC 의 것을 쓴다.</param>
    function  PlainText(ADecimalPoint: Char = '.'): string;
    /// <summary>견줄 수 있는 수로. 비어 있거나 글이거나 수가 아니면(NaN) False.</summary>
    function  TryToDouble(out AValue: Double): Boolean;
  end;

  /// <summary>한 열의 합계 — 바닥글과 묶음 소계가 함께 쓴다.</summary>
  /// <remarks>실수 필드만 <c>Double</c> 로 더한다. 나머지는 십진수로 더해 끝자리까지 맞다.</remarks>
  TGridTotal = record
    { 실수 필드의 열 }
    IsReal: Boolean;
    Reals: TRealTotal;
    { 그 밖의 열 }
    Exact: TDecimalTotal;
    /// <summary>수로 읽지 못한 칸(빈칸은 빼고).</summary>
    Unread: Integer;
    /// <summary>따로 센 것을 합친다.</summary>
    procedure Merge(const AOther: TGridTotal);
    /// <summary>합계·평균·최댓값·최솟값의 글. 센 수가 없으면 빈 글.</summary>
    /// <param name="AFormat">열의 서식. 비어 있으면 천 단위 쉼표와 소수 둘째 자리까지.</param>
    function  Text(AFunction: TFooterFunction; const AFormat: string): string;
    /// <summary>합계·평균·최댓값·최솟값. 센 수가 없으면 <c>gvkEmpty</c>.</summary>
    function  Value(AFunction: TFooterFunction): TGridCellValue;
  end;

  /// <summary>
  ///   집계 함수를 푸터에 붙일 <b>짧은 표시</b>로 바꿉니다.
  /// </summary>
  TFooterFunctionHelper = record helper for TFooterFunction
    /// <summary>'SUM'·'AVG'·'CNT'·'MAX'·'MIN'. <c>ffNone</c> 이면 빈 문자열.</summary>
    /// <returns>집계 종류 약어.</returns>
    function ToString: string;
  end;

  /// <summary>왼쪽 인디케이터 칸에 무엇을 그릴지.</summary>
  TIndicatorMode = (
    /// <summary>아무것도 그리지 않음(현재 행 표시만).</summary>
    imNone,
    /// <summary>행 번호(1부터).</summary>
    imRowNumber
  );

  /// <summary>
  ///   인디케이터 행 번호 표시 모드
  /// </summary>
  TIndicatorNumberMode = (
    inmAll,         // 모든 행 번호 표시
    inmInterval,    // 간격별 표시 (1, 5, 10, 15...)
    inmCurrentOnly  // 현재 행만 표시
  );

  /// <summary>
  ///   인디케이터 설정. 모드, 번호 표시, 폰트, 너비를 통합 관리합니다.
  /// </summary>
  TIndicator = class(TProperty)
  private
    FFont: TFont;
    FMode: TIndicatorMode;
    FNumberInterval: Integer;
    FNumberMode: TIndicatorNumberMode;
    FSelectAllOnHeaderClick: Boolean;
    FSelectColumnOnHeaderClick: Boolean;
    FWidth: Integer;

    procedure FontChanged(Sender: TObject);
    procedure SetMode(AValue: TIndicatorMode);
    procedure SetNumberInterval(AValue: Integer);
    procedure SetNumberMode(AValue: TIndicatorNumberMode);
    procedure SetWidth(AValue: Integer);
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;

    /// <summary>
    ///   인디케이터 전용 폰트
    /// </summary>
    property Font: TFont read FFont;
    /// <summary>
    ///   인디케이터 표시 모드 (없음 / 행 번호)
    /// </summary>
    property Mode: TIndicatorMode read FMode write SetMode;
    /// <summary>
    ///   행 번호 간격 (inmInterval 모드, 기본 5)
    /// </summary>
    property NumberInterval: Integer read FNumberInterval write SetNumberInterval;
    /// <summary>
    ///   행 번호 표시 모드 (전체 / 간격 / 현재만)
    /// </summary>
    property NumberMode: TIndicatorNumberMode read FNumberMode write SetNumberMode;
    /// <summary>
    ///   인디케이터 헤더 클릭 시 전체 선택 여부 (기본: True)
    /// </summary>
    property SelectAllOnHeaderClick: Boolean read FSelectAllOnHeaderClick write FSelectAllOnHeaderClick;
    /// <summary>
    ///   컬럼 헤더 클릭 시 해당 컬럼 전체 선택 여부 (기본: True)
    /// </summary>
    property SelectColumnOnHeaderClick: Boolean read FSelectColumnOnHeaderClick write FSelectColumnOnHeaderClick;
    /// <summary>
    ///   인디케이터 컬럼 너비 (96DPI 논리값, 기본 40)
    /// </summary>
    property Width: Integer read FWidth write SetWidth;
  end;

  /// <summary>
  ///   그룹화 표시 옵션 그룹 프로퍼티. 값은 소유 그리드의 필드/세터에 위임한다.
  ///   (group-by-box 밴드·닫기 버튼, 그룹 요약, 고정 그룹 헤더, 스크롤바 그룹 마커)
  /// </summary>
  TGridGrouping = class(TProperty)
  private
    FGrid: TCustomGrid;
    function  GetShowByBox: Boolean;
    function  GetShowByBoxCloseButton: Boolean;
    function  GetShowMarkers: Boolean;
    function  GetShowSummaries: Boolean;
    function  GetStickyHeaders: Boolean;
    procedure SetShowByBox(const AValue: Boolean);
    procedure SetShowByBoxCloseButton(const AValue: Boolean);
    procedure SetShowMarkers(const AValue: Boolean);
    procedure SetShowSummaries(const AValue: Boolean);
    procedure SetStickyHeaders(const AValue: Boolean);
  public
    constructor Create(AGrid: TCustomGrid); reintroduce;
  published
    /// <summary>
    ///   컬럼 헤더 위에 그룹박스 밴드를 표시합니다. True면 밴드 높이(30px 96DPI)만큼
    ///   헤더와 데이터 영역이 아래로 내려갑니다. 헤더에서 드래그한 컬럼을 밴드 위로
    ///   드롭하면 GroupByColumn으로 그룹화됩니다. 기본값: False.
    /// </summary>
    property ShowByBox: Boolean read GetShowByBox write SetShowByBox default False;
    /// <summary>
    ///   group-by-box 밴드 우측에 닫기 버튼을 표시합니다. 호버 시 강조되고 클릭하면
    ///   전체 그룹을 해제(ClearGrouping)합니다. ShowByBox=True·그룹 1개 이상일 때만
    ///   나타납니다. 기본값: False.
    /// </summary>
    property ShowByBoxCloseButton: Boolean read GetShowByBoxCloseButton write SetShowByBoxCloseButton default False;
    /// <summary>
    ///   그룹 헤더 행에 각 그룹의 집계 요약(컬럼 FooterFunction 재사용)을 컬럼 위치에
    ///   맞춰 표시합니다. FooterFunction이 ffNone이 아닌 컬럼만 대상이며, 그룹 기준
    ///   컬럼은 제외합니다. 그룹화되지 않았으면 무영향. 기본값: True.
    /// </summary>
    property ShowSummaries: Boolean read GetShowSummaries write SetShowSummaries default True;
    /// <summary>
    ///   그룹화 상태에서 스크롤할 때, 현재 화면 최상단 행이 속한 그룹의 헤더를
    ///   데이터 영역 상단에 고정 표시합니다(중첩 그룹은 레벨별로 스택). 기본값: False.
    /// </summary>
    property StickyHeaders: Boolean read GetStickyHeaders write SetStickyHeaders default False;
    /// <summary>
    ///   그룹화 상태에서 수직 스크롤바 트랙에 각 그룹(레벨0)의 시작 위치를 마커로 표시합니다.
    ///   전체 데이터에서 그룹 경계를 한눈에 파악할 수 있습니다. 기본값: True.
    /// </summary>
    property ShowMarkers: Boolean read GetShowMarkers write SetShowMarkers default True;
  end;

  /// <summary>셀 좌표 (Col, Row). 실제 정의는 <c>Vcl.GridSelection</c> 에 있다.</summary>
  TCellCoord = Vcl.GridSelection.TCellCoord;
  /// <summary>사각 셀 범위. 실제 정의는 <c>Vcl.GridSelection</c> 에 있다.</summary>
  TGridRange = Vcl.GridSelection.TGridRange;

  /// <summary>선택 단위.</summary>
  /// <remarks>
  ///   <c>smCell</c> 은 항상 셀 하나다(<c>goMultiSelect</c> 를 무시한다).
  ///   <c>smRow</c> 는 행 단위이며 <c>goMultiSelect</c> 가 다중 행을 켠다.
  ///   <c>smRange</c> 는 엑셀식 범위 선택으로 항상 다중이다.
  /// </remarks>
  TSelectionMode = (
    smCell,
    smRow,
    smRange
  );

  /// <summary>
  ///   스크롤바 표시 모드.
  ///   sbsOverlay: 콘텐츠 영역을 차지하지 않고(오버레이), 내용이 넘치며
  ///   마우스가 그리드 위에 있을 때만 표시(자동 숨김).
  /// </summary>
  TScrollBarStyle = (
    sbsAuto,
    sbsAlways,
    blsNone,
    sbsOverlay
  );

  /// <summary>내보낼 때 화면의 무엇까지 함께 낼지.</summary>
  /// <remarks>
  ///   주의: <b>기본은 아무것도 켜지 않는다</b> — 데이터 행만 낸다.
  ///   화면에서 지역별로 묶고 소계까지 본 뒤 내보내도 <b>묶임도 소계도 없는 평평한
  ///   목록</b>이 나온다 — 그것이 계약이고, 그대로 두어야 이미 쓰는 곳이 깨지지 않는다.
  ///   <para>화면과 같은 모양이 필요하면 여기서 골라 켠다.</para>
  /// </remarks>
  TGridExportOption = (
    /// <summary>그룹 머리글 행을 낸다(첫 열에 <c>제목: 값 (개수)</c>).</summary>
    geoGroupHeaders,
    /// <summary>그룹 소계 행을 낸다(집계가 있는 열에 값).</summary>
    geoGroupFooters,
    /// <summary>맨 끝에 전체 합계 행을 하나 낸다(<c>FooterFunction</c> 기준).</summary>
    geoTotals
  );
  /// <summary>내보내기에 더할 요소들(<see cref="TGridExportOption"/> 집합).</summary>
  TGridExportOptions = set of TGridExportOption;

  /// <summary>그리드 동작·표시 스위치 하나.</summary>
  TGridOption = (
    /// <summary>편집을 막는다.</summary>
    goReadOnly,
    /// <summary>머리글을 눌러 정렬할 수 있게 한다. <b>기본 꺼짐</b>.</summary>
    /// <remarks>
    ///   주의: <b>opt-in 이다</b>. 머리글을 누르면 표의 순서가 바뀌는 것은
    ///   <b>되돌릴 수 없는</b> 종류의 놀람이다 — 입력 순서가 뜻을 갖는 표(작업 순서·전표
    ///   줄번호)에서 무심코 누르면 그 뜻이 사라지고, 실행취소로도 돌아오지 않는다.
    ///   <para>표의 순서가 바뀌어도 되는 화면에서만 켠다.</para>
    /// </remarks>
    goSorting,
    /// <summary>머리글 필터 단추를 쓸 수 있게 한다. <b>기본 꺼짐</b>.</summary>
    /// <remarks>
    ///   주의: <b>opt-in 이다</b>. 필터는 <b>행을 숨긴다</b> — 켜 둔 줄
    ///   모르고 거른 사용자는 데이터가 없어졌다고 여긴다. 필터를 쓸 화면에서만 켠다.
    ///   <para>고유 값이 많은 열에서는 <see cref="FilterValueLimit"/>·
    ///   <see cref="OnGetFilterValues"/> 를 함께 본다.</para>
    /// </remarks>
    goFiltering,
    /// <summary>머리글 경계를 끌어 컬럼 폭을 바꿀 수 있게 한다.</summary>
    goColResize,
    /// <summary>여러 행을 함께 고를 수 있게 한다.</summary>
    goMultiSelect,
    /// <summary>한 줄 걸러 배경색을 달리 칠한다.</summary>
    goAlternateRows,
    /// <summary>격자선을 그린다.</summary>
    goGridLines,
    /// <summary>세로 격자선을 마지막 행 아래까지 이어 그린다.</summary>
    goGridLinesFullHeight,

    /// <summary>
    ///   격자선을 <b>가로만</b> 긋습니다(<c>goGridLines</c> 와 함께 켜야 합니다).
    /// </summary>
    /// <remarks>
    ///   주의: 숫자 표에서 <b>세로선은 자릿수를 읽는 눈길을 끊는다</b> — 금액을 위아래로
    ///   훑을 때 세로줄이 매번 시선을 가로막는다. 가로선만 두면 줄을 따라가기 쉽고
    ///   열은 정렬만으로 갈린다.
    ///   <para>기존 화면은 바뀌지 않는다 — 켜야 달라지는 <b>더하기 옵션</b>이다.</para>
    /// </remarks>
    goGridLinesHorzOnly,
    /// <summary>
    ///   현재 행/칸 <b>테두리</b>를 그리지 않습니다. <b>기본 꺼짐</b>(=테두리를 그린다).
    /// </summary>
    /// <remarks>
    ///   <c>smRow</c> 처럼 <b>선택 배경</b>이 이미 「지금 이 줄」을 말해 주는 표에서 켠다.
    ///   줄 높이가 낮고 줄 수가 많은 시세·관심종목 판에서는 1px 사각이 격자선·묶음선과
    ///   섞여 <b>줄이 잘린 것처럼</b> 보인다.
    ///   <para>주의: <c>smCell</c> 에서는 켜지 말 것 — 그 모드에서 <b>현재 칸</b>을 알리는
    ///   표시는 이 테두리뿐이라, 끄면 <b>어디에 입력되는지 알 수 없어진다</b>.</para>
    ///   <para>주의: 테마로는 끌 수 없다. 선택된 줄에서는 테두리 색이 <c>grid.focus.border</c>
    ///   가 아니라 <c>SelectionFont</c>(글자색)로 바뀌므로, 그 색을 배경과 같게 맞추면
    ///   <b>글자까지 사라진다</b>. 그래서 색이 아니라 스위치로 연다.</para>
    ///   <para>범위 선택 테두리(<c>PaintSelectionBorder</c>)는 별개다 — 이 옵션은
    ///   <b>현재 행/칸 테두리</b>에만 해당한다.</para>
    /// </remarks>
    goHideFocusRect,
    /// <summary>컨트롤 바깥 테두리를 그린다.</summary>
    goBorder,
    /// <summary>왼쪽 인디케이터 칸을 표시한다.</summary>
    goIndicator,
    /// <summary>현재 행을 화살표로 가리킨다.</summary>
    goRowPointer,
    /// <summary>
    ///   글자를 누르면 <b>현재 컬럼</b>에서 그 글자로 시작하는 행으로 건너뛴다(증분 검색).
    /// </summary>
    /// <remarks>
    ///   주의: 켜면 타이핑이 <b>편집 시작</b>이 아니라 검색이 된다 — 편집 가능한 그리드에서는
    ///   둘을 함께 쓸 수 없다. 목록으로 쓰는(읽기 전용) 그리드에 알맞다.
    ///   <para>같은 글자를 거듭 누르면 다음 후보로 순환하고, 1초가 지나면 모아 둔 글자를 버린다
    ///   (윈도우 목록의 관용).</para>
    ///   <para>주의: <see cref="TCustomGrid.ShowFindPanel"/> 과는 다른 기능이다 — 그쪽은 찾기 칸에
    ///   친 글자와 <b>맞는 곳을 전부 강조</b>하고, 이쪽은 행을 <b>옮긴다</b>.</para>
    /// </remarks>
    goIncrementalSearch
  );

  /// <summary><see cref="TGridOption"/> 의 집합.</summary>
  TGridOptions = set of TGridOption;

  /// <summary>
  ///   정렬 단계 하나. 여러 개를 쌓으면 1순위 → 2순위 순으로 비교합니다
  ///   (앞 단계 값이 같을 때만 다음 단계를 봅니다).
  /// </summary>
  TSortKey = record
    /// <summary>정렬 기준 컬럼 인덱스.</summary>
    ColIndex: Integer;
    /// <summary>정렬 방향.</summary>
    Order: TSortOrder;
  end;

  /// <summary>
  ///   컬럼 필터. 제외할 값 목록을 관리합니다.
  /// </summary>
  TColumnFilter = class
    ColIndex: Integer;
    Active: Boolean;
    ExcludedValues: TDictionary<string, Boolean>;
    constructor Create(AColIndex: Integer);
    destructor Destroy; override;
  end;

  /// <summary>그리드 색 팔레트의 밝기.</summary>
  TGridTheme = (
    /// <summary>어두운 배경.</summary>
    gtDark,
    /// <summary>밝은 배경.</summary>
    gtLight
  );

  /// <summary>
  ///   그리드가 쓰는 색 묶음. 지정하지 않으면 전역 테마에서 채워집니다.
  /// </summary>
  TGridColors = record
    AltRow: TColor;
    Background: TColor;
    FocusRect: TColor;
    FontColor: TColor;
    GridLine: TColor;
    HeaderBg: TColor;
    DeletedFont: TColor;
    IndicatorModified: TColor;
    InsertedBg: TColor;
    HeaderFont: TColor;
    HeaderLine: TColor;
    NavBarBg: TColor;
    NavBarBorder: TColor;
    NavBarText: TColor;
    ModifiedBg: TColor;
    NullBg: TColor;
    NullFont: TColor;
    /// <summary>값이 아닌 안내·보조 글자(빈 표, 필터 줄, 새 항목 행, 둘째 줄, 미리보기 줄).</summary>
    HintFont: TColor;
    ScrollThumb: TColor;
    ScrollThumbHover: TColor;
    ScrollTrack: TColor;
    Selection: TColor;
    SelectionFont: TColor;
  end;


  /// <summary>
  ///   행 아래 <b>미리보기 밴드</b>에 넣을 글자를 앱이 공급하는 이벤트.
  /// </summary>
  /// <param name="Sender">그리드.</param>
  /// <param name="ADataRow"><b>데이터 행</b> 인덱스 — 정렬·필터가 걸려도 같은 레코드를 가리킨다.</param>
  /// <param name="AText">밴드에 그릴 글자. 비워 두면 그 행은 밴드가 비어 보인다.</param>
  TGetRowPreviewEvent = procedure(Sender: TObject; ADataRow: Integer; var AText: string) of object;

  TGetCellTextEvent = procedure(Sender: TObject; ACol, ARow: Integer; var AText: string) of object;
  TSetCellTextEvent = procedure(Sender: TObject; ACol, ARow: Integer; const AText: string) of object;
  THeaderClickEvent = procedure(Sender: TObject; ACol: Integer) of object;
  THeaderRightClickEvent = procedure(Sender: TObject; ACol: Integer; const AScreenPt: TPoint; var AHandled: Boolean) of object;
  TCellClickEvent = procedure(Sender: TObject; ACol, ARow: Integer) of object;
  /// <summary>마스터 행에 딸린 디테일 행 수를 묻는다. 0 이면 펼칠 것이 없다.</summary>
  /// <remarks>
  ///   주의: <c>AMasterRow</c> 는 <b>데이터 행</b>이다 — 정렬·필터가 걸려도 앱이 같은 레코드를
  ///   본다. 뷰 행을 넘기면 앱이 정렬 상태를 알아야 하고, 그리드가 정렬을 바꿀 때마다 앱의
  ///   캐시가 틀어진다.
  /// </remarks>
  TGridDetailCountEvent = procedure(Sender: TObject; AMasterRow: Integer;
    var ACount: Integer) of object;

  /// <summary>디테일 셀의 표시 텍스트를 묻는다.</summary>
  TGridDetailTextEvent = procedure(Sender: TObject; AMasterRow, ADetailRow,
    ACol: Integer; var AText: string) of object;
  /// <summary>채우기 핸들 드래그가 끝났을 때 — 실제 채우기는 앱이 한다.</summary>
  /// <remarks>
  ///   주의: 그리드는 값을 건드리지 않는다. 무엇을 어떻게 채울지(복사인지 등차수열인지,
  ///   날짜를 며칠씩 늘릴지)는 앱의 도메인 규칙이라 컴포넌트가 정할 일이 아니다.
  ///   <c>ATarget</c> 은 <c>ASource</c> 를 <b>포함</b>한다 — 새로 채울 칸만 원하면 빼면 된다.
  ///
  ///   <c>AShift</c> 로 드래그를 시작할 때 누르고 있던 보조키가 온다. 엑셀은 Ctrl 로
  ///   '복사'와 '연속 채우기'를 가르는데, 어느 쪽을 어떻게 할지는 앱이 정한다.
  ///
  ///   그리드가 이 호출을 실행취소 묶음으로 감싸므로, 여기서 <c>Cells</c> 에 쓴 값들은
  ///   Ctrl+Z 한 번에 함께 되돌아간다.
  /// </remarks>
  TGridFillRangeEvent = procedure(Sender: TObject; const ASource, ATarget: TGridRange;
    AShift: TShiftState) of object;
  TNextCellEvent = procedure(Sender: TObject; AFromCol, AFromRow: Integer; ABackwards: Boolean;
    var ACol, ARow: Integer) of object;
  TCanEditEvent = procedure(Sender: TObject; ACol, ARow: Integer; var ACanEdit: Boolean) of object;
  /// <summary>체크 셀을 <b>이 행에서</b> 바꿀 수 있는지 묻는다. False 면 흐리게 그리고 클릭·머리글 전체 선택에서 뺀다.</summary>
  /// <param name="ADataRow"><b>데이터 행</b> 인덱스.</param>
  TCanCheckEvent = procedure(Sender: TObject; ACol, ADataRow: Integer; var ACanCheck: Boolean) of object;
  /// <summary>사용자가 체크 열의 체크를 바꿨다 — 칸 하나든 머리글 전체 선택이든 <b>한 번</b>만 알린다.</summary>
  /// <param name="ACol">체크가 바뀐 열.</param>
  TGridCheckChangeEvent = procedure(Sender: TObject; ACol: Integer) of object;
  TSortCompareEvent = procedure(Sender: TObject; ACol, ARow1, ARow2: Integer; var ACompare: Integer) of object;
  /// <summary>
  ///   정렬을 <b>통째로</b> 앱에 맡기는 이벤트. <c>AMap</c> 은 표시 순서대로의 데이터
  ///   행 번호 배열이며, 이것을 다시 놓아 돌려주면 그리드는 그대로 그린다.
  /// </summary>
  /// <remarks>
  ///   주의: <see cref="TSortCompareEvent"/> 는 <b>쌍 단위</b>라 비교만 갈아 끼울 뿐
  ///   정렬 자체는 그리드가 한다 — 가상 모드에서 10만 행이면 <c>OnGetCellText</c> 가
  ///   대략 N log N × 2 번 불린다. 서버가 이미 <c>ORDER BY</c> 로 정렬해 주는 구조에서는
  ///   그 일이 통째로 낭비다.
  ///   <para><c>AHandled := True</c> 로 두면 그리드는 <b>정렬하지 않고</b> 넘겨받은
  ///   순서를 그대로 쓴다. 배열을 손대지 않고 True 만 세우면 "원본 순서 그대로" 가 된다.</para>
  /// </remarks>
  TGridSortRowsEvent = procedure(Sender: TObject; const AKeys: TArray<TSortKey>;
    var AMap: TArray<Integer>; var AHandled: Boolean) of object;
  /// <summary>칸의 상태(델파이의 <c>Vcl.Grids.TGridDrawState</c>) — <c>TDBGrid.OnDrawColumnCell</c> 이 받는다.</summary>
  TGridDrawStateKind = (gdSelected, gdFocused, gdFixed, gdRowSelected, gdHotTrack, gdPressed);
  TGridDrawState = set of TGridDrawStateKind;

  TDrawCellEvent = procedure(Sender: TObject; AD2D: TD2DCanvas; ACol, ARow: Integer; ARect: TRect; var AHandled: Boolean) of object;

  /// <summary>컬럼 머리글에 무엇을 적을지.</summary>
  TGridHeaderStyle = (
    /// <summary>컬럼 제목만(기본).</summary>
    ghsTitle,
    /// <summary>엑셀식 열 글자만 — <c>A</c>, <c>B</c>, <c>C</c> …</summary>
    ghsLetter,
    /// <summary>열 글자와 제목을 함께 — <c>A · 담당자</c>.</summary>
    ghsBoth
  );

  /// <summary>
  ///   가상 모드에서 셀 서식을 묻는다. 서식을 줄 셀에서만 <paramref name="AStyle"/> 의
  ///   <c>Flags</c> 를 채운다.
  /// </summary>
  /// <remarks>
  ///   주의: <b>그릴 때마다</b> 보이는 셀 수만큼 불린다 — 여기서 계산하거나 조회하지 말고
  ///   이미 손에 있는 값으로 답한다.
  /// </remarks>
  TGetCellStyleEvent = procedure(Sender: TObject; ACol, ADataRow: Integer;
    var AStyle: TGridCellStyle) of object;
  TDrawIndicatorEvent = procedure(Sender: TObject; AD2D: TD2DCanvas; ARow: Integer; ARect: TRect; var AHandled: Boolean) of object;
  TGetRowHeightEvent = procedure(Sender: TObject; ARow: Integer; var AHeight: Integer) of object;
  TEditEvent = procedure(Sender: TObject; ACol, ARow: Integer; var AHandled: Boolean) of object;
  /// <summary>편집기 값을 셀에 쓰기 <b>직전</b> — 앱이 업무 규칙으로 거부할 수 있다.</summary>
  /// <param name="ADataRow"><b>데이터 행</b> 인덱스(정렬·필터와 무관하게 같은 레코드).</param>
  /// <param name="AValue">편집기가 돌려준 저장값(룩업 컬럼은 코드).</param>
  /// <param name="AErrorText">거부 사유. 비워 두면 기본 문구.</param>
  /// <param name="AAccept">False 로 두면 편집기를 열어 둔 채 사유를 보인다.</param>
  TValidateEditEvent = procedure(Sender: TObject; ACol, ADataRow: Integer; const AValue: string;
    var AErrorText: string; var AAccept: Boolean) of object;
  /// <summary>값이 셀에 들어간 <b>직후</b>. 저장·재계산·다른 셀 갱신을 거는 자리.</summary>
  /// <param name="ADataRow"><b>데이터 행</b> 인덱스.</param>
  TEditCommittedEvent = procedure(Sender: TObject; ACol, ADataRow: Integer;
    const AOldValue, ANewValue: string) of object;
  TCellButtonEvent = procedure(Sender: TObject; ACol, ARow: Integer) of object;

  /// <summary>룩업 목록을 앱이 직접 채운다. <c>'CODE=명칭'</c> 형태로 담는다.</summary>
  /// <param name="ACol">대상 컬럼 인덱스.</param>
  /// <param name="AList">채울 목록. 진입 시 비어 있다.</param>
  TGridLookupEvent = procedure(Sender: TObject; ACol: Integer; AList: TStrings) of object;

  /// <summary>
  ///   사용자가 인디케이터를 끌어 행 순서를 바꾸려 한다. 가상 모드에서 <b>대신 옮겨 달라는
  ///   요청</b>이다.
  /// </summary>
  /// <param name="AFrom">끌기 시작한 행(화면 인덱스).</param>
  /// <param name="ATo">놓은 행(화면 인덱스).</param>
  /// <param name="AHandled">앱이 실제로 옮겼으면 <c>True</c> 로 세운다.</param>
  /// <remarks>
  ///   주의: 가상 모드(<c>gdmVirtual</c>)에서는 행을 그리드가 소유하지 않으므로 <b>그리드가
  ///   직접 옮길 수 없다</b>. 그렇다고 끌기 자체를 막아 두면 소유자가 대신 옮길 창구도
  ///   함께 사라진다 — 그래서 <b>요청만 하고 실제 이동은 앱이 한다</b>.
  ///   이 이벤트를 붙여야 가상 모드에서 <c>AllowRowMove</c> 가 뜻을 갖는다.
  ///   <para>앱은 자기 자료를 옮긴 뒤 <c>AHandled := True</c> 로 두고, 필요하면
  ///   <c>Invalidate</c> 로 다시 그리게 한다. <c>False</c> 로 두면 아무 일도 없었던
  ///   것으로 처리된다(실행 취소 이력에도 남지 않는다).</para>
  /// </remarks>
  TGridRowMoveRequestEvent = procedure(Sender: TObject; AFrom, ATo: Integer;
    var AHandled: Boolean) of object;

  /// <summary>
  ///   인플레이스 편집기가 셀 하나를 편집하는 데 필요한 정보 묶음.
  /// </summary>
  /// <remarks>
  ///   주의: <b>편집기를 컬럼에서 떼어내기 위한 것이다.</b> <see cref="TGridColumn"/> 을
  ///   통째로 넘기면 "행 = 레코드" 축을 쓰지 않는 컨트롤(세로 그리드 등)이 같은
  ///   편집기를 재사용할 수 없다. 편집기가 실제로 읽는 속성만 담는다.
  ///
  ///   <para>주의: <c>LookupList</c>/<c>PickList</c> 는 <b>참조만</b> 담는다 — 소유하지 않고,
  ///   <c>Activate</c> 호출이 끝난 뒤에는 유효를 보장하지 않는다. 편집기가 나중에 쓸 값은
  ///   반드시 값으로 복사해 둔다.</para>
  /// </remarks>
  TInplaceEditContext = record
    Alignment: TAlignment;
    ColumnType: TColumnType;
    DisplayFormat: string;
    EditMask: string;
    EditorKind: TEditorKind;
    /// <summary>사용자 정의 편집기 이름(<see cref="TGridColumn.EditorName"/>). 비어 있으면 EditorKind 를 쓴 것.</summary>
    EditorName: string;
    /// <summary>목록에서 고르면 곧바로 확정할지(<see cref="TGridColumn.CommitOnPick"/>).</summary>
    CommitOnPick: Boolean;
    Increment: Double;
    LookupList: TStrings;
    { 앱이 정한 쪽만 범위다. 정하지 않은 쪽의 MinValue·MaxValue 는 뜻이 없다 }
    HasMaxValue: Boolean;
    HasMinValue: Boolean;
    MaxValue: Double;
    MinValue: Double;
    PickList: TStrings;
  end;

  /// <summary>컬럼(행)의 <c>MinValue</c>·<c>MaxValue</c> 와, 그것을 앱이 정했는지.</summary>
  /// <remarks>
  ///   주의: 정하지 않아도 0 과 100 으로 읽힌다(진행 막대가 그리는 범위). 그 수로 친 값을 막으면 정한 적 없는 한계가
  ///   값을 바꾸므로, 숫자 편집기는 정한 쪽만 본다.
  /// </remarks>
  TCellLimits = record
  private
    FMax: Double;
    FMaxGiven: Boolean;
    FMin: Double;
    FMinGiven: Boolean;
    procedure SetMax(AValue: Double);
    procedure SetMin(AValue: Double);
  public
    /// <summary>정하지 않은 0..100 으로 되돌린다.</summary>
    procedure Reset;
    /// <summary>편집기가 볼 범위를 적는다. 둘이 같으면 범위가 없다.</summary>
    procedure PutInto(var AContext: TInplaceEditContext);
    property Max: Double read FMax write SetMax;
    property MaxGiven: Boolean read FMaxGiven;
    property Min: Double read FMin write SetMin;
    property MinGiven: Boolean read FMinGiven;
  end;

  /// <summary>셀 툴팁을 언제 낼지.</summary>
  TCellHintMode = (
    /// 내지 않는다(기본).
    chmNone,
    /// <b>글자가 잘렸을 때만</b>. 헤더 툴팁과 같은 규칙이다.
    chmWhenTruncated,
    /// 늘 낸다.
    chmAlways
  );

  /// <summary>
  ///   그리드 컬럼 하나. 폼 디자이너의 컬렉션 편집기에서 만들고 고칩니다.
  /// </summary>
  /// <remarks>
  ///   화면 표시(<see cref="Title"/>·<see cref="Width"/>), 값 해석(<see cref="ColumnType"/>),
  ///   편집기 선택(<see cref="EditorKind"/>), 집계(<see cref="FooterFunction"/>)를 한 자리에
  ///   모아 둡니다.
  /// </remarks>
  TGridColumn = class(TCollectionItem)
  private
    FAlignment: TAlignment;
    FAutoMerge: TGridAutoMerge;
    FCheckExclusive: Boolean;
    FCheckKeyColumn: Integer;
    FCheckMode: TGridCheckMode;
    FCheckOnSpace: Boolean;
    { 체크된 행의 키(CheckKeyColumn 이 가리키는 열의 값). 처음 체크할 때 만든다. }
    FCheckedKeys: TDictionary<string, Boolean>;
    FCommitOnPick: Boolean;
    FTitleAlignment: TGridTitleAlign;
    FAutoWidth: Boolean;
    FCanGroup: Boolean;
    FColumnType: TColumnType;
    FDisplayFormat: string;
    FEditorKind: TEditorKind;
    FEditorName: string;
    FEditMask: string;
    FEditTrigger: TGridEditTrigger;
    FFilterable: Boolean;
    FFooterBold: Boolean;
    FFooterFunction: TFooterFunction;
    FFooterText: string;
    FHeaderDiagonal: Boolean;
    FHeaderGroup: string;
    FMinWidth: Integer;
    FSubTextColor: TColor;
    FSubTextColumn: Integer;
    FSubTextFontDelta: Integer;
    FLookupList: TStrings;
    FLookupCursor: IDataCursor;
    FLookupDisplayField: string;
    FLookupKeyField: string;
    { 주의: 목록을 이미 확정했는가. Count 로는 "정말 빈 소스"와 "아직 안 읽음"을 가를 수 없어,
      Count 를 보면 매 페인트마다 다시 읽는다. }
    FLookupLoaded: Boolean;
    { 주의: 그 목록을 우리가 채웠는가(커서·이벤트). 앱이 손수 넣은 목록은 지우면 안 된다. }
    FLookupOwned: Boolean;
    { 코드 → LookupList 인덱스(첫 항목이 이긴다 — IndexOfName 과 같다). 목록이 바뀌면 버린다. }
    FLookupIndex: TDictionary<string, Integer>;
    FLookupIndexCount: Integer;
    FLookupIndexMode: string;
    FPickList: TStrings;
    FReadOnly: Boolean;
    FSearchable: Boolean;
    FCellHintMode: TCellHintMode;
    FShowCellHint: Boolean;
    FShowHeaderCheckBox: Boolean;
    FSortable: Boolean;
    FSortOrder: TSortOrder;
    FDataField: string;
    FTitle: string;
    FVisible: Boolean;
    FWidth: Integer;
    FButtonCaption: string;
    FIncrement: Double;
    FLimits: TCellLimits;

    function  GetMaxValue: Double;
    function  GetMinValue: Double;
    function  IsMaxValueStored: Boolean;
    function  IsMinValueStored: Boolean;
    procedure SetMaxValue(AValue: Double);
    procedure SetMinValue(AValue: Double);
    procedure SetLookupList(AValue: TStrings);
    procedure SetSubTextColor(AValue: TColor);
    procedure SetSubTextColumn(AValue: Integer);
    procedure SetSubTextFontDelta(AValue: Integer);
    procedure SetCheckKeyColumn(AValue: Integer);
    { 키 하나의 체크를 바꾼다. 실제로 바뀌었으면 True — 알리는 일은 부른 쪽의 몫이다. }
    function  StoreKeyCheck(const AKey: string; AChecked: Boolean): Boolean;
    { 기억한 체크가 코드로 바뀌었다 — 머리글 상태 캐시를 낡게 하고 다시 그린다. }
    procedure CheckedKeysChanged;
    function  GetKeyChecked(const AKey: string): Boolean;
    procedure SetKeyChecked(const AKey: string; AValue: Boolean);
    procedure SetLookupCursor(const AValue: IDataCursor);
    procedure SetLookupDisplayField(const AValue: string);
    procedure SetLookupKeyField(const AValue: string);
    procedure SetPickList(AValue: TStrings);
    function  GetGrid: TCustomGrid;
    procedure SetAlignment(AValue: TAlignment);
    procedure SetAutoMerge(AValue: TGridAutoMerge);
    procedure SetColumnType(AValue: TColumnType);
    procedure SetDataField(const AValue: string);
    procedure SetFooterBold(AValue: Boolean);
    procedure SetFooterFunction(AValue: TFooterFunction);
    procedure SetDisplayFormat(const AValue: string);
    procedure SetFooterText(const AValue: string);
    procedure SetHeaderGroup(const AValue: string);
    procedure SetTitle(const AValue: string);
    procedure SetVisible(AValue: Boolean);
    procedure SetWidth(AValue: Integer);
    /// <summary>룩업 캐시를 무효로 돌린다. 우리가 채운 목록만 지운다.</summary>
    procedure InvalidateLookup;
    /// <summary>룩업 목록을 확정했다고 표시한다.</summary>
    /// <param name="AOwned">우리가(커서·이벤트) 채웠으면 True, 앱이 넣은 것이면 False.</param>
    procedure SetLookupLoaded(AOwned: Boolean);
    procedure LookupListChanged(ASender: TObject);
    function  LookupIndexKey(const AName: string): string;
    function  LookupIndexMode: string;
    /// <summary>LookupList 에서 코드의 표시값을 찾습니다 — IndexOfName 과 같은 판정을 사전으로 합니다.</summary>
    /// <remarks>
    ///   주의: 셀마다 IndexOfName(선형 + 로캘 비교)을 부르면 1,000 항목 목록으로 10만 셀이 5.5초 걸린다.
    ///   대소문자 무시는 목록의 CaseSensitive·UseLocale 을 따라 AnsiUpperCase/UpperCase 로 접는다.
    ///   로캘 비교가 대소문자 말고도 같다고 보는 글자(무시 문자 등)는 사전이 구별하므로 드물게
    ///   IndexOfName 과 다를 수 있다 — 코드 값에는 사실상 나오지 않는다.
    /// </remarks>
    function  FindLookupDisplay(const AValue: string; out ADisplay: string): Boolean;
  protected
    procedure SetIndex(AValue: Integer); override;
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    procedure Assign(ASource: TPersistent); override;
    /// <summary>이 컬럼을 인플레이스 편집기용 컨텍스트로 옮긴다.</summary>
    /// <returns>편집기가 읽는 속성만 담은 값 묶음.</returns>
    function  ToEditContext: TInplaceEditContext;

    /// <summary>
    ///   체크된 행의 키들 — <b>지금 그리드에 있는 행</b>만, 데이터 행 순서로(<see cref="CheckKeyColumn"/>).
    /// </summary>
    /// <returns>키 배열. 키로 기억하는 열이 아니면 빈 배열.</returns>
    /// <remarks>
    ///   주의: 기억은 하고 있어도 <b>지금 목록에 없는 키는 돌려주지 않는다</b> — 조회 조건을 바꿔 화면에서 사라진
    ///   행까지 「고른 것」으로 처리(삭제·일괄 변경)하면 사용자가 보지 못한 행이 바뀐다.
    ///   그리드의 거르기(필터)에 가려진 행은 그리드에 있는 행이므로 들어간다 — 보통 체크 열과 같다.
    /// </remarks>
    function  CheckedKeys: TArray<string>;
    /// <summary>체크를 이 키들<b>만</b>으로 바꿉니다(먼저 모두 지웁니다). 빈 키는 버립니다.</summary>
    procedure SetCheckedKeys(const AKeys: TArray<string>);
    /// <summary>기억한 체크를 모두 지웁니다(목록에 없는 키까지).</summary>
    procedure ClearCheckedKeys;
    /// <summary>지금 그리드에 없는 키의 체크를 잊습니다 — 다시 조회한 뒤, 사라졌다 돌아온 행이 체크된 채 나타나지 않게.</summary>
    procedure ForgetAbsentCheckedKeys;
    /// <summary>그 키의 행이 체크됐는지. 쓰면 그 키의 체크를 바꿉니다(행이 지금 없어도 기억합니다).</summary>
    property KeyChecked[const AKey: string]: Boolean read GetKeyChecked write SetKeyChecked;

    /// <summary>이 컬럼이 속한 그리드. 컬렉션이 아직 붙지 않았으면 nil.</summary>
    property Grid: TCustomGrid read GetGrid;
    /// <summary>
    ///   이 컬럼의 현재 정렬 방향. 정렬은 <see cref="TCustomGrid.SortKeys"/> 가 정합니다.
    /// </summary>
    property SortOrder: TSortOrder read FSortOrder write FSortOrder;
    /// <summary>
    ///   룩업 목록을 읽어 올 커서. 데이터셋·JSON·REST 어느 쪽이든 같은 방식으로 물린다.
    ///   <see cref="LookupKeyField"/> 와 함께 지정해야 동작한다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>참조만</b> 담는다. 인터페이스라 참조 카운팅이 붙으므로, 앱이 커서를 놓아도
    ///   컬럼이 붙들고 있는 동안에는 살아 있다. nil 을 넣거나 컬럼이 사라져야 놓인다.
    ///   주의: <see cref="LookupList"/> 를 직접 채워 두었다면 <b>그쪽이 이긴다</b> — 커서를 읽지 않는다.
    ///   주의: 목록은 처음 필요할 때 한 번만 읽는다 — 데이터셋이라면 <b>Open 한 뒤에</b> 물리거나,
    ///   나중에 열었다면 <see cref="TCustomGrid.RefreshLookup"/> 을 불러야 한다.
    /// </remarks>
    property LookupCursor: IDataCursor read FLookupCursor write SetLookupCursor;
    /// <summary>저장할 값이 들어 있는 필드명(대소문자 무시).</summary>
    property LookupKeyField: string read FLookupKeyField write SetLookupKeyField;
    /// <summary>화면에 보여줄 값이 들어 있는 필드명. 비우면 키 필드를 쓴다.</summary>
    property LookupDisplayField: string read FLookupDisplayField write SetLookupDisplayField;
    /// <summary>룩업 목록이 이미 확정됐는지.</summary>
    property LookupLoaded: Boolean read FLookupLoaded;
    /// <summary><c>DataField</c> 의 델파이 이름(<c>TDBGrid</c> 의 <c>Columns[I].FieldName</c>).</summary>
    property FieldName: string read FDataField write SetDataField;
  published
    /// <summary>셀 텍스트 가로 정렬(기본 왼쪽). 숫자 컬럼은 보통 오른쪽으로 둡니다.</summary>
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    /// <summary>
    ///   값이 같은 이웃 행끼리 이 열의 셀을 자동으로 세로 병합할지(기본 <c>amNone</c>).
    /// </summary>
    /// <remarks>
    ///   <para>병합은 <b>보이는 행</b>에 대해 그릴 때마다 다시 셈한다 — 정렬·필터·그룹을 바꾸면
    ///   그 결과에 맞춰 바뀌고, 그룹 머리글·새 항목 행에서 끊긴다. 빈 값끼리는 합치지 않는다.</para>
    ///   <para>주의: 병합된 칸을 편집하면 <b>그 범위의 모든 행</b>에 같은 값이 들어간다(실행취소 한 번).
    ///   앵커 한 칸만 바꾸면 그 순간 병합이 갈라져 나머지 행이 옛 값으로 드러나기 때문이다.</para>
    ///   <para>주의: 컬럼을 여러 줄로 쌓는 그리드(<c>RowLineCount &gt; 1</c>)에서는 무시한다 —
    ///   그 배치의 병합은 행 안의 격자에서만 일어난다.</para>
    ///   <para>수동 <c>MergeCells</c> 와 함께 쓸 수 있다. 같은 칸에 둘이 겹치면 수동이 이긴다.</para>
    /// </remarks>
    property AutoMerge: TGridAutoMerge read FAutoMerge write SetAutoMerge default amNone;

    /// <summary>
    ///   <c>ekCheckBox</c> 셀을 언제 눌러 바꿀 수 있는지. 기본 <c>cmEdit</c>.
    /// </summary>
    /// <remarks>
    ///   조회 전용 그리드에 <b>고르기용 체크</b>를 두려면 <c>cmAlways</c> 로 둡니다 —
    ///   그리드 전체를 편집 가능하게 열 필요가 없습니다.
    ///   <para>주의: <c>cmAlways</c> 는 <c>goReadOnly</c> 와 컬럼 <c>ReadOnly</c> 를 모두 넘어섭니다.
    ///   그 자체가 이 값의 목적입니다.</para>
    /// </remarks>
    property CheckMode: TGridCheckMode read FCheckMode write FCheckMode default cmEdit;
    /// <summary>
    ///   True 면 이 열에서 <b>한 행만</b> 켜진다(라디오). 한 행을 켜면 켜져 있던 다른 행은 꺼진다.
    /// </summary>
    /// <remarks>
    ///   「대표 연락처」·「기본 주소」처럼 여럿 중 하나를 고르는 열에 쓴다. 글리프도 원형으로 그린다.
    ///   <para>주의: 켜진 행을 다시 눌러도 꺼지지 않는다 — 라디오와 같다. 비우려면 Delete 로 값을 지운다.</para>
    ///   <para>주의: 머리글 전체 선택(<c>ShowHeaderCheckBox</c>)은 무시한다 — 전부 켜는 것이 뜻이 없다.</para>
    ///   <para>다른 행을 끄는 것도 <see cref="TCustomGrid.OnEditCommitted"/> 로 행마다 알리고
    ///   실행취소 한 번에 함께 되돌아간다.</para>
    /// </remarks>
    property CheckExclusive: Boolean read FCheckExclusive write FCheckExclusive default False;
    /// <summary>
    ///   체크를 <b>행의 키로 기억</b>할 때, 그 키가 들어 있는 컬럼의 번호. 기본 <c>-1</c>(기억하지 않음 — 체크는 셀 값).
    /// </summary>
    /// <remarks>
    ///   주면 이 체크 열은 셀 값을 쓰지 않습니다 — 체크는 「그 행의 키가 체크된 키 모음에 있는가」입니다. 그래서
    ///   <b>다시 조회해 행이 통째로 바뀌어도</b> 같은 키의 행은 체크된 채 나타납니다. 고르기용 체크 열에 씁니다
    ///   (<c>CheckMode = cmAlways</c> 와 함께).
    ///   <para>읽고 비우는 것은 <see cref="CheckedKeys"/>·<see cref="ClearCheckedKeys"/>, 사용자가 바꾼 때는
    ///   <see cref="TCustomGrid.OnCheckChange"/>.</para>
    ///   <para>주의: <b>키가 빈 행은 체크할 수 없다</b> — 합계 행처럼 레코드가 아닌 행이 그렇게 빠진다
    ///   (머리글 전체 선택에서도 빠진다). 키가 있는데도 빼야 하는 행은 <see cref="TCustomGrid.OnCanCheck"/> 로 막는다.</para>
    ///   <para>주의: 체크는 데이터가 아니라 <b>고른 표시</b>다 — 실행 취소와 변경 추적에 남지 않는다.</para>
    ///   <para>주의: 자기 자신이나 범위 밖의 번호, 또 키로 기억하는 다른 체크 열을 가리키면 없는 것으로 친다.</para>
    /// </remarks>
    property CheckKeyColumn: Integer read FCheckKeyColumn write SetCheckKeyColumn default -1;
    /// <summary>
    ///   True 면 포커스가 <b>다른 열</b>에 있어도 Space 가 그 행의 이 열 체크를 바꿉니다. 기본 False.
    /// </summary>
    /// <remarks>
    ///   고르기용 체크 열에 씁니다 — 목록을 방향키로 오르내리며 Space 로 고릅니다. 체크 열에 포커스가 있을 때의
    ///   Space 는 이 값과 무관하게 늘 그 칸을 바꿉니다.
    ///   <para>주의: 켠 열이 여럿이면 앞의 것이 받는다. 켜 두면 Space 로는 셀 편집을 시작하지 않는다.</para>
    /// </remarks>
    property CheckOnSpace: Boolean read FCheckOnSpace write FCheckOnSpace default False;
    /// <summary>
    ///   True 면 콤보·드롭다운 칸에서 <b>목록의 항목을 고르는 것으로 편집이 끝납니다</b>. 기본 False.
    /// </summary>
    /// <remarks>
    ///   기본(False)은 고른 값이 편집기에 담긴 채 남아 Enter 를 한 번 더 눌러야 확정됩니다. 켜면
    ///   <para>· 목록의 줄을 <b>마우스로 누르면</b> 그 값으로 확정하고 그 칸에 머뭅니다.</para>
    ///   <para>· 목록이 열린 채 <b>Enter</b> 를 누르면 목록을 닫고 확정한 뒤, 편집 중 Enter 와 같이 옮깁니다
    ///   (<c>grid.editEnterAction</c>). 이름을 쳐 넣고 Enter 한 번이면 끝납니다.</para>
    ///   <para>주의: 목록이 닫힌 채 방향키·글자로 값을 바꾸는 것은 확정이 아니다 — 훑어보는 중이다.</para>
    /// </remarks>
    property CommitOnPick: Boolean read FCommitOnPick write FCommitOnPick default False;

    /// <summary>
    ///   머리글 글자 맞춤. 기본 <c>gtaAuto</c> — <see cref="Alignment"/> 를 따라갑니다.
    /// </summary>
    /// <remarks>
    ///   주의: 숫자 컬럼은 값이 오른쪽인데 머리글만 왼쪽이면 눈이 두 줄을 따로 읽게 된다 —
    ///   표에서 숫자를 훑는 일이 그만큼 느려진다.
    ///   <para>주의: 기본이 <c>gtaAuto</c> 라 오른쪽 맞춤 컬럼의 머리글은 오른쪽으로 간다.
    ///   늘 왼쪽에 두려면 <c>gtaLeft</c> 를 지정한다.</para>
    /// </remarks>
    property TitleAlignment: TGridTitleAlign read FTitleAlignment write FTitleAlignment default gtaAuto;
    /// <summary>
    ///   나머지 공간을 자동으로 차지합니다. True이면 Width는 최소 너비로 사용됩니다.
    /// </summary>
    property AutoWidth: Boolean read FAutoWidth write FAutoWidth default False;
    /// <summary>
    ///   이 컬럼을 그룹 기준으로 묶을 수 있는지 여부. False이면 group-by-box 드롭·
    ///   GroupByColumn 호출이 모두 무시됩니다. (기본: True)
    /// </summary>
    property CanGroup: Boolean read FCanGroup write FCanGroup default True;
    /// <summary>
    ///   이 컬럼이 담는 값의 종류. 정렬 비교와 기본 정렬(맞춤)이 여기에 따릅니다.
    /// </summary>
    property ColumnType: TColumnType read FColumnType write SetColumnType default ctText;
    /// <summary>바인딩할 데이터셋 필드명(TDBGrid 전용). 비워두면 비바운드(계산) 컬럼.</summary>
    property DataField: string read FDataField write SetDataField;
    /// <summary>
    ///   표시 형식 (FormatFloat/FormatDateTime 패턴). 비어있으면 원본 텍스트 사용.
    /// </summary>
    property DisplayFormat: string read FDisplayFormat write SetDisplayFormat;
    /// <summary>
    ///   편집 마스크 (TMaskEdit 형식). 비어있으면 자유 입력.
    /// </summary>
    property EditMask: string read FEditMask write FEditMask;
    /// <summary>
    ///   셀 편집기 종류. ekCheckBox는 클릭 시 즉시 토글됩니다.
    /// </summary>
    /// <remarks>주의: <see cref="EditorName"/> 이 비어 있지 않으면 <b>그쪽이 이깁니다.</b></remarks>
    property EditorKind: TEditorKind read FEditorKind write FEditorKind default ekText;
    /// <summary>
    ///   <see cref="TGridEditors"/> 에 등록된 <b>사용자 정의 편집기</b>의 이름.
    ///   비어 있으면(기본) <see cref="EditorKind"/> 를 씁니다.
    /// </summary>
    /// <remarks>
    ///   대소문자를 가리지 않습니다. 등록되지 않은 이름을 넣으면 **조용히 무시**되고
    ///   <c>EditorKind</c> 로 되돌아갑니다 — 편집기를 등록하는 유닛을 앱의 <c>uses</c> 에
    ///   넣었는지 확인하십시오(등록은 보통 그 유닛의 <c>initialization</c> 에서 일어납니다).
    /// </remarks>
    property EditorName: string read FEditorName write FEditorName;
    /// <summary>
    ///   이 컬럼의 머리글에 필터 단추를 둘지(기본 True).
    /// </summary>
    /// <remarks>
    ///   그리드 <c>Options</c> 에 <c>goFiltering</c> 이 없으면 이 값과 무관하게 필터가 없습니다.
    /// </remarks>
    property Filterable: Boolean read FFilterable write FFilterable default True;
    /// <summary>
    ///   이 컬럼의 셀을 몇 번 눌러 편집을 시작할지. <c>etDefault</c>(기본)면 그리드의
    ///   <c>AutoEdit</c> 를 따른다.
    /// </summary>
    /// <remarks>
    ///   Enter·F2·글자 입력으로 여는 편집은 이 값과 무관하게 언제나 된다 — 이 값은
    ///   <b>마우스로 몇 번 눌러야 열리는가</b>만 정한다.
    /// </remarks>
    property EditTrigger: TGridEditTrigger read FEditTrigger write FEditTrigger default etDefault;
    /// <summary>
    ///   찾기(Ctrl+F)가 이 컬럼을 뒤질지(기본 True). 코드·내부 키처럼 사용자가 검색할 일이
    ///   없는 열은 끄면 엉뚱한 일치가 줄어든다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>보이는 글자에만</b> 영향을 준다 — 필터·정렬·내보내기는 이 값을 보지 않는다.
    ///   숨긴 컬럼(<c>Visible = False</c>)은 이 값과 무관하게 찾지 않는다.
    /// </remarks>
    property Searchable: Boolean read FSearchable write FSearchable default True;
    /// <summary>
    ///   <b>저장값 → 표시값</b> 대응표(<c>코드=명칭</c> 한 줄에 하나). 비어 있으면 룩업 없음.
    /// </summary>
    /// <remarks>
    ///   업무 화면에서 흔한 "코드는 저장하고 명칭을 보여 주는" 컬럼을 위한 것이다.
    ///   <code>
    ///   Col.LookupList.Text := 'A=우수'#13#10'B=보통'#13#10'C=미흡';
    ///   Col.EditorKind := ekDropDown;   // 드롭다운에 명칭이 뜨고, 고르면 코드가 저장된다
    ///   </code>
    ///   <para>주의: 대응표에 없는 코드는 <b>코드 그대로</b> 보여 준다 — 값을 감추면 데이터가
    ///   잘못된 것을 알아챌 수 없다.</para>
    ///   <para>찾기·필터·내보내기는 화면에 보이는 <b>표시값</b>을 기준으로 동작한다.</para>
    /// </remarks>
    property LookupList: TStrings read FLookupList write SetLookupList;
    /// <summary>
    ///   <c>ekCombo</c>/<c>ekDropDown</c> 편집기가 보여 줄 선택 목록(한 줄에 하나).
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="LookupList"/> 와 다릅니다 — 이쪽은 <b>고른 글자가 그대로 저장</b>되고,
    ///   저쪽은 코드로 바꿔 저장합니다.
    /// </remarks>
    property PickList: TStrings read FPickList write SetPickList;
    /// <summary>
    ///   푸터에 표시할 집계(기본 <c>ffNone</c> = 집계 없음).
    ///   <c>ShowFooter</c> 가 켜져 있어야 보입니다.
    /// </summary>
    property FooterFunction: TFooterFunction read FFooterFunction write SetFooterFunction default ffNone;
    /// <summary>
    ///   푸터 칸에 보일 글. 비어 있지 않으면 <see cref="FooterFunction"/> 의 집계 대신 이 글이 보입니다("합계",
    ///   "3건", 앱이 따로 낸 금액). 열의 <see cref="Alignment"/> 를 따르고, 내보내기·접근성도 이 글을 씁니다.
    /// </summary>
    property FooterText: string read FFooterText write SetFooterText;
    /// <summary>푸터 칸을 굵은 글씨로 그릴지(기본 False).</summary>
    property FooterBold: Boolean read FFooterBold write SetFooterBold default False;
    /// <summary>
    ///   헤더 셀에 좌상단→우하단 대각선을 그린다(비활성/플레이스홀더 표시 등).
    ///   (기본: False)
    /// </summary>
    property HeaderDiagonal: Boolean read FHeaderDiagonal write FHeaderDiagonal default False;
    /// <summary>
    ///   같은 이름을 가진 이웃 컬럼끼리 <b>한 칸 위에 묶음 머리글</b>을 얹습니다.
    ///   비우면 묶지 않습니다.
    /// </summary>
    property HeaderGroup: string read FHeaderGroup write SetHeaderGroup;
    /// <summary>
    ///   컬럼이 줄어들 수 있는 하한(96DPI 논리 px, 기본 30). <c>AutoWidth</c> 일 때 특히 중요합니다.
    /// </summary>
    property MinWidth: Integer read FMinWidth write FMinWidth default 30;

    /// <summary>
    ///   셀 <b>둘째 줄</b>에 쓸 다른 컬럼의 인덱스. -1(기본)이면 한 줄로 그린다.
    /// </summary>
    /// <remarks>
    ///   <para>한 칸에 두 줄을 쌓는다(예: 위 한글명, 아래 영문명). <b>머리글은 한 줄</b>
    ///   그대로다 — 밴드로 쌓으면 머리글까지 두 단이 되는 것과 다르다.</para>
    ///   <para>주의: 값을 따로 받지 않고 <b>컬럼을 가리킨다</b> — 그래야 가상 모드든 데이터셋
    ///   모드든 룩업이든 같은 경로(<c>GetCell</c>)로 읽혀 데이터가 두 벌이 되지 않는다.
    ///   가리킬 컬럼은 대개 <c>Visible := False</c> 로 두어 가로로는 나오지 않게 한다.</para>
    ///   <para>주의: 가리킨 컬럼의 값이 비면 <b>한 줄로</b> 그린다(빈 줄을 남기지 않는다).</para>
    ///   <para>주의: 찾기 강조·정렬·말줄임은 두 줄 모두 <b>기존 경로를 그대로</b> 탄다 —
    ///   <c>OnDrawCell</c> 로 직접 그리면 그리드가 해 주던 강조가 조용히 사라진다.</para>
    ///   <para>주의: <b>보이는 것에만</b> 영향을 준다 — 내보내기·인쇄는 컬럼 단위로 값을 읽으므로
    ///   둘째 줄은 따라가지 않는다(가리킨 컬럼을 보이게 두면 그쪽이 한 열로 나간다).</para>
    /// </remarks>
    property SubTextColumn: Integer read FSubTextColumn write SetSubTextColumn default -1;
    /// <summary>둘째 줄 글자색. <c>clNone</c>(기본)이면 테마의 보조 글자색.</summary>
    property SubTextColor: TColor read FSubTextColor write SetSubTextColor default clNone;
    /// <summary>둘째 줄 글꼴 크기 차(pt). 기본 -1 — 한 단계 작게 그린다.</summary>
    property SubTextFontDelta: Integer read FSubTextFontDelta write SetSubTextFontDelta default -1;
    /// <summary>이 컬럼만 편집을 막습니다. 그리드 전체는 <c>goReadOnly</c> 로 막습니다.</summary>
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;
    /// <summary>
    ///   셀 텍스트가 잘릴 때 툴팁으로 표시 (기본: False)
    /// </summary>
    property ShowCellHint: Boolean read FShowCellHint write FShowCellHint default False;
    /// <summary>셀 툴팁을 언제 낼지. 기본 <c>chmNone</c>.</summary>
    /// <remarks>
    ///   <para>주의: <c>chmWhenTruncated</c> 는 <b>그린 그대로</b>를 기준으로 판단한다 —
    ///   들여쓰기·체크박스·아이콘·패딩·둘째 줄 글꼴을 모두 뺀 <b>실제 가용 폭</b>과 견준다
    ///   (<see cref="TCustomGrid.CellTextAvailWidth"/>). 헤더 툴팁이 이미 같은 규칙이다.</para>
    ///   <para>주의: <b>앱이 바깥에서 이 판단을 대신할 수 없다</b> — 트리의 들여쓰기 폭도,
    ///   둘째 줄의 글꼴 계산도 컨트롤 안에만 있다. 앱이 어림하면 경계에서 어긋나
    ///   필요한 자리에 안 뜨거나 멀쩡한 자리에 뜬다.</para>
    ///   <para>잘린 줄이 하나라도 있으면 <b>그 셀의 모든 줄</b>을 한 줄씩 담아 낸다
    ///   (한글은 들어가는데 영문만 잘리는 경우가 흔하다).</para>
    ///   <para><see cref="ShowCellHint"/> 는 <c>chmAlways</c> 와 같은 뜻으로 계속 동작한다.</para>
    /// </remarks>
    property CellHintMode: TCellHintMode read FCellHintMode write FCellHintMode default chmNone;
    /// <summary>
    ///   ekCheckBox 컬럼의 헤더에 마스터 체크박스를 표시한다(전체 선택/취소).
    ///   헤더 클릭 시 모든 행의 체크 상태를 일괄 토글하며, 체크박스는 전체/일부/
    ///   없음 상태를 반영한다. (기본: False)
    /// </summary>
    property ShowHeaderCheckBox: Boolean read FShowHeaderCheckBox write FShowHeaderCheckBox default False;
    /// <summary>
    ///   머리글을 눌러 이 컬럼으로 정렬할 수 있는지(기본 True).
    /// </summary>
    /// <remarks>그리드 <c>Options</c> 에 <c>goSorting</c> 이 없으면 이 값과 무관하게 정렬하지 않습니다.</remarks>
    property Sortable: Boolean read FSortable write FSortable default True;
    /// <summary>머리글에 표시할 텍스트.</summary>
    property Title: string read FTitle write SetTitle;
    /// <summary>False 면 컬럼을 감춥니다. 데이터는 그대로 남습니다.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;
    /// <summary>
    ///   컬럼 너비(96DPI 논리 px, 기본 100). <c>AutoWidth</c> 가 True 면 최소 너비로 쓰입니다.
    /// </summary>
    property Width: Integer read FWidth write SetWidth default 100;
    /// <summary>
    ///   ekButton 셀 버튼 캡션 (기본: '...')
    /// </summary>
    property ButtonCaption: string read FButtonCaption write FButtonCaption;
    /// <summary>
    ///   ekSpin 증감 단계 (기본: 1)
    /// </summary>
    property Increment: Double read FIncrement write FIncrement;
    /// <summary>
    ///   ekSpin/ekProgress 최댓값 (기본: 100)
    /// </summary>
    /// <remarks>
    ///   ekSpin 은 정한 때에만 막습니다. 넘는 수를 치면 셀이 열린 채 까닭을 보입니다. 정하지 않으면 필드의 범위를 따르고, 그것도 없으면
    ///   범위가 없습니다. <c>MinValue</c> 와 같은 수로 정하면 범위가 없습니다. ekProgress 는 정하지 않아도 0..100 입니다.
    /// </remarks>
    property MaxValue: Double read GetMaxValue write SetMaxValue stored IsMaxValueStored;
    /// <summary>
    ///   ekSpin/ekProgress 최솟값 (기본: 0). ekSpin 은 정한 때에만 막습니다(<see cref="MaxValue"/> 참조).
    /// </summary>
    property MinValue: Double read GetMinValue write SetMinValue stored IsMinValueStored;
  end;

  /// <summary>
  ///   셀 인플레이스 에디터 공통 인터페이스. 종류별 TGrid* 서브클래스가 구현한다.
  ///   구현 객체는 모두 TComponent 계열이라 참조 카운팅에 관여하지 않는다(수명은 Owner=grid).
  /// </summary>
  IGridInplaceEditor = interface
    ['{5F2A0E10-1C4B-4E7A-9B3D-8C2F6A1D0E11}']
    /// <summary>셀 영역에 맞춰 컨트롤을 배치·초기화·표시·포커스한다.</summary>
    /// <param name="ACellRect">편집기가 덮을 셀 영역(컨트롤 좌표).</param>
    /// <param name="AContext">편집 대상의 타입·서식·목록 정보.</param>
    /// <param name="AText">초기 표시 텍스트.</param>
    procedure Activate(const ACellRect: TRect; const AContext: TInplaceEditContext;
      const AText: string);
    /// <summary>편집 진입 직후 후처리(콤보 자동 드롭다운 등). 없으면 no-op.</summary>
    procedure PostActivate;
    /// <summary>커밋할 값을 회수한다. 검증 실패면 AAccepted:=False(커밋 취소).</summary>
    function  GetValue(out AAccepted: Boolean): string;
    /// <summary>편집을 종료하고 컨트롤을 숨긴다.</summary>
    procedure Deactivate;
    /// <summary>이 편집기가 지금 자체 팝업(드롭다운·달력)을 띄우고 있는가.</summary>
    /// <remarks>
    ///   주의: <c>TPopupControl.ShowAt</c> 은 <c>SetForegroundWindow</c> 로 포커스를 팝업 안으로
    ///   옮긴다. 그러면 편집기가 포커스를 잃어 그리드의 <c>EditorExit</c> 가 편집을 닫아
    ///   버린다 — <b>목록을 고를 새도 없이 사라진다.</b> Enter/Esc 도 마찬가지로 그리드가
    ///   먼저 가로채면 목록 선택이 되지 않는다.
    ///
    ///   상태를 아는 것은 편집기 자신이므로 판단을 여기에 둔다. 그리드가 콤보·달력을
    ///   타입으로 특수 취급하면 편집기를 늘릴 때마다 그리드를 고쳐야 한다.
    /// </remarks>
    /// <returns>팝업이 열려 있으면 True.</returns>
    function  IsModalActive: Boolean;
  end;

  /// <summary>
  ///   셀을 열지 않고도 그 셀에 글이 들어갈 수 있는지 답하는 편집기(선택 구현).
  /// </summary>
  /// <remarks>
  ///   붙여넣기와 <see cref="TCustomGrid.EditCellValue"/> 는 편집기를 열지 않는다. 편집기가 스스로 거절하는 값이 있으면
  ///   여기서도 같은 규칙으로 거절해야 그 길로 새지 않는다.
  /// </remarks>
  IGridCellRule = interface
    ['{9A6E0C35-5D1B-4C8F-A2E7-40B3D9F1682C}']
    /// <summary>이 셀에 넣을 수 없는 까닭. 넣을 수 있으면 빈 글.</summary>
    /// <remarks>주의: 다른 셀을 편집하는 중에도 불린다. 편집기의 상태를 보거나 바꾸지 않는다.</remarks>
    function  CellError(const AContext: TInplaceEditContext; const AText: string): string;
  end;

  /// <summary>
  ///   편집기가 그리드에 <b>편집 종료</b>를 알리는 통로.
  /// </summary>
  /// <remarks>
  ///   주의: 기본 편집기 10종은 그리드가 자기 <c>OnExit</c>/<c>OnKeyDown</c> 에 직접 배선하므로
  ///   이것이 필요 없다. 그러나 <see cref="TGridEditors"/> 로 <b>등록된</b> 편집기는 그리드가
  ///   컨트롤 타입을 모르므로 그 배선을 할 수 없다 — <b>편집기 쪽이 이 통로로 알려야 한다.</b>
  ///   알리지 않으면 Enter·Esc·포커스 이탈에서 편집이 닫히지 않는다(다른 셀을 누르는 등
  ///   그리드 자신의 이벤트로는 닫힌다).
  /// </remarks>
  IGridEditorHost = interface
    ['{2B9D4C61-7A55-4F0E-8D31-3E6C90A4B712}']
    /// <summary>편집 값을 확정하고 편집기를 닫는다(Enter·포커스 이탈).</summary>
    procedure EditorCommit;
    /// <summary>편집을 버리고 편집기를 닫는다(Esc).</summary>
    procedure EditorCancel;
  end;

  /// <summary>
  ///   호스트(<see cref="IGridEditorHost"/>)를 받아 두는 편집기. <b>선택 구현</b>이다.
  /// </summary>
  /// <remarks>
  ///   그리드는 팩토리로 편집기를 만든 직후 <c>Supports</c> 로 이 인터페이스를 물어보고,
  ///   구현했으면 자기 자신을 넘긴다. 편집기는 그 참조를 보관했다가 Enter·Esc·포커스 이탈에서
  ///   <c>EditorCommit</c>/<c>EditorCancel</c> 을 부르면 된다.
  ///   <para>주의: 호스트 참조는 <b>약한 뜻</b>으로 쓴다 — 그리드가 편집기의 Owner 라 수명이 항상
  ///   그리드가 더 길다. 그래도 <c>Deactivate</c> 이후 부르지 않도록 주의한다.</para>
  /// </remarks>
  IGridEditorHostAware = interface
    ['{7C4E1F83-06B2-4A9D-B5E0-1F28D3C6A055}']
    /// <summary>그리드가 자기 자신을 넘긴다. 편집기를 만든 직후 <b>한 번</b> 호출된다.</summary>
    procedure SetEditorHost(const AHost: IGridEditorHost);
  end;

  /// <summary>
  ///   사용자 정의 셀 편집기를 만드는 팩토리.
  /// </summary>
  /// <param name="AOwner">편집기를 소유할 그리드. 만든 컨트롤의 <c>Owner</c> 로 넘기면
  ///   수명이 그리드에 묶인다. <b>Parent 도 이것으로 지정한다.</b></param>
  /// <returns>새로 만든 편집기.</returns>
  /// <remarks>
  ///   주의: 한 그리드당 **한 번만** 호출되고 결과가 캐시된다 — 셀마다 만들지 않는다.
  ///   컨트롤은 <c>Visible := False</c> 로 만들고 <see cref="IGridInplaceEditor.Activate"/>
  ///   에서 보이게 한다.
  /// </remarks>
  TGridEditorFactory = reference to function(AOwner: TWinControl): IGridInplaceEditor;

  /// <summary>
  ///   셀 편집기 등록소 — <see cref="TGridColumn.EditorName"/> 이 여기서 편집기를 찾는다.
  /// </summary>
  /// <remarks>
  ///   주의: <see cref="TEditorKind"/> 는 <b>닫힌 열거형</b>이라 새 편집기를 넣으려면 그리드
  ///   엔진을 손대야 한다. 이 등록소는 그 제약을 없앤다 — 앱이나 별도 유닛이
  ///   <c>Register</c> 로 얹으면 그리드는 이름으로만 찾는다(엔진은 어떤 편집기가 있는지 모른다).
  ///   <para>주의: <b>기존 <c>EditorKind</c> 는 그대로 동작한다.</b> 컬럼에 <c>EditorName</c> 이
  ///   비어 있으면 열거형 경로(10종)를 탄다 — 이미 저장된 <c>.dfm</c> 이 깨지지 않는다.</para>
  ///   <para>이름은 <b>대소문자를 가리지 않는다.</b></para>
  ///   <example>
  ///   <code>
  ///   TGridEditors.Register('color',
  ///     function(AOwner: TWinControl): IGridInplaceEditor
  ///     begin
  ///       Result := TMyColorCellEditor.Create(AOwner);
  ///     end);
  ///
  ///   Grid.Columns[2].EditorName := 'color';
  ///   </code>
  ///   </example>
  /// </remarks>
  TGridEditors = class
  strict private
    class var FItems: TDictionary<string, TGridEditorFactory>;
    class constructor Create;
    class destructor Destroy;
  public
    /// <summary>편집기를 이름으로 등록한다. 같은 이름이 이미 있으면 <b>덮어쓴다</b>.</summary>
    /// <param name="AName">컬럼의 <c>EditorName</c> 에 적을 이름. 빈 문자열이면 무시된다.</param>
    /// <param name="AFactory">편집기 팩토리. nil 이면 무시된다.</param>
    class procedure Register(const AName: string; const AFactory: TGridEditorFactory); static;
    /// <summary>등록을 해제한다. 없는 이름이면 아무 일도 하지 않는다.</summary>
    /// <remarks>주의: 이미 만들어져 그리드가 들고 있는 인스턴스는 회수되지 않는다 —
    ///   해제는 보통 <c>finalization</c> 에서만 쓴다.</remarks>
    class procedure Unregister(const AName: string); static;
    /// <summary>이름으로 팩토리를 찾는다.</summary>
    /// <param name="AName">찾을 이름(대소문자 무시).</param>
    /// <param name="AFactory">찾은 팩토리.</param>
    /// <returns>있으면 True.</returns>
    class function  Find(const AName: string; out AFactory: TGridEditorFactory): Boolean; static;
    /// <summary>등록된 이름을 모두 돌려준다(디자이너 드롭다운·진단용).</summary>
    class function  Names: TArray<string>; static;
  end;

  /// <summary>
  ///   <see cref="TGridColumn"/> 의 컬렉션. 폼 디자이너에서 컬럼을 만들고 편집합니다.
  /// </summary>
  TGridColumnClass = class of TGridColumn;

  TGridColumns = class(TControlOwnedCollection)
  private
    function GetItem(AIndex: Integer): TGridColumn;
    procedure SetItem(AIndex: Integer; AValue: TGridColumn);
  protected
    procedure Update(AItem: TCollectionItem); override;
    /// <summary>
    ///   컬럼이 <b>들어오거나 빠질 때</b> 그리드에 알린다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>Update</c> 는 항목의 <b>값</b>이 바뀔 때만 온다 — 추가·삭제는 오지 않는다.
    ///   컬럼과 <b>나란한 배열</b>을 들고 있는 파생(밴드 그리드의 밴드 소속)은 이 통지가
    ///   없으면 컬럼 하나를 지운 순간 뒤쪽 소속이 통째로 한 칸씩 밀린다.
    /// </remarks>
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
  public
    constructor Create(AOwner: TCustomGrid; AColumnClass: TGridColumnClass = nil);

    /// <summary>빈 컬럼을 추가합니다.</summary>
    /// <returns>추가된 컬럼.</returns>
    function Add: TGridColumn;
    /// <summary>제목·너비를 지정해 컬럼을 추가합니다.</summary>
    /// <param name="ATitle">머리글 텍스트.</param>
    /// <param name="AWidth">컬럼 너비(96DPI 논리 px, 기본 100).</param>
    /// <returns>추가된 컬럼.</returns>
    function AddColumn(const ATitle: string; AWidth: Integer = 100): TGridColumn; overload;
    /// <summary>제목·값 종류·너비를 지정해 컬럼을 추가합니다.</summary>
    /// <param name="ATitle">머리글 텍스트.</param>
    /// <param name="AColumnType">값의 종류. 정렬 비교와 기본 정렬(맞춤)이 여기에 따릅니다.</param>
    /// <param name="AWidth">컬럼 너비(96DPI 논리 px, 기본 100).</param>
    /// <returns>추가된 컬럼.</returns>
    function AddColumn(const ATitle: string; AColumnType: TColumnType; AWidth: Integer = 100): TGridColumn; overload;

    /// <summary>인덱스로 컬럼에 접근합니다.</summary>
    property Items[AIndex: Integer]: TGridColumn read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   조건부 서식 컬럼 통계 캐시 레코드 (DataBar·ColorScale·TopBottom 성능 최적화)
  /// </summary>
  TRuleStats = record
    MinV: Double;
    MaxV: Double;
    Threshold: Double;
    HasNumeric: Boolean;
  end;

  /// <summary>
  ///   디스플레이 행 종류. 그룹 활성 시에만 사용합니다.
  /// </summary>
  TDisplayRowKind = (
    drData,         // 일반 데이터 행
    drGroupHeader,  // 그룹 헤더 행
    drGroupFooter,  // 그룹 푸터(소계) 행 — 펼친 그룹의 끝에 요약 표시
    drDetailHeader, // 디테일 컬럼 제목 한 줄
    drDetail        // 디테일 데이터 행
  );

  /// <summary>
  ///   그룹화 디스플레이 행 레코드. 그룹헤더 또는 데이터행을 표현합니다.
  /// </summary>
  TDisplayRow = record
    Kind: TDisplayRowKind;
    DataRow: Integer;      // drData: 실제 데이터행 인덱스
    Level: Integer;        // drGroupHeader: 중첩 레벨(0..)
    GroupCol: Integer;     // drGroupHeader: 그룹 기준 컬럼
    GroupValue: string;    // drGroupHeader: 그룹 키값
    ChildCount: Integer;   // drGroupHeader: 하위 데이터행 수
    PathKey: string;       // drGroupHeader: 고유 경로키(접힘 상태 식별용)
    /// <summary>drDetail: 마스터 안에서 몇 번째 디테일 행인지(0-based).</summary>
    /// <remarks>
    ///   주의: <c>drDetailHeader</c>·<c>drDetail</c> 의 <c>DataRow</c> 는 <b>마스터 데이터 행</b>이다.
    /// </remarks>
    DetailRow: Integer;
  end;

  /// <summary>사용자 지정 메뉴 항목이 나타날 자리.</summary>
  TGridMenuLocation = (
    /// <summary>컬럼 머리글에서 우클릭했을 때.</summary>
    gmlHeader,
    /// <summary>데이터 영역에서 우클릭했을 때.</summary>
    gmlBody,
    /// <summary>푸터에서 우클릭했을 때.</summary>
    gmlFooter
  );

  /// <summary><see cref="TGridMenuLocation"/> 의 집합.</summary>
  TGridMenuLocations = set of TGridMenuLocation;

  /// <summary>
  ///   사용자 지정 메뉴 항목 클릭 이벤트. ACol/ARow 는 클릭 시점의 컨텍스트(없으면 -1).
  /// </summary>
  TGridMenuClickEvent = procedure(Sender: TObject; ACol, ARow: Integer) of object;

  /// <summary>
  ///   그리드 컨텍스트 메뉴에 추가할 사용자 지정 항목. Locations 로 표시 위치를 지정합니다.
  /// </summary>
  TGridMenuItem = class(TCollectionItem)
  private
    FCaption: string;
    FEnabled: Boolean;
    FLocations: TGridMenuLocations;
    FTag: Integer;
    FOnClick: TGridMenuClickEvent;
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>메뉴 표시 텍스트. '-' 이면 구분선으로 표시됩니다.</summary>
    property Caption: string read FCaption write FCaption;
    /// <summary>False 면 회색으로 그려지고 고를 수 없습니다.</summary>
    property Enabled: Boolean read FEnabled write FEnabled default True;
    /// <summary>이 항목이 나타날 메뉴 위치 집합(헤더/본문/푸터). 기본: [gmlBody].</summary>
    property Locations: TGridMenuLocations read FLocations write FLocations default [gmlBody];
    /// <summary>호출측이 자유롭게 쓰는 사용자 데이터. 컴포넌트는 해석하지 않습니다.</summary>
    property Tag: Integer read FTag write FTag default 0;
    /// <summary>
    ///   항목을 눌렀을 때 발생합니다. 우클릭한 자리의 컬럼·행 번호가 인자로 넘어옵니다
    ///   (자리를 특정할 수 없으면 -1).
    /// </summary>
    property OnClick: TGridMenuClickEvent read FOnClick write FOnClick;
  end;

  /// <summary>
  ///   <see cref="TGridMenuItem"/> 의 컬렉션. 그리드 기본 컨텍스트 메뉴에 <b>덧붙일</b>
  ///   항목을 담습니다.
  /// </summary>
  TGridMenuItems = class(TControlOwnedCollection)
  private
    function GetItem(AIndex: Integer): TGridMenuItem;
    procedure SetItem(AIndex: Integer; AValue: TGridMenuItem);
  public
    /// <summary>빈 메뉴 항목을 추가합니다.</summary>
    /// <returns>추가된 메뉴 항목.</returns>
    function Add: TGridMenuItem; overload;
    /// <summary>캡션·클릭 핸들러를 지정해 메뉴 항목을 추가합니다(코드 조립용).</summary>
    /// <param name="ACaption">메뉴 텍스트.</param>
    /// <param name="AOnClick">클릭 핸들러.</param>
    /// <param name="ALocations">이 항목이 나타날 위치(기본 본문).</param>
    /// <returns>추가된 메뉴 항목.</returns>
    function Add(const ACaption: string; AOnClick: TGridMenuClickEvent = nil;
      ALocations: TGridMenuLocations = [gmlBody]): TGridMenuItem; overload;
    /// <summary>인덱스로 메뉴 항목에 접근합니다.</summary>
    property Items[AIndex: Integer]: TGridMenuItem read GetItem write SetItem; default;
  end;

  /// <summary>셀이 어느 영역에 속하는지 — 렌더 패스를 가르는 값.</summary>
  TGridFixedKind = (
    /// <summary>가로 스크롤되는 가운데 영역.</summary>
    gfkNone,
    /// <summary>좌측 고정(<c>FixedCols</c>).</summary>
    gfkLeft,
    /// <summary>우측 고정(<c>FixedColsRight</c>).</summary>
    gfkRight
  );

  /// <summary>
  ///   셀 하나가 놓일 자리. 렌더·히트테스트·좌표 계산이 공통으로 보는 <b>유일한</b> 배치 정보.
  /// </summary>
  /// <remarks>
  ///   주의: <b>행에 무관하다.</b> 컬럼 배치만 담기 때문에 한 번 만들어 캐시할 수 있다. 실제 픽셀
  ///   Y 는 렌더가 <c>행 상단 + Line × 줄 높이</c> 로 계산한다 — 여기에 Y 를 담으면 행마다
  ///   목록을 다시 만들어야 한다.
  ///
  ///   <para><c>X</c> 는 <b>그 패스의 기준점부터</b>의 오프셋이다(스크롤 미반영). 렌더가
  ///   패스별 기준점만 더하면 되므로 스크롤할 때 목록을 다시 만들 필요가 없다.</para>
  /// </remarks>
  TGridCellSlot = record
    /// <summary>컬럼 인덱스.</summary>
    Col: Integer;
    /// <summary>행 안에서 몇 번째 줄인지. 평면 그리드는 항상 0.</summary>
    Line: Integer;
    /// <summary>이 셀이 차지하는 줄 수. 평면 그리드는 항상 1.</summary>
    LineSpan: Integer;
    /// <summary>패스 기준점부터의 좌측 오프셋.</summary>
    X: Integer;
    Width: Integer;
    Fixed: TGridFixedKind;
  end;

  /// <summary>
  ///   한 데이터 행을 그리는 동안 <b>셀마다 다시 계산하지 않아도 되는</b> 값 묶음.
  /// </summary>
  /// <remarks>
  ///   주의: 셀 렌더가 <b>패스마다 복제</b>돼 있던 것을 하나로 합치려고 만들었다(스크롤 영역 ·
  ///   좌측 고정 · 우측 고정). 복제 시절에는 한쪽만 고쳐지는 일이 실제로 있었다 —
  ///   삭제 행 취소선이 고정 컬럼에만 그려지지 않았다.
  /// </remarks>
  /// <summary>칸의 내용을 누가 그리는지.</summary>
  TGridCellPainter = (
    /// <summary>그리드가 그린다.</summary>
    gcpGrid,
    /// <summary>그리드가 그리고, 행을 다 그린 뒤 처리기가 그 위에 그린다.</summary>
    gcpGridThenHandler,
    /// <summary>처리기가 그린다. 그리드는 선택 표시도 없는 바탕만 칠한다.</summary>
    gcpHandler
  );

  /// <summary>처리기가 그릴 칸 하나.</summary>
  TGridHandledCell = record
    Col: Integer;
    /// <summary>화면 행 번호.</summary>
    Row: Integer;
    /// <summary>데이터 행 번호.</summary>
    DataRow: Integer;
    /// <summary>칸. 격자선은 들지 않는다.</summary>
    Bounds: TRect;
    /// <summary>그려도 되는 자리 — 격자선은 들고, 고정 컬럼에 가린 부분은 빠진다.</summary>
    Clip: TRect;
    /// <summary>선택 강조가 칠해졌는지.</summary>
    Selected: Boolean;
    /// <summary>그 강조가 행 선택의 것인지.</summary>
    RowSelected: Boolean;
    /// <summary>그리드가 칠한 바탕색·글자색·글꼴 모양.</summary>
    Ground: TColor;
    FontColor: TColor;
    FontStyle: TFontStyles;
  end;

  TRowPaintCtx = record
    /// <summary>화면 행 번호(그룹 모드에서는 표시 행).</summary>
    Row: Integer;
    /// <summary>데이터 행 번호(<c>MapRow</c> 결과).</summary>
    DataRow: Integer;
    /// <summary>행 상단 Y.</summary>
    Y: Integer;
    /// <summary>행 높이.</summary>
    Height: Integer;
    RowSelected: Boolean;
    /// <summary>선택 강조를 지금 보여야 하는지(<c>HideSelection</c> 반영).</summary>
    SelVisible: Boolean;
    /// <summary>이 행에 걸린 병합이 하나라도 있는지.</summary>
    HasRowMerge: Boolean;
    RowState: TGridRowState;
    BgColor: TColor;
    FontColor: TColor;
    /// <summary>그룹 모드 들여쓰기 폭(px). 0 이면 들여쓰기 없음.</summary>
    GroupIndent: Integer;
    /// <summary>들여쓰기를 적용할 첫 보이는 컬럼. 없으면 -1.</summary>
    FirstVisCol: Integer;
    /// <summary>지금 그리는 컬럼들이 보이는 자리(스크롤 영역이나 고정 영역).</summary>
    Pane: TRect;
  end;

  /// <summary>
  ///   D2D 로 그리는 데이터 그리드의 공통 베이스. 팔레트에 올라가는 것은
  ///   <see cref="TGrid"/> 이고, 파생(트리 목록·DB 그리드·밴드 그리드)이 이 클래스를 나눠 씁니다.
  /// </summary>
  /// <remarks>
  ///   <para>내용을 담는 방식은 <see cref="DataMode"/> 가 정합니다 — 기본
  ///   <c>gdmInternal</c> 은 내부 배열(<see cref="Cells"/>)을 읽고, <c>gdmVirtual</c> 은
  ///   그릴 때마다 <see cref="OnGetCellText"/> 로 묻습니다.</para>
  ///   <para>주의: 가상 모드로 쓸 거면 <b><see cref="DataMode"/> 를 먼저 세우십시오</b> —
  ///   콜백만 지정하면 기본값 <c>gdmInternal</c> 이 내부 배열을 읽어 화면이 조용히 빈칸으로
  ///   나옵니다.</para>
  ///   <para>대량으로 채울 때는 <see cref="BeginUpdate"/>/<see cref="EndUpdate"/> 로 감싸십시오.</para>
  /// </remarks>
  TCustomGrid = class(TCustomControl, IPrintable, IGridEditorHost, IEditTarget, IUndoTarget, IExportTarget,
    ILineSized, ICommandProvider, IDefaultMenu)
  private
    { 다음 HideEditor(True) 는 값만 쓰고 편집기를 열어 둔다(FinishEdit 를 제자리에서) }
    FEditorStays: Boolean;
    { 값을 쓰는 사이 누가 편집을 끝내려 했다 — 행이 지워지거나 다시 정렬됐다. 열어 두면 안 된다 }
    FEditEnded: Boolean;
    FTypedKeptBack: Boolean;   // 취소로 포커스가 떠나는 중 — 고치던 칸을 그대로 둔다
    { IPrintable — PreparePrint 가 계산해 두면 PrintPage 가 페이지마다 다시 쓴다. }
    FPrintLayoutF: TGridPrintLayoutF;
    FPrintTitle: string;

    FAlternateRowInterval: Integer;
    FAlternateEmptyRows: Boolean;
    FAutoEdit: Boolean;
    FAutoFitMaxWidth: Integer;
    FEmptyText: string;
    FShowEmptyText: Boolean;
    { 로딩 오버레이 — Loading=True 인 동안 데이터 영역을 덮고 입력을 막는다. }
    FLoading: Boolean;
    FLoadingAngle: Integer;
    FLoadingSpinnerRect: TRect;
    FLoadingText: string;
    FLoadingTimer: UINT_PTR;
    FTabNavigatesOut: Boolean;
    FAutoFitPadding: Integer;
    FChangeTracker: TChangeTracker;
    FCol: Integer;
    FColors: TGridColors;
    { 마지막으로 테마·시트에서 계산한 값. 앱이 Colors 에 대입했을 때 '어느 멤버를
      일부러 바꿨는지' 를 이것과의 차이로 판별한다. }
    FThemeColors: TGridColors;
    { 머리글·셀 부분 스타일(::header, ::item)의 글꼴 — InitThemeColors 가 채운다 }
    FHeaderPartStyle: TResolvedStyle;
    FItemPartStyle: TResolvedStyle;
    FGridLineWidth: Single;
    FColorOverrides: TGridColors;
    FThemeColorsKnown: Boolean;
    FHasFormText: Boolean;
    FHasColorOverride: array[0..GRID_COLOR_COUNT - 1] of Boolean;
    FEditTracking: Boolean;
    FFixedCols: Integer;
    FFixedRows: Integer;
    FFixedColsRight: Integer;
    FColumns: TGridColumns;
    FDataMode: TGridDataMode;
    FDefaultColWidth: Integer;
    FDefaultRowHeight: Integer;
    FDragInsertPos: Integer;
    FDraggingCol: Integer;
    FDragStartX: Integer;
    FDragX: Integer;          // 컬럼 드래그 중 현재 마우스 X(고스트 위치용)
    FDragY: Integer;          // 컬럼 드래그 중 현재 마우스 Y(group-by-box 드롭 판정용)
    FHoverBtnCol: Integer;    // ekButton 호버 셀(컬럼/뷰행, -1 없음)
    FHoverBtnRow: Integer;
    { 마우스가 얹힌 데이터 행(뷰행, -1 없음).
      주의: hot 추적은 헤더 열·ekButton 셀만이 아니라 <b>주 표면인 데이터 행</b>에도 둔다.
        파생 5종(TreeList·BandGrid·DbGrid·DbTreeList·DbBandGrid)이 이것을 그대로 물려받는다. }
    FHoverRow: Integer;
    FPressBtnCol: Integer;    // ekButton 눌림 셀(컬럼/뷰행, -1 없음)
    FPressBtnRow: Integer;
    FEditing: Boolean;
    { OnValidateEdit 가 거부한 사유 — 편집기 아래에 그려 둔다. 다음 확정 시도·취소에서 비운다. }
    FEditErrorText: string;
    { 까닭 뒤에 덧붙여 보이는 말: 어떻게 되돌리는가. 까닭을 묻는 쪽에는 주지 않는다 }
    FEditErrorHint: string;
    { 편집기를 연 직후의 값 — 닫을 때 이것과 같으면 손대지 않은 편집이다(HideEditor 참조). }
    FEditInitialValue: string;
    FEditInitialKnown: Boolean;
    { 편집기가 포커스를 잃어 닫히는 중 — 그리드가 포커스를 도로 가져오지 않는다(EditorExit 참조). }
    FEditorLosingFocus: Boolean;
    FRefocusingEditor: Boolean;
    FEditCol: Integer;
    FEditRow: Integer;
    FEditDataRow: Integer;   { 편집 시작 시점의 데이터 행 — 편집 중 정렬/필터가 뷰 매핑을 바꿔도 원래 행에 커밋 }
    { 글자를 쳐서 편집을 시작하는 중 — 콤보는 목록을 스스로 펼치지 않고, 친 글자가 걸러진 목록을 연다. }
    FEditStartedByTyping: Boolean;
    { 편집을 시작한 글자는 OnKeyPress 가 이미 보았다. 편집기에 닿을 때 다시 알리지 않는다 }
    FToldChar: Char;
    FEditSession: Cardinal;  { 편집을 시작할 때마다 오른다 — HideEditor 가 커밋 도중 새 편집이 시작됐는지 알아본다 }
    FInplaceEditors: array[TEditorKind] of IGridInplaceEditor;
    { 이름으로 등록된 사용자 편집기의 <b>이 그리드 전용</b> 인스턴스. 처음 쓰는 순간 팩토리로
      만들어 여기 캐시한다 — 셀마다 만들지 않는다. 키는 소문자(대소문자 무시). }
    FNamedEditors: TDictionary<string, IGridInplaceEditor>;
    { goIncrementalSearch — 모아 둔 글자와 마지막 입력 시각. 시간이 지나면 버퍼를 버린다. }
    FIncSearch: string;
    FIncSearchTick: Cardinal;
    FRowPreviewHeight: Integer;               // 미리보기 밴드 높이(96DPI 논리 px). 0=끔
    FOnGetRowPreview: TGetRowPreviewEvent;  // 밴드에 넣을 글자를 앱이 공급
    { 터치 팬(끌어서 스크롤) — 직전 접점 좌표와 세로 이동의 잔여 픽셀.
      주의: 그리드의 세로 스크롤 단위는 <b>행</b>이라 픽셀을 그대로 옮길 수 없다. 남는 픽셀을
      모아 두었다가 한 행 높이를 넘을 때 옮긴다 — 안 그러면 느린 끌기가 아예 먹지 않는다. }
    FPanActive: Boolean;
    FPanLastX: Integer;
    FPanLastY: Integer;
    FPanRestY: Integer;
    FTouchScroll: Boolean;
    FActiveEditor: IGridInplaceEditor;
    FFooterHeight: Integer;
    FHasActiveFilters: Boolean;
    FHeaderClickCol: Integer;
    FHeaderHeight: Integer;
    FHoverHeaderCol: Integer;
    { PERF: paint 프레임 동안 레이아웃 값 캐싱. Paint 진입 시 1회 계산하고
      FPaintCacheValid=True 로 표시 — 프레임 내내 ContentTop/DataBottom/
      IndicatorOffset/FixedColsWidth 가 불변이므로 PaintRow/PaintHeader/
      PaintFooter 의 반복 호출에서 재계산을 생략한다. Paint 종료 시 해제. }
    FPaintCacheValid: Boolean;
    FCachedContentTop: Integer;
    FCachedDataBottom: Integer;
    FCachedIndicatorOffset: Integer;
    FCachedFixedColsWidth: Integer;
    FCachedFixedRightWidth: Integer;
    FCachedFixedRightStart: Integer;
    /// <summary>컬럼 배치 슬롯 캐시. <c>FCellSlotsValid</c> 가 False 면 다시 만든다.</summary>
    FCellSlots: TArray<TGridCellSlot>;
    FCellSlotsValid: Boolean;
    { 슬롯을 만든 때의 배율. 슬롯은 배율을 곱한 픽셀 폭을 담으므로, 배율이 달라지면 무효다. }
    FCellSlotsPPI: Integer;
    FMerges: TList<TMergeRange>;
    { 자동 병합 — 컬럼 AutoMerge 로 그릴 때마다 보이는 행에 대해 다시 셈한 범위(화면 행 좌표).
      읽는 쪽은 FMerges 와 이것을 합쳐 본다(MergeCount/MergeItem). }
    FAutoMerges: TList<TMergeRange>;
    FIndicatorDragAnchor: Integer;
    FIndicatorDragging: Boolean;
    { 행 순서 드래그 — AllowRowMove 가 켜졌을 때만 인디케이터 드래그가 이동이 된다. }
    FAllowRowMove: Boolean;
    FRowMoveFrom: Integer;
    FRowMoveTo: Integer;
    FHScrollDragging: Boolean;
    FHScrollDragStartX: Integer;
    FHScrollDragStartLeft: Integer;
    FHideSelection: Boolean;
    FHintRow: Integer;
    FHScrollBarStyle: TScrollBarStyle;
    FHScrollHover: Boolean;
    FMouseOver: Boolean;          // 그리드 위 마우스 호버(sbsOverlay 스크롤바 표시용)
    FVScrollBarStyle: TScrollBarStyle;
    FVScrollHover: Boolean;
    FBorderEdges: TBorderEdges;
    FIndicator: TIndicator;
    FNullStyle: TNullStyle;
    FSelection: TGridSelection;
    FSelAnchorCol: Integer;
    FSelAnchorRow: Integer;
    FOptions: TGridOptions;
    FSelectionMode: TSelectionMode;
    FResizeColIndex: Integer;
    FResizeRowIndex: Integer;
    FResizeStartHeight: Integer;
    FResizeStartWidth: Integer;
    FResizeStartX: Integer;
    FResizeStartY: Integer;
    FResizing: Boolean;
    FRowResizable: Boolean;
    FRowResizing: Boolean;
    FRow: Integer;
    FRows: TObjectList<TObject>;
    FScrollDragging: Boolean;
    FScrollDragStartLeft: Integer;
    FScrollDragStartX: Integer;
    FScrollLeft: Integer;
    FSelectedRows: TGridRowList;
    FShowFooter: Boolean;
    FShowHeader: Boolean;
    FShowingFilterPopup: Boolean;
    FStyleRules: TGridStyleRules;
    FRuleStatsCache: TDictionary<Integer, TRuleStats>;
    { 규칙 통계 캐시를 채울 때의 데이터 스탬프·행 수·규칙 버전 — 셋이 같으면 다시 쓴다(내부 모드). }
    FRuleStatsRows: Integer;
    FRuleStatsRulesVer: Cardinal;
    FRuleStatsStamp: Cardinal;
    { 바닥글 집계 캐시(내부 모드 전용) — 키=컬럼 인덱스, 값=집계 글과 세지 못한 셀 수. FDataStamp·행 수가 같을 때만 유효하다. }
    FFooterCache: TDictionary<Integer, TPair<string, Integer>>;
    FFooterCacheRows: Integer;
    FFooterCacheStamp: Cardinal;
    { 가상 모드에서도 바닥글 값을 캐시하는가. 값을 쥔 쪽이 바뀔 때마다 NotifyDataChanged 로 알려 줄 때만 켠다. }
    FFooterCacheInVirtualMode: Boolean;
    { 헤더 마스터 체크 상태 캐시(내부 모드·OnCanCheck 미지정 시) — 키=컬럼, 값=0/1/2. 바닥글 캐시와 같은 규칙. }
    FHeaderCheckCache: TDictionary<Integer, Integer>;
    FHeaderCheckRows: Integer;
    { 체크를 키로 기억하는 열(TGridColumn.CheckKeyColumn)이 하나라도 있었는가 — GetCell 의 빠른 갈림. }
    FHasKeyedChecks: Boolean;
    FHeaderCheckStamp: Cardinal;
    { 그룹 정렬·집계를 마지막으로 끝냈을 때의 데이터 스탬프와 키 서명 — 접기/펼치기만 바뀌었으면
      정렬·집계를 건너뛰고 표시 행만 다시 낸다. FGroupChildCounts·FGroupEmitFooters 가 그 결과다. }
    FGroupBuildStamp: Cardinal;
    FGroupBuildSig: string;
    FGroupChildCounts: TDictionary<string, Integer>;
    FGroupEmitFooters: Boolean;
    { 내부 데이터·보기(필터·그룹)가 바뀔 때마다 오른다. DataChanged 참조. }
    FDataStamp: Cardinal;
    FSortKeys: TList<TSortKey>;
    FSortMap: TList<Integer>;
    { 묶음 갱신(BeginUpdate) 안에서 정렬을 다시 걸어야 할 일이 생겼다 — EndUpdate 가 한 번 건다. }
    FSortPending: Boolean;
    FMovingColumn: Boolean;   // MoveColumn 이 컬렉션의 순서를 바꾸는 중(TGridColumn.SetIndex 참조)
    FSelectionNotifyPending: Boolean;   // 묶음 중에 선택이 비워졌다 — EndUpdate 에서 한 번 알린다
    FFilteredMap: TList<Integer>;
    FFilters: TObjectDictionary<Integer, TColumnFilter>;
    FTheme: TGridTheme;
    FTopRow: Integer;
    FUpdateCount: Integer;
    FVisibleRowCount: Integer;
    FVirtualRowCount: Integer;
    FVScrollDragging: Boolean;
    FVScrollDragStartTopRow: Integer;
    FVScrollDragStartY: Integer;

    { 그룹화 — gdmInternal 전용. IsGrouped=False이면 진입 안 함. }
    FGroupColumns: TList<Integer>;
    FDisplayRows: TList<TDisplayRow>;
    FCollapsedGroups: TDictionary<string, Boolean>;
    { 그룹 요약 — 키=PathKey + #2 + 컬럼인덱스 → 서식화된 집계 문자열. BuildDisplayRows에서 채움 }
    FGroupAggCache: TDictionary<string, string>;
    { 같은 열쇠 → 서식 없는 집계. 내보내기가 쓴다 }
    FGroupAggPlain: TDictionary<string, string>;
    FShowGroupSummaries: Boolean;
    FStickyGroupHeaders: Boolean;   // 스크롤 시 현재 그룹 헤더를 상단 고정
    FShowGroupMarkers: Boolean;     // 수직 스크롤바에 그룹 시작 위치 마커 표시
    FGrouping: TGridGrouping;     // 위 그룹화 표시 플래그를 묶는 그룹 프로퍼티(위임)
    FGroupMarkerHint: THintWindow;   // 스크롤바 그룹 마커 툴팁(테마 힌트)
    { 잘린 글자 툴팁 — <b>셀 자리</b>에 띄운다(커서를 따라가지 않는다). }
    FCellHint: THintWindow;
    { 풍선이 떠 있는 동안만 도는 타이머(Vcl.Timers.TTimer) — 표가 안 보이게 되면 감춘다 }
    FCellHintWatch: TComponent;
    FCellHintText: string;
    FCellHintCol: Integer;
    FGroupMarkerHintText: string;      // 현재 표시 중인 마커 힌트(중복 표시 방지)

    { 컨텍스트(우클릭) 메뉴 }
    FCustomMenuItems: TGridMenuItems;
    FDefaultPopupMenus: Boolean;
    { 마지막으로 메뉴를 연 자리 — 앱의 PopupMenu 에 기본 항목을 합칠 때 쓴다 }
    FMenuLocation: TGridMenuLocation;
    FMenuCol: Integer;
    FMenuRow: Integer;

    { ekImage 비트맵 캐시 — 키=파일경로. 디바이스 로스 시 무효화 }
    FImageCache: TDictionary<string, ID2D1Bitmap>;
    FImageCacheGen: Cardinal;

    { BLOB 셀 바이너리 저장소 — 키=셀좌표(컬럼,데이터행). 셀 문자열은 마커만 보관 }
    FCellBlobs: TDictionary<Int64, TBytes>;
    { 그룹박스 밴드 UI — ShowGroupByBox=True일 때만 활성 }
    FShowGroupByBox: Boolean;
    FGroupChipRects: TArray<TRect>;
    FGroupChipCloseRects: TArray<TRect>;
    FShowGroupByBoxClose: Boolean;  // 밴드 우측 닫기(전체 그룹 해제) 버튼 표시
    FGroupByCloseHover: Boolean;
    FGroupByCloseRect: TRect;

    { 필터 행 — 헤더 바로 아래의 조건 입력 행. ShowFilterRow=True 일 때만 활성. }
    FShowFooterFunction: Boolean;
    FExportOptions: TGridExportOptions;
    FShowNewItemRow: Boolean;
    FShowFilterRow: Boolean;
    FFilterExprs: TDictionary<Integer, string>;   // 컬럼 → 조건식
    FFilterEdit: TObject;                         // TEdit — 클릭한 컬럼 위로 옮겨 다닌다
    FFilterEditCol: Integer;
    FFilterTree: TFilterNode;                   // 필터 빌더 조건 트리(루트는 항상 그룹)
    FFilterEvalRow: Integer;                      // 트리 평가 콜백이 지금 보는 행(클로저 재사용용)
    FFilterEvalValueProc: TFilterValueProc;     // 행 루프마다 새로 만들지 않는다 — 최초 1회만 생성
    FFilterEvalKindProc: TFilterColumnKindProc;
    FFilterEvalNumberProc: TFilterNumberProc;
    FShowFilterPanel: Boolean;
    FFilterPanelClearRect: TRect;

    { 찾기 패널 — ShowFindPanel=True 일 때만 활성. 그룹박스 바로 아래에 놓인다. }
    FShowFindPanel: Boolean;
    FFindText: string;
    FFindEdit: TObject;             // TEdit — 순환 uses 를 피해 TObject 로 보관
    FFindCloseRect: TRect;
    FFindCloseHover: Boolean;
    FFindMatchInfo: string;         // '3 / 17' 같은 진행 표시
    FFindHighlightColor: TColor;    // 일치 글자색

    { 마우스 드래그 셀 선택 }
    FDetailColumns: TGridColumns;
    FDetailSlots: TArray<TGridCellSlot>;
    FDetailSlotsValid: Boolean;
    FDetailIndent: Integer;
    FDetailRowHeight: Integer;
    FShowDetailHeader: Boolean;

    FCellDragging: Boolean;
    FCellDragAnchorCol: Integer;
    FCellDragAnchorRow: Integer;
    /// Ctrl 드래그 — 기존 선택을 지우지 않고 더한다.
    FCellDragAdditive: Boolean;
    /// 더하기 드래그에서 직전에 더한 범위. 다음 갱신 때 이것만 빼고 새로 더한다.
    FCellDragLastRange: TGridRange;
    FAutoEditPending: Boolean;
    FAutoScrollTimer: UINT_PTR;
    FLastToggleTick: UInt64;
    FLastDragX: Integer;
    FLastDragY: Integer;

    { 채우기 핸들 드래그 }
    FFillDragging: Boolean;
    /// 드래그를 시작할 때 누르고 있던 보조키 — OnFillRange 로 넘긴다.
    FFillShift: TShiftState;
    /// 드래그를 시작한 원본 범위.
    FFillSource: TGridRange;
    /// 지금 마우스 위치가 가리키는 대상 범위. 원본을 포함한다.
    FFillTarget: TGridRange;

    FOnCanCheck: TCanCheckEvent;
    FOnCheckChange: TGridCheckChangeEvent;
    FOnCanEdit: TCanEditEvent;
    FOnNextCell: TNextCellEvent;
    FOnCellButtonClick: TCellButtonEvent;
    FOnCellClick: TCellClickEvent;
    FOnEdit: TEditEvent;
    FOnEditCommitted: TEditCommittedEvent;
    FOnValidateEdit: TValidateEditEvent;
    FOnFillRange: TGridFillRangeEvent;
    FOnGetDetailCount: TGridDetailCountEvent;
    FOnGetDetailText: TGridDetailTextEvent;
    FOnGetLookupValues: TGridLookupEvent;

    { 실행취소 }
    FUndo: TGridUndoStack;
    FUndoEnabled: Boolean;
    /// 열려 있는 묶음 깊이 — 0 이면 기록하지 않는다.
    FUndoBatchDepth: Integer;
    /// 지금 모으는 중인 묶음.
    FUndoBatch: TList<TGridCellEdit>;
    /// 묶음 안에서 일어난 행 조작(과 그 앞까지의 셀 변경) — 닫을 때 한 걸음으로 쌓는다.
    FUndoBatchSteps: TList<TGridUndoEntry>;
    /// 되돌리는 중 — 이때의 쓰기는 다시 기록하지 않는다.
    FUndoApplying: Boolean;
    FOnGetRowHeight: TGetRowHeightEvent;
    FOnDrawCell: TDrawCellEvent;
    FOnDrawIndicator: TDrawIndicatorEvent;
    FHasCellStyles: Boolean;
    FHeaderStyle: TGridHeaderStyle;
    FOnGetCellHint: TGetCellTextEvent;
    FOnGetCellStyle: TGetCellStyleEvent;
    FOnGetCellText: TGetCellTextEvent;
    FOnHeaderClick: THeaderClickEvent;
    FOnHeaderRightClick: THeaderRightClickEvent;
    FOnSelectionChanged: TNotifyEvent;
    FOnSetCellText: TSetCellTextEvent;
    FFilterValueLimit: Integer;
    FOnGetFilterValues: TGridFilterValuesEvent;
    FOnPasteOverflow: TGridPasteOverflowEvent;
    FOnRowMoveRequest: TGridRowMoveRequestEvent;
    FOnSortRows: TGridSortRowsEvent;
    FOnSortCompare: TSortCompareEvent;
    FOnFilterChanged: TNotifyEvent;
    FOnScrollEnd: TNotifyEvent;
    FScrollEndFiring: Boolean;

    procedure BuildRuleStats(ARuleIndex: Integer; out AStats: TRuleStats);
    function  GetRuleStats(ARuleIndex: Integer): TRuleStats;
    function  InterpolateColor(AColor1, AColor2: TColor; AT: Double): TColor;
    function  EvalDataBar(ACol, ADataRow: Integer; out AFraction: Single; out ABarColor: TColor): Boolean;
    /// <summary>바닥글 집계값 — 내부 모드에서는 데이터가 바뀌기 전까지 캐시를 돌려줍니다.</summary>
    /// <remarks>
    ///   주의: 그릴 때마다 전 행을 훑으면 10만 행에서 그리기 1회가 3.5ms 대 18.8ms 다(호버로 다시
    ///   그릴 때도). 가상 모드는 데이터가 앱 쪽에 있어 바뀐 줄 알 수 없으므로
    ///   캐시하지 않는다.
    /// </remarks>
    function CalcFooterValue(ACol: Integer): string;
    function ComputeFooterValue(ACol: Integer; out AUnread: Integer): string;
    function ReadFooter(ACol: Integer; out AUnread: Integer): string;
    procedure AddCellTo(var ATotal: TGridTotal; ACol, ADataRow: Integer);
    { 합계를 보일 서식: 열의 것, 없으면 필드의 것 }
    function TotalFormat(ACol: Integer): string;
    function TotalOf(ACol: Integer): TGridTotal;
    { 합계 행의 값을 파일에 쓸 글로 }
    function PlainFooterValue(ACol: Integer): string;
    { 셈과 견주기에 쓰는 칸의 글: 필드의 값이 있으면 그것을 서식 없이, 없으면 칸의 글 }
    function CellValueText(ACol, ADataRow: Integer): string;
    { 수(ADate 면 날짜)의 필드를 보이는 열이면 그 값. 비어 있거나 글을 읽어야 하면 False }
    function TryGetFieldNumber(ACol, ADataRow: Integer; ADate: Boolean; out AValue: Double): Boolean;
    { 칸의 수. 글도 읽어 본다 }
    function TryGetCellNumber(ACol, ADataRow: Integer; out AValue: Double): Boolean;
    /// <summary>내부 데이터나 보기(필터·그룹·열)가 바뀌었음을 표시합니다 — 파생 캐시를 낡게 합니다.</summary>
    /// <remarks>
    ///   주의: <b>행·셀을 바꾸는 경로는 반드시 이것을 부른다.</b> 빠지면 바닥글이 옛 합계를 보인다.
    ///   지금 부르는 곳: SetCell·AddRow·SetRowCells·SetRowCount·InsertRowAt·InsertEditableRow·
    ///   DeleteRow·DeleteRowsCore·MoveRow·MoveColumn·RestoreRow·DiscardAllChanges·Clear·SetDataMode·
    ///   RebuildFilterMap·RebuildRows·BuildDisplayRows·컬럼 컬렉션 Update.
    /// </remarks>
    procedure DataChanged; inline;
    /// <summary>오름차순·유일·범위 안의 데이터 행들을 한 번에 지웁니다(실행취소 기록 포함).</summary>
    procedure DeleteRowsCore(const ARows: TArray<Integer>);
    function  NormalizeDeleteRows(const ADataRows: TArray<Integer>): TArray<Integer>;
    procedure BuildDisplayRows;
    /// <summary>BuildDisplayRows 의 뒷단 — 이미 정렬된 FSortMap 과 FGroupChildCounts 로 표시 행만 냅니다.</summary>
    procedure EmitGroupDisplayRows;
    function  GroupBuildSignature: string;
    function  IsGroupRow(AVisualRow: Integer): Boolean;
    function  GroupRowAt(AVisualRow: Integer): TDisplayRow;
    procedure ToggleGroupCollapse(const APathKey: string);
    procedure PaintGroupHeaderRow(ARow, AY: Integer);
    procedure PaintGroupFooterRow(ARow, AY: Integer);
    procedure PaintGroupSummaryCells(const APathKey: string; AY: Integer);
    procedure PaintStickyGroupHeaders;
    function  GroupMarkerHintAt(AY: Integer): string;
    function  GetGroupedColumnCount: Integer;
    function  GroupBoxChipHit(AX, AY: Integer; out AChipIndex: Integer; out AIsClose: Boolean): Boolean;
    function  GroupBoxHeight: Integer;
    /// <summary>열 경계 드래그를 감지하는 좌우 폭(현재 DPI).</summary>
    /// <remarks>
    ///   주의: <b>상수가 아니라 함수인 것이 요점이다.</b> 상수(4)면 고배율에서 <b>그대로 4px</b>
    ///   이라 — 열은 1.5배로 넓어지는데 경계를 잡는 띠만 좁은 채라 끌기가 어렵다.
    ///   함수라서 부르는 자리가 전부 배율을 따라간다.
    /// </remarks>
    function  ResizeHitZone: Integer;
    /// <summary>머리글 정렬 버튼이 차지하는 폭(현재 DPI).</summary>
    /// <remarks>
    ///   주의: <b>그리는 자리와 누르는 자리가 이 하나를 같이 봐야 한다.</b> 따로 상수를
    ///   쓰면 <b>고배율에서 보이는 자리와 눌리는 자리가 어긋난다</b>.
    /// </remarks>
    function  SortBtnW: Integer;
    /// <summary>머리글 필터 버튼이 차지하는 폭(현재 DPI).</summary>
    /// <remarks>주의: <see cref="SortBtnW"/> 와 같은 이유로 함수다.</remarks>
    function  FilterBtnW: Integer;
    /// <summary>그 컬럼 머리글에 필터 단추가 있는가(<c>goFiltering</c> + <c>Filterable</c>).</summary>
    function  HasFilterBtn(AColIndex: Integer): Boolean;
    /// <summary>
    ///   머리글 칸 안에서 정렬 단추가 비켜 서야 할 폭 — 필터 단추가 있으면 그 폭, 없으면 0.
    /// </summary>
    function  SortBtnShift(AColIndex: Integer): Integer;
    /// <summary>자동 맞춤이 글자 폭에 더하는 여백(현재 DPI).</summary>
    /// <remarks>
    ///   주의: <c>AutoFitPadding</c> 프로퍼티는 <b>96DPI 논리값</b>이다. 글자 폭은 이미
    ///   물리 픽셀이므로 더하기 전에 여기서 배율을 맞춘다 — 안 맞추면 고배율에서
    ///   여백만 상대적으로 좁아져 글자가 열 경계에 붙는다.
    /// </remarks>
    function  ScaledAutoFitPadding: Integer;
    /// <summary>96DPI 논리값을 이 그리드의 현재 배율로 올린다.</summary>
    /// <remarks>
    ///   주의: 그리기·재기·히트테스트가 <b>모두</b> 이것을 거쳐야 한다. 한쪽만 올리면
    ///   보이는 자리와 눌리는 자리가 갈리는데, 개발은 96DPI 에서 하므로 드러나지 않는다.
    /// </remarks>
    function  Sc96(AValue: Integer): Integer; inline;
    procedure PaintGroupByBox;
    procedure SetShowGroupByBox(AValue: Boolean);
    procedure SetShowGroupSummaries(AValue: Boolean);
    /// <summary>그 셀의 체크를 눌러 바꿀 수 있는지.</summary>
    /// <remarks>
    ///   주의: <b>편집 가능 여부와 별개</b>다. 고르기용 체크는 편집이 아니라서, 조회 전용
    ///   그리드에서도 열려 있어야 하는 경우가 흔하다(<c>cmAlways</c>).
    ///   <para>주의: 판정을 여기 하나로 모은다 — 그리지는 클릭 처리와 UIA 가 각자 판단하면
    ///   「보이는데 안 눌리는」 상태가 생긴다.</para>
    /// </remarks>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <param name="ARow">화면 행 인덱스.</param>
    /// <returns>바꿀 수 있으면 True.</returns>
    function  CanToggleCheck(ACol, ARow: Integer): Boolean;
    /// <summary>선택을 둘 이상 담을 수 있는 상태인지.</summary>
    /// <remarks>
    ///   주의: <c>smCell</c> 은 <c>goMultiSelect</c> 와 무관하게 항상 셀 하나다. 다중이 필요하면
    ///   <c>smRange</c> 를 쓴다. <c>goMultiSelect</c> 는 <c>smRow</c> 의 다중 행만 켠다.
    /// </remarks>
    /// <returns>다중 선택이 허용되면 True.</returns>
    function IsMultiSelect: Boolean;
    /// <summary>엑셀식 사각 범위 선택 모드인지.</summary>
    /// <returns><c>SelectionMode</c> 가 <c>smRange</c> 이면 True.</returns>
    function IsRangeSelect: Boolean;
    /// <summary>컬럼 하나를 통째로 선택한다. Shift/Ctrl 조합을 해석한다.</summary>
    /// <param name="ACol">대상 컬럼.</param>
    /// <param name="AShift">누른 보조키. Shift=앵커 컬럼부터 범위, Ctrl=선택에 추가.</param>
    procedure SelectColumnRange(ACol: Integer; AShift: TShiftState);
    function FindMerge(ACol, ARow: Integer; out AMerge: TMergeRange): Boolean;
    /// <summary>셀 하나가 선택 상태인지 — 셀 선택 모드에서의 판정.</summary>
    /// <remarks>
    ///   주의: 셀 렌더와 머지 셀 렌더가 <b>같은 규칙</b>을 써야 한다. 규칙이 두 곳에 있으면
    ///   갈라진다 — 실제로 머지 셀만 셀 선택을 못 그려 "클릭이 안 된다"로 보였다.
    /// </remarks>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <param name="ARow">표시 행 인덱스.</param>
    /// <returns>선택 상태이면 True. 행 선택 모드이면 항상 False.</returns>
    function IsCellSelected(ACol, ARow: Integer): Boolean;
    /// <summary>범위 선택 안의 <b>활성 셀</b>인지 — 선택색으로 칠하지 않고 비워 둘 셀.</summary>
    /// <remarks>
    ///   엑셀은 범위를 파랗게 칠하되 기준이 되는 셀 하나만 비워 둔다. 그것이 없으면 어디서
    ///   입력이 시작되는지 보이지 않는다. 일반 셀과 머지 셀 두 렌더가 같이 쓴다.
    /// </remarks>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <param name="ARow">표시 행 인덱스.</param>
    /// <returns>비워 둘 활성 셀이면 True. 선택이 셀 하나뿐이면 False.</returns>
    function IsRangeActiveCell(ACol, ARow: Integer): Boolean;
    /// <summary>머지가 가로로 덮는 폭(앵커 줄의 컬럼 폭 합).</summary>
    /// <param name="AMerge">대상 머지.</param>
    function MergeSpanWidth(const AMerge: TMergeRange): Integer;
    function MergedCellRect(const AMerge: TMergeRange): TRect;
    procedure PaintMergedCells;
    /// <summary>고정 영역과 스크롤 영역 사이 경계선을 긋는다.</summary>
    /// <remarks>
    ///   주의: 행마다 긋지 않는다. 머지 셀은 행 렌더를 건너뛰고 나중에 따로 그려지므로,
    ///   행 단위로 그으면 병합·값 유무에 따라 같은 자리에 쌓이는 획 수가 달라져
    ///   굵기가 들쭉날쭉해 보인다.
    /// </remarks>
    /// <param name="ATop">경계선 시작 Y.</param>
    /// <param name="ABottom">경계선 끝 Y.</param>
    procedure PaintFixedSeparators(ATop, ABottom: Integer);
    /// <summary>디테일 제목 줄·데이터 행을 그린다.</summary>
    /// <param name="ACanvas">캔버스.</param>
    /// <param name="ARow">표시 행 인덱스.</param>
    /// <param name="AY">행 상단 Y.</param>
    procedure PaintDetailRow(ARow, AY: Integer);
    /// <summary>마스터 행의 디테일 펼침 토글 사각형. 펼칠 것이 없으면 빈 사각형.</summary>
    /// <param name="AVisualRow">표시 행 인덱스.</param>
    function  DetailToggleRect(AVisualRow: Integer): TRect;
    /// <summary>좌표에 있는 디테일 펼침 토글의 표시 행. 없으면 -1.</summary>
    /// <param name="AX">컨트롤 좌표 X.</param>
    /// <param name="AY">컨트롤 좌표 Y.</param>
    function  DetailToggleAt(AX, AY: Integer): Integer;
    /// <summary>병합이 여러 행에 걸치는가. 그런 칸은 행 선택에서 묶음의 이름표로 본다 — 어느 행을 골라도 칠하지도 두르지도 않는다.</summary>
    function  MergeSpansRows(const AMerge: TMergeRange): Boolean;
    /// <summary>행 선택 테두리의 구간들 — 여러 행에 걸친 병합 칸을 뺀, 이어진 열마다 하나.</summary>
    function  RowFrameParts(ARow: Integer): TArray<TRect>;
    procedure PaintFocusCell;
    /// <summary>채우기 핸들의 사각형. 핸들을 띄우지 않는 상태면 빈 사각형.</summary>
    /// <returns>컨트롤 좌표 기준 핸들 영역.</returns>
    function FillHandleRect: TRect;
    /// <summary>채우기 핸들을 띄울 상태인지.</summary>
    /// <remarks>
    ///   주의: <c>OnFillRange</c> 가 없으면 띄우지 않는다. 끌어도 아무 일이 없는 핸들은 거짓말이다.
    /// </remarks>
    /// <returns>핸들을 그릴 수 있으면 True.</returns>
    function CanShowFillHandle: Boolean;
    /// <summary>드래그 위치로 채우기 대상 범위를 구한다.</summary>
    /// <remarks>
    ///   원본과 지금 가리키는 칸을 모두 감싸는 사각형이다 — 가로·세로가 함께 늘어나므로
    ///   대각선으로 끌면 한 번에 넓어진다.
    /// </remarks>
    /// <param name="AX">컨트롤 좌표 X.</param>
    /// <param name="AY">컨트롤 좌표 Y.</param>
    /// <returns>원본을 포함한 대상 범위.</returns>
    function FillTargetAt(AX, AY: Integer): TGridRange;
    /// <summary>채우기 핸들과 드래그 중인 대상 범위 윤곽을 그린다.</summary>
    procedure PaintFillHandle;
    /// <summary>진행 중인 드래그의 대상을 마지막 마우스 위치로 다시 계산한다.</summary>
    /// <remarks>
    ///   주의: 자동 스크롤 타이머와 MouseMove 가 함께 쓴다. 드래그 종류를 여기 한 곳에서만
    ///   가려야 새 드래그를 붙일 때 스크롤 쪽을 빠뜨리지 않는다 — 실제로 채우기 드래그를
    ///   붙였을 때 자동 스크롤이 빠져 있었다.
    /// </remarks>
    procedure UpdateActiveDragTarget;
    /// <summary>채우기 드래그가 끝났음을 알린다. <c>OnFillRange</c> 를 발생시킨다.</summary>
    /// <param name="ASource">드래그를 시작한 범위.</param>
    /// <param name="ATarget">채울 범위. <c>ASource</c> 를 포함한다.</param>
    /// <param name="AShift">드래그를 시작할 때 누르고 있던 보조키.</param>
    procedure DoFillRange(const ASource, ATarget: TGridRange; AShift: TShiftState); virtual;
    /// <summary>실행취소 묶음에 셀 변경 하나를 담는다. 묶음이 열려 있을 때만 기록한다.</summary>
    /// <param name="ACol">컬럼.</param>
    /// <param name="ARow">데이터 행.</param>
    /// <param name="AOldValue">바뀌기 전 값.</param>
    /// <param name="ANewValue">바뀐 뒤 값.</param>
    procedure RecordUndo(ACol, ARow: Integer; const AOldValue, ANewValue: string);
    procedure ApplyUndoBlob(ACol, ARow: Integer; const AData: TBytes);
    /// <summary>묶음 하나를 셀에 되쓴다.</summary>
    /// <param name="ABatch">적용할 묶음.</param>
    /// <param name="AUseOld">True 면 <c>OldValue</c>(되돌리기), False 면 <c>NewValue</c>(다시하기).</param>
    procedure ApplyUndoBatch(const ABatch: TGridUndoBatch; AUseOld: Boolean);
    procedure ApplyUndoEntry(const AEntry: TGridUndoEntry; AUndoing: Boolean);
    /// <summary>되돌리기·다시하기가 셀 하나를 되쓴다. 변경 추적 중이면 추적기도 맞춘다.</summary>
    /// <param name="ACol">컬럼.</param>
    /// <param name="ARow">데이터 행.</param>
    /// <param name="AValue">쓸 값.</param>
    procedure ApplyUndoCell(ACol, ARow: Integer; const AValue: string);
    /// <summary><c>InsertRow</c> 의 본체 — 화면 위치를 지정할 수 있다(되살리기용).</summary>
    /// <param name="AIndex">끼워 넣을 데이터 행.</param>
    /// <param name="AViewIndex">화면 위치. -1 이면 <c>AddToSortMap</c> 규칙.</param>
    procedure InsertRowAt(AIndex, AViewIndex: Integer);
    /// <summary>새로 생긴 데이터 행을 화면 순서 목록(FSortMap)에 넣는다.</summary>
    /// <param name="ADataRow">넣을 데이터 행. 뒤쪽 항목은 이미 한 칸씩 밀려 있어야 한다.</param>
    /// <param name="AViewIndex">놓을 화면 위치. -1 이면 정렬이 없을 때 데이터 위치, 있으면 맨 끝.</param>
    procedure AddToSortMap(ADataRow, AViewIndex: Integer);
    /// <summary>묶음에 모인 셀 변경을 한 걸음으로 떼어 <c>FUndoBatchSteps</c> 끝에 붙인다.</summary>
    procedure FlushUndoCells;
    /// <summary>조작 하나를 쌓는다. 묶음이 열려 있으면 닫을 때까지 모아 둔다.</summary>
    /// <param name="AEntry">쌓을 조작.</param>
    procedure PushUndoEntry(const AEntry: TGridUndoEntry);
    function  SnapshotRow(ADataRow: Integer): TGridRowSnapshot;
    procedure RestoreRow(const ASnapshot: TGridRowSnapshot);
    /// <summary>지운 행 여럿을 한 번에 되살립니다 — 배열 순서대로 <see cref="RestoreRow"/> 를 부른 것과 같습니다.</summary>
    procedure RestoreRows(const ASnapshots: TArray<TGridRowSnapshot>);
    procedure RecordRowsDeleted(const ARows: TArray<TGridRowSnapshot>);
    procedure RecordRowInserted(ADataRow: Integer);
    procedure RecordRowMoved(AFrom, ATo: Integer);
    /// <summary>선택 범위마다 바깥 테두리를 그린다. 엑셀처럼 선택 덩어리를 한눈에 보이게 한다.</summary>
    /// <remarks>
    ///   주의: 사각형은 <c>CellRect</c> 로 구한다. 스크롤·고정 컬럼·다중 줄 규칙이 이미 거기
    ///   들어 있어, 여기서 다시 계산하면 둘이 갈라진다.
    /// </remarks>
    /// <summary>데이터 영역에서 컨트롤 테두리(<c>goBorder</c>·<c>BorderEdges</c>)가 덮는 변을 뺀 사각형.</summary>
    /// <remarks>
    ///   주의: <b>테두리는 셀보다 <u>나중에</u> 그려진다</b>(Paint 끝의 <c>goBorder</c>·<c>BorderEdges</c> 블록) —
    ///   그래서 데이터 영역의 맨 왼쪽·맨 위에 걸친 선은 테두리에 <b>덮여 사라진다</b>.
    ///   실측 결함: 첫 열의 셀을 고르면 <b>포커스 사각의 왼쪽 변이 안 보였다</b>
    ///   (위·아래·오른쪽은 보인다). <c>goBorder</c> 를 켠 그리드에서만 나타나 오래 숨어 있었다.
    ///   주의: 그래서 포커스·선택 테두리를 이 두께만큼 <b>안으로 들여</b> 그린다.
    /// </remarks>
    function  FrameClip: TRect;
    procedure PaintSelectionBorder;
    procedure SetNullStyle(AValue: TNullStyle);
    function ColAtX(AX: Integer): Integer;
    /// <summary>
    ///   좌표에 있는 컬럼 — <b>행 안의 줄까지</b> 본다.
    /// </summary>
    /// <remarks>
    ///   주의: 컬럼을 여러 줄로 쌓으면 같은 X 에 컬럼이 둘 이상 있다. <c>ColAtX</c> 는 X 만 보므로
    ///   첫 줄만 잡힌다 — 데이터 영역 클릭은 반드시 이쪽을 써야 한다.
    /// </remarks>
    /// <param name="AX">컨트롤 좌표 X.</param>
    /// <param name="AY">컨트롤 좌표 Y.</param>
    /// <returns>컬럼 인덱스. 없으면 -1.</returns>
    /// <summary>
    ///   같은 줄에서 좌/우로 이웃한 컬럼.
    /// </summary>
    /// <remarks>
    ///   주의: 컬럼 <b>인덱스</b> 순으로 찾는다. 슬롯의 X 는 패스(스크롤·좌측 고정·우측 고정)마다
    ///   0 부터 다시 세므로, 패스를 넘나들며 X 를 비교하면 순서가 뒤집힌다.
    ///   <para>숨은 컬럼은 슬롯에 없으므로 자연히 건너뛴다.</para>
    /// </remarks>
    /// <param name="ACol">현재 컬럼.</param>
    /// <param name="ADelta">+1 이면 오른쪽, -1 이면 왼쪽.</param>
    /// <returns>옮겨갈 컬럼. 더 갈 곳이 없으면 <paramref name="ACol"/> 그대로.</returns>
    function NextCellCol(ACol, ADelta: Integer): Integer;
    /// <summary>
    ///   같은 행 안에서 위/아래 <b>줄</b>로 옮긴다.
    /// </summary>
    /// <remarks>
    ///   평면 그리드는 줄이 하나라 항상 False — 호출측은 그때 행을 옮기면 된다.
    ///   세로로 늘어난 컬럼(여러 줄을 덮는 컬럼)은 위아래가 자기 자신이라 역시 False다.
    /// </remarks>
    /// <param name="ACol">현재 컬럼.</param>
    /// <param name="ADelta">+1 이면 아래, -1 이면 위.</param>
    /// <param name="ANewCol">옮겨갈 컬럼.</param>
    /// <returns>같은 행 안에서 옮길 곳이 있으면 True.</returns>
    function NextCellLine(ACol, ADelta: Integer; out ANewCol: Integer): Boolean;
    /// <summary>
    ///   지정한 줄에서 <b>가로로 가장 가까운</b> 컬럼.
    /// </summary>
    /// <remarks>
    ///   주의: 행 경계를 넘을 때 쓴다. 컬럼을 그대로 두고 행만 옮기면 화면상 두 칸 아래로 튄다 —
    ///   둘째 줄에서 아래를 누르면 다음 행의 <b>첫 줄</b>이 바로 아래 칸이다.
    ///   <para>자기 자신도 후보다 — 세로로 늘어난 컬럼은 대상 줄도 덮으므로 제자리가 맞다.</para>
    /// </remarks>
    /// <param name="ACol">기준 컬럼(가로 위치를 여기서 딴다).</param>
    /// <param name="ATargetLine">옮겨갈 줄.</param>
    /// <returns>컬럼 인덱스. 찾지 못하면 -1.</returns>
    function NearestColInLine(ACol, ATargetLine: Integer): Integer;
    function DataRight: Integer;
    /// <summary>수직 스크롤바 띠 폭(px). 공용 규격(TScrollBarRenderer)에서 가져오며 DPI 스케일된다.</summary>
    function VScrollW: Integer;
    function GetEffectiveHScrollHeight: Integer;
    procedure ApplyFilters;
    procedure RebuildFilterMap;
    { RebuildFilterMap 의 행 루프에서 FFilterTree 판정만 떼어낸 헬퍼 — 행 번호는 필드
      (FFilterEvalRow)로 넘긴다. 클로저를 행마다 새로 만들면 캡처 프레임이 행 수만큼
      할당되고, 루프 변수를 캡처하면 반복마다 슬롯을 공유하는 함정도 있다. }
    function  EvaluateFilterTreeRow(ARow: Integer): Boolean;
    /// <summary>트리 평가에 쓰는 콜백 두 개를 최초 1회만 만든다(필드 캡처라 행마다 만들 이유가 없다).</summary>
    procedure EnsureFilterEvalProcs;
    /// <summary>필터가 이 컬럼을 어떤 값으로 견줄지 — 컬럼 타입을 모델의 종류로 옮긴다.</summary>
    function  FilterColumnKind(ACol: Integer): TFilterColumnKind;
    /// <summary>필터 요약에 쓸 컬럼 이름. 범위를 벗어나면 빈 문자열.</summary>
    function  FilterColumnName(ACol: Integer): string;
    /// <summary>빌더 트리를 비운다 — 자식을 지우고 루트 결합 방식도 fgkAnd 로 되돌린다.</summary>
    procedure ResetFilterTreeNodes;
    procedure DoSort;
    procedure ClearSelectionAndNotify;
    procedure UpdateActiveFiltersFlag;
    function FindSortKeyIndex(AColIndex: Integer): Integer;
    function FixedColsWidth: Integer;
    /// <summary>우측 고정 컬럼들의 폭 합. 고정이 없으면 0.</summary>
    function FixedColsRightWidth: Integer;
    /// <summary>
    ///   우측 고정이 시작되는 컬럼 인덱스. 이 값 이상이면 우측 고정 컬럼이다.
    /// </summary>
    /// <returns>고정이 없으면 <c>FColumns.Count</c>(=해당 없음).</returns>
    function FixedRightStartIndex: Integer;
    function FooterAreaHeight: Integer;
    function HasHeaderGroups: Boolean;
    function IsFixedCol(AColIndex: Integer): Boolean;
    procedure CreateInplaceEditors;
    procedure EditorExit(Sender: TObject);
    /// <summary>지금 열린 편집기가 자체 팝업을 띄우고 있는가.</summary>
    /// <returns>팝업이 열려 있으면 True.</returns>
    function  EditorHasPopup: Boolean;
    procedure IndicatorChanged(Sender: TObject);
    procedure EditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    { 지금 칸을 고치는 편집기이거나 그 안의 컨트롤인가 }
    function  EditorHolds(AControl: Vcl.Base.Controls.TControl): Boolean;
    { 편집기가 치던 것을 값으로 확정한다(FinishEdit) }
    function  FinishEditor: Boolean;
    procedure EditorKeyPress(Sender: TObject; var Key: Char);
    { 편집기에 친 글자도 그리드의 OnKeyPress 가 본다 }
    procedure TellEditorChar(Sender: TObject; var Key: Char);
    procedure NamedEditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure MemoEditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    function  GetEffectiveEditorKind(ACol: Integer): TEditorKind;

    { IGridEditorHost — 등록된 사용자 편집기가 편집 종료를 알리는 통로.
      기본 편집기 10종은 OnExit/OnKeyDown 배선을 쓰므로 이 경로를 타지 않는다. }
    procedure EditorCommit;
    procedure EditorCancel;
    /// <summary>저장값을 화면에 보일 문구로 바꾼다 — 룩업 치환 · 표시 서식.</summary>
    /// <param name="ADataRow">
    ///   셀 서식(<c>csfNumberFormat</c>)까지 보려면 데이터 행을 준다. <c>-1</c>(기본)이면
    ///   컬럼 서식만 본다 — 행을 모르는 자리(머리글 폭 재기 등)를 위한 것이다.
    /// </param>
    function FormatDisplayValue(const AValue: string; AColumn: TGridColumn;
      ADataRow: Integer = -1): string;
    procedure SetEditTracking(AValue: Boolean);
    procedure ToggleBoolean;
    { 그 칸의 체크를 뒤집는다(ACol 열, ARow 화면 행). 바꿨으면 True. ToggleBoolean 은 포커스 칸으로 이것을 부른다. }
    function ToggleCheckAt(ACol, ARow: Integer): Boolean;
    { 이 열이 체크를 키로 기억하는가. 그렇다면 AKeyCol 에 키가 든 열. }
    function KeyedCheckColumn(ACol: Integer; out AKeyCol: Integer): Boolean;
    procedure DoCheckChange(ACol: Integer);
    function GetActualRowHeight(ARow: Integer): Integer;
    { 두 줄(SubTextColumn) 컬럼이 하나라도 보이면 필요한 기본 행 높이. 없으면 0. }
    function SubTextRowHeight: Integer;
    /// <summary>잘린 줄이 있으면 그 셀의 전체 글자를 툴팁 글로 돌려준다(없으면 빈 문자열).</summary>
    /// <param name="ACol">컬럼.</param>
    /// <param name="ARow">화면 행.</param>
    /// <returns>줄바꿈으로 이은 전체 글자. 잘린 줄이 없으면 빈 문자열.</returns>
    function TruncatedCellHint(ACol, ARow: Integer): string;
    function GetCell(ACol, ARow: Integer): string;
    function GetRowCount: Integer;
    /// <summary>헤더 마스터 체크 상태(0=없음 1=일부 2=전체) — 내부 모드에서는 데이터가 바뀌기 전까지 캐시를 돌려줍니다.</summary>
    /// <remarks>
    ///   주의: 그릴 때마다 전 행을 훑으면 10만 행에서 호출 1회 3.7ms 다. 헤더는 호버로도
    ///   다시 그려진다. 체크 변경은 SetCell 을 거치므로 DataChanged 가 캐시를 낡게 한다.
    /// </remarks>
    function HeaderCheckState(ACol: Integer): Integer;
    function ComputeHeaderCheckState(ACol: Integer): Integer;
    procedure ToggleHeaderCheck(ACol: Integer);
    function GetSelectedCell(AIndex: Integer): TCellCoord;
    function GetSelectedCellCount: Integer;
    function GetSelectedRange(AIndex: Integer): TGridRange;
    function GetSelectedRangeCount: Integer;
    function GetSelectionBounds: TGridRange;
    function GetSelectedRow(AIndex: Integer): Integer;
    function GetSelectedRowCount: Integer;
    procedure InitThemeColors(ATheme: TGridTheme);
    procedure InvalidateHeaderBand;
    procedure InvalidateHScrollBand;
    procedure InvalidateVScrollBand;
    /// <summary>선택된 셀을 데이터 좌표로 훑는다. 돌려주는 값은 훑은 셀 수.</summary>
    /// <remarks>그룹 머리글·소계 행은 건너뛴다. 내부 모드가 아니면 0.</remarks>
    function  EnumSelectedCells(AProc: TProc<Integer, Integer>): Integer;
    /// <summary>
    ///   데이터 셀 하나를 배경·강조·조건부 서식·내용까지 모두 그린다.
    /// </summary>
    /// <remarks>
    ///   주의: 스크롤 영역·좌측 고정·우측 고정 <b>세 패스가 공유</b>한다 — 패스마다 복제하지 않는다.
    /// </remarks>
    /// <param name="ACanvas">셀 내용 렌더에 넘길 캔버스.</param>
    /// <param name="ACtx">행 단위로 한 번만 계산한 값들.</param>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <param name="AX">셀 좌측 X.</param>
    /// <param name="AWidth">셀 폭.</param>
    /// <param name="AFillBg">
    ///   True 면 행 배경색을 먼저 칠한다. 고정 영역은 스크롤된 셀이 밑으로 지나가므로
    ///   반드시 True 여야 한다.
    /// </param>
    procedure PaintDataCell(const ACtx: TRowPaintCtx;
      ACol, AX, AWidth: Integer; AFillBg: Boolean);
    /// <summary>푸터 셀 하나(집계값)를 그린다. 세 패스가 공유한다.</summary>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <param name="AX">셀 좌측 X.</param>
    /// <param name="AWidth">셀 폭.</param>
    /// <param name="ATop">푸터 상단 Y.</param>
    /// <param name="ABottom">푸터 하단 Y.</param>
    procedure PaintFooterCell(ACol, AX, AWidth, ATop, ABottom: Integer);
    procedure PaintCell(ACol, ARow, AX, AY, AW, AH: Integer);
    { 선택도 호버도 아닌 행의 바탕색 }
    function  RowGround(ARow: Integer): TColor;
    procedure PaintFooter;
    procedure PaintHeader;
    procedure PaintHScrollBar;
    procedure PaintHeaderCol(AColIndex, AX, ATop, ABot, AW, ATextY: Integer);
    procedure PaintRow(ARow, AY: Integer);
    procedure PaintSortIndicator(AX, AY: Integer; AOrder: TSortOrder);
    procedure PaintVScrollBar;
    function RowAtY(AY: Integer): Integer;
    function RowTop(ARow: Integer): Integer;
    procedure SetActualRowHeight(ARow, AValue: Integer);
    procedure SetFooterHeight(AValue: Integer);
    procedure PaintFooterBox(AX, AWidth, ATop, ABottom: Integer);
    procedure SetAlternateEmptyRows(AValue: Boolean);
    procedure PushPartFont(const APart: TResolvedStyle);
    procedure PopPartFont;
    procedure SetHeaderHeight(AValue: Integer);
    procedure SetCell(ACol, ARow: Integer; const AValue: string);
    procedure SetCol(AValue: Integer);
    procedure SetColumns(AValue: TGridColumns);
    procedure SetDataMode(AValue: TGridDataMode);
    procedure SetFixedCols(AValue: Integer);
    procedure SetFixedColsRight(AValue: Integer);
    procedure SetFixedRows(AValue: Integer);
    procedure SetHeaderStyle(AValue: TGridHeaderStyle);
    procedure SetDefaultRowHeight(AValue: Integer);
    procedure SetBorderEdges(const AValue: TBorderEdges);
    procedure SetOptions(AValue: TGridOptions);
    procedure SetEditorMode(AValue: Boolean);
    procedure SetSelectionMode(AValue: TSelectionMode);
    procedure SetDetailColumns(AValue: TGridColumns);
    function  IsColumnsStored: Boolean;
    function  IsCustomMenuItemsStored: Boolean;
    function  IsDetailColumnsStored: Boolean;
    function  IsThemeStored: Boolean;
    procedure SetDetailIndent(AValue: Integer);
    procedure SetDetailRowHeight(AValue: Integer);
    procedure SetShowDetailHeader(AValue: Boolean);
    procedure SetOnGetDetailCount(AValue: TGridDetailCountEvent);
    procedure SetHScrollBarStyle(AValue: TScrollBarStyle);
    procedure SetVScrollBarStyle(AValue: TScrollBarStyle);
    procedure SetShowFooter(AValue: Boolean);
    procedure SetShowHeader(AValue: Boolean);
    procedure SetRowCount(AValue: Integer);
    function  GetColors: TGridColors;
    procedure SetColors(const AValue: TGridColors);
    procedure SetTheme(AValue: TGridTheme);
    procedure SetTopRow(AValue: Integer);
    /// <summary>
    ///   ekImage 셀의 이미지 파일을 고른다(셀 값 = 파일 경로).
    /// </summary>
    /// <remarks>
    ///   에디터 객체를 두지 않고 체크박스처럼 "즉시 동작"으로 처리한다 — 인플레이스 편집기가
    ///   모달 대화상자를 띄우면 포커스·수명 규칙이 어긋난다. 앱이 자체 선택 UI 를 쓰려면
    ///   <c>OnEdit</c> 에서 <c>Handled</c> 로 가로채면 된다.
    /// </remarks>
    procedure PickImageFile;
    function TotalColumnsWidth: Integer;
    procedure UpdateIndicatorOffset;
    procedure UpdateScrollBars;
    function VScrollBarLeft: Integer;
    /// <summary>가로 스크롤 위치를 옮긴다. 범위를 넘지 않게 자르고 다시 그린다.</summary>
    /// <param name="AValue">원하는 스크롤 위치(px).</param>
    procedure ScrollHorzTo(AValue: Integer);
    function VScrollBarState: TScrollBarState;
    /// <summary>가로 스크롤바의 현재 상태. 그리기와 판정이 같은 값을 쓰게 한다.</summary>
    /// <returns>렌더러에 넘길 상태.</returns>
    function HScrollBarState: TScrollBarState;
    function HScrollHitBounds(out ATop, ABot: Integer): Boolean;

    procedure StartAutoScrollTimer;
    procedure StopAutoScrollTimer;
    procedure StartLoadingTimer;
    procedure StopLoadingTimer;
    procedure SetLoading(AValue: Boolean);
    procedure SetLoadingText(const AValue: string);
    procedure SetEmptyText(const AValue: string);
    procedure SetShowEmptyText(AValue: Boolean);
    procedure PaintEmptyText;
    procedure PaintLoadingOverlay;
    /// <summary>이 컬럼을 한 번 눌러 편집을 열지 — 컬럼 <c>EditTrigger</c> 가 그리드 <c>AutoEdit</c> 를 덮어쓴다.</summary>
    function  EffectiveAutoEdit(ACol: Integer): Boolean;
    /// <summary>화면 행의 셀에 글자가 있는지. 그룹 헤더·새 항목 행은 비어 있는 것으로 본다.</summary>
    function  IsCellFilled(ACol, AVisualRow: Integer): Boolean;
    /// <summary>Ctrl+↑↓ — Excel 규칙으로 데이터 블록의 끝 행을 찾는다.</summary>
    function  BlockEdgeRow(ACol, ARow, ADir: Integer): Integer;
    /// <summary>Ctrl+←→ — Excel 규칙으로 데이터 블록의 끝 컬럼을 찾는다(보이는 컬럼만).</summary>
    function  BlockEdgeCol(ACol, ARow, ADir: Integer): Integer;
    procedure WMDestroy(var Message: TWMDestroy); message WM_DESTROY;
    procedure UpdateDragSelection;
    procedure WMChar(var Message: TWMChar); message WM_CHAR;
    /// <summary>이 컨트롤 위에서 제스처가 시작될 때 — 팬을 받겠다고 윈도우에 알린다.</summary>
    procedure WMGestureNotify(var AMsg: TMessage); message WM_GESTURENOTIFY;
    /// <summary>팬 제스처를 행·가로 스크롤로 옮긴다.</summary>
    procedure WMGesture(var AMsg: TMessage); message WM_GESTURE;
    /// <summary>
    ///   <c>goIncrementalSearch</c> 의 본체 — 누른 글자를 모아 현재 컬럼에서 그 글자로
    ///   시작하는 행으로 옮긴다.
    /// </summary>
    /// <param name="AChar">방금 누른 글자.</param>
    procedure IncrementalSearchChar(AChar: Char);
    /// <summary>이 행에 붙는 미리보기 밴드의 높이(device px). 0 이면 밴드 없음.</summary>
    function  PreviewBandHeight(ARow: Integer): Integer;
    /// <summary>미리보기 밴드에 그릴 글자 — <see cref="OnGetRowPreview"/> 에 묻는다.</summary>
    function  RowPreviewText(ARow: Integer): string;
    procedure WMGetDlgCode(var Message: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure WMGridShowEditor(var Message: TMessage); message WM_GRID_SHOWEDITOR;
    /// <summary>
    ///   폼 디자이너에서 머리글의 열 경계를 끌어 폭을 정하고, 열 머리글을 눌러 고르거나 끌어 순서를 바꾸게 —
    ///   그 자리에서만 마우스를 받는다(나머지는 디자이너 몫: 그리드 고르기·옮기기).
    /// </summary>
    procedure CMDesignHitTest(var AMsg: TCMDesignHitTest); message CM_DESIGNHITTEST;
    procedure WMTimer(var Message: TWMTimer); message WM_TIMER;
    procedure CMDialogKey(var AMsg: TCMDialogKey); message CM_DIALOGKEY;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure CellHintWatchTick(ASender: TObject);
    procedure WMIMEStartComposition(var Message: TMessage); message WM_IME_STARTCOMPOSITION;
    procedure WMIMEComposition(var Message: TMessage); message WM_IME_COMPOSITION;
    procedure WMIMEEndComposition(var Message: TMessage); message WM_IME_ENDCOMPOSITION;
    procedure WMIMEChar(var Message: TMessage); message WM_IME_CHAR;
    function  CompositionEditor: TWinControl;
    function  ForwardImeToEditor(var AMessage: TMessage): Boolean;
    procedure SettleEditorComposition(const AEditor: IGridInplaceEditor; AAccept: Boolean);
  protected
    function  PaintsChosenColor: Boolean; override;
    procedure ColorApplied; override;
    procedure FontApplied; override;
    function  IsDefaultColor(AValue: TColor): Boolean; override;
    /// <summary>
    ///   이 컬럼에 쓸 편집기를 정한다 — <see cref="TGridColumn.EditorName"/> 이 등록소
    ///   (<see cref="TGridEditors"/>)에서 찾아지면 그것을, 아니면
    ///   <see cref="GetEffectiveEditorKind"/> 의 기본 편집기를 돌려준다.
    /// </summary>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <returns>편집기. 편집기가 없는 종류(체크박스·진행바 등)면 nil.</returns>
    /// <remarks>주의: 등록되지 않은 이름은 <b>조용히 무시</b>하고 기본 경로로 되돌아간다 —
    ///   이름 하나 틀렸다고 셀 편집이 통째로 막히면 원인을 찾기 어렵다.
    ///   <para>가상이다 — 편집기를 제 메서드로 만드는 파생 그리드(델파이의 <c>CreateEditor</c>)가 재정의한다.</para></remarks>
    function  ResolveInplaceEditor(ACol: Integer): IGridInplaceEditor; virtual;
    /// <summary>선택된 칸의 편집을 시작한다. 고칠 수 없는 칸이거나 이미 편집 중이면 아무 일도 하지 않는다.</summary>
    procedure ShowEditor;
    /// <summary>편집을 끝낸다. 검증이 거부하면 편집기가 남는다(<see cref="IsEditing"/>).</summary>
    /// <param name="AAccept">True 면 값을 셀에 쓰고, False 면 버린다.</param>
    procedure HideEditor(AAccept: Boolean);
    /// <summary>편집 중인 칸의 값을 코드로 바꾸고 편집기의 글도 맞춘 뒤 부른다. 지금 글이 「손대지 않은 글」이 되어, 그 뒤
    ///   사용자가 처음 값으로 되돌려 쳐도 고친 것으로 친다.</summary>
    procedure EditorTextWasSet;
    /// <summary>칸이 편집 중인가.</summary>
    property IsEditing: Boolean read FEditing;
    function  DrawsLiteralText: Boolean; override;
    procedure CancelPointerTracking; override;
    /// <summary>머리글 열 경계(크기 조절 자리)에 있는 열. 없으면 -1. MouseDown 의 크기 조절 시작과 같은 판정.</summary>
    function  ColResizeEdgeAt(X, Y: Integer): Integer;
    /// <summary>끌던 열을 AX 에서 놓으면 들어갈 자리(그 열의 앞). 파생이 놓을 수 있는 자리를 좁힌다.</summary>
    function  FindInsertCol(AX: Integer): Integer; virtual;
    /// <summary>머리글을 끌어 이 열을 옮길 수 있는가. 기본은 모두 True.</summary>
    function  CanMoveColumn(ACol: Integer): Boolean; virtual;
    /// <summary>누른 마우스가 지금 하고 있는 일.</summary>
    function  PointerAction: TGridPointerAction;
    /// <summary>누른 마우스가 할 일이 정해졌다(<see cref="PointerAction"/>). OnMouseDown 보다 먼저 온다.</summary>
    procedure PointerActionStarted; virtual;
    { 마우스를 누른 자리에서 끌기를 시작한다 — 그다음은 MouseMove·MouseUp 이 맡는다. 인디케이터가 없는 파생 그리드가
      제 손잡이 자리(고정 열)에서 쓴다. }
    procedure StartSizingColumn(ACol, AX: Integer);
    procedure StartSizingRow(ARow, AY: Integer);
    procedure StartMovingColumn(ACol, AX, AY: Integer);
    procedure StartMovingRow(ARow: Integer);
    /// <summary>행이 옮겨진 뒤 — 끌기·Alt+화살표·<c>MoveRow</c>·실행 취소 모두. 데이터 행 번호다.</summary>
    procedure RowWasMoved(AFrom, ATo: Integer); virtual;
    /// <summary>한 행의 높이가 바뀐 뒤. 데이터 행 번호다.</summary>
    procedure RowHeightWasSet(ARow: Integer); virtual;
    /// <summary>행 수·열 수·열 폭 가운데 무엇이 바뀌었을 수 있다 — 바뀌는 길은 모두 여기를 지난다(묶음 갱신 중에는 끝에
    ///   한 번). 무엇이 달라졌는지는 파생이 견준다.</summary>
    procedure LayoutMayHaveChanged; virtual;
    /// <summary>현재 칸을 옮긴다. 정렬·필터 중에는 화면 행이다.</summary>
    /// <param name="AKeepAnchor">True 면 선택의 기준 칸을 두고 그 칸부터 새 칸까지 고른다(Shift+이동과 같다).</param>
    /// <param name="AShow">True 면 새 칸이 보이게 굴린다.</param>
    procedure MoveCurrentTo(ACol, ARow: Integer; AKeepAnchor, AShow: Boolean);
    /// <summary>디자인 중 열 머리글 → 그 열.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    /// <summary>True — 열 끌기는 그리드 자신의 끌기(삽입 표시·밴드)를 쓴다.</summary>
    function  DesignOwnsMouse: Boolean; override;
    /// <summary>
    ///   <see cref="OnRowMoveRequest"/> 를 발생시킵니다(가상 모드 전용).
    /// </summary>
    /// <param name="AFrom">끌기 시작한 행.</param>
    /// <param name="ATo">놓은 행.</param>
    /// <param name="AHandled">앱이 실제로 옮겼으면 True 로 돌아옵니다.</param>
    procedure DoRowMoveRequest(AFrom, ATo: Integer; var AHandled: Boolean); virtual;

    /// <summary>그 셀에서 <b>글자가 실제로 쓸 수 있는</b> 가로 폭(px).</summary>
    /// <param name="ACol">컬럼.</param>
    /// <param name="ARow">화면 행.</param>
    /// <returns>패딩을 뺀 가용 폭. 파생이 들여쓰기 등을 더 뺀다.</returns>
    /// <remarks>
    ///   주의: <b>그리는 쪽과 판단하는 쪽이 같은 값을 봐야 한다.</b> 가용 폭 계산이 두 곳에
    ///   생기면 반드시 어긋나고, 그때 증상은 <b>툴팁이 어긋나게 뜨는 것</b>이라 눈으로
    ///   알아채기 어렵다. <c>TTreeList</c> 가 이것을 재정의해 들여쓰기·체크박스·아이콘을 뺀다.
    /// </remarks>
    function CellTextAvailWidth(ACol, ARow: Integer): Integer; virtual;
    /// <summary>그 셀에서 <b>글자가 시작하는</b> 가로 좌표(컨트롤 기준).</summary>
    /// <param name="ACol">컬럼.</param>
    /// <param name="ARow">화면 행.</param>
    /// <returns>글자 왼쪽 x. 파생이 들여쓰기 등을 더한다.</returns>
    /// <remarks>
    ///   주의: <see cref="CellTextAvailWidth"/> 와 <b>짝</b>이다 — 하나는 폭, 하나는 시작점.
    ///   툴팁을 글자 위에 정확히 얹으려면 둘이 다 필요하고, 둘이 같은 규칙을 봐야 한다.
    /// </remarks>
    function CellTextLeft(ACol, ARow: Integer): Integer; virtual;
    /// <summary>잘린 글자 툴팁을 그 셀 자리에 띄운다(빈 글이면 감춘다).</summary>
    /// <param name="ACol">컬럼. -1 이면 감춘다.</param>
    /// <param name="ARow">화면 행.</param>
    /// <param name="AText">보일 글. 빈 문자열이면 감춘다.</param>
    procedure ShowCellHintAt(ACol, ARow: Integer; const AText: string);
    /// <summary>마스터-디테일이 켜진 상태인지(이벤트와 디테일 컬럼이 모두 있어야 한다).</summary>
    /// <remarks>
    ///   주의: 스위치를 따로 두지 않는다 — 채울 사람이 없으면 펼칠 것도 없다
    ///   (채우기 핸들이 <c>OnFillRange</c> 유무로 켜지는 것과 같은 규칙).
    /// </remarks>
    /// <returns>디테일을 펼칠 수 있으면 True.</returns>
    function  HasDetails: Boolean;
    /// <summary>화면 행이 데이터 행과 1:1 이 아닌 상태인지(그룹화 또는 마스터-디테일).</summary>
    /// <returns>표시 행 목록을 써야 하면 True.</returns>
    function  UseDisplayRows: Boolean;
    /// <summary>디테일 펼침 상태를 담는 키. <b>데이터 행</b> 기준이다.</summary>
    /// <remarks>
    ///   주의: 뷰 인덱스로 잡으면 정렬 한 번에 엉뚱한 행이 펼쳐진다. 그룹 경로키와 섞이지
    ///   않도록 접두어를 둔다.
    /// </remarks>
    /// <param name="AMasterDataRow">마스터 데이터 행.</param>
    function  DetailPathKey(AMasterDataRow: Integer): string;
    /// <summary>그 마스터 행의 디테일이 펼쳐져 있는지.</summary>
    /// <param name="AMasterDataRow">마스터 데이터 행.</param>
    function  IsDetailExpanded(AMasterDataRow: Integer): Boolean;
    /// <summary>표시 행이 디테일(제목 줄 포함)인지.</summary>
    /// <param name="AVisualRow">표시 행 인덱스.</param>
    function  IsDetailRow(AVisualRow: Integer): Boolean;
    /// <summary>표시 행 목록을 다시 만든다. 그룹화·마스터-디테일 어느 쪽이든 이것을 부른다.</summary>
    procedure RebuildRows;
    /// <summary>펼쳐진 마스터 행 아래에 디테일 제목·데이터 행을 붙인다.</summary>
    /// <param name="AMasterDataRow">마스터 데이터 행.</param>
    procedure AppendDetailRows(AMasterDataRow: Integer);
    /// <summary>마스터 데이터 행에 딸린 디테일 행 수. 음수는 0 으로 본다.</summary>
    /// <param name="AMasterDataRow">마스터 <b>데이터</b> 행.</param>
    /// <returns>디테일 행 수. 없으면 0.</returns>
    function  DetailRowCount(AMasterDataRow: Integer): Integer;
    /// <summary>디테일 셀의 표시 텍스트.</summary>
    /// <param name="AMasterDataRow">마스터 <b>데이터</b> 행.</param>
    /// <param name="ADetailRow">디테일 안의 행 인덱스.</param>
    /// <param name="ACol">디테일 컬럼 인덱스.</param>
    /// <returns>표시할 문자열. 이벤트가 없으면 빈 문자열.</returns>
    function  DetailCellText(AMasterDataRow, ADetailRow, ACol: Integer): string;
    /// <summary>컬럼을 다른 위치로 옮깁니다. 행 데이터·정렬 키도 함께 따라갑니다.</summary>
    /// <remarks>
    ///   주의: 파생이 컬럼과 나란한 배열을 들고 있으면(밴드 소속 등) 반드시 재정의해 같이
    ///   섞어야 합니다. 그러지 않으면 컬럼을 옮길 때마다 그 정보가 엉뚱한 컬럼에 붙습니다.
    /// </remarks>
    /// <param name="AFromIndex">옮길 컬럼.</param>
    /// <param name="AToIndex">옮겨 갈 자리.</param>
    procedure MoveColumn(AFromIndex, AToIndex: Integer); virtual;
    /// <summary>
    ///   컬럼 배치를 만든다. 파생 클래스가 다른 배치(밴드·다중 줄)를 제공하려면 여기를 재정의한다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>이 그리드가 여는 유일한 배치 훅이다.</b> 렌더·히트테스트·좌표 계산은 결과 목록만
    ///   보므로, 재정의하는 쪽은 긴 렌더 함수를 복제할 필요가 없다.
    /// </remarks>
    /// <param name="ASlots">채울 목록. 호출 전에 비워진다.</param>
    procedure BuildCellSlots(var ASlots: TArray<TGridCellSlot>); virtual;
    /// <summary>배치 슬롯을 무효화한다 — 다음 접근에서 다시 만들어진다.</summary>
    procedure InvalidateCellSlots;
    /// <summary>
    ///   행 수·가시 행·스크롤 범위를 다시 계산한다. 파생이 레이아웃을 바꾼 뒤 호출한다.
    /// </summary>
    procedure UpdateMetrics;
    /// <summary>슬롯 목록(필요하면 다시 만든다).</summary>
    function  CellSlots: TArray<TGridCellSlot>;
    /// <summary>컬럼에 해당하는 슬롯을 찾는다. 숨은 컬럼이면 False.</summary>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <param name="ASlot">찾은 슬롯.</param>
    function  SlotOfColumn(ACol: Integer; out ASlot: TGridCellSlot): Boolean;
    /// <summary>그 행에서 컬럼이 차지하는 슬롯. 디테일 행이면 디테일 슬롯에서 찾는다.</summary>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <param name="AVisualRow">표시 행 인덱스.</param>
    /// <param name="ASlot">찾은 슬롯.</param>
    /// <returns>찾았으면 True.</returns>
    function  SlotOfColumnInRow(ACol, AVisualRow: Integer; out ASlot: TGridCellSlot): Boolean;
    /// <summary>
    ///   그 행이 쓰는 셀 슬롯. 디테일 행이면 디테일 슬롯을 준다.
    /// </summary>
    /// <remarks>
    ///   주의: 행 종류에 따라 슬롯이 다르다는 사실을 아는 곳은 <b>여기 하나</b>여야 한다.
    ///   이 분기가 CellRect·히트테스트·렌더·키보드에 흩어지면 한 곳을 놓쳐 화면과 클릭이
    ///   조용히 어긋난다.
    /// </remarks>
    /// <param name="AVisualRow">표시 행 인덱스.</param>
    /// <returns>그 행에 쓸 슬롯 배열.</returns>
    function  SlotsForRow(AVisualRow: Integer): TArray<TGridCellSlot>;
    /// <summary>디테일 행 배치를 만든다.</summary>
    /// <param name="ASlots">채울 목록.</param>
    procedure BuildDetailCellSlots(var ASlots: TArray<TGridCellSlot>); virtual;
    /// <summary>디테일 슬롯(캐시). 무효화되면 다시 만든다.</summary>
    /// <returns>디테일 컬럼 배치.</returns>
    function  DetailCellSlots: TArray<TGridCellSlot>;
    /// <summary>슬롯의 화면 X — 패스 기준점과 스크롤을 반영한다.</summary>
    /// <param name="ASlot">대상 슬롯.</param>
    function  SlotScreenX(const ASlot: TGridCellSlot): Integer;
    /// <summary>그 고정 방향에 속한 슬롯이 하나라도 있는지.</summary>
    /// <remarks>
    ///   주의: 렌더 패스를 여는 판정은 <b>슬롯</b>으로 해야 한다. 컬럼 개수(<c>FixedCols</c>)로
    ///   가르면 파생 그리드가 다른 규칙으로 고정을 정했을 때(밴드 단위 고정) 슬롯에는
    ///   고정 컬럼이 있는데 그리는 쪽이 통째로 건너뛴다 — 그 자리가 백지로 남는다.
    /// </remarks>
    /// <param name="AKind">고정 방향.</param>
    function  HasFixedSlots(AKind: TGridFixedKind): Boolean;
    /// <summary>
    ///   좌표에 있는 <b>컬럼 헤더</b> — 세로 위치까지 본다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>ColAtX</c> 는 X 만 본다. 컬럼을 여러 줄로 쌓으면 같은 X 에 헤더가 둘 이상이라
    ///   늘 첫 줄만 잡힌다 — 둘째 줄 헤더에는 호버가 걸리지 않아 정렬·필터 버튼이 아예
    ///   나타나지 않았다. 헤더 영역 판정은 반드시 이쪽을 쓴다.
    ///
    ///   사각형은 그리는 쪽과 같은 규칙(<c>SlotScreenX</c> + <c>ColumnHeaderTop/Bottom</c>)으로
    ///   구한다.
    /// </remarks>
    /// <param name="AX">컨트롤 좌표 X.</param>
    /// <param name="AY">컨트롤 좌표 Y.</param>
    /// <returns>컬럼 인덱스. 헤더 영역이 아니거나 빈자리면 -1.</returns>
    function  HeaderColAtPos(AX, AY: Integer): Integer;
    /// <summary>좌표에 있는 컬럼 — 행 안의 줄까지 본다. <c>ColAtX</c> 는 첫 줄만 잡는다.</summary>
    /// <param name="AX">컨트롤 좌표 X.</param>
    /// <param name="AY">컨트롤 좌표 Y.</param>
    /// <returns>컬럼 인덱스. 없으면 -1.</returns>
    function  CellColAtPos(AX, AY: Integer): Integer;
    /// <summary>컬럼들의 클래스. 생성자에서 불린다.</summary>
    function  ColumnClass: TGridColumnClass; virtual;
    /// <summary>자료 영역의 칸을 왼쪽 단추로 눌렀다. 기반은 <see cref="OnCellClick"/> 을 부른다.</summary>
    /// <param name="ACol">현재 컬럼.</param>
    /// <param name="ADataRow">데이터 행.</param>
    /// <param name="AOnColumn">컬럼 위를 눌렀는지. False 면 인디케이터나 마지막 컬럼 오른쪽이다.</param>
    procedure CellPressed(ACol, ADataRow: Integer; AOnColumn: Boolean); virtual;
    /// <summary>컬럼 머리글을 왼쪽 단추로 눌렀다 — 필터 단추와 폭 조절 경계는 빼고.</summary>
    procedure HeaderPressed(ACol: Integer); virtual;
    /// <summary>이 데이터 행의 칸을 누가 그리는지. 칸마다 묻는다.</summary>
    function  CellPainter(ADataRow: Integer): TGridCellPainter; virtual;
    /// <summary>처리기가 그릴 칸. 그리는 것은 <see cref="PaintHandledCells"/> 에서 한다.</summary>
    procedure QueueHandledCell(const ACell: TGridHandledCell); virtual;
    /// <summary>
    ///   보이는 행을 다 그렸다 — 모아 둔 칸을 그린다. 한꺼번에 그려야 Direct2D 와 GDI 가 한 번만 바뀐다
    ///   (<c>Vcl.CanvasFrame</c>: 바뀔 때마다 화면을 읽는다).
    /// </summary>
    procedure PaintHandledCells; virtual;
    /// <summary>
    ///   칸에 보이는 것이 한 줄의 글뿐이면 그 글.
    /// </summary>
    /// <returns>체크·진행바·그림·단추·두 줄·찾기 강조·NULL 표시처럼 글만으로 그릴 수 없으면 False.</returns>
    function  PlainCellText(ACol, ADataRow: Integer; out AText: string): Boolean;
    /// <summary>칸의 내용을 <c>Canvas.Font</c> 로 다시 그린다(그리는 중에만). 바탕은 칠하지 않는다.</summary>
    procedure PaintCellAgain(ACol, ARow: Integer; const ARect, AClip: TRect);
    /// <summary>행의 글꼴(<c>::item</c> 까지 입힌 것).</summary>
    procedure AssignItemFont(AFont: TFont);
    /// <summary>컬럼 헤더 한 칸의 사각형. 그리는 쪽과 같은 규칙으로 구한다.</summary>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <returns>컨트롤 좌표 사각형. 슬롯이 없으면 빈 사각형.</returns>
    function  HeaderColRect(ACol: Integer): TRect;
    /// <summary>
    ///   한 데이터 행이 몇 줄인지. 평면 그리드는 항상 1.
    /// </summary>
    /// <remarks>행 높이는 <c>기존 행 높이 × 이 값</c> 이 된다.</remarks>
    function  RowLineCount: Integer; virtual;
    /// <summary>
    ///   행 안에서 <c>ALine</c> 부터 <c>ASpan</c> 줄이 차지하는 세로 구간.
    /// </summary>
    /// <remarks>
    ///   주의: 줄 높이 규칙은 <b>여기 하나뿐</b>이어야 한다. <c>CellRect</c>·
    ///   <c>CellColAtPos</c>·<c>MergedCellRect</c>·<c>PaintRow</c> 가 각자
    ///   <c>행높이 div 줄수</c> 를 계산하면 — 줄마다 높이를 달리할 때 네 곳을 모두
    ///   손대야 하고, 하나만 놓쳐도 화면과 클릭이 조용히 어긋난다.
    ///
    ///   기본은 균등 분할이다. 파생이 줄마다 다른 높이를 주려면 이것만 재정의하면 된다.
    /// </remarks>
    /// <param name="ARowHeight">행 전체 높이(px).</param>
    /// <param name="ALine">시작 줄(0-based).</param>
    /// <param name="ASpan">차지하는 줄 수(1 이상).</param>
    /// <param name="AOffset">행 상단 기준 오프셋(px).</param>
    /// <param name="AHeight">구간 높이(px). 최소 1.</param>
    procedure LineBounds(ARowHeight, ALine, ASpan: Integer; out AOffset, AHeight: Integer); virtual;
    /// <summary>슬롯이 차지하는 줄에 맞춰 행 렌더 컨텍스트의 Y·높이를 채운다.</summary>
    /// <param name="ACtx">채울 컨텍스트.</param>
    /// <param name="ARowY">행 상단 Y.</param>
    /// <param name="ARowHeight">행 전체 높이.</param>
    /// <param name="ASlot">대상 슬롯.</param>
    /// <param name="AMultiLine">다중 줄 그리드인지. False 면 행 전체를 쓴다.</param>
    procedure SetRowCtxLine(var ACtx: TRowPaintCtx; ARowY, ARowHeight: Integer;
      const ASlot: TGridCellSlot; AMultiLine: Boolean);
    /// <summary>세로 좌표가 행 안에서 몇 번째 줄인지. <c>LineBounds</c> 와 짝을 이룬다.</summary>
    /// <param name="ARowHeight">행 전체 높이(px).</param>
    /// <param name="AOffset">행 상단 기준 오프셋(px).</param>
    /// <returns>줄 인덱스(0-based). 범위를 벗어나면 가장 가까운 줄로 자른다.</returns>
    function  LineAtOffset(ARowHeight, AOffset: Integer): Integer; virtual;
    /// <summary>
    ///   헤더 전체 높이(밴드 줄 포함). 평면 그리드는 <c>HeaderHeight</c> 그대로다.
    /// </summary>
    /// <remarks>
    ///   주의: 밴드 계층이 깊어지면 헤더가 그만큼 높아져야 한다. <c>ContentTop</c> 등 헤더 아래
    ///   좌표를 쓰는 곳은 <c>FHeaderHeight</c> 가 아니라 이 함수를 봐야 한다.
    /// </remarks>
    function  HeaderTotalHeight: Integer; virtual;
    /// <summary>
    ///   헤더 안에서 밴드 줄들이 차지하는 높이. 컬럼 헤더는 그 아래에 놓인다.
    /// </summary>
    /// <remarks>
    ///   평면 그리드는 <c>HeaderGroup</c> 이 하나라도 있으면 헤더의 절반을 쓴다(기존 동작).
    /// </remarks>
    function  HeaderBandsHeight: Integer; virtual;
    /// <summary>
    ///   헤더의 밴드 영역을 그린다. 평면 그리드는 <c>HeaderGroup</c> 한 줄을 그린다.
    /// </summary>
    /// <param name="ACanvas">캔버스.</param>
    /// <param name="ATop">밴드 영역 상단 Y.</param>
    /// <param name="ABottom">밴드 영역 하단 Y.</param>
    /// <param name="AKind">지금 그리는 패스(스크롤·좌측 고정·우측 고정).</param>
    /// <param name="ABaseX">이 패스의 기준 X — 슬롯의 X 를 여기에 더한다.</param>
    /// <param name="AClipLeft">클립 좌측 경계.</param>
    /// <param name="AClipRight">클립 우측 경계.</param>
    procedure PaintHeaderBandArea(ATop, ABottom: Integer;
      AKind: TGridFixedKind; ABaseX, AClipLeft, AClipRight: Integer); virtual;
    /// <summary>
    ///   컬럼 헤더 셀의 상단 Y. 기본은 밴드 영역 <b>아래</b>다.
    /// </summary>
    /// <remarks>
    ///   주의: 밴드에 속하지 않은 컬럼은 위쪽 밴드 영역까지 헤더를 늘려야 한다 — 그러지 않으면
    ///   그 컬럼 위에 밴드 줄 수만큼 <b>빈칸</b>이 남고, 계층이 깊을수록 커진다.
    /// </remarks>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <param name="ABandTop">밴드 영역 상단(= 헤더 전체의 상단).</param>
    /// <param name="AColTop">밴드 영역 아래, 컬럼 헤더가 놓이는 기본 상단.</param>
    /// <returns>이 컬럼 헤더를 그리기 시작할 Y.</returns>
    function  ColumnHeaderTop(ACol, ABandTop, AColTop: Integer): Integer; virtual;
    /// <summary>
    ///   컬럼 헤더 셀의 하단 Y. 기본은 헤더 영역의 바닥이다.
    /// </summary>
    /// <remarks>
    ///   컬럼을 여러 줄로 쌓는 파생은 <b>줄 하나 높이</b>로 끊는다 — 그러지 않으면 위 줄의
    ///   헤더가 아래 줄까지 덮는다.
    /// </remarks>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <param name="AColTop">이 컬럼 헤더의 상단(<see cref="ColumnHeaderTop"/> 결과).</param>
    /// <param name="AColBot">헤더 영역의 바닥.</param>
    /// <returns>이 컬럼 헤더가 끝날 Y.</returns>
    function  ColumnHeaderBottom(ACol, AColTop, AColBot: Integer): Integer; virtual;
    /// <summary>
    ///   좌표가 <b>밴드 영역</b>(컬럼 헤더 위쪽)인지.
    /// </summary>
    /// <remarks>
    ///   주의: 밴드 줄에서 정렬·필터·리사이즈가 걸리면 안 된다 — 그 줄은 컬럼이 아니라 묶음을
    ///   가리킨다. 헤더 판정이 <c>Y &lt; ContentTop</c> 하나뿐이라 밴드 줄까지 컬럼 헤더로
    ///   취급되던 것을 여기서 가른다.
    ///
    ///   <para>밴드에 속하지 않아 헤더가 위까지 올라온 컬럼은 <b>컬럼 헤더로 본다</b> —
    ///   화면에서 그 자리는 실제로 컬럼 헤더다.</para>
    /// </remarks>
    /// <param name="AX">컨트롤 좌표 X.</param>
    /// <param name="AY">컨트롤 좌표 Y.</param>
    function  IsBandAreaPos(AX, AY: Integer): Boolean;

    /// <summary>
    ///   셀의 화면 사각형 (서브클래스 — 드래그 핸들/변경 표시 등에 사용).
    /// </summary>
    function GetCellBoundingRect(ACol, ARow: Integer): TRect;
    /// <summary>
    ///   셀에 적용할 조건부 서식 스타일을 평가합니다.
    /// </summary>
    /// <param name="ACol">평가할 컬럼 인덱스</param>
    /// <param name="ADataRow">데이터 행 인덱스 (MapRow 적용 후)</param>
    /// <param name="ABg">배경색 반환 (clDefault = 미변경)</param>
    /// <param name="AFg">폰트색 반환 (clDefault = 미변경)</param>
    /// <param name="AStyle">폰트 스타일 반환</param>
    /// <returns>하나라도 규칙이 매칭되면 True</returns>
    function  EvalCellStyle(ACol, ADataRow: Integer;
      out ABg, AFg: TColor; out AStyle: TFontStyles): Boolean;
    /// <summary>조건부 서식 규칙만 평가한다 — 셀 지정 서식은 보지 않는다.</summary>
    /// <remarks>
    ///   주의: <see cref="EvalCellStyle"/> 가 이것을 먼저 부르고 그 위에 셀 지정을 덮는다.
    ///   둘을 한 함수에 두면 조건부 규칙이 없을 때의 early-out 이 셀 지정까지 건너뛴다.
    /// </remarks>
    function  EvalRuleStyle(ACol, ADataRow: Integer;
      out ABg, AFg: TColor; out AStyle: TFontStyles): Boolean;
    /// <summary>
    ///   셀에 <b>지정된</b> 서식을 푼다 — 내부 모드의 저장분에 <c>OnGetCellStyle</c> 을 덧씌운다.
    /// </summary>
    function  ResolveCellStyle(ACol, ADataRow: Integer): TGridCellStyle;
    /// <summary>셀이 실제로 쓸 가로 맞춤 — 셀 지정이 없으면 컬럼 값.</summary>
    function  CellAlignment(ACol, ADataRow: Integer): TAlignment;
    /// <summary>
    ///   셀 서식이 하나라도 걸려 있는가 — 아니면 그리기 경로가 조회 비용을 아예 치르지 않는다.
    /// </summary>
    /// <remarks>주의: 이벤트만 걸린 경우도 <b>있는 것</b>이다. 저장분만 보면 가상 모드가 통째로 빠진다.</remarks>
    function  HasAnyCellStyle: Boolean; inline;
    /// <summary>
    ///   화면 (X, Y) 좌표에 있는 행 인덱스 — RowAtY 의 protected 노출.
    /// </summary>
    function GetRowAt(AY: Integer): Integer;
    /// <summary>
    ///   화면 X 좌표에 있는 컬럼 인덱스.
    /// </summary>
    function GetColAt(AX: Integer): Integer;

    function ColLeft(AColIndex: Integer): Integer;
    function ContentTop: Integer;
    /// <summary>실제로 고정되는 행 수 — <c>FixedRows</c> 를 데이터 행 수로 자르고, 그룹 모드면 0.</summary>
    function EffectiveFixedRows: Integer;
    /// <summary>고정 행 띠가 시작하는 Y(머리글·필터 행 바로 아래). 고정 행이 없으면 <c>ContentTop</c> 과 같다.</summary>
    function FixedRowsTop: Integer;
    /// <summary>고정 행 띠의 높이(픽셀). 고정 행이 없으면 0.</summary>
    function FixedRowsHeight: Integer;
    /// <summary>스크롤 영역의 첫 행 — <c>FTopRow</c> 를 고정 행 수 아래로 못 내려가게 한 값.</summary>
    function FirstScrollRow: Integer;
    /// <summary>수동 병합 + 자동 병합의 총 개수. 읽는 쪽은 이것으로 순회한다.</summary>
    function MergeCount: Integer;
    /// <summary>수동 병합을 먼저, 이어서 자동 병합을 돌려준다.</summary>
    function MergeItem(AIndex: Integer): TMergeRange;
    /// <summary>AutoMerge 를 켠 컬럼이 하나라도 있는지.</summary>
    function HasAnyAutoMerge: Boolean;
    /// <summary>같은 자동 병합 묶음에 드는지 — 값이 같고(빈 값 제외), 계층 모드면 왼쪽 열도 같은 묶음.</summary>
    function AutoMergeEqual(ACol, ARow1, ARow2: Integer): Boolean;
    /// <summary><c>ACol</c> 왼쪽에서 가장 가까운, 보이는 자동 병합 컬럼. 없으면 -1.</summary>
    function LeftAutoMergeColumn(ACol: Integer): Integer;
    /// <summary>보이는 행 구간에 대해 자동 병합 범위를 다시 셈한다. Paint 가 부른다.</summary>
    procedure RebuildAutoMerges;
    /// <summary>한 띠(고정 행 띠·스크롤 띠) 안의 보이는 행에 대해 자동 병합 범위를 셈한다.</summary>
    procedure BuildAutoMergeBand(AFirst, ALast: Integer);
    /// <summary>자동 병합 범위만 찾는다(편집 값을 범위 전체에 퍼뜨릴 때).</summary>
    function FindAutoMerge(ACol, ARow: Integer; out AMerge: TMergeRange): Boolean;
    /// <summary><c>OnValidateEdit</c> 를 묻는다. 핸들러가 없으면 True.</summary>
    function DoValidateEdit(ACol, ADataRow: Integer; const AValue: string; out AErrorText: string): Boolean;
    { 열지 않은 셀에 넣을 글을 그 셀의 편집기와 앱의 검증이 받는가. 받지 않으면 까닭이 있다 }
    function AcceptsValue(ACol, ADataRow: Integer; const AValue: string; out AError: string): Boolean;
    { 행이 어떤 상태든 이 셀이 이 값을 받는가 — AcceptsValue 에서 RowWriteError 를 뺀 것 }
    function AcceptsText(ACol, ADataRow: Integer; const AValue: string; out AError: string): Boolean;
    { 읽기 전용이거나 OnCanEdit 가 막아 값과 상관없이 쓸 수 없는 셀 }
    function CellWriteBlocked(ACol, ADataRow: Integer): Boolean;
    { AStopped: 마지막 셀에서 붙여넣기를 멈췄다 }
    function RefusedText(const ACells: TArray<TGridRefusedCell>; AStopped: Boolean): string;
    { 셀마다 한 줄. 많으면 앞의 몇 개와 남은 수 }
    function RefusedList(const ACells: TArray<TGridRefusedCell>; AStopped: Boolean): string;
    { PasteFromClipboard 가 클립보드의 글로 부른다. AAsk: 사용자가 시킨 일이라 물어봐도 된다 }
    function PasteText(const AText: string; AAsk: Boolean = False): Integer;
    { 행이 저장되는 레코드인가. 그러면 여러 행에 쓰는 일은 WriteRows 를 거치고, 모자란 줄도 알린다 }
    function SavesRecords: Boolean; virtual;
    { 레코드가 아직 없는 맨 아래 새 행 }
    function IsAppendRow(ADataRow: Integer): Boolean; virtual;
    { 둘 이상의 행에 닿는 쓰기를 통째로 맡는다. 데이터 그리드는 모두 저장하거나 하나도 바꾸지 않는다.
      False 면 맡지 않았다: 호출한 쪽이 ACells(바뀌는 셀만 남아 있을 수 있다)를 한 셀씩 쓴다. ARefused 는 이미 거절한 셀 }
    function WriteRows(var ACells: TArray<TGridCellWrite>; var ARefused: TArray<TGridRefusedCell>; ADroppedLines: Integer;
      AAsk: Boolean; out AChanged: Integer): Boolean; virtual;
    { ACells 가 둘 이상의 행에 닿고 그 행이 레코드면 WriteRows 에 맡긴다 }
    function WroteRows(var ACells: TArray<TGridCellWrite>; var ARefused: TArray<TGridRefusedCell>; ADroppedLines: Integer;
      AAsk: Boolean; out AChanged: Integer): Boolean;
    /// <summary><c>OnEditCommitted</c> 를 쏜다. 값이 실제로 셀에 들어간 뒤에만 부른다.</summary>
    procedure DoEditCommitted(ACol, ADataRow: Integer; const AOldValue, ANewValue: string);
    /// <summary>거부된 편집기에 포커스를 되돌린다. 재진입은 한 번만.</summary>
    procedure RefocusEditor;
    /// <summary>거부 사유를 편집기 아래에 그린다.</summary>
    procedure PaintEditError;
    /// <summary><c>OnCanCheck</c> 를 묻는다. 핸들러가 없거나 데이터 행이 아니면 True.</summary>
    function  CanCheckRow(ACol, ADataRow: Integer): Boolean;
    function IndicatorOffset: Integer;
    procedure ShowFilterPopup(ACol: Integer; const AScreenPt: TPoint);
    { 스크롤 상태 접근 — 서브클래스(TDataGrid 등)에서 NavBar 수평 스크롤에 사용 }
    function GetScrollLeft: Integer;
    procedure SetScrollLeftValue(AValue: Integer);
    function GetScrollDragging: Boolean;
    procedure SetScrollDragging(AValue: Boolean);
    function GetScrollDragStartX: Integer;
    procedure SetScrollDragStartX(AValue: Integer);
    function GetScrollDragStartLeft: Integer;
    procedure SetScrollDragStartLeft(AValue: Integer);

    property ScrollLeft: Integer read GetScrollLeft write SetScrollLeftValue;
    property ScrollDragging: Boolean read GetScrollDragging write SetScrollDragging;
    property ScrollDragStartX: Integer read GetScrollDragStartX write SetScrollDragStartX;
    property ScrollDragStartLeft: Integer read GetScrollDragStartLeft write SetScrollDragStartLeft;

    function GetTotalColumnsWidth: Integer;
    function GetIndicatorOffset: Integer;
    function GetDataRight: Integer;
    /// <summary>행이 그려지는 자리의 아래 끝(그 아래는 푸터·가로 막대).</summary>
    function DataBottom: Integer;

    procedure CreateParams(var Params: TCreateParams); override;
    procedure DblClick; override;
    procedure DoEnter; override;
    procedure DoExit; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    /// <summary>
    ///   그리드가 키로 하는 일(칸 옮기기·편집 열기·지우기 …). <c>KeyDown</c> 이 <c>OnKeyDown</c> 을 부른 <b>뒤</b>에 온다 — 핸들러가
    ///   <c>Key</c> 를 0 으로 만들었거나 포커스를 옮겼으면 오지 않는다. 파생 그리드의 제 키도 여기에 둔다.
    /// </summary>
    procedure TakeGridKey(var Key: Word; Shift: TShiftState); virtual;
    /// <summary>실수(<c>Double</c>) 필드를 보이는 열인지. 그러면 합계와 표시 서식도 실수로 한다.</summary>
    function IsRealColumn(ACol: Integer): Boolean; virtual;
    { 이 열의 셀을 여는 편집기에 줄 것. 데이터 그리드는 필드의 범위를 더한다 }
    function EditContext(ACol: Integer): TInplaceEditContext; virtual;
    { 지금 이 행에 쓸 수 없는 까닭. 쓸 수 있으면 빈 글. 데이터 그리드는 레코드 하나만 편집한다 }
    function RowWriteError(ADataRow: Integer): string; virtual;
    /// <summary>열이 수나 날짜의 필드를 보이면 그 종류. 그러면 정렬, 필터, 복사, 내보내기는 칸의 글이 아니라 값으로 한다.</summary>
    /// <param name="ACol">열.</param>
    /// <returns><c>gvkText</c>(기본)면 칸의 글이 곧 값이다. 앱이 글을 정하는 열도 그렇다.</returns>
    function ColumnValueKind(ACol: Integer): TGridValueKind; virtual;
    /// <summary>
    ///   칸이 보이는 필드의 값을 읽는다. 합계와 조건 서식은 늘, 정렬, 필터, 복사, 내보내기는
    ///   <see cref="ColumnValueKind"/> 가 <c>gvkText</c> 가 아닐 때 쓴다.
    /// </summary>
    /// <param name="ACol">열.</param>
    /// <param name="ADataRow">데이터 행.</param>
    /// <param name="AValue">읽은 값.</param>
    /// <returns>False 면(기본) 그리드가 칸의 글을 읽는다.</returns>
    function ReadCellValue(ACol, ADataRow: Integer; out AValue: TGridCellValue): Boolean; virtual;
    /// <summary>칸의 글(<c>GetCell</c>)에 이미 입혀진 서식. 데이터 그리드는 필드의 <c>DisplayFormat</c>.</summary>
    /// <param name="ACol">열.</param>
    function ShownFormat(ACol: Integer): string; virtual;
    /// <summary>지금 칸의 글자를 고칠 수 있는가. False 면 편집기를 열지 않는다.</summary>
    function CanEdit: Boolean; virtual;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    function  KeepsFontOffsets: Boolean; override;
    procedure Paint; override;
    procedure Resize; override;

    /// <summary>
    ///   현재 행(Row)을 변경합니다. 서브클래스(예: data-aware 그리드)에서
    ///   행 이동 시 추가 동작(예: 미수정 삽입행 자동 취소)을 넣기 위해 override합니다.
    /// </summary>
    procedure SetRow(AValue: Integer); virtual;

    /// <summary>
    ///   테마 변경 후 호출됩니다. 서브클래스에서 추가 테마 처리 시 override합니다.
    /// </summary>
    /// <summary>
    ///   <c>OnSelectionChanged</c> 를 내는 보호된 가상 디스패처.
    /// </summary>
    /// <remarks>
    ///   주의: <b>선택을 바꾸는 곳이 35군데인데 알리는 곳은 8군데였다.</b> 특히 정렬·필터는
    ///   뷰 좌표가 뒤집히므로 선택을 <b>비우면서도</b> 알리지 않았다 — 그것을 보고
    ///   "선택한 행 삭제" 버튼을 켜고 끄는 앱은 정렬 뒤에도 버튼이 켜진 채 남는다.
    ///   눌러도 아무 일이 없으니 사용자에게는 그리드가 고장난 것으로 보인다.
    ///   <para>발화를 한 곳으로 모아 두면 빠진 자리를 찾기도 쉬워진다.</para>
    /// </remarks>
    procedure DoSelectionChanged; virtual;
    /// <summary>
    ///   맨 위 행이 바뀐 뒤(세로로 굴린 뒤) 불린다. 기본은 하는 일이 없다 — 파생이 재정의한다
    ///   (델파이 격자의 <c>TopLeftChanged</c> 가 여기에 걸린다).
    /// </summary>
    procedure TopRowChanged; virtual;
    /// <summary>
    ///   컬럼이 들어오거나 빠졌을 때 불린다. 컬럼과 나란한 배열을 들고 있는 파생이
    ///   재정의해 그 배열을 함께 맞춘다.
    /// </summary>
    /// <param name="AColumn">대상 컬럼. <c>cnDeleting</c> 이면 아직 컬렉션에 있다.</param>
    /// <param name="AAction">추가인지 삭제인지.</param>
    procedure ColumnNotify(AColumn: TGridColumn; AAction: TCollectionNotification); virtual;
    /// <summary>정렬 키대로 행을 정렬하려는 참이다. 파생이 스스로 정렬했으면 <c>AHandled</c> 를 True 로 한다.</summary>
    /// <param name="AHandled">True 로 하면 기반의 정렬(정렬 맵)을 건너뛴다.</param>
    /// <remarks>
    ///   주의: 머리글 정렬 단추는 <c>SortByColumn</c> 을 거치지 않고 정렬 키를 고친 뒤 정렬을 부른다. 행이 평면이
    ///   아닌 파생(트리)이 <c>SortByColumn</c> 만 재정의해 두면 머리글 클릭에서는 기반의 평면 정렬이 돈다.
    /// </remarks>
    procedure CustomSort(var AHandled: Boolean); virtual;
    /// <summary>열이 지워지려 한다 — 그 열 번호로 묶인 정렬·필터·그룹·셀 값을 정리하고 뒤의 번호를 당긴다.</summary>
    /// <param name="AIndex">지워질 열의 인덱스(아직 컬렉션에 있다).</param>
    procedure ColumnRemoving(AIndex: Integer);
    procedure DoThemeChanged; virtual;

    /// <summary>
    ///   전역 테마 변경 옵저버 — gtDark/gtLight 동기화 후 색상 재적용·재페인트.
    /// </summary>
    procedure ThemeChanged; override;

    /// <summary>
    ///   툴바 등 상단 추가 영역의 높이를 반환합니다.
    /// </summary>
    function GetExtraTopHeight: Integer; virtual;
    /// <summary>찾기 패널 높이(꺼져 있으면 0). 그룹박스 <b>아래</b>에 놓인다.</summary>
    function FindPanelHeight: Integer;
    { ILineSized }
    function HeightForLines(ACount: Integer): Integer;
    function UsualLines: Integer;

    /// <summary>필터 행 높이(꺼져 있으면 0). 헤더 <b>아래</b>에 놓인다.</summary>
    function FilterRowHeight: Integer;
    /// <summary>하단 필터 요약 패널 높이(꺼져 있거나 필터가 없으면 0).</summary>
    function FilterPanelHeight: Integer;
    /// <summary>필터 행을 그립니다(컬럼별 조건 칸 + 깔때기 표시).</summary>
    procedure PaintFilterRow;
    /// <summary>하단 필터 요약 패널을 그립니다(현재 조건 + 지우기).</summary>
    procedure PaintFilterPanel;
    procedure SetShowFooterFunction(AValue: Boolean);
    procedure SetShowFilterRow(AValue: Boolean);
    procedure SetShowFilterPanel(AValue: Boolean);
    /// <summary>필터 행의 <paramref name="ACol"/> 칸에 입력란을 띄웁니다.</summary>
    procedure BeginFilterEdit(ACol: Integer);
    /// <summary>입력 중이던 조건을 확정하고 입력란을 감춥니다.</summary>
    procedure EndFilterEdit(AAccept: Boolean);
    procedure FilterEditKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    /// <summary>입력란이 포커스를 잃으면 조건을 확정합니다(Enter 와 같은 결과).</summary>
    procedure FilterEditExit(ASender: TObject);
    /// <summary>
    ///   입력란 텍스트가 바뀔 때마다 조건을 <b>즉시</b> 반영합니다(입력란은 열어 둔 채).
    /// </summary>
    procedure FilterEditChanged(ASender: TObject);
    /// <summary>지연된 필터 편집 시작(MouseDown 이 끝난 뒤 실행된다).</summary>
    procedure CMGridFilterEdit(var AMsg: TMessage); message CM_SCGRID_FILTEREDIT;
    /// <summary>현재 조건들을 사람이 읽는 한 줄로 만듭니다(하단 패널용).</summary>
    function FilterSummary: string;
    /// <summary>
    ///   컨텍스트 메뉴에 <b>열 선택</b> 서브메뉴(컬럼별 체크 항목)를 붙입니다.
    /// </summary>
    /// <param name="AMenu">항목을 추가할 팝업 메뉴(<c>TPopupMenu</c>).</param>
    procedure AddColumnChooserMenu(AMenu: TObject);
    /// <summary>조건식 하나로 셀 텍스트를 판정합니다.</summary>
    function MatchesFilterExpr(const AText, AValueText, AExpr: string; AColumnType: TColumnType): Boolean;
    /// <summary>
    ///   이 컬럼의 셀에서 <b>강조할 글자</b>. 찾기 검색어가 우선이고, 없으면 필터 행에
    ///   걸린 <b>부분일치 조건</b>을 쓴다. 강조할 것이 없으면 빈 문자열.
    /// </summary>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <returns>강조할 부분 문자열.</returns>
    /// <remarks>
    ///   비교 연산자(<c>&gt;100</c>)나 범위(<c>10..20</c>) 조건은 강조하지 않는다 —
    ///   셀 안에 그 글자가 있는 것이 아니라 값을 견준 결과라서 강조할 자리가 없다.
    /// </remarks>
    function CellHighlightText(ACol: Integer): string;
    /// <summary>새 항목 행을 실제로 표시할 수 있는 상태인지(내부 데이터 + 비그룹).</summary>
    function NewItemRowEnabled: Boolean;
    /// <summary>가장 왼쪽에 보이는 컬럼 인덱스. 보이는 컬럼이 없으면 -1.</summary>
    /// <summary>
    ///   이 컬럼이 <b>화면에 실제로 나오는가</b>. 복사·붙여넣기·내보내기가 이것을 본다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>Columns[i].Visible</c> 과 다르다. 파생이 <b>다른 이유로도</b> 컬럼을 화면에서
    ///   뺄 수 있기 때문이다 — 밴드 그리드는 밴드를 접거나 숨기면 그 안의 컬럼이 사라진다.
    ///   <c>Visible</c> 만 보면 <b>화면에 없는 열이 복사·내보내기에 섞이고</b>, 더 나쁘게는
    ///   <b>붙여넣기가 보이지도 않는 열에 값을 쓴다</b>.
    /// </remarks>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <returns>화면에 나오면 True.</returns>
    function IsColumnDisplayed(ACol: Integer): Boolean; virtual;
    function FirstVisibleColumn: Integer;
    /// <summary>ACol 에서 ADelta(+1/-1) 쪽으로 가장 가까운 <b>보이는</b> 열. 없으면 -1.</summary>
    function DisplayedColFrom(ACol, ADelta: Integer): Integer;
    /// <summary>선택과 앵커를 현재 칸(FCol, FRow) 하나로 맞춘다 — 키보드 이동이 하는 것과 같다.</summary>
    procedure SyncSelectionToCurrent;
    /// <summary>
    ///   지금 행을 끌어 옮길 수 있는 상태인지 — 순서가 <b>의미를 갖는</b> 때만 참이다.
    /// </summary>
    function CanMoveRows: Boolean;
    procedure SetShowNewItemRow(AValue: Boolean);
    /// <summary>찾기 패널을 그립니다(배경·닫기 버튼·일치 개수).</summary>
    procedure PaintFindPanel;
    /// <summary>찾기 입력란을 만들고 패널 안에 배치합니다.</summary>
    procedure UpdateFindEditBounds;
    procedure SetShowFindPanel(AValue: Boolean);
    procedure SetRowPreviewHeight(AValue: Integer);
    procedure SetFindText(const AValue: string);
    /// <summary>입력란 텍스트가 바뀌면 증분 검색을 수행합니다.</summary>
    procedure FindEditChanged(ASender: TObject);
    /// <summary>입력란에서 Enter/Esc/F3 를 처리합니다.</summary>
    procedure FindEditKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    /// <summary>
    ///   <paramref name="AForward"/> 방향으로 다음 일치를 찾아 이동합니다(순환).
    /// </summary>
    function FindStep(AForward: Boolean): Boolean;
    /// <summary>일치 개수와 현재 위치를 다시 계산해 패널 표시 문자열을 갱신합니다.</summary>
    procedure UpdateFindMatchInfo;
    /// <summary>
    ///   내비게이션 바 등 하단 추가 영역의 높이를 반환합니다.
    /// </summary>
    function GetExtraBottomHeight: Integer; virtual;
    /// <summary>
    ///   상단 추가 영역을 그립니다.
    /// </summary>
    procedure DoPaintExtraTop; virtual;
    /// <summary>
    ///   하단 추가 영역을 그립니다.
    /// </summary>
    procedure DoPaintExtraBottom; virtual;
    /// <summary>
    ///   행 선택 강조(<c>smRow</c>)를 <b>행 전체 폭</b>에 칠할지 여부. 기본 True.
    ///   False 를 반환하면 행 배경·행 글자색이 선택색으로 바뀌지 않고,
    ///   <see cref="SelectionCoversColumn"/> 가 True 인 컬럼만 셀 단위로 강조된다.
    ///   <see cref="TTreeList"/> 가 "선택막대를 항목 이름 열에만" 적용하려고 사용한다.
    /// </summary>
    function  SelectionCoversWholeRow: Boolean; virtual;
    /// <summary>
    ///   행 선택 강조를 이 컬럼에도 칠할지 여부. 기본 True(모든 컬럼).
    /// </summary>
    /// <param name="ACol">컬럼 인덱스(0-based).</param>
    function  SelectionCoversColumn(ACol: Integer): Boolean; virtual;
    /// <summary>
    ///   상단/하단 추가 영역의 마우스 다운 처리. True 반환 시 기본 처리 건너뜁니다.
    /// </summary>
    function DoExtraMouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer): Boolean; virtual;
    /// <summary>
    ///   상단/하단 추가 영역의 마우스 이동 처리. True 반환 시 기본 처리 건너뜁니다.
    /// </summary>
    function DoExtraMouseMove(AShift: TShiftState; AX, AY: Integer): Boolean; virtual;
    /// <summary>
    ///   상단/하단 추가 영역의 마우스 업 처리.
    /// </summary>
    procedure DoExtraMouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); virtual;
    /// <summary>
    ///   헤더 컨텍스트 메뉴를 표시합니다.
    /// </summary>
    /// <param name="ACol">
    ///   대상 컬럼 인덱스
    /// </param>
    /// <param name="AScreenPt">
    ///   화면 좌표
    /// </param>
    function  GetImageBitmap(const APath: string): ID2D1Bitmap;
    procedure OpenBlobViewer(ACol, ADataRow: Integer);
    procedure ShowGridContextMenu(ALocation: TGridMenuLocation; ACol, ARow: Integer; const AScreenPt: TPoint);
    function  FillGridMenu(LMenu: TPopupMenu; ALocation: TGridMenuLocation; ACol, ARow: Integer): TObject;
    procedure SetCustomMenuItems(AValue: TGridMenuItems);
    procedure DoHeaderContextMenu(ACol: Integer; const AScreenPt: TPoint); virtual;
    /// <summary>
    ///   데이터 영역 컨텍스트 메뉴를 표시합니다.
    /// </summary>
    /// <param name="ARow">
    ///   대상 행 인덱스
    /// </param>
    /// <param name="AScreenPt">
    ///   화면 좌표
    /// </param>
    procedure DoDataContextMenu(ARow: Integer; const AScreenPt: TPoint); virtual;
    procedure DoFooterContextMenu(ACol: Integer; const AScreenPt: TPoint); virtual;
    /// <summary>
    ///   컬럼의 룩업 목록이 아직 확정되지 않았으면 공급원에서 채운다. 이미 확정됐으면
    ///   아무것도 하지 않는다(핫패스에서 매번 불려도 싸다).
    /// </summary>
    /// <param name="AColumn">대상 컬럼. nil 이면 무시한다.</param>
    procedure EnsureLookupLoaded(AColumn: TGridColumn);
    /// <summary>컬럼의 <c>LookupCursor</c> 를 훑어 <c>LookupList</c> 를 채운다.</summary>
    /// <param name="AColumn">대상 컬럼. 커서와 키 필드가 있어야 한다.</param>
    procedure LoadLookupFromCursor(AColumn: TGridColumn);
  public
    /// <summary><see cref="Vcl.Base.Controls.TControl.KeyHints"/> 참조.</summary>
    procedure KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc); override;
    /// <summary>받겠다고 하는 키. Esc 는 <b>쓸 일이 있을 때만</b>(찾기 판이 열려 있을 때) — 그 밖에는 대화상자의 취소로 간다.
    ///   편집 중의 Esc 는 편집기가 받는다.</summary>
    function WantKeys: TWantKeys; override;
    { 칸 편집기가 스스로 받지 않는 Enter·Esc(날짜, 앱이 등록한 편집기)도 다른 칸처럼 확정·취소다 }
    function TakesChildKey(AFrom: Vcl.Base.Controls.TControl; AKey: Word; AShift: TShiftState): Boolean; override;
    function  HoldsTyped: Boolean; override;
    procedure KeepBackTyped(AOn: Boolean); override;
    procedure DropTyped; override;
    { 편집기의 글이 열 때와 다른가 }
    function  EditorChanged: Boolean;
    { 레코드를 취소했다 — 고치던 칸도 버린다 }
    procedure RecordCancelled;
    { 고치던 칸을 확정한다. False 면 값이 거부되어 편집기가 남았다. }
    function FinishEdit: Boolean; override;
    function TellWayBack(const AHint: string): Boolean; override;
    /// <summary><see cref="Vcl.Base.Controls.TControl.InputUnread"/> 참조.</summary>
    function InputUnread(out AReason: string): Boolean; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   셀 편집 중이면 편집기를 닫습니다. 편집 중이 아니면 아무 일도 하지 않습니다.
    /// </summary>
    /// <param name="AAccept">True 면 입력한 값을 반영하고, False 면 버립니다.</param>
    /// <remarks>
    ///   주의: <b>데이터가 밑에서 바뀌는 쪽</b>이 부르는 길이다. 데이터셋이 닫히거나 레코드
    ///   창이 움직이면 편집기가 가리키던 행은 더 이상 같은 레코드가 아니므로, 그대로 두면
    ///   확인 키 한 번에 <b>엉뚱한 레코드</b>가 고쳐진다. 그때는 <c>AAccept = False</c> 로
    ///   닫는 것이 맞다 — 치던 값을 잃는 편이 남의 행을 덮어쓰는 것보다 낫다.
    /// </remarks>
    procedure CloseEdit(AAccept: Boolean);

    /// <summary>
    ///   셀 편집기가 열려 있는가(델파이 그리드와 같은 이름). True 를 넣으면 현재 셀의 편집기를 열고,
    ///   False 를 넣으면 입력한 값을 반영하고 닫는다(<see cref="CloseEdit"/>(True)).
    /// </summary>
    property EditorMode: Boolean read FEditing write SetEditorMode;

    /// <summary>
    ///   컬럼 너비를 데이터에 맞게 자동 조정합니다.
    /// </summary>
    procedure AutoFitColumn(AColIndex: Integer);
    /// <summary>
    ///   셀 값을 샘플링해 컬럼의 데이터 타입(ctNumber/ctDate/ctBoolean)을 추론합니다.
    ///   이미 ctText 가 아니면 건너뜁니다. DeclType 이 비어있어 좌측정렬되던 컬럼을
    ///   실제 값에 따라 올바른 정렬로 자동 교정합니다.
    /// </summary>
    procedure InferColumnType(AColIndex: Integer);
    /// <summary>
    ///   InferColumnType 과 AutoFitColumn 을 동일한 샘플 행 1회 스캔으로 함께 수행합니다.
    ///   두 메서드를 따로 호출한 것과 결과는 동일하나 행 스캔 횟수가 절반입니다.
    /// </summary>
    procedure InferTypeAndAutoFit(AColIndex: Integer);
    /// <summary>맨 아래에 빈 행을 더합니다(내부 모드 전용).</summary>
    /// <returns>추가된 행의 데이터 인덱스.</returns>
    /// <remarks>
    ///   주의: <b><c>BeginUpdate</c>~<c>EndUpdate</c> 안에서 더한 행은 실행 취소에 쌓이지 않는다</b> — 그 꼴은
    ///   데이터를 채우는 코드라서, 쌓으면 채운 직후의 Ctrl+Z 가 방금 채운 행을 지운다. 묶음 밖에서 더한 행은
    ///   쌓인다. 묶음 안에서도 되돌릴 수 있어야 하면 <see cref="BeginUndoBatch"/> 로 감싼다.
    /// </remarks>
    function AddRow: Integer;
    /// <summary>
    ///   맨 아래에 빈 행을 더하되, 변경 추적 중이면 그 행을 「삽입된 행」으로 기록합니다.
    /// </summary>
    /// <returns>추가된 행의 데이터 인덱스. 가상 모드면 -1.</returns>
    /// <remarks>
    ///   주의: 사용자 조작으로 행을 늘릴 때는 <see cref="AddRow"/> 가 아니라 이것을 쓴다.
    ///   <c>AddRow</c> 는 데이터 적재용이라 추적기에 남기지 않는다 — 편집 추적 중인 그리드에서
    ///   그것으로 늘린 행은 화면에는 보이는데 저장할 때 INSERT 가 빠진다.
    ///   변경 추적(<see cref="EditTracking"/>)이 꺼져 있으면 <c>AddRow</c> 와 같습니다.
    /// </remarks>
    function AddEditableRow: Integer;
    /// <summary>
    ///   한 행 전체 셀을 배열째 설정합니다 (내부 모드 전용).
    ///   셀 단위 SetCell 반복과 동일한 최종 상태를 만들되 가상 setter 호출을 제거합니다.
    /// </summary>
    procedure SetRowCells(ARow: Integer; const AValues: TArray<string>);
    /// <summary>
    ///   BLOB 셀의 바이너리를 설정합니다(ARow=데이터행 인덱스). 셀 표시 문자열은
    ///   '(BLOB n bytes)' 마커로 갱신됩니다. 빈 배열이면 BLOB 을 제거합니다.
    /// </summary>
    procedure SetCellBlob(ACol, ARow: Integer; const AData: TBytes);
    /// <summary>지정 셀의 BLOB 바이너리를 반환합니다(없으면 빈 배열).</summary>
    function  GetCellBlob(ACol, ARow: Integer): TBytes;
    /// <summary>지정 셀에 BLOB 바이너리가 저장되어 있는지 여부.</summary>
    function  HasCellBlob(ACol, ARow: Integer): Boolean;
    /// <summary>마스터 행의 디테일을 펼치거나 접습니다.</summary>
    /// <remarks>
    ///   주의: <b>데이터 행</b>을 넘깁니다. 뷰 행을 넘기면 정렬이 바뀔 때 엉뚱한 행이 펼쳐집니다
    ///   — 화면에서 고른 행이라면 <c>MapRow</c> 를 거치십시오.
    /// </remarks>
    /// <param name="AMasterDataRow">마스터 데이터 행.</param>
    procedure ToggleDetail(AMasterDataRow: Integer);
    /// <summary>
    ///   대량으로 채우는 동안 다시 그리기·배치 재계산을 미룹니다.
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="EndUpdate"/> 와 반드시 짝지으십시오 — 중첩 호출은 세어서 마지막
    ///   <c>EndUpdate</c> 에서 한 번만 갱신합니다.
    /// </remarks>
    procedure BeginUpdate;
    /// <summary>
    ///   특정 행만 다시 그립니다.
    /// </summary>
    procedure InvalidateRow(ARow: Integer);
    /// <summary>
    ///   특정 셀만 다시 그립니다.
    /// </summary>
    procedure InvalidateCell(ACol, ARow: Integer);
    /// <summary>모든 행과 셀 내용을 지웁니다. 컬럼 정의는 남습니다.</summary>
    procedure Clear;
    /// <summary>병합된 셀을 모두 풀어 원래 격자로 되돌립니다.</summary>
    procedure ClearMerges;
    /// <summary>선택 영역(없으면 현재 셀)을 탭 구분 텍스트로 클립보드에 복사합니다.</summary>
    procedure CopyToClipboard;
    /// <summary>
    ///   클립보드의 표 형식 텍스트를 <b>현재 셀부터</b> 붙여넣습니다(Ctrl+V).
    /// </summary>
    /// <returns>실제로 값이 바뀐 셀 수. 0 이면 붙일 것이 없었거나 전부 막혀 있었습니다.</returns>
    /// <remarks>
    ///   탭이 열, 줄바꿈이 행 구분이다 — 엑셀·구글시트에서 복사한 범위가 그대로 들어온다.
    ///   큰따옴표로 감싼 값(탭·줄바꿈이 든 값, 안의 <c>""</c> 는 <c>"</c>)은 풀어서 넣으므로
    ///   엑셀이 여러 줄 셀을 복사한 것도 한 셀로 들어온다.
    ///   <para>편집이 막힌 곳은 <b>건너뛴다</b>(읽기 전용 그리드·컬럼, <c>OnCanEdit</c> 거부,
    ///   표시 전용 에디터). 붙일 자리가 모자라면 <see cref="OnPasteOverflow"/> 에 묻고, 답이
    ///   없으면 <b>있는 만큼만</b> 채운다 — 실수로 붙여넣었을 때 데이터가 불어나는 편이 되돌리기
    ///   어렵다. 늘린 행은 <see cref="AddEditableRow"/> 로 만들어 변경 추적에도 남는다.</para>
    ///   <para>셀 편집기나 <c>OnValidateEdit</c> 가 거절하는 값(범위를 넘는 수, 숫자가 아닌 글)은 넣지 않고 나머지를 마저
    ///   붙인 뒤, 들어가지 못한 셀과 까닭을 예외 하나로 알린다.</para>
    ///   <para>값은 <see cref="EditCellValue"/> 를 거치므로 변경 추적(<see cref="ChangeTracker"/>)에
    ///   기록되고, 늘린 행까지 포함해 실행취소 한 번으로 돌아간다.</para>
    ///   주의: 따옴표로 <b>시작</b>하지만 닫히지 않는 값은 끝까지 한 셀로 읽힌다(엑셀과 같은 규칙).
    ///   <para>데이터 그리드에서 둘 이상의 행에 닿으면 창을 띄우지 않고 <c>OnConfirmSaveRows</c> 에 묻는다. 처리기가 없으면 아무것도
    ///   바꾸지 않고 <see cref="EGridRowsNotSaved"/> 를 낸다. 사용자가 시킨 붙여넣기는 <see cref="EditPaste"/> 로 부른다.</para>
    /// </remarks>
    /// <exception cref="EGridPasteRefused">들어가지 못한 셀이 있을 때. 다른 셀은 이미 들어갔다.</exception>
    /// <exception cref="EGridRowsNotSaved">데이터 그리드에서 여러 행을 저장하지 않았을 때. 바뀐 행은 없다.</exception>
    function  PasteFromClipboard: Integer;
    /// <summary>
    ///   사용자 편집과 같은 경로로 셀 하나에 값을 씁니다 — 편집 가능 여부 확인, 변경 추적,
    ///   실행취소 기록, <c>OnEditCommitted</c> 까지 한 번에 합니다.
    /// </summary>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <param name="ADataRow">주의: <b>데이터 행</b> 인덱스.</param>
    /// <param name="AValue">쓸 값.</param>
    /// <returns>값이 실제로 바뀌었으면 True. 막혔거나 같은 값이면 False.</returns>
    /// <remarks>
    ///   막는 조건: <c>goReadOnly</c>, 컬럼 <c>ReadOnly</c>, 표시 전용 에디터(진행률·버튼·이미지),
    ///   <c>OnCanEdit</c> 거부, 셀 편집기가 받지 않는 값(열의 <c>MinValue</c>·<c>MaxValue</c> 를 넘는 수),
    ///   <c>OnValidateEdit</c> 거부. 여러 셀을 쓸 때는 <see cref="BeginUndoBatch"/> 로 감싸면
    ///   실행취소 한 번에 모두 돌아간다(감싸지 않으면 셀마다 한 걸음).
    ///   주의: <c>Cells[..] :=</c> 는 이 중 아무것도 하지 않는다 — 데이터 적재용이다.
    /// </remarks>
    /// <summary>셀 값을 복사·내보내기로 내보낼 때의 글 — NULL 은 빈 글, 룩업은 명칭.</summary>
    function  CellTransferText(ACol, ADataRow: Integer): string;
    /// <summary>복사할 때의 글 — 수와 날짜의 필드는 서식 없는 값을, 그 밖은 <c>CellTransferText</c>.</summary>
    function  CellCopyText(ACol, ADataRow: Integer): string;
    /// <summary>화면에 보이는 열을 화면 차례로 — 줄, 고정 구역(왼쪽·가운데·오른쪽), 왼쪽부터.</summary>
    function  ColumnsInScreenOrder: TArray<Integer>;
    /// <summary>붙여넣은 글을 셀에 둘 값으로 — 룩업 컬럼은 명칭을 코드로 되돌린다.</summary>
    function  PastedToStored(ACol: Integer; const AText: string): string;
    function  EditCellValue(ACol, ADataRow: Integer; const AValue: string): Boolean; overload;
    /// <summary>같은 일을 하고, 값이 거절되었으면 그 까닭도 준다.</summary>
    /// <param name="AError">편집기의 규칙이나 <c>OnValidateEdit</c> 가 거절한 까닭. 고칠 수 없는 셀이거나 같은 값이면 빈 글.</param>
    function  EditCellValue(ACol, ADataRow: Integer; const AValue: string; out AError: string): Boolean; overload;
    /// <summary>Tab 이나 Shift+Tab 으로 그리드를 떠난다 — 칸 이동이 끝난 자리, 또는 Ctrl 을 함께 눌렀을 때.</summary>
    /// <returns>떠났으면 True. Ctrl 없이 끝에 닿은 것은 폼의 <c>KeyEntry</c> 가 켜져 있을 때만 떠난다.</returns>
    function  LeaveByTab(AShift: TShiftState): Boolean;
    /// <summary>
    ///   칸을 마친 키(Tab, 편집 뒤의 Enter)가 갈 칸. 앱의 <see cref="OnNextCell"/> 에 묻는다.
    /// </summary>
    /// <returns>False 면 갈 칸이 없다 — 나갈 자리였으면 이미 다음 입력 칸으로 나갔다.</returns>
    function  NextCellByKey(AKey: Word; AShift: TShiftState; out ACol, ARow: Integer): Boolean;
    procedure StepByKey(AKey: Word; AShift: TShiftState);
    /// <summary>F4·Alt+↓: 칸을 고치기 시작하고 그 편집기의 목록·달력·팔레트를 펼친다.</summary>
    function  OpenCellByKey: Boolean;
    /// <summary>지금 칸의 편집기가 펼칠 것을 가졌고 칸을 고칠 수 있는가.</summary>
    function  OpensByKey: Boolean;
    // IEditTarget — 툴바·메뉴가 포커스된 컨트롤에 표준 편집을 시킬 때 쓴다.
    /// <summary>복사할 수 있고 편집이 허용될 때 참. 잘라내기는 행 삭제까지 하므로 편집이 막힌 그리드에서는 거짓이다.</summary>
    function  CanCut: Boolean;
    /// <summary>컬럼과 행이 하나라도 있으면 참.</summary>
    function  CanCopy: Boolean;
    /// <summary>편집이 허용되고 클립보드에 유니코드 텍스트가 있을 때 참.</summary>
    function  CanPaste: Boolean;
    /// <summary>편집이 허용되고 선택된 행이 있을 때 참.</summary>
    function  CanDelete: Boolean;
    /// <summary>행이 하나라도 있으면 참.</summary>
    function  CanSelectAll: Boolean;
    /// <summary><see cref="CopyToClipboard"/> 로 복사한 뒤 <see cref="EditDelete"/> 로 선택된 행을 지운다.</summary>
    /// <remarks>주의: 셀 내용이 아니라 <b>선택된 행을 통째로</b> 지운다. 선택된 행이 없으면 복사만 된다.</remarks>
    procedure EditCut;
    /// <summary><see cref="CopyToClipboard"/> 를 부른다.</summary>
    procedure EditCopy;
    /// <summary>사용자가 시킨 붙여넣기(Ctrl+V, 메뉴, 툴바). <see cref="PasteFromClipboard"/> 와 같되, 데이터 그리드에서 여러 행에
    ///   닿으면 저장하기 전에 확인 창으로 묻는다.</summary>
    procedure EditPaste;
    /// <summary>선택된 행을 모두 지운다. 행마다 <c>DeleteRow</c> 를 부르므로 되돌리기에 한 걸음씩 남는다.</summary>
    procedure EditDelete;
    /// <summary><c>SelectAll</c> 을 부른다.</summary>
    procedure EditSelectAll;

    /// <summary>행을 삭제합니다.</summary>
    /// <param name="AIndex">주의: <b>데이터 행</b> 인덱스다(뷰 행이 아니다). 커서 위치를 지우려면
    ///   <see cref="DeleteCurrentRow"/> 를 쓴다.</param>
    procedure DeleteRow(AIndex: Integer);
    /// <summary>
    ///   현재 커서가 놓인 행을 삭제합니다. 정렬·필터가 걸려 있어도 <b>화면에서 보이는 그 행</b>이
    ///   지워집니다.
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="DeleteRow"/> 는 <b>데이터 행</b>을 받고 <see cref="Row"/> 는 <b>뷰 행</b>이라
    ///   둘을 그대로 이으면 정렬·필터 상태에서 엉뚱한 레코드가 지워진다. 그 변환을 여기서 한다.
    /// </remarks>
    /// <returns>지웠으면 True. 유효한 행이 없으면 False.</returns>
    function  DeleteCurrentRow: Boolean;
    /// <summary>
    ///   여러 데이터 행을 한꺼번에 지웁니다. 실행취소 <b>한 번</b>으로 모두 제자리에 돌아옵니다.
    /// </summary>
    /// <param name="ADataRows">주의: <b>데이터 행</b> 인덱스들. 순서·중복·범위 밖 값은 알아서 거릅니다.</param>
    /// <remarks>
    ///   주의: <see cref="DeleteRow"/> 를 반복해 부르면 행마다 실행취소 걸음이 하나씩 생겨, 열 줄을
    ///   지운 뒤 Ctrl+Z 를 열 번 눌러야 한다. 또 작은 인덱스부터 지우면 뒤 인덱스가 당겨져
    ///   엉뚱한 행이 지워진다 — 이 메서드는 큰 것부터 지운다. 가상 모드에서는 아무 일도 하지 않습니다.
    /// </remarks>
    procedure DeleteRows(const ADataRows: TArray<Integer>);
    /// <summary>
    ///   선택된 행들의 데이터 인덱스를 오름차순으로 돌려줍니다.
    /// </summary>
    /// <returns>
    ///   행 선택이 있으면 그 행들, 셀 범위 선택이 있으면 범위가 걸친 행들, 둘 다 없으면 현재 행.
    ///   그룹 머리글처럼 데이터가 없는 행은 뺍니다. 중복은 없습니다.
    /// </returns>
    /// <remarks>
    ///   주의: <see cref="SelectedRow"/> 는 <b>뷰 행</b>이다. 지우기·내보내기처럼 데이터를 다룰 때는
    ///   이 결과를 쓴다 — 정렬·필터 상태에서 뷰 행을 그대로 넘기면 다른 레코드를 건드린다.
    /// </remarks>
    function  SelectedDataRows: TArray<Integer>;
    /// <summary>
    ///   지금 칸에 바로 윗줄의 값을 넣는다 — 사람이 친 것처럼 검증을 거치고 실행취소에 남는다. 치던 글은 그 값으로 바뀐다.
    ///   키에 걸려면 <c>Application.FieldKeys</c> 에 둔다.
    /// </summary>
    /// <returns>들어갔으면 True. 첫 줄이거나 고칠 수 없는 칸이거나 검증이 거부하면 False.</returns>
    function  CopyFromAbove: Boolean;
    /// <summary><see cref="BeginUpdate"/> 로 미뤄 둔 갱신을 수행합니다.</summary>
    procedure EndUpdate;
    /// <summary>지정한 자리에 빈 행을 끼워 넣습니다(내부 모드 전용).</summary>
    /// <param name="AIndex">끼워 넣을 데이터 행 인덱스. 행 수와 같으면 맨 뒤에 붙습니다.</param>
    procedure InsertRow(AIndex: Integer);
    /// <summary>CSV 파일을 읽어 현재 내용을 대체합니다.</summary>
    /// <param name="AFileName">읽을 파일 경로.</param>
    procedure LoadFromFile(const AFileName: string);
    /// <summary>스트림에서 CSV 를 읽어 현재 내용을 대체합니다.</summary>
    /// <param name="AStream">읽을 스트림(현재 위치부터 끝까지).</param>
    procedure LoadFromStream(AStream: TStream);
    /// <summary>
    ///   셀을 병합합니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b><c>ARowSpan</c> 의 뜻이 배치에 따라 다릅니다.</b> 평면 그리드에서는 <b>데이터 행
    ///   수</b>이고, 컬럼을 여러 줄로 쌓는 그리드에서는 <b>한 데이터 행 안의 줄 수</b>입니다 —
    ///   병합은 행을 가로지르지 않고 행 안의 격자에서만 일어납니다.
    /// </remarks>
    /// <param name="ACol">앵커 컬럼.</param>
    /// <param name="ARow">앵커 행.</param>
    /// <param name="AColSpan">가로로 합칠 컬럼 수(1 이상).</param>
    /// <param name="ARowSpan">세로로 합칠 행 수(평면) 또는 줄 수(다중 줄). 1 이상.</param>
    procedure MergeCells(ACol, ARow, AColSpan, ARowSpan: Integer);

    /// <summary>화면(뷰) 행 번호를 <b>데이터 행 번호</b>로 옮깁니다.</summary>
    /// <param name="AVisualRow">화면에 보이는 순서의 행 번호.</param>
    /// <returns>데이터 행 번호. 그룹 머리글·소계처럼 데이터가 없는 행이면 <c>-1</c>.</returns>
    /// <remarks>
    ///   주의: 정렬·필터·그룹이 걸리면 화면 행과 데이터 행이 <b>다르다</b>. 화면에서 고른 행으로
    ///   <c>Cells</c>·<see cref="SetCellStyle"/> 같은 데이터 API 를 부르려면 반드시 이걸 거친다.
    ///   <para>주의: 앱이 부를 수 있도록 <b>public</b> 이다.</para>
    /// </remarks>
    function  MapRow(AVisualRow: Integer): Integer;
    /// <summary>데이터 행 수 — 필터·그룹·새 항목 행과 무관하게 그리드(내부 모드)나 소유자(가상 모드)가 가진 행.</summary>
    /// <returns>내부 모드는 저장된 행 수, 가상 모드는 알려 준 행 수.</returns>
    /// <remarks>
    ///   주의: <see cref="RowCount"/> 는 <b>화면</b> 행 수다 — 필터가 모두 가리면 0, 새 항목 행이 켜져 있으면 빈 표에서도
    ///   1 이다. 「잃을 데이터가 있는가」는 이것으로 묻는다.
    /// </remarks>
    function  DataRowCount: Integer;

    /// <summary>컬럼 번호를 엑셀식 열 글자로 바꿉니다 — <c>0</c>→<c>A</c>, <c>25</c>→<c>Z</c>, <c>26</c>→<c>AA</c>.</summary>
    /// <remarks>
    ///   주의: 엑셀의 열 이름은 26진수가 <b>아니다</b>. 0 에 해당하는 글자가 없어(A 가 1)
    ///   자리를 넘길 때마다 1 을 더 빼야 한다 — 그래서 <c>Z</c> 다음이 <c>AA</c> 다.
    /// </remarks>
    class function ColumnLetter(AIndex: Integer): string; static;
    /// <summary>셀을 엑셀식 주소로 적습니다 — 컬럼 2 · 데이터 행 4 이면 <c>C5</c>.</summary>
    /// <param name="ACol">컬럼 번호(0-based).</param>
    /// <param name="ADataRow">데이터 행 번호(0-based). 화면 행이라면 <see cref="MapRow"/> 를 먼저 거친다.</param>
    /// <remarks>주의: 행 번호는 <b>1부터</b> 적는다(엑셀 관행). 열은 글자라 0-based 여부가 드러나지 않는다.</remarks>
    class function CellReference(ACol, ADataRow: Integer): string; static;

    /// <summary>셀 하나에 직접 서식을 지정합니다(엑셀식 「셀 서식」).</summary>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <param name="ADataRow">데이터 행 인덱스(화면 행이 아니다 — 필요하면 <c>MapRow</c> 로 바꾼다).</param>
    /// <param name="AStyle">지정할 서식. <c>Flags</c> 에 든 항목만 적용된다.</param>
    /// <remarks>
    ///   주의: <b>내부 모드(<c>gdmInternal</c>) 전용</b>이다. 가상 모드는 행을 앱이 들고 있으므로
    ///   <see cref="OnGetCellStyle"/> 로 답한다 — 값(<c>OnGetCellText</c>)과 같은 갈래다.
    ///   가상 모드에서 부르면 아무 일도 하지 않는다.
    ///   <para>서식은 행 객체에 매달리므로 정렬·필터·행 삽입·삭제를 그대로 따라간다.</para>
    /// </remarks>
    procedure SetCellStyle(ACol, ADataRow: Integer; const AStyle: TGridCellStyle);
    /// <summary>셀에 지정된 서식을 읽습니다. 없으면 빈 서식(<c>IsEmpty</c>)을 돌려줍니다.</summary>
    function  GetCellStyle(ACol, ADataRow: Integer): TGridCellStyle;
    /// <summary>셀 하나의 서식 지정을 지웁니다.</summary>
    procedure ClearCellStyle(ACol, ADataRow: Integer);
    /// <summary>그리드 전체의 셀 서식 지정을 지웁니다. 조건부 서식 규칙은 건드리지 않습니다.</summary>
    procedure ClearCellStyles;
    /// <summary>
    ///   <b>지금 선택된 범위</b> 전체에 서식을 지정합니다 — 엑셀에서 범위를 잡고
    ///   서식을 주는 동작에 해당합니다.
    /// </summary>
    /// <param name="AStyle">지정할 서식. <c>Flags</c> 에 든 항목만 적용된다.</param>
    /// <returns>서식을 지정한 셀 수.</returns>
    /// <remarks>불연속 선택(사각형 여러 개)도 그대로 처리한다.</remarks>
    function  SetSelectionStyle(const AStyle: TGridCellStyle): Integer;
    /// <summary><b>지금 선택된 범위</b>의 셀 서식 지정을 지웁니다.</summary>
    /// <returns>지운 셀 수.</returns>
    /// <remarks>
    ///   주의: <see cref="SetSelectionStyle"/> 에 빈 서식을 넘기는 것으로는 지워지지 않는다 —
    ///   그쪽은 <b>지정된 항목만</b> 덮으므로 빈 서식은 아무 일도 하지 않는다.
    /// </remarks>
    function  ClearSelectionStyle: Integer;

    /// <summary>현재 내용을 CSV 파일로 저장합니다.</summary>
    /// <param name="AFileName">저장할 경로.</param>
    procedure SaveToFile(const AFileName: string);
    /// <summary>현재 내용을 CSV 로 스트림에 씁니다.</summary>
    /// <param name="AStream">쓸 스트림.</param>
    procedure SaveToStream(AStream: TStream);
    /// <summary>
    ///   보이는 컬럼만 RFC4180 CSV 형식으로 파일에 내보냅니다. UTF-8 BOM으로 저장합니다 (Excel 한글 호환).
    /// </summary>
    /// <param name="AFileName">저장할 파일 경로</param>
    /// <param name="ADelimiter">필드 구분자 (기본값: 쉼표). 필드에 구분자·따옴표·개행이 포함되면 자동으로 인용부호 처리합니다.</param>
    procedure ExportToCSV(const AFileName: string; ADelimiter: Char = ',');

    /// <summary>내보낼 때 그룹 머리글·소계·합계를 함께 낼지.</summary>
    /// <remarks>
    ///   주의: 기본은 <c>[]</c> — 데이터 행만 낸다. 화면과 같은 모양으로 내보내려면
    ///   <c>[geoGroupHeaders, geoGroupFooters]</c> 를 켠다.
    ///   <para>그룹이 걸려 있지 않으면 앞의 둘은 아무 효과가 없다.
    ///   <c>geoTotals</c> 는 <see cref="TGridColumn.FooterFunction"/> 이 설정된 열이
    ///   있을 때만 값이 채워진다.</para>
    /// </remarks>
    property ExportOptions: TGridExportOptions read FExportOptions write FExportOptions default [];
    /// <summary>
    ///   보이는 컬럼만 HTML 표 형식으로 파일에 내보냅니다. UTF-8로 저장합니다.
    /// </summary>
    /// <param name="AFileName">저장할 파일 경로</param>
    /// <param name="AApplyStyles">True이면 조건부 서식 색상·스타일을 인라인 style 속성으로 적용합니다.</param>
    procedure ExportToHtml(const AFileName: string; AApplyStyles: Boolean = True);
    /// <summary>
    ///   보이는 컬럼만 XLSX 형식으로 파일에 내보냅니다.
    ///   숫자로 변환 가능한 셀은 숫자 셀로, 그 외는 문자열 셀로 기록합니다.
    /// </summary>
    /// <param name="AFileName">저장할 파일 경로</param>
    /// <param name="ASheetName">시트 이름 (기본값: Sheet1)</param>
    /// <exception cref="EExportError">워크북 생성·저장 실패 시 발생</exception>
    procedure ExportToXlsx(const AFileName: string; const ASheetName: string = 'Sheet1');
    /// <summary>이 형식으로 내보낼 수 있는가(IExportTarget).</summary>
    function  CanExport(AFormat: TExportFormat): Boolean;
    /// <summary>파일로 내보낸다(IExportTarget).</summary>
    procedure ExportFile(AFormat: TExportFormat; const AFileName: string);
    /// <summary>xlsx 시트 하나를 읽어 그리드를 <b>통째로 채웁니다</b>(기존 내용은 지워집니다).</summary>
    /// <param name="AFileName">읽을 xlsx 경로.</param>
    /// <param name="ASheetIndex">시트 번호(0 = 첫 시트).</param>
    /// <param name="AFirstRowIsHeader">
    ///   True(기본)면 첫 행을 컬럼 제목으로 쓰고 데이터는 둘째 행부터 채운다.
    ///   False 면 컬럼 제목을 <c>A</c>, <c>B</c>, <c>C</c> … 로 붙이고 첫 행부터 데이터로 본다.
    /// </param>
    /// <returns>채운 데이터 행 수.</returns>
    /// <exception cref="EXlsxImportError">파일·시트를 열 수 없거나 시트가 한도를 넘을 때.</exception>
    /// <remarks>
    ///   주의: <b>내부 모드(<c>gdmInternal</c>) 전용</b>이다. 가상 모드는 데이터를 앱이 들고 있으므로
    ///   그리드가 채울 자리가 없다 — 그때는 <c>TXlsxImport.ReadSheet</c> 를 앱이 직접 부른다.
    ///   <para>엑셀의 병합 칸은 <see cref="MergeCells"/> 로 그대로 옮긴다. 정렬·필터·그룹은
    ///   가져오기 전에 풀어 둔다 — 화면 순서와 데이터 순서가 어긋난 채로 채우면
    ///   엉뚱한 자리에 병합이 생긴다.</para>
    /// </remarks>
    function  ImportFromXlsx(const AFileName: string; ASheetIndex: Integer = 0;
      AFirstRowIsHeader: Boolean = True): Integer;
    /// <summary>
    ///   보이는 컬럼·데이터 행을 FBExport 소스(IExportSource)로 구성합니다.
    ///   TDataExport 로 임의 포맷(csv/tsv/json/xlsx/...)으로 내보낼 수 있습니다.
    ///   그룹 헤더 행은 제외하며, 수와 날짜의 필드는 서식 없는 값을, 그 밖은 표시 텍스트를 줍니다(NULL 은 IsNull 로 판별).
    ///   소스는 그리드를 직접 순회하는 스트리밍 커서이므로 행을 메모리에 적재하지 않습니다 —
    ///   소스 사용(내보내기 완료) 전에 그리드를 해제하거나 데이터를 변경하지 마십시오.
    /// </summary>
    function BuildExportSource: IExportSource;
    /// <summary>
    ///   기본 프린터로 그리드를 인쇄합니다.
    ///   매 페이지 컬럼 헤더를 반복하고 하단에 페이지 번호를 표시합니다.
    /// </summary>
    /// <param name="ATitle">페이지 상단 제목. 빈 문자열이면 생략됩니다.</param>
    /// <remarks>
    ///   공용 인쇄 인프라(<c>Vcl.Printers</c>)를 거친다 — 벡터(XPS) 백엔드가 쓸 수 있으면
    ///   그쪽으로, 아니면 D2D 래스터로 나간다. 화면과 <b>같은 렌더 경로</b>다.
    /// </remarks>
    procedure Print(const ATitle: string = '');

    /// <summary>
    ///   인쇄 미리보기 창을 띄웁니다 — 종이에 나갈 모습을 페이지 단위로 보고 바로 인쇄합니다.
    /// </summary>
    /// <param name="ATitle">페이지 상단 제목. 빈 문자열이면 생략됩니다.</param>
    /// <remarks>
    ///   공용 미리보기 창(<c>Vcl.PrintPreview</c>)을 쓴다 — 미리보기와 인쇄가 같은
    ///   <see cref="PrintPage"/> 를 거치므로 화면과 종이가 어긋나지 않는다.
    /// </remarks>
    procedure PrintPreview(const ATitle: string = '');

    { IPrintable — 공용 인쇄 인프라(Vcl.Printers) 계약. D2D 로 종이에 그린다. }

    /// <summary>
    ///   주어진 지면에 맞춰 인쇄 배치를 계산하고 총 페이지 수를 돌려줍니다(<c>IPrintable</c>).
    /// </summary>
    /// <param name="APage">지면 정보(96DPI 논리 단위).</param>
    /// <returns>총 페이지 수. 보이는 컬럼이나 행이 없으면 0.</returns>
    function  PreparePrint(const APage: TPrintPageInfo): Integer;

    /// <summary>
    ///   계산된 배치로 한 페이지를 캔버스에 그립니다(<c>IPrintable</c>).
    /// </summary>
    /// <param name="ACanvas">그릴 캔버스. 좌표는 96DPI 논리 단위다.</param>
    /// <param name="APage">그릴 페이지 정보.</param>
    /// <remarks>반드시 <see cref="PreparePrint"/> 뒤에 호출된다 — 배치를 다시 계산하지 않는다.</remarks>
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);

    /// <summary>모든 행을 선택합니다. <c>goMultiSelect</c> 가 없으면 아무 일도 하지 않습니다.</summary>
    procedure SelectAll;
    /// <summary>지정한 셀이 속한 병합을 풀어 원래 격자로 되돌립니다.</summary>
    procedure UnmergeCells(ACol, ARow: Integer);

    /// <summary>
    ///   특정 컬럼의 필터를 해제합니다. 그 컬럼의 체크리스트 필터와 빌더 트리의 조건을
    ///   모두 없앱니다(<c>IsColumnFiltered</c> 가 True 를 돌려주는 근거를 전부 지웁니다).
    ///   필터 행에 친 조건식은 화면에 남아 있으므로 건드리지 않습니다.
    ///   지운 것이 있을 때만 필터를 다시 적용하고 <c>OnFilterChanged</c> 를 발생시킵니다.
    /// </summary>
    /// <param name="ACol">해제할 컬럼 인덱스.</param>
    procedure ClearFilter(ACol: Integer);
    /// <summary>컬럼 필터나 필터식이 하나라도 걸려 있는지. 값은 캐시되어 있어 호출이 싸다.</summary>
    function  HasActiveFilters: Boolean;
    /// <summary>
    ///   세 가지 필터를 모두 해제합니다 — 컬럼 체크리스트, 필터 행의 조건식, 빌더 트리.
    ///   필터 행 편집기가 열려 있으면 편집을 취소하고 닫습니다(화면에 남은 글자와 실제
    ///   상태가 어긋나지 않게 하기 위함). 필터를 다시 적용하고 <c>OnFilterChanged</c> 를
    ///   발생시킵니다.
    /// </summary>
    /// <remarks>
    ///   빌더 트리만 남기고 싶으면 이 메서드가 아니라 개별 해제 수단을 쓰십시오 —
    ///   빌더 트리만 지우려면 <c>ClearFilterTree</c> 입니다.
    /// </remarks>
    procedure ClearAllFilters;
    /// <summary>정렬을 모두 풀어 데이터 순서 그대로 보이게 합니다.</summary>
    /// <remarks>
    ///   주의: <c>SortByColumn(-1, soNone)</c> 으로는 풀리지 않는다 — 그쪽은 <b>키를 하나 더하는</b>
    ///   메서드라 컬럼이 없는 정렬 키가 남는다. 필터·그룹에는 각각 <c>ClearAllFilters</c>·
    ///   <c>ClearGrouping</c> 이 있는데 정렬만 없었다.
    /// </remarks>
    procedure ClearSorting;
    /// <summary>
    ///   특정 컬럼의 고유 값 목록을 반환합니다 (정렬됨).
    /// </summary>
    function GetDistinctValues(ACol: Integer): TArray<string>; overload;
    /// <summary>
    ///   특정 컬럼의 고유 값 목록을 반환합니다(정렬됨). <see cref="FilterValueLimit"/> 에
    ///   걸려 잘렸는지 함께 알려 줍니다.
    /// </summary>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <param name="ATruncated">상한에 걸려 <b>일부만</b> 모았으면 True.</param>
    /// <returns>고유 값 목록(오름차순).</returns>
    function GetDistinctValues(ACol: Integer; out ATruncated: Boolean): TArray<string>; overload;
    /// <summary>
    ///   특정 컬럼에 활성 필터가 있는지 반환합니다. 컬럼 체크리스트뿐 아니라 빌더 트리가
    ///   그 컬럼을 보는 조건을 들고 있어도 True 입니다(헤더의 필터 표시가 이 값을 씁니다).
    ///   필터 행의 조건식은 화면에 그대로 보이므로 여기에 포함하지 않습니다.
    /// </summary>
    /// <param name="ACol">확인할 컬럼 인덱스.</param>
    /// <returns>필터가 걸려 있으면 True.</returns>
    function IsColumnFiltered(ACol: Integer): Boolean;
    /// <summary>
    ///   특정 컬럼에 제외할 값 목록으로 필터를 설정합니다.
    /// </summary>
    procedure SetColumnFilter(ACol: Integer; const AExcluded: TArray<string>);

    /// <summary>
    ///   필터 빌더 조건 트리의 루트(항상 그룹). 자식이 없으면 필터가 걸리지 않은 것입니다.
    /// </summary>
    /// <remarks>
    ///   주의: 이 트리는 체크리스트·필터 행과 <b>AND</b> 로 묶입니다 — 셋 중 하나라도 통과하지
    ///   못하면 그 행은 걸러집니다. 트리를 직접 바꾼 뒤에는
    ///   <see cref="ApplyFilters"/> 를 불러 다시 적용하십시오.
    ///   주의: 여기서 얻은 <b>자식 노드 참조는 오래 들고 있지 마십시오</b> —
    ///   <see cref="ShowFilterBuilder"/> · <see cref="LoadFilterTree"/> ·
    ///   <see cref="ClearFilterTree"/> 가 기존 자식을 전부 해제합니다. 루트 자체는 그리드가
    ///   사는 동안 같은 인스턴스로 남습니다.
    /// </remarks>
    property FilterTree: TFilterNode read FFilterTree;
    /// <summary>필터 빌더 트리를 비웁니다. 체크리스트·필터 행은 건드리지 않습니다.</summary>
    procedure ClearFilterTree;
    /// <summary>필터 빌더 트리를 JSON 으로 저장합니다.</summary>
    function  SaveFilterTree: string;
    /// <summary>
    ///   JSON 에서 필터 빌더 트리를 되읽습니다. 형식이 어긋나면 기존 트리를 그대로 두고
    ///   로그만 남깁니다.
    /// </summary>
    /// <param name="AJson">읽을 JSON.</param>
    procedure LoadFilterTree(const AJson: string);
    /// <summary>
    ///   필터 빌더 다이얼로그를 엽니다. 확인을 누르면 트리를 반영하고 필터를 다시 적용합니다.
    /// </summary>
    /// <returns>사용자가 확인을 눌렀으면 True.</returns>
    function  ShowFilterBuilder: Boolean;

    /// <summary>
    ///   편집 가능 행을 삽입합니다 (ChangeTracker에 rsInserted 기록).
    /// </summary>
    procedure InsertEditableRow(AIndex: Integer);
    /// <summary>
    ///   행을 삭제 마킹합니다 (실제 삭제 없이 rsDeleted 표시).
    /// </summary>
    procedure DeleteEditableRow(AIndex: Integer);
    /// <summary>
    ///   삭제 마킹된 행을 복원합니다.
    /// </summary>
    procedure UndeleteRow(AIndex: Integer);
    /// <summary>
    ///   모든 변경을 되돌립니다 (셀 OldValue 복원, 삽입 행 제거).
    /// </summary>
    procedure DiscardAllChanges;

    /// <summary>
    ///   화면 행(visual) → 데이터 행(data) 매핑. 정렬/필터 적용 시 차이가 있음.
    ///   ChangeTracker.GetRowState/IsCellModified 호출 시 변환 필수.
    /// </summary>
    function VisualToDataRow(AVisualRow: Integer): Integer;

    /// <summary>
    ///   지정 셀이 화면에 보이도록 수직·수평 스크롤합니다. 현재 셀(Col/Row)·선택 상태는
    ///   바꾸지 않습니다(스크롤만 수행) — 선택까지 옮기려면 Col/Row 를 설정하십시오.
    ///   범위를 벗어난 좌표는 무시합니다.
    /// </summary>
    /// <param name="ACol">대상 컬럼 인덱스.</param>
    /// <param name="AVisualRow">대상 화면 행(visual) 인덱스.</param>
    procedure MakeCellVisible(ACol, AVisualRow: Integer);

    /// <summary>
    ///   행별 높이 (0이면 DefaultRowHeight 사용). 쓰기는 96DPI 논리값입니다.
    /// </summary>
    /// <remarks>
    ///   주의: 읽기는 <b>화면 px</b>다 — 배율·줄 수·미리보기 밴드까지 더한 실제 높이라 쓴 값과 다르다.
    ///   <c>ActualRowHeight[R] := ActualRowHeight[R]</c> 처럼 되돌려 쓰지 않는다.
    /// </remarks>
    property ActualRowHeight[ARow: Integer]: Integer read GetActualRowHeight write SetActualRowHeight;
    /// <summary>
    ///   셀 텍스트(내부 모드). <c>ARow</c> 는 <b>데이터 행</b>이지 화면 행이 아닙니다.
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="DataMode"/> 가 <c>gdmVirtual</c> 이면 여기에 넣어도 화면에 나오지 않습니다 —
    ///   그 모드는 <see cref="OnGetCellText"/> 로 묻습니다.
    /// </remarks>
    property Cells[ACol, ARow: Integer]: string read GetCell write SetCell;
    /// <summary>컬럼의 바닥글 집계 값(합계·평균 등). 집계가 없는 컬럼은 빈 문자열.</summary>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <remarks>
    ///   숫자는 <c>TryReadNumber</c> 로 읽는다("1,234" 도 1234). 필터를 지난 모든 행이 대상이고, 그룹을 접어도 바뀌지
    ///   않는다. 숫자로 읽지 못한 셀은 빠진다 — 몇 개인지는 <see cref="FooterUnreadCount"/>.
    /// </remarks>
    function  FooterValue(ACol: Integer): string;
    /// <summary>글이 있는데 숫자로 읽지 못해 바닥글 집계(합계·평균·최대·최소)에서 빠진 셀의 수. 빈 셀은 세지 않는다.</summary>
    /// <param name="ACol">컬럼 인덱스.</param>
    function  FooterUnreadCount(ACol: Integer): Integer;
    /// <summary>그리드 밖에 있는 데이터(가상 모드)가 바뀌었음을 알린다 — 캐시해 둔 집계를 버리게 한다.</summary>
    /// <remarks>다시 그리지는 않는다. 화면도 바꾸려면 <c>Invalidate</c> 를 함께 부른다.</remarks>
    procedure NotifyDataChanged;
    /// <summary>
    ///   가상 모드에서도 바닥글 집계와 조건부 서식 통계(데이터 막대·색 눈금·상하위)를 캐시할지. 기본 False.
    /// </summary>
    /// <remarks>
    ///   주의: 가상 모드는 값이 그리드 밖에 있어, 그리드는 값이 언제 바뀌는지 모른다. 그래서 기본은 그릴 때마다
    ///   모든 행을 다시 집계한다(행이 많으면 스크롤·호버마다 전 행을 돈다). 값이 바뀔 때마다
    ///   <see cref="NotifyDataChanged"/> 를 부르는 쪽만 이것을 켠다 — 켜 놓고 알리지 않으면 옛 집계가 남는다.
    /// </remarks>
    property FooterCacheInVirtualMode: Boolean read FFooterCacheInVirtualMode write FFooterCacheInVirtualMode;
    /// <summary>
    ///   셀 변경 추적기. <see cref="EditTracking"/> 이 True 일 때만 만들어집니다(아니면 nil).
    /// </summary>
    property ChangeTracker: TChangeTracker read FChangeTracker;
    /// <summary>현재 셀의 컬럼 인덱스.</summary>
    property Col: Integer read FCol write SetCol;
    /// <summary>
    ///   그리드 색상 묶음. 대입하면 <b>바꾼 멤버만</b> 앱 지정값으로 고정되고, 나머지는
    ///   계속 테마·스타일 시트를 따라갑니다.
    /// </summary>
    /// <remarks>
    ///   주의: 대입 시점의 테마 계산값과 다른 멤버를 '앱이 일부러 바꾼 것' 으로 기억해 테마가
    ///   바뀌어도 유지한다(그러지 않으면 대입한 값이 다음 테마 변경 때 조용히 사라진다). 따라서
    ///   <c>LC := Grid.Colors; LC.Background := clWhite; Grid.Colors := LC;</c> 는
    ///   Background 하나만 고정하고 나머지 21개는 테마를 계속 따른다.
    ///   여러 컨트롤에 한꺼번에 적용할 색은 이 프로퍼티가 아니라 스타일 시트
    ///   (<c>TGrid::header { bg: ... }</c>)를 쓴다.
    ///   주의: getter 가 값을 복사해 돌려주므로 <c>Grid.Colors.Background := clWhite;</c> 는
    ///   <b>컴파일되지 않는다</b>(E2064). 의도한 제약이다 — 필드를 그대로 노출하면 그
    ///   대입이 세터를 거치지 않아 오버라이드로 기록되지 않고 다음 테마 변경 때 조용히
    ///   사라진다. 레코드를 받아 고치고 통째로 되돌려 준다.
    /// </remarks>
    property Colors: TGridColors read GetColors write SetColors;
    /// <summary>
    ///   편집 추적 모드. True이면 ChangeTracker를 생성하고 셀 변경을 추적합니다.
    /// </summary>
    property EditTracking: Boolean read FEditTracking write SetEditTracking;
    /// <summary>
    ///   현재 셀의 행. <b>화면 행</b>(정렬·필터 적용 후) 기준입니다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>Cells[]</c>·<c>DeleteRow</c> 는 <b>데이터 행</b>을 받습니다 — 이 값을 그대로
    ///   넘기면 정렬·필터 상태에서 엉뚱한 레코드를 건드립니다. <c>MapRow</c> 를 거치십시오.
    /// </remarks>
    property Row: Integer read FRow write SetRow;
    /// <summary>데이터 행 수. 대입하면 늘리거나 잘라 냅니다(내부 모드).</summary>
    property RowCount: Integer read GetRowCount write SetRowCount;
    /// <summary>
    ///   선택된 셀 개수 (셀 선택 모드)
    /// </summary>
    property SelectedCellCount: Integer read GetSelectedCellCount;
    /// <summary>
    ///   선택된 셀 좌표 (셀 선택 모드).
    ///   경고: O(N) lookup — 반복 순회 시 GetSelectedCellsSnapshot 사용 권장.
    /// </summary>
    property SelectedCells[AIndex: Integer]: TCellCoord read GetSelectedCell;
    /// <summary>선택을 이루는 사각 범위 수. 전체 선택이어도 보통 1 이다.</summary>
    property SelectedRangeCount: Integer read GetSelectedRangeCount;
    /// <summary>
    ///   선택을 이루는 사각 범위. 범위끼리 겹치지 않으므로 그대로 순회해도 셀이 중복되지 않는다.
    /// </summary>
    property SelectedRanges[AIndex: Integer]: TGridRange read GetSelectedRange;
    /// <summary>선택 전체를 감싸는 최소 사각형. 선택이 없으면 빈 범위.</summary>
    property Selection: TGridRange read GetSelectionBounds;
    /// <summary>기존 선택을 버리고 사각 범위 하나를 선택합니다.</summary>
    /// <param name="ALeft">한쪽 컬럼.</param>
    /// <param name="ATop">한쪽 행(뷰 인덱스).</param>
    /// <param name="ARight">반대쪽 컬럼.</param>
    /// <param name="ABottom">반대쪽 행(뷰 인덱스).</param>
    procedure SelectRange(ALeft, ATop, ARight, ABottom: Integer);
    /// <summary>사각 범위를 기존 선택에 더합니다. 겹치는 부분은 중복되지 않습니다.</summary>
    /// <param name="ALeft">한쪽 컬럼.</param>
    /// <param name="ATop">한쪽 행(뷰 인덱스).</param>
    /// <param name="ARight">반대쪽 컬럼.</param>
    /// <param name="ABottom">반대쪽 행(뷰 인덱스).</param>
    procedure AddSelectedRange(ALeft, ATop, ARight, ABottom: Integer);
    /// <summary>
    ///   선택된 셀 전체를 한 번에 TArray&lt;TCellCoord&gt; 로 반환.
    ///   SelectedCells[i] 를 루프로 읽으면 O(N²) — 이 메서드는 O(N) 보장.
    /// </summary>
    function GetSelectedCellsSnapshot: TArray<TCellCoord>;
    /// <summary>컬럼을 그룹 키로 추가합니다. gdmInternal 전용. 중복 무시.</summary>
    procedure GroupByColumn(AColIndex: Integer);
    /// <summary>그룹 키 컬럼을 해제합니다.</summary>
    procedure UngroupColumn(AColIndex: Integer);
    /// <summary>모든 그룹화를 해제하고 일반 정렬로 복귀합니다.</summary>
    procedure ClearGrouping;
    /// <summary>
    ///   지금 이 그리드에서 <b>그룹화가 가능한가</b>. 그룹 상자 표시·드롭 처리·우클릭
    ///   메뉴·<see cref="LoadLayout"/> 이 모두 이 하나를 본다.
    /// </summary>
    /// <remarks>
    ///   주의: 판정이 흩어져 있어서 <b>가상 모드에서 그룹 상자만 떠 있었다</b> —
    ///   <c>GroupByColumn</c> 은 즉시 나가는데 상자는 <c>DataMode</c> 를 보지 않아,
    ///   "여기로 끌어 놓으세요" 라고 적힌 자리에 컬럼을 놓아도 아무 일도 없었다.
    ///   같은 뿌리로 <c>LoadLayout</c> 의 그룹 복원도 조용히 실패했다.
    ///   <para>가상 모드는 행을 그리드가 소유하지 않아 묶을 대상이 없다 — 못 하는 일에
    ///   자리를 내주지 않는다.</para>
    /// </remarks>
    /// <returns>그룹화를 받을 수 있으면 True.</returns>
    function  CanGroup: Boolean;
    /// <summary><c>TGridAction</c> 이 이 그리드를 대상으로 삼는가. 셀이 그리드의 것이 아닌 파생 클래스는 False.</summary>
    function  TakesGridCommands: Boolean; virtual;
    /// <summary>이 그리드가 툴바와 기본 메뉴에 내놓는 명령 목록을 채운다(<c>ICommandProvider</c>).</summary>
    /// <param name="AList">채울 목록.</param>
    procedure ListCommands(AList: TControlCommands); virtual;
    /// <summary>False — 누른 자리(헤더·본문·요약 줄)에 맞는 메뉴를 스스로 띄운다.</summary>
    function  ShowsDefaultMenu: Boolean;
    /// <summary>마지막으로 누른 자리의 기본 메뉴 항목을 더한다(<c>IDefaultMenu</c>).</summary>
    function  FillDefaultMenu(AMenu: TPopupMenu; const ASpot: TPoint): TObject;
    /// <summary>현재 그룹화 활성 여부 (gdmInternal + FGroupColumns.Count > 0).</summary>
    function  IsGrouped: Boolean;
    /// <summary>
    ///   그 행이 <b>새 항목 입력용 빈 행</b>인지(맨 아래 한 줄). 데이터 행이 아닙니다.
    /// </summary>
    /// <param name="ARow">뷰 행 인덱스.</param>
    /// <returns>새 항목 행이면 True.</returns>
    function  IsNewItemRow(ARow: Integer): Boolean;
    /// <summary>
    ///   행을 <paramref name="AFrom"/> 에서 <paramref name="ATo"/> 위치로 옮깁니다.
    /// </summary>
    /// <param name="AFrom">옮길 행(뷰=데이터 인덱스, 정렬·필터가 없을 때만 유효).</param>
    /// <param name="ATo">놓을 자리.</param>
    /// <returns>실제로 옮겼으면 True.</returns>
    /// <remarks>
    ///   정렬·필터·그룹이 걸려 있으면 화면 순서가 저장 순서와 다르므로 아무 것도 하지 않는다 —
    ///   그 상태에서 옮기면 사용자가 본 위치와 다른 곳에 놓인다.
    /// </remarks>
    function  MoveRow(AFrom, ATo: Integer): Boolean;
    /// <summary>
    ///   현재 행을 위(<c>-1</c>)나 아래(<c>+1</c>)로 한 칸 옮기고 커서가 따라갑니다.
    ///   Alt+↑/↓ 가 부르는 것과 같은 동작입니다.
    /// </summary>
    /// <param name="ADelta">옮길 칸 수. 음수면 위로.</param>
    /// <returns>옮겼으면 True. <c>AllowRowMove</c> 가 꺼져 있거나 정렬·필터·그룹이 걸려 있거나
    ///   끝에 닿았으면 False.</returns>
    /// <remarks>
    ///   주의: 가상 모드에서는 <see cref="OnRowMoveRequest"/> 가 처리해야 옮겨진다 — 그리드가
    ///   행을 소유하지 않아서다. 새 항목 행은 옮기지 않는다.
    /// </remarks>
    function  MoveCurrentRow(ADelta: Integer): Boolean;
    /// <summary>
    ///   <see cref="MoveCurrentRow"/> 가 지금 성공할 수 있는 상태인지 묻습니다. 버튼·메뉴의 활성
    ///   상태를 정할 때 씁니다.
    /// </summary>
    /// <param name="ADelta">옮길 칸 수. 음수면 위로. 0 이면 False.</param>
    /// <returns>현재 행을 그만큼 옮길 수 있으면 True.</returns>
    /// <remarks>
    ///   주의: <c>AllowRowMove</c> 가 꺼져 있으면 늘 False 다 — 행 이동 버튼을 달았는데 눌러도
    ///   아무 일이 없다면 그것부터 본다.
    /// </remarks>
    function  CanMoveCurrentRow(ADelta: Integer): Boolean;

    /// <summary>
    ///   클라이언트 좌표에 있는 셀의 사각형을 돌려줍니다(클라이언트 좌표 기준).
    /// </summary>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <param name="ARow">행 인덱스(화면 순서).</param>
    /// <returns>셀 사각형. 화면 밖이거나 인덱스가 잘못됐으면 빈 사각형.</returns>
    /// <remarks>
    ///   끌어다 놓기에서 <b>놓을 자리 표시선</b>을 앱이 그릴 때 쓴다. 앱이 <c>OnDrawCell</c> 에서
    ///   사각형을 기록해 역산하면 <b>줄 높이가 일정하다는 가정</b>에 기대게 되어 그리드가
    ///   그것을 바꿀 때 조용히 깨진다.
    /// </remarks>
    function  CellRect(ACol, ARow: Integer): TRect;

    /// <summary>
    ///   클라이언트 좌표에 있는 행의 인덱스(화면 순서)를 돌려줍니다.
    /// </summary>
    /// <param name="AX">클라이언트 X. 자료 영역 밖이면 -1 을 돌려줍니다.</param>
    /// <param name="AY">클라이언트 Y.</param>
    /// <returns>행 인덱스. 그 자리에 행이 없으면 -1.</returns>
    /// <remarks>
    ///   주의: <c>AX</c> 를 함께 받는 것은 <b>자료 영역 밖을 걸러 내기</b> 위해서다.
    ///   인디케이터·스크롤바 위에서도 행 번호를 돌려주면 앱이 엉뚱한 자리에 놓는다.
    /// </remarks>
    function  RowAtPos(AX, AY: Integer): Integer;

    /// <summary>모든 그룹을 펼칩니다.</summary>
    procedure ExpandAllGroups;
    /// <summary>모든 그룹을 접습니다.</summary>
    procedure CollapseAllGroups;
    /// <summary>현재 그룹화된 컬럼 수.</summary>
    property GroupedColumnCount: Integer read GetGroupedColumnCount;
    /// <summary><paramref name="AIndex"/> 번째 그룹 키 컬럼의 인덱스. 없으면 -1.</summary>
    /// <param name="AIndex">그룹 키 순번(0 = 가장 바깥 그룹).</param>
    /// <returns>컬럼 인덱스, 범위를 벗어나면 -1.</returns>
    function  GroupedColumn(AIndex: Integer): Integer;

    /// <summary>
    ///   찾기 패널을 열고 입력란에 포커스를 줍니다(Ctrl+F 와 같은 동작).
    /// </summary>
    procedure ShowFind;
    /// <summary>찾기 패널을 닫고 강조를 지웁니다(Esc 와 같은 동작).</summary>
    procedure HideFind;
    /// <summary>
    ///   현재 선택 위치 <b>다음</b>의 일치 셀로 이동합니다. 끝에 닿으면 처음으로 돌아갑니다.
    /// </summary>
    /// <returns>일치를 찾아 이동했으면 True.</returns>
    function  FindNext: Boolean;
    /// <summary>현재 선택 위치 <b>이전</b>의 일치 셀로 이동합니다. 처음에 닿으면 끝으로 돌아갑니다.</summary>
    /// <returns>일치를 찾아 이동했으면 True.</returns>
    function  FindPrevious: Boolean;
    /// <summary>
    ///   셀 텍스트가 현재 <see cref="FindText"/> 와 일치하는지(대소문자 무시 부분일치).
    /// </summary>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <param name="ARow">화면에 보이는 순서의 행(<see cref="Row"/> 와 같은 번호).</param>
    /// <returns>검색어가 비어 있지 않고 셀 텍스트에 포함되면 True.</returns>
    function  IsFindMatch(ACol, ARow: Integer): Boolean;

    /// <summary>
    ///   찾기 검색어. 값을 넣으면 <b>즉시</b> 일치 셀이 강조되고 첫 일치로 이동합니다
    ///   (증분 검색). 빈 문자열이면 강조가 사라집니다.
    /// </summary>
    property FindText: string read FFindText write SetFindText;

    /// <summary>
    ///   컬럼 폭·순서·표시·정렬·그룹 상태를 JSON 한 덩어리로 뽑습니다.
    /// </summary>
    /// <returns>
    ///   <see cref="LoadLayout"/> 에 그대로 되돌려 줄 수 있는 JSON. 설정 파일에 담아 두는 용도입니다.
    /// </returns>
    /// <remarks>
    ///   주의: 파생이 자기 상태를 얹을 수 있게 <c>virtual</c> 이다 — 밴드 그리드는 밴드의
    ///   접힘·순서·고정을 여기에 더한다. 그러지 않으면 컬럼 폭·순서는 돌아오는데
    ///   <b>밴드만 펼쳐진 채</b> 복원돼 더 헷갈린다.
    /// </remarks>
    function  SaveLayout: string; virtual;
    /// <summary>
    ///   <see cref="SaveLayout"/> 이 만든 JSON 을 읽어 컬럼 폭·순서·표시·정렬·그룹을 되돌립니다.
    /// </summary>
    /// <param name="AJson">저장해 둔 배치 JSON. 빈 문자열이면 아무 일도 하지 않습니다.</param>
    /// <remarks>
    ///   JSON 에 없는 컬럼은 <b>건드리지 않는다</b> — 저장 이후 새로 추가된 컬럼이 사라지지 않게
    ///   하기 위해서다. 반대로 JSON 에만 있고 지금은 없는 키는 조용히 무시한다.
    /// </remarks>
    procedure LoadLayout(const AJson: string); virtual;
    /// <summary>
    ///   선택된 행 개수 (행 선택 모드)
    /// </summary>
    property SelectedRowCount: Integer read GetSelectedRowCount;
    /// <summary>
    ///   선택된 행 인덱스 (행 선택 모드)
    /// </summary>
    property SelectedRow[AIndex: Integer]: Integer read GetSelectedRow;
    /// <summary>지정한 표시 행이 선택 집합에 들어 있는지(행 선택 모드).</summary>
    /// <param name="ARow">표시 행 인덱스.</param>
    /// <returns>선택돼 있으면 True.</returns>
    /// <remarks>주의: <see cref="Row"/>(현재 행)와는 다르다 — 현재 행이라고 선택 집합에 들어 있는 것은
    ///   아니다(<c>goMultiSelect</c> 없이 쓰면 집합은 늘 비어 있다).</remarks>
    function  IsRowSelected(ARow: Integer): Boolean;
    /// <summary>
    ///   지정한 표시 행을 선택 집합에 넣거나 뺀다(행 선택 모드).
    /// </summary>
    /// <param name="ARow">표시 행 인덱스. 범위를 벗어나면 아무 일도 하지 않는다.</param>
    /// <param name="AValue">True=선택, False=해제.</param>
    /// <remarks>
    ///   주의: 다시 그리지도, <see cref="OnSelectionChanged"/> 를 내지도 <b>않는다</b> — 여러 행을
    ///   한 번에 세우는 복원 루프에서 매 행마다 화면과 이벤트가 흔들리지 않게 하기 위함이다.
    ///   루프를 마친 뒤 호출측이 <c>Invalidate</c> 를 부른다.
    /// </remarks>
    procedure SetRowSelected(ARow: Integer; AValue: Boolean);
    /// <summary>
    ///   컬럼 인덱스와 정렬 방향으로 정렬합니다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>virtual</c> 인 이유 — <c>TTreeList</c> 는 행 순서를 뒤섞는 <c>FSortMap</c> 을 쓸 수
    ///   없다(가시 행 인덱스가 곧 트리의 평탄화 인덱스다). 트리는 이 메서드를 재정의해
    ///   <b>형제 노드끼리</b> 정렬한다.
    /// </remarks>
    procedure SortByColumn(AColIndex: Integer; AOrder: TSortOrder); virtual;
    /// <summary>
    ///   다중 정렬 단계 목록. 앞에 있는 것이 1순위입니다.
    /// </summary>
    /// <remarks>주의: 목록만 고쳐도 다시 정렬되지 않습니다 — <see cref="SortByColumn"/> 을 쓰십시오.</remarks>
    property SortKeys: TList<TSortKey> read FSortKeys;
    /// <summary>화면 맨 위에 보이는 행(화면 행 기준). 대입하면 그 행으로 스크롤합니다.</summary>
    property TopRow: Integer read FTopRow write SetTopRow;

    /// <summary>필터가 바뀌어 보이는 행 집합이 달라졌을 때 발생합니다.</summary>
    property OnFilterChanged: TNotifyEvent read FOnFilterChanged write FOnFilterChanged;
    /// <summary>
    ///   세로 스크롤이 <b>맨 아래에 닿았을 때</b> 발생합니다. 다음 페이지를 이어 붙이는
    ///   무한 스크롤에 씁니다.
    /// </summary>
    property OnScrollEnd: TNotifyEvent read FOnScrollEnd write FOnScrollEnd;
    /// <summary>화면에 한 번에 보이는 행 수(부분적으로 보이는 행 제외).</summary>
    property VisibleRowCount: Integer read FVisibleRowCount;

    /// <summary>
    ///   교대 행 배경색 간격. N행마다 배경색 변경 (기본 1 = 매 행)
    /// </summary>
    property AlternateRowInterval: Integer read FAlternateRowInterval write FAlternateRowInterval default 1;
    /// <summary>
    ///   줄무늬(<c>goAlternateRows</c>)를 자료 아래 빈 자리까지 이어 그릴지. 기본 True. False 면 자료가 있는 행만
    ///   칠해, 행이 적을 때 빈 행이 더 있는 것처럼 보이지 않습니다.
    /// </summary>
    property AlternateEmptyRows: Boolean read FAlternateEmptyRows write SetAlternateEmptyRows default True;
    /// <summary>
    ///   셀 클릭 시 즉시 편집 모드 진입 (기본: False)
    /// </summary>
    property AutoEdit: Boolean read FAutoEdit write FAutoEdit default False;
    /// <summary>
    ///   데이터 행이 하나도 없을 때 데이터 영역 가운데에 보일 안내문. 비워 두면(기본)
    ///   언어 자원 <c>grid.empty</c>(「표시할 데이터가 없습니다」)를 쓴다.
    /// </summary>
    /// <remarks>
    ///   빈 화면은 「아직 안 불러온 것」과 「불러왔는데 없는 것」을 가르지 못한다 — 이 글자가
    ///   그 둘을 가른다. 조회 중에는 <see cref="Loading"/> 이 이 글자를 가린다.
    ///   <para>새 항목 행이 켜져 있으면 그 줄 아래에 그린다.</para>
    /// </remarks>
    property EmptyText: string read FEmptyText write SetEmptyText;
    /// <summary>데이터가 없을 때 <see cref="EmptyText"/> 를 보일지(기본 True).</summary>
    property ShowEmptyText: Boolean read FShowEmptyText write SetShowEmptyText default True;
    /// <summary>
    ///   True 면 데이터 영역을 반투명하게 덮고 회전 표시와 <see cref="LoadingText"/> 를 보이며
    ///   마우스·키보드 입력을 막습니다. 조회를 시작할 때 켜고 끝나면 끕니다.
    /// </summary>
    /// <remarks>
    ///   주의: 켜는 순간 진행 중이던 셀 편집은 <b>버려진다</b> — 조회 결과가 덮어쓸 값을 확정해
    ///   두면 어느 쪽이 남을지 알 수 없다.
    ///   <para>스크롤바·머리글은 덮지 않는다. 휠 스크롤은 된다.</para>
    ///   <para>워커 스레드에서 조회한다면 이 값은 메인 스레드에서만 바꾼다(<c>TThread.Queue</c>).</para>
    /// </remarks>
    property Loading: Boolean read FLoading write SetLoading default False;
    /// <summary>로딩 오버레이의 글자. 비워 두면 언어 자원 <c>grid.loading</c>(「불러오는 중...」).</summary>
    property LoadingText: string read FLoadingText write SetLoadingText;
    /// <summary>
    ///   True이면 Tab 키가 그리드 밖으로 포커스를 이동합니다. False이면 셀 간 이동.
    /// </summary>
    property TabNavigatesOut: Boolean read FTabNavigatesOut write FTabNavigatesOut default False;
    /// <summary>
    ///   자동 맞춤 최대 너비 (기본값: 500)
    /// </summary>
    property AutoFitMaxWidth: Integer read FAutoFitMaxWidth write FAutoFitMaxWidth default 500;
    /// <summary>자동 맞춤이 글자 폭에 더하는 여백. <b>96DPI 기준 논리값</b>.</summary>
    /// <remarks>주의: 물리 픽셀을 넣지 않는다 — 쓰는 자리에서 현재 배율로 올린다.</remarks>
    property AutoFitPadding: Integer read FAutoFitPadding write FAutoFitPadding default 12;
    /// <summary>컬럼 정의. 폼 디자이너의 컬렉션 편집기에서 편집합니다.</summary>
    property Columns: TGridColumns read FColumns write SetColumns stored IsColumnsStored;
    /// <summary>
    ///   셀 내용을 어디서 가져올지(기본 <c>gdmInternal</c>).
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="OnGetCellText"/> 를 걸어도 이 값이 <c>gdmVirtual</c> 이 아니면
    ///   <b>호출되지 않습니다</b> — 기본값은 내부 배열을 읽으므로 화면이 조용히 빈칸으로 나옵니다.
    /// </remarks>
    property DataMode: TGridDataMode read FDataMode write SetDataMode default gdmInternal;
    /// <summary>컬럼을 새로 만들 때 쓸 기본 너비(96DPI 논리 px, 기본 100).</summary>
    property DefaultColWidth: Integer read FDefaultColWidth write FDefaultColWidth default 100;
    /// <summary>
    ///   고정 컬럼 수. 왼쪽부터 지정 개수만큼 스크롤에 영향받지 않습니다.
    /// </summary>
    property FixedCols: Integer read FFixedCols write SetFixedCols default 0;
    /// <summary>
    ///   오른쪽 끝에 고정할 컬럼 수. 지정 개수만큼 가로 스크롤에 영향받지 않습니다.
    /// </summary>
    /// <remarks>
    ///   합계·상태처럼 <b>항상 보여야 하는 컬럼</b>을 오른쪽에 붙일 때 씁니다.
    ///   좌우 고정 수의 합이 보이는 컬럼 수 이상이면 스크롤할 것이 남지 않으므로
    ///   <b>우측 고정을 무시</b>합니다(좌측이 우선).
    /// </remarks>
    property FixedColsRight: Integer read FFixedColsRight write SetFixedColsRight default 0;
    /// <summary>
    ///   위쪽에 고정할 행 수. 지정 개수만큼 머리글 바로 아래에 붙어 세로 스크롤에 영향받지 않습니다.
    /// </summary>
    /// <remarks>
    ///   Excel 의 「틀 고정」처럼 <b>화면 순서의 첫 N 행</b>이 고정됩니다 — 정렬·필터를 걸면
    ///   그 결과의 첫 N 행이 고정 행이 됩니다(특정 레코드를 못 박는 것이 아닙니다).
    ///   <para>주의: 그룹 모드에서는 무시합니다 — 그룹 머리글이 첫 행이 되어 뜻이 없습니다.
    ///   새 항목 행은 세지 않습니다.</para>
    ///   <para>고정 행이 데이터 영역을 다 차지하면 스크롤 영역이 0 이 되므로, 보이는 행 수보다
    ///   작게 두십시오.</para>
    /// </remarks>
    property FixedRows: Integer read FFixedRows write SetFixedRows default 0;
    /// <summary>컬럼 머리글에 무엇을 적을지. 기본 <c>ghsTitle</c>(제목만).</summary>
    /// <remarks>
    ///   주의: <c>ghsLetter</c>·<c>ghsBoth</c> 는 <b>보이는 순서</b>가 아니라 <b>컬럼 번호</b>로 글자를
    ///   붙인다. 열을 숨기거나 끌어 옮겨도 같은 열은 같은 글자를 지킨다 — 주소가 자리에 따라
    ///   바뀌면 「C열」이라고 말할 수가 없다.
    /// </remarks>
    property HeaderStyle: TGridHeaderStyle read FHeaderStyle write SetHeaderStyle default ghsTitle;
    /// <summary>
    ///   행 높이(96DPI 논리 px, 기본 24). 행별로 달리 주려면 <c>ActualRowHeight[]</c> 를 씁니다.
    /// </summary>
    property DefaultRowHeight: Integer read FDefaultRowHeight write SetDefaultRowHeight default 24;
    /// <summary>푸터 줄 높이(96DPI 논리 px, 기본 24).</summary>
    property FooterHeight: Integer read FFooterHeight write SetFooterHeight default 28;
    /// <summary>머리글 줄 높이(96DPI 논리 px). 기본은 SC 공용 표준 높이입니다.</summary>
    property HeaderHeight: Integer read FHeaderHeight write SetHeaderHeight default HEADER_HEIGHT;
    /// <summary>개별로 그을 가장자리 집합(기본 빈 집합 = 쓰지 않음).</summary>
    /// <remarks>
    ///   주의: <c>goBorder</c> 와 <b>직교</b>한다 — 그쪽은 네 변을 한꺼번에만 그린다.
    ///   한 변씩 고르려면 <c>goBorder</c> 를 끄고 이 집합을 채운다.
    ///   예: 위는 툴바가, 아래는 푸터가 이미 선을 긋는 자리에서 좌우만 두를 때
    ///   <c>BorderEdges := [beLeft, beRight]</c>.
    ///   <para>주의: <c>TBorderedControl.BorderEdges</c> 와 <b>같은 규칙</b>이다 — 그쪽을 쓰던
    ///   눈이 여기서도 그대로 통해야 한다. 이 컨트롤은 그 자손이 아니라서(그래서 <c>Border</c>
    ///   프로퍼티도 없다) 같은 것을 따로 둔다.</para>
    ///   <para>주의: 색은 격자선 색(<c>Colors.GridLine</c>)을 쓴다 — <c>goBorder</c> 의 테두리와
    ///   같은 색이라야 둘을 섞어 써도 한 벌로 보인다.</para>
    /// </remarks>
    property BorderEdges: TBorderEdges read FBorderEdges write SetBorderEdges default [];
    /// <summary>
    ///   인디케이터 설정 (모드, 번호 표시, 폰트, 너비)
    /// </summary>
    property Indicator: TIndicator read FIndicator;
    /// <summary>
    ///   조건부 서식 규칙 목록. 값 기반으로 셀/행 배경·폰트색·굵게·기울임을 지정합니다.
    /// </summary>
    property ConditionalFormats: TGridStyleRules read FStyleRules;
    /// <summary>
    ///   우클릭 시 헤더/본문/푸터에 기본 컨텍스트 메뉴(정렬·그룹화·복사·집계 등)를 표시합니다.
    ///   VCL PopupMenu 가 지정되면 그쪽이 우선합니다. (기본: True)
    /// </summary>
    property DefaultPopupMenus: Boolean read FDefaultPopupMenus write FDefaultPopupMenus default True;
    /// <summary>
    ///   사용자 지정 컨텍스트 메뉴 항목. 각 항목의 Locations(헤더/본문/푸터)에 따라
    ///   기본 메뉴 아래에 추가되어 표시됩니다.
    /// </summary>
    property CustomMenuItems: TGridMenuItems read FCustomMenuItems write SetCustomMenuItems stored IsCustomMenuItemsStored;
    /// <summary>
    ///   그리드 동작·표시 스위치 묶음. 정렬·필터·다중선택·격자선 등을 켜고 끕니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>정렬(<c>goSorting</c>)·필터(<c>goFiltering</c>)는
    ///   기본이 <u>꺼짐</u>이다.</b> 둘 다 <b>사용자가 표를 바꾸는</b> 동작이라 화면을
    ///   만든 쪽이 의도해서 켜야 한다.
    ///   <para>주의: <c>Options</c> 를 <c>.dfm</c> 에 적지 않은 폼은 <b>정렬·필터가 꺼진
    ///   채</b>다. 필요하면 폼에서 명시적으로 켠다.</para>
    ///   <para>왼쪽 인디케이터 칸(<c>goIndicator</c>)은 반대로 기본이 <u>켜짐</u>이다 — 현재 행 표시와 행 고르기가
    ///   거기서 이루어진다. 필요 없는 화면은 <c>Options</c> 에서 뺀다.</para>
    /// </remarks>
    property Options: TGridOptions read FOptions write SetOptions
      default [goColResize, goAlternateRows, goGridLines, goIndicator, goRowPointer];
    /// <summary>
    ///   가로 스크롤바 표시 방식. 기본은 <c>sbsAuto</c> — 스크롤이 필요할 때만 띠 높이를
    ///   예약합니다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>sbsOverlay</c> 는 높이를 차지하지 않는 대신 그 자리의 콘텐츠를 <b>가립니다</b>.
    ///   마지막 행을 편집하면 가로바가 그 위를 덮으므로, 편집 가능한 그리드에는 권하지
    ///   않습니다.
    /// </remarks>
    property HScrollBarStyle: TScrollBarStyle read FHScrollBarStyle write SetHScrollBarStyle default sbsAuto;
    /// <summary>
    ///   세로 스크롤바 표시 방식. 기본은 <c>sbsAuto</c> — 스크롤이 필요할 때만 띠 폭을
    ///   예약합니다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>sbsOverlay</c> 는 폭을 차지하지 않는 대신 그 자리의 콘텐츠를 <b>가립니다</b>.
    ///   오른쪽 끝 열의 값이 바 밑에 들어갑니다.
    /// </remarks>
    property VScrollBarStyle: TScrollBarStyle read FVScrollBarStyle write SetVScrollBarStyle default sbsAuto;
    /// <summary>
    ///   데이터 행의 세로(높이) 리사이즈 허용 여부. False면 행 경계 드래그/커서 비활성. (기본 True)
    /// </summary>
    property RowResizable: Boolean read FRowResizable write FRowResizable default True;
    /// <summary>
    ///   선택 단위 — 셀 하나(기본) 또는 행 전체.
    /// </summary>
    /// <remarks>여러 행을 고르려면 <c>Options</c> 에 <c>goMultiSelect</c> 도 필요합니다.</remarks>
    property SelectionMode: TSelectionMode read FSelectionMode write SetSelectionMode default smCell;
    /// <summary>
    ///   터치 스크린에서 <b>손가락으로 끌어</b> 스크롤할 수 있게 합니다(기본 True).
    /// </summary>
    /// <remarks>
    ///   주의: 끄면 손가락 끌기가 <b>마우스 드래그로 변환</b>되어 셀 범위 선택이 됩니다 —
    ///   그것을 원하는 화면(터치로 범위를 고르는 입력 화면)에서만 끄십시오.
    ///   <para>세로는 행 단위로 움직입니다. 한 행 높이에 못 미치는 이동은 모아 두었다가
    ///   넘는 순간 옮기므로 천천히 끌어도 반응합니다.</para>
    /// </remarks>
    property TouchScroll: Boolean read FTouchScroll write FTouchScroll default True;
    /// <summary>
    ///   각 데이터 행 <b>아래</b>에 붙는 미리보기 밴드의 높이(96DPI 논리 px). <c>0</c>(기본)이면 없음.
    /// </summary>
    /// <remarks>
    ///   긴 설명·비고를 <b>컬럼 폭에 묶이지 않고</b> 행 전체 폭으로 보여 주는 자리입니다
    ///   (DevExpress 의 Preview Section 에 해당). 글자는 <see cref="OnGetRowPreview"/> 가 공급합니다.
    ///   <para>주의: 밴드는 <b>셀이 아닙니다</b> — 셀 사각형·편집기·클릭 판정은 밴드를 뺀 자리만
    ///   차지합니다. 밴드를 눌러도 편집기가 열리지 않습니다.</para>
    ///   <para>그룹 머리글·디테일 행에는 붙지 않습니다.</para>
    /// </remarks>
    property RowPreviewHeight: Integer read FRowPreviewHeight write SetRowPreviewHeight default 0;
    /// <summary>미리보기 밴드에 넣을 글자를 공급합니다. 지정하지 않으면 밴드가 비어 보입니다.</summary>
    property OnGetRowPreview: TGetRowPreviewEvent read FOnGetRowPreview write FOnGetRowPreview;
    /// <summary>
    ///   True 면 그리드가 포커스를 잃었을 때 셀/행 선택 강조를 숨깁니다.
    ///   포커스가 있을 때만 셀 선택기가 보이도록 합니다 (기본 False).
    /// </summary>
    property HideSelection: Boolean read FHideSelection write FHideSelection default False;
    /// <summary>
    ///   NULL 셀 표시 스타일
    /// </summary>
    property NullStyle: TNullStyle read FNullStyle write SetNullStyle default nsHighlight;
    /// <summary>
    ///   푸터 줄을 표시할지. 컬럼의 <c>FooterFunction</c> 집계가 여기에 나옵니다.
    /// </summary>
    property ShowFooter: Boolean read FShowFooter write SetShowFooter default False;
    /// <summary>
    ///   푸터 집계값 왼쪽에 <b>어떤 집계인지</b>(SUM/AVG/CNT/MAX/MIN) 표시할지. 기본 False.
    /// </summary>
    /// <remarks>
    ///   값만 보면 합계인지 평균인지 알 수 없어 넣었지만, 세 글자라도 좁은 숫자 컬럼에서는
    ///   자리를 크게 먹는다 — 그래서 기본은 꺼 두고 필요한 화면에서만 켠다.
    ///   칸이 좁아 값과 겹칠 상황에서는 이 값과 무관하게 생략한다(집계값이 잘리는 쪽이 더 나쁘다).
    /// </remarks>
    property ShowFooterFunction: Boolean read FShowFooterFunction write SetShowFooterFunction default False;
    /// <summary>컬럼 머리글 줄을 표시할지.</summary>
    property ShowHeader: Boolean read FShowHeader write SetShowHeader default True;
    /// <summary>
    ///   그룹화 표시 옵션 그룹(밴드·닫기 버튼·요약·고정 헤더·스크롤바 마커).
    ///   하위 프로퍼티는 TGridGrouping 참조.
    /// </summary>
    property Grouping: TGridGrouping read FGrouping;
    /// <summary>
    ///   찾기 패널 표시 여부. 기본 False — <c>Ctrl+F</c> 로 열리고 <c>Esc</c> 로 닫힙니다.
    /// </summary>
    /// <remarks>
    ///   패널은 그룹박스 바로 아래, 헤더 위에 놓인다. 검색어를 입력하면 일치하는 셀이
    ///   즉시 강조되고(증분 검색) <c>Enter</c>/<c>F3</c> 로 다음, <c>Shift+</c> 조합으로
    ///   이전 일치로 이동한다.
    /// </remarks>
    property ShowFindPanel: Boolean read FShowFindPanel write SetShowFindPanel default False;
    /// <summary>
    ///   찾기 일치 <b>글자</b>의 색. 기본 <c>clRed</c>.
    /// </summary>
    /// <remarks>
    ///   주의: 배경을 반전시키지 않고 글자색만 바꾼다 — 반전은 셀 전체가 물들어 어떤 글자가
    ///   걸렸는지 되레 알아보기 어렵고, 다른 컨트롤(자동완성·검색 제안)의 관례와도 어긋난다.
    /// </remarks>
    property FindHighlightColor: TColor read FFindHighlightColor write FFindHighlightColor default clRed;
    /// <summary>
    ///   인디케이터를 끌어 <b>행 순서를 바꿀</b> 수 있게 할지. 기본 False.
    /// </summary>
    /// <remarks>
    ///   켜면 인디케이터 드래그가 "행 이동"이 된다 — 끄면 기존대로 "행 범위 선택"이다.
    ///   둘은 같은 제스처라 동시에 가질 수 없다.
    ///   <para>정렬·필터·그룹이 걸려 있으면 이 값과 무관하게 이동하지 않는다. 화면 순서가
    ///   저장 순서와 달라, 옮기면 사용자가 본 자리와 다른 곳에 놓이기 때문이다.</para>
    ///   <para>켜면 <b>Alt+↑/↓</b> 로도 현재 행을 한 칸씩 옮긴다(<see cref="MoveCurrentRow"/>).
    ///   마우스 없이 순서를 바꾸는 길이자 스크린리더 사용자의 유일한 길이다.</para>
    /// </remarks>
    property AllowRowMove: Boolean read FAllowRowMove write FAllowRowMove default False;
    /// <summary>
    ///   맨 아래에 <b>새 행 입력 줄</b>을 둘지. 거기에 입력하면 행이 하나 생깁니다.
    /// </summary>
    property ShowNewItemRow: Boolean read FShowNewItemRow write SetShowNewItemRow default False;
    /// <summary>
    ///   머리글 아래에 <b>컬럼별 필터 입력 줄</b>을 둘지. 입력하는 대로 걸러집니다.
    /// </summary>
    property ShowFilterRow: Boolean read FShowFilterRow write SetShowFilterRow default False;
    /// <summary>
    ///   하단에 <b>현재 필터 요약</b> 패널을 표시할지. 기본 False.
    ///   조건이 하나도 없으면 켜져 있어도 자리를 차지하지 않습니다.
    /// </summary>
    property ShowFilterPanel: Boolean read FShowFilterPanel write SetShowFilterPanel default False;
    property TabStop default True;
    /// <summary>
    ///   그리드 자체 명암 테마. 생성 시 전역 테마에 맞춰 초기화됩니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>전역 테마와 다르게 지정하면 인플레이스 편집기의 색은 따라오지 않습니다.</b>
    ///   편집기(텍스트·콤보·스핀·달력·메모)는 다른 SC 컨트롤과 마찬가지로 전역 테마와
    ///   스타일 캐스케이드에서 색을 뽑기 때문에, 그리드에만 있는 이 속성을 알지 못합니다.
    ///   셀은 어두운데 편집을 시작하면 밝은 입력란이 뜨는 식으로 어긋납니다.
    ///
    ///   앱 전체를 한 테마로 쓰면 이 문제는 생기지 않습니다. 화면마다 다른 명암이
    ///   필요하면 이 속성 대신 전역 테마를 바꾸십시오.
    ///   <para>주의: 생성자와 테마 변경이 전역 테마에서 값을 정하므로, 그 값과 같으면 <c>.dfm</c> 에 쓰지 않는다.</para>
    /// </remarks>
    property Theme: TGridTheme read FTheme write SetTheme stored IsThemeStored nodefault;

    /// <summary>
    ///   셀 편집을 시작하기 <b>직전</b>에 발생합니다. <c>AAllow := False</c> 로 막을 수 있습니다.
    /// </summary>
    property OnCanEdit: TCanEditEvent read FOnCanEdit write FOnCanEdit;
    /// <summary>
    ///   Tab 이나 편집을 마친 Enter 로 다음 칸에 가기 직전. <c>ACol</c>, <c>ARow</c> 에 갈 칸이 들어 있고 바꿀 수 있다 —
    ///   자동으로 계산되는 칸을 건너뛰거나, 마지막 열에서 다음 줄의 코드 칸으로 보낸다.
    /// </summary>
    /// <remarks>
    ///   줄 번호는 <c>Row</c> 와 같은 <b>화면 줄</b>이다. 갈 칸이 없으면 -1 이 온다. -1 을 넣으면 그리드를 떠나 다음
    ///   입력 칸으로 간다. 방향키와 마우스로 옮길 때는 나지 않는다.
    /// </remarks>
    property OnNextCell: TNextCellEvent read FOnNextCell write FOnNextCell;
    /// <summary>
    ///   체크 셀을 <b>이 행에서</b> 바꿀 수 있는지 묻습니다. False 로 두면 흐리게 그리고,
    ///   클릭해도 바뀌지 않으며, 머리글 전체 선택에서도 빠집니다.
    /// </summary>
    /// <remarks>
    ///   <see cref="OnCanEdit"/> 와 다릅니다 — 그쪽은 <c>cmEdit</c> 모드의 편집 관문이고, 이쪽은
    ///   <c>cmAlways</c> 를 포함해 <b>체크 자체</b>의 행별 관문입니다. 「마감된 행은 못 고른다」에
    ///   씁니다. 그릴 때마다 행마다 묻으므로 가볍게 답해야 합니다.
    /// </remarks>
    property OnCanCheck: TCanCheckEvent read FOnCanCheck write FOnCanCheck;
    /// <summary>
    ///   <b>사용자가</b> 체크 열의 체크를 바꾼 뒤에 발생합니다 — 칸을 누르거나 Space 로 바꾼 것도, 머리글의 전체 선택도
    ///   <b>한 번</b>입니다.
    /// </summary>
    /// <remarks>
    ///   고른 건수를 보이거나 단추를 켜고 끄는 자리입니다. <see cref="OnEditCommitted"/> 는 바뀐 칸마다 오므로
    ///   전체 선택 한 번에 행 수만큼 불립니다 — 그것을 세어 모을 필요가 없습니다.
    ///   <para>주의: 코드가 바꾼 것(<c>Cells[]</c> 대입, <see cref="TGridColumn.SetCheckedKeys"/> 등)은 알리지 않는다.</para>
    /// </remarks>
    property OnCheckChange: TGridCheckChangeEvent read FOnCheckChange write FOnCheckChange;
    /// <summary>
    ///   ekButton 셀 버튼 클릭 시 발생합니다. 룩업 창을 띄워 값을 고르는 자리입니다.
    /// </summary>
    /// <remarks>
    ///   코드와 명칭처럼 <b>여러 셀을 한 번에</b> 쓰면 <c>BeginUndoBatch</c>/<c>EndUndoBatch</c> 로
    ///   감싸십시오 — 그래야 실행취소 한 번에 함께 되돌아갑니다. <c>ARow</c> 는 화면 행이므로
    ///   <c>Cells[]</c> 에 쓰기 전에 <c>VisualToDataRow</c> 로 데이터 행으로 바꿉니다.
    /// </remarks>
    property OnCellButtonClick: TCellButtonEvent read FOnCellButtonClick write FOnCellButtonClick;
    /// <summary>셀을 눌렀을 때 발생합니다. 컬럼·행 번호가 인자로 넘어옵니다.</summary>
    property OnCellClick: TCellClickEvent read FOnCellClick write FOnCellClick;
    /// <summary>
    ///   셀을 그리기 직전에 발생합니다. 직접 그린 뒤 처리했다고 표시하면 기본 렌더를 건너뜁니다.
    /// </summary>
    property OnDrawCell: TDrawCellEvent read FOnDrawCell write FOnDrawCell;
    /// <summary>왼쪽 인디케이터 칸을 그리기 직전에 발생합니다(직접 그릴 자리).</summary>
    property OnDrawIndicator: TDrawIndicatorEvent read FOnDrawIndicator write FOnDrawIndicator;
    /// <summary>
    ///   <b>가상 모드</b>에서 셀 서식을 묻습니다. 내부 모드에서는 <see cref="SetCellStyle"/> 를
    ///   쓰고 이 이벤트는 필요 없습니다.
    /// </summary>
    /// <remarks>
    ///   주의: 내부 모드에서도 이 이벤트가 걸려 있으면 <b>지정된 서식 위에 덧씌워</b> 불린다 —
    ///   행마다 다른 규칙을 코드로 얹을 수 있게 하려는 것이다. 조건부 서식보다 우선한다.
    /// </remarks>
    property OnGetCellStyle: TGetCellStyleEvent read FOnGetCellStyle write FOnGetCellStyle;
    /// <summary>
    ///   셀 편집이 <b>시작되기 직전</b>에 발생합니다. <c>AHandled := True</c> 로 두면 그리드의
    ///   인플레이스 편집기를 띄우지 않으므로, 대화상자 같은 것으로 직접 편집할 때 씁니다.
    /// </summary>
    /// <remarks>
    ///   주의: 확정 시점의 이벤트가 <b>아닙니다</b> — 새 값은 넘어오지 않습니다. 확정 전 검증은 <see cref="OnValidateEdit"/>, 확정 후 처리는
    ///   <see cref="OnEditCommitted"/> 입니다.
    /// </remarks>
    property OnEdit: TEditEvent read FOnEdit write FOnEdit;
    /// <summary>
    ///   값이 셀에 들어간 <b>직후</b> 발생합니다. 저장·재계산·다른 셀 갱신을 거는 자리입니다.
    /// </summary>
    /// <remarks>
    ///   인플레이스 편집 확정, 체크 토글, Delete·Ctrl+0, 붙여넣기(셀마다), 이미지 경로 선택,
    ///   BLOB 뷰어 편집, 자동 병합 전파(행마다)에서 발생합니다. <c>Cells[]</c> 직접 대입과
    ///   실행취소·다시하기에서는 발생하지 않습니다 — 그것은 사용자의 편집이 아닙니다.
    ///   <para>가상 모드에서는 <see cref="OnSetCellText"/> 가 값을 <b>돌려받는</b> 자리이고,
    ///   이 이벤트는 그 뒤에 <b>알리는</b> 자리입니다.</para>
    ///   <para>여러 필드를 한 번에 쓰는 룩업(코드+명칭)은 핸들러 안에서 <c>BeginUndoBatch</c>/
    ///   <c>EndUndoBatch</c> 로 감싸 <c>Cells[]</c> 에 쓰면 실행취소 한 번으로 묶입니다.</para>
    /// </remarks>
    property OnEditCommitted: TEditCommittedEvent read FOnEditCommitted write FOnEditCommitted;
    /// <summary>
    ///   편집기 값을 셀에 쓰기 <b>직전</b> 발생합니다. <c>AAccept := False</c> 로 두면 값을 버리지
    ///   않고 <b>편집기를 열어 둔 채</b> <c>AErrorText</c> 를 그 아래에 보입니다.
    /// </summary>
    /// <remarks>
    ///   「수량은 재고를 넘을 수 없다」 같은 업무 규칙을 거는 자리입니다. 거부하면 Enter·Tab·
    ///   화살표·마우스 클릭으로 다른 칸에 갈 수 없고, 값을 고치거나 Esc 로 취소해야 합니다.
    ///   <para>주의: 붙여넣기·체크 토글에는 묻지 않습니다 — 셀 단위로 막으려면 <see cref="OnCanEdit"/>.</para>
    ///   <para>컨트롤이 파괴되는 중이면 묻지 않고 버립니다 — 닫히는 창을 막을 수는 없습니다.</para>
    /// </remarks>
    property OnValidateEdit: TValidateEditEvent read FOnValidateEdit write FOnValidateEdit;
    /// <summary>
    ///   선택 우하단 채우기 핸들을 끌어 놓았을 때 발생합니다. 값 채우기는 앱이 수행합니다.
    ///   이 이벤트를 연결해야 핸들이 표시됩니다.
    /// </summary>
    property OnFillRange: TGridFillRangeEvent read FOnFillRange write FOnFillRange;
    /// <summary>디테일 컬럼. 마스터와 구성이 다른 것이 정상이라 따로 둡니다.</summary>
    property DetailColumns: TGridColumns read FDetailColumns write SetDetailColumns stored IsDetailColumnsStored;
    /// <summary>디테일 행을 왼쪽으로 들여쓸 폭(96DPI 논리값). 기본 24.</summary>
    property DetailIndent: Integer read FDetailIndent write SetDetailIndent default 24;
    /// <summary>디테일 행 높이(96DPI 논리값). 0 이면 마스터 행 높이를 씁니다.</summary>
    property DetailRowHeight: Integer read FDetailRowHeight write SetDetailRowHeight default 0;
    /// <summary>디테일 컬럼 제목 줄을 표시할지. 기본 True.</summary>
    property ShowDetailHeader: Boolean read FShowDetailHeader write SetShowDetailHeader default True;
    /// <summary>
    ///   마스터 행에 딸린 디테일 행 수를 묻습니다. 이 이벤트를 연결해야 마스터-디테일이
    ///   켜집니다.
    /// </summary>
    property OnGetDetailCount: TGridDetailCountEvent read FOnGetDetailCount
      write SetOnGetDetailCount;
    /// <summary>디테일 셀의 표시 텍스트를 묻습니다.</summary>
    property OnGetDetailText: TGridDetailTextEvent read FOnGetDetailText write FOnGetDetailText;
    /// <summary>
    ///   룩업 목록을 앱이 직접 채웁니다. 컬럼의 <c>LookupList</c> 가 비어 있고,
    ///   <c>LookupCursor</c> 가 없거나 <c>LookupKeyField</c> 가 비어 있을 때 호출됩니다.
    /// </summary>
    property OnGetLookupValues: TGridLookupEvent read FOnGetLookupValues write FOnGetLookupValues;
    /// <summary>
    ///   그 컬럼의 룩업 캐시를 비웁니다. 다음에 필요할 때 공급원에서 다시 읽습니다.
    /// </summary>
    /// <param name="ACol">컬럼 인덱스. 범위 밖이면 무시합니다.</param>
    /// <remarks>앱이 직접 채운 목록은 지우지 않습니다 — 공급원 판정만 다시 합니다.</remarks>
    procedure RefreshLookup(ACol: Integer);
    /// <summary>모든 컬럼의 룩업 캐시를 비웁니다.</summary>
    procedure RefreshAllLookups;
    /// <summary>
    ///   실행취소를 기록할지 여부. 내부 데이터 모드(<c>gdmInternal</c>)에서만 동작합니다.
    /// </summary>
    /// <remarks>
    ///   가상 모드는 데이터를 앱이 들고 있어 그리드가 되돌릴 수 없습니다.
    ///   data-aware 파생은 데이터셋 자체의 편집 수명주기가 있으므로 그쪽을 쓰십시오.
    /// </remarks>
    property UndoEnabled: Boolean read FUndoEnabled write FUndoEnabled default True;
    /// <summary>되돌릴 것이 남아 있는지.</summary>
    /// <returns>실행취소가 가능하면 True.</returns>
    function CanUndo: Boolean;
    /// <summary>다시할 것이 남아 있는지.</summary>
    /// <returns>다시하기가 가능하면 True.</returns>
    function CanRedo: Boolean;
    /// <summary>가장 최근 조작을 되돌립니다. Ctrl+Z 와 같습니다.</summary>
    /// <returns>되돌렸으면 True.</returns>
    function Undo: Boolean;
    /// <summary>되돌린 조작을 다시 적용합니다. Ctrl+Y 와 같습니다.</summary>
    /// <returns>다시했으면 True.</returns>
    function Redo: Boolean;
    /// <summary><see cref="Undo"/> 를 부른다(<c>IUndoTarget</c>).</summary>
    procedure EditUndo;
    /// <summary><see cref="Redo"/> 를 부른다(<c>IUndoTarget</c>).</summary>
    procedure EditRedo;
    /// <summary>실행취소·다시하기 기록을 모두 지웁니다.</summary>
    procedure ClearUndo;
    /// <summary>
    ///   실행취소 묶음을 엽니다. 닫을 때까지의 셀 변경이 <b>한 번에</b> 되돌아갑니다.
    /// </summary>
    /// <remarks>
    ///   주의: 반드시 <c>try..finally</c> 로 <c>EndUndoBatch</c> 와 짝을 맞추십시오. 중첩해도
    ///   안전하며, 가장 바깥 짝이 닫힐 때 한 묶음으로 쌓입니다.
    ///   묶음을 열지 않고 <c>Cells</c> 에 쓴 값은 기록되지 않습니다 — 데이터 적재를
    ///   실행취소 기록으로 채우지 않으려는 것입니다.
    /// </remarks>
    procedure BeginUndoBatch;
    /// <summary>실행취소 묶음을 닫고 쌓습니다. 담긴 변경이 없으면 아무것도 쌓지 않습니다.</summary>
    procedure EndUndoBatch;
    /// <summary>
    ///   셀 힌트 텍스트 커스터마이즈. ShowCellHint가 켜진 컬럼에서 호출됩니다.
    /// </summary>
    property OnGetCellHint: TGetCellTextEvent read FOnGetCellHint write FOnGetCellHint;
    /// <summary>
    ///   가상 모드에서 셀 텍스트를 <b>묻는</b> 콜백.
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="DataMode"/> 가 <c>gdmVirtual</c> 일 때만 호출됩니다 — 기본
    ///   <c>gdmInternal</c> 로 두면 이 핸들러는 영영 불리지 않고 화면이 빈칸으로 나옵니다.
    ///   주의: 그릴 때마다 불리므로 <b>빠르게</b> 반환하십시오.
    /// </remarks>
    property OnGetCellText: TGetCellTextEvent read FOnGetCellText write FOnGetCellText;
    /// <summary>컬럼 머리글을 눌렀을 때 발생합니다(정렬 처리보다 먼저).</summary>
    property OnHeaderClick: THeaderClickEvent read FOnHeaderClick write FOnHeaderClick;
    /// <summary>
    ///   헤더 우클릭 — 핸들러가 처리하면 AHandled := True 로 설정 (기본 컨텍스트 메뉴 차단).
    /// </summary>
    property OnHeaderRightClick: THeaderRightClickEvent read FOnHeaderRightClick write FOnHeaderRightClick;
    /// <summary>현재 셀이나 선택 행 집합이 바뀔 때 발생합니다.</summary>
    property OnSelectionChanged: TNotifyEvent read FOnSelectionChanged write FOnSelectionChanged;
    /// <summary>
    ///   가상 모드에서 편집한 값을 <b>돌려주는</b> 콜백. 저장은 호출측 책임입니다.
    /// </summary>
    property OnSetCellText: TSetCellTextEvent read FOnSetCellText write FOnSetCellText;
    /// <summary>
    ///   행 높이를 묻는 콜백. 지정하지 않으면 <see cref="DefaultRowHeight"/> 를 씁니다.
    ///   받는 높이와 돌려줄 높이는 <b>화면 px</b>(이미 배율에 올라간 값)입니다.
    /// </summary>
    property OnGetRowHeight: TGetRowHeightEvent read FOnGetRowHeight write FOnGetRowHeight;
    /// <summary>
    ///   필터 드롭다운이 모을 <b>고유 값의 최대 개수</b>. 기본 1000. 0 이면 무제한.
    /// </summary>
    /// <remarks>
    ///   주의: 상한이 없으면 필터 화살표를 누를 때 <b>전 행을 훑는다</b>. 가상
    ///   모드면 앱 콜백이 행 수만큼 불려 큰 데이터에서는 그대로 정지한다.
    ///   <para>넘치면 목록을 자르고 검색 안내를 바꿔 <b>잘렸다는 사실을 알린다</b> —
    ///   말없이 자르면 사용자는 없는 값을 찾다가 필터가 고장났다고 여긴다.</para>
    ///   <para>고유 값이 애초에 많은 열(주문번호 등)은 <see cref="OnGetFilterValues"/>
    ///   로 앱이 공급하는 편이 맞다.</para>
    /// </remarks>
    property FilterValueLimit: Integer read FFilterValueLimit write FFilterValueLimit default 1000;
    /// <summary>필터 드롭다운 값 목록을 앱이 공급합니다. <c>AHandled</c> 를 세우면 그리드는 모으지 않습니다.</summary>
    property OnGetFilterValues: TGridFilterValuesEvent read FOnGetFilterValues write FOnGetFilterValues;
    /// <summary>붙여넣기가 행이 모자라 잘렸을 때 발생합니다. 처리하지 않으면 경고를 로그에 남깁니다.</summary>
    property OnPasteOverflow: TGridPasteOverflowEvent read FOnPasteOverflow write FOnPasteOverflow;
    /// <summary>
    ///   가상 모드에서 행을 끌어 옮길 때, <b>대신 옮겨 달라</b>고 요청합니다.
    /// </summary>
    /// <remarks>
    ///   주의: 이 이벤트를 붙여야 가상 모드(<c>gdmVirtual</c>)에서 <c>AllowRowMove</c> 가
    ///   뜻을 갖는다. 안 붙이면 그리드가 옮길 방법이 없어 끌기 자체가 시작되지 않는다.
    ///   내부 모드(<c>gdmInternal</c>)에서는 그리드가 직접 옮기므로 불리지 않는다.
    /// </remarks>
    property OnRowMoveRequest: TGridRowMoveRequestEvent
      read FOnRowMoveRequest write FOnRowMoveRequest;
    /// <summary>
    ///   정렬을 통째로 앱에 맡깁니다. 서버가 이미 정렬해 주는 구조에서 씁니다.
    /// </summary>
    /// <remarks>
    ///   주의: 이 핸들러가 <c>AHandled</c> 를 세우면 <see cref="OnSortCompare"/> 는
    ///   <b>불리지 않는다</b> — 그리드가 비교 자체를 하지 않기 때문이다.
    /// </remarks>
    property OnSortRows: TGridSortRowsEvent read FOnSortRows write FOnSortRows;
    /// <summary>
    ///   정렬 비교를 직접 하고 싶을 때 지정합니다. 처리했다고 표시하면 기본 비교를 건너뜁니다.
    /// </summary>
    property OnSortCompare: TSortCompareEvent read FOnSortCompare write FOnSortCompare;
  published
    { 상속 프로퍼티 재노출 — public 이 아니라 published 여야 오브젝트 인스펙터에 보이고
      .dfm 에 저장된다. }
    property Align;
    property Anchors;
    property Font;
    property ParentFont;
    property PopupMenu;
    property TabOrder;
    property OnClick;
    property OnDblClick;
    property OnKeyDown;
    property OnKeyPress;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    { 델파이 모양의 휠 이벤트 — 올리지 않으면 폼 파일이 바닥(TControl)의 OnMouseWheel 을 찾는다.
      OnMouseWheel 이 처리하지 않은 한 칸마다 OnMouseWheelDown·OnMouseWheelUp 이 오고, 거기서도 처리하지 않으면 굴린다. }
    property OnMouseWheel;
    property OnMouseWheelDown;
    property OnMouseWheelUp;
  end;

  /// <summary>
  ///   팔레트에 올라가는 데이터 그리드. <see cref="TCustomGrid"/> 의 기능을 그대로 쓰고
  ///   프로퍼티를 디자이너에 노출합니다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TGrid = class(TCustomGrid, IAccessibleControl, IAccessibleEditable,
    IAccessibleGrid, IAccessibleScroll, IAccessibleMultiSelect,
    IAccessibleSelectionEdit, IAccessibleFocus, IAccessibleSelectionState)
  protected
    /// <summary>지정 셀의 UIA 요소 하나를 만든다.</summary>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <param name="AVisualRow">가시(정렬·필터 적용) 행 인덱스.</param>
    /// <param name="ASelected">선택 상태. 호출자가 정한다.</param>
    /// <returns>채워진 요소.</returns>
    /// <remarks>
    ///   주의: 셀 요소 구성은 여기 한 곳이다. <c>UIAElements</c>(가시 범위)와
    ///   <c>UIASelectedElements</c>(스크롤 밖 선택 포함)가 같은 모양을 내야 하는데,
    ///   두 벌이면 한쪽만 고쳐져 자동화가 보는 셀과 화면이 갈라진다.
    /// </remarks>
    function  BuildCellElement(ACol, AVisualRow: Integer; ASelected: Boolean): TUIAElement;

    { IAccessibleSelectionState — 선택 셀은 스크롤 밖이어도 보고한다. }
    function  UIASelectedElements: TUIAElements;
    /// <summary>UIA 요소 Id → (가시행, 컬럼) 역산. 헤더 요소 Id 는 False. 유효하지 않으면 False.</summary>
    function  UIADecodeId(const AId: Integer; out ARow, ACol: Integer): Boolean;
    /// <summary>UIA 요소 Id 가 컬럼 헤더 아이템이면 컬럼 인덱스를 반환한다(헤더 컨테이너는 False).</summary>
    function  UIADecodeHeaderId(const AId: Integer; out ACol: Integer): Boolean;
    /// <summary>UIA AutomationId 의 그리드 이름(컴포넌트 Name, 없으면 grid).</summary>
    function  UIAGridKey: string;
    /// <summary>UIA AutomationId 의 열 키(DataField, 없으면 c+순번).</summary>
    function  UIAColumnKey(ACol: Integer): string;
    /// <summary>지정 컬럼 헤더를 클릭한 것처럼 정렬을 순환 전환한다(없음→오름차순→내림차순→없음).</summary>
    procedure UIAHeaderSort(const ACol: Integer);
    /// <summary>지정 (가시행, 컬럼) 셀이 편집 가능한지(그리드/컬럼 읽기전용·BLOB·그룹행 판정). DB 파생이 확장한다.</summary>
    function  UIACellEditable(const ARow, ACol: Integer): Boolean; virtual;

    // IAccessibleEditable — 셀 값 쓰기(ValuePattern.SetValue).
    procedure UIAElementSetValue(const AId: Integer; const AValue: string);

    // IAccessibleMultiSelect / IAccessibleSelectionEdit — Selection 패턴(다중 선택).
    function  UIACanSelectMultiple: Boolean;
    function  UIAElementAddToSelection(const AId: Integer): Boolean;
    function  UIAElementRemoveFromSelection(const AId: Integer): Boolean;

    // IAccessibleFocus — 셀 단위 키보드 포커스.
    procedure UIAElementSetFocus(const AId: Integer);
    /// <summary>선택 집합은 그대로 두고 현재 셀만 지정 Id 의 (가시행, 컬럼)으로 옮긴다.</summary>
    /// <param name="AId">대상 셀 요소 Id.</param>
    procedure UIAMoveCurrentCell(const AId: Integer);

    // IAccessibleGrid — IGridProvider 의 총 행/열 수 + 화면 밖 셀 실체화.
    function  UIAGridRowCount: Integer;
    function  UIAGridColumnCount: Integer;
    procedure UIAGridScrollCellIntoView(const ARow, ACol: Integer);

    // IAccessibleScroll — Scroll/ScrollItem 패턴.
    function  UIAScrollInfo: TUIAScrollInfo;
    procedure UIAScroll(const AHorz, AVert: TUIAScrollAmount);
    procedure UIAScrollToPercent(const AHorzPercent, AVertPercent: Double);
    procedure UIAElementScrollIntoView(const AId: Integer);

    // IAccessibleControl — UIA 복합(그리드 FragmentRoot + 셀 프래그먼트) 노출.
    // 트리 파생(TTreeList)이 역할·요소 스냅샷·확장 동작을 확장할 수 있도록 일부를 virtual 로 노출한다.
    function  UIARole: TUIARole; virtual;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements; virtual;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean); virtual;
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
  published
    property Align;
    property AlternateRowInterval;
    property AlternateEmptyRows;
    property AutoFitMaxWidth;
    property AutoFitPadding;
    property Anchors;
    property Columns;
    property EmptyText;
    property ShowEmptyText;
    property DataMode;
    property DefaultColWidth;
    property DefaultRowHeight;
    property FixedCols;
    property FixedRows;
    property HeaderStyle;
    property Font;
    property FooterHeight;
    property HeaderHeight;
    property BorderEdges;
    property Indicator;
    property NullStyle;
    property Options;
    property HScrollBarStyle;
    property VScrollBarStyle;
    property ParentFont;
    property PopupMenu;
    property SelectionMode;
    property ShowFooter;
    property ShowHeader;
    property Grouping;
    property DefaultPopupMenus;
    property CustomMenuItems;
    property TabOrder;
    property TabStop;
    property Theme;
    property ConditionalFormats;
    /// <summary>디테일 컬럼. 디자이너의 컬렉션 편집기에서 짠다.</summary>
    property DetailColumns;
    /// <summary>생성자가 셀 힌트를 켜 둔다 — 그 값이면 <c>.dfm</c> 에 쓰지 않는다.</summary>
    property ParentShowHint default False;
    /// <summary>잘린 셀 글자를 힌트로 보일지. 기본 True.</summary>
    property ShowHint default True;

    property OnCanCheck;
    property OnCheckChange;
    property OnCanEdit;
    property OnEditCommitted;
    property OnValidateEdit;
    property OnCellButtonClick;
    property OnCellClick;
    property OnClick;
    property OnFillRange;
    property OnDblClick;
    property OnDrawCell;
    property OnDrawIndicator;
    property OnGetCellHint;
    property OnGetCellText;
    property OnGetRowHeight;
    property OnHeaderClick;
    property OnHeaderRightClick;
    property OnKeyDown;
    property OnKeyPress;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    property OnSelectionChanged;
    property OnSetCellText;
    property OnSortCompare;
    property OnSortRows;
  end;

// 변경→SQL 생성(BuildChangeSQLList)은 DB 전용이라 SCGridSql 유닛으로 분리됨.

/// <summary>체크박스 셀의 값이 <b>켜짐</b>인가.</summary>
/// <param name="AText">셀 값. <c>'1'</c> · <c>'true'</c> · <c>'YES'</c> 가 켜짐이다(대소문자 무시).</param>
/// <returns>켜짐이면 <c>True</c>.</returns>
/// <remarks>
///   주의: <b>같은 판정을 앱에서 다시 적지 말 것.</b> 여러 곳에 따로 적으면 그중 하나가
///   <c>'YES'</c> 를 빠뜨려, <b>켤 수는 있는데 끌 수 없고</b>(<c>ToggleBoolean</c>)
///   <b>UIA 가 체크 상태를 반대로 보고하는</b> 결함이 된다. 여기가 유일한 정의다.
///   주의: <c>OnSetCellText</c> 로 받은 값을 해석할 때 쓴다 — 그리드는 켤 때 <c>'1'</c>, 끌 때
///   <c>'0'</c> 을 넘기지만 머리글 전체 선택은 <c>'YES'</c>/빈값을 넘긴다. 두 경로를 한
///   함수로 받아야 어긋나지 않는다.
/// </remarks>
function GridIsChecked(const AText: string): Boolean;

implementation

{$REGION 'uses'}
uses
  Vcl.Forms,          { UsesKeyEntry }
  System.StrUtils,
  System.Json,
  System.JsonHelpers,
  Vcl.GridActions,
  Vcl.Color,
  System.CrashReport,
  System.Csv,         { 붙여넣기 — 따옴표로 감싼 탭 구분 값 }
  Vcl.Edit,
  Vcl.Glyphs,
  Vcl.GridBlobViewer,
  Vcl.Ime,
  Winapi.Imm,
  Vcl.GridEditors,
  Vcl.GridFilter,
  Vcl.GridFilterBuilderDlg,
  Vcl.PrintPreview,
  System.Lang,
  Vcl.ListBox,
  System.Log,         { 필터·찾기 진단 로그 }
  Vcl.PopupControl,
  System.Settings,
  Vcl.Themes,
  Vcl.Timers,
  System.Utils,
  Data.Export.Manager,
  Data.Export.AllFormats,   { ExportToCSV·ExportToXlsx 가 쓰는 포맷을 등록한다 }
  Vcl.UIAutomation,   { UIA_SelectionItem_ElementSelectedEventId }
  Data.Excel.Import.Xlsx;
{$ENDREGION}

type
  { TGridColors 를 배열처럼 훑기 위한 뷰. 멤버가 전부 TColor 라 메모리 배치가
    TColor 배열과 같다 — 22개 멤버를 손으로 나열하지 않으려는 것이고, 멤버가
    바뀌면 아래 initialization 의 Assert 가 잡는다. }
  TGridColorArray = array[0..GRID_COLOR_COUNT - 1] of TColor;
  PGridColorArray = ^TGridColorArray;

const
  { 셀 버튼 hover 전환용 부분 ID 인코딩 — (열, 행) 두 좌표를 정수 하나로 접는다.
    주의: 열 수가 이 값을 넘으면 다른 행과 ID 가 겹친다(현실적으로 없다). }
  CGridColsPerRow = 4096;

  { 주의: <b>여기 있는 치수는 전부 96DPI 논리값이다</b> — 쓰는 자리에서
    <c>MulDiv(값, FCurrentPPI, 96)</c> 으로 올린다. 이름의 <c>_96</c> 이 그 약속이다.
    맨값으로 쓰면 <b>고배율에서 그대로 남아</b> 열 경계 잡는 폭이 상대적으로 좁아져 끌기
    어렵고, 자동 맞춤이 정렬·필터 버튼 자리를 실제보다 좁게 잡아 <b>머리글이 버튼과 겹친다</b>. }
  RESIZE_HIT_ZONE_96 = 4;   { 열 경계 드래그를 감지하는 좌우 폭 }
  FILTER_BTN_W_96 = 20;     { 머리글 필터 버튼이 차지하는 폭(단추 + 오른쪽 여백) }
  FILTER_BOX_96 = 16;       { 머리글 필터 단추(네모 ▼)의 한 변 }
  SORT_BTN_W_96 = 16;       { 머리글 정렬 버튼이 차지하는 폭 }
  DefaultAutoFitMaxWidth = 500;
  AUTOFIT_PAD_96 = 12;      { 자동 맞춤이 글자 폭에 더하는 여백 }

  { 그리기 치수 — Paint 루틴 안에 맨숫자로 박으면 고배율에서 패딩·배지·선만 96DPI 크기로
    남는다(글자는 커지는데 여백은 그대로라 겹친다). }
  PAD_XS_96 = 2;            { 셀 안쪽 미세 여백 }
  PAD_SM_96 = 4;            { 셀·머리글 좌우 패딩 }
  LINE_W_96 = 2;            { 고정 영역 경계 등 강조 구분선 두께 }
  BADGE_R_96 = 10;          { 머리글 정렬·필터 배지 반지름 }
  FILTER_DOT_R_96 = 2;      { 필터 아이콘 점 반지름 }
  FILTER_DOT_GAP_96 = 4;    { 필터 아이콘 점 사이 간격 }
  SORT_ICON_OFS_96 = 14;    { 정렬 아이콘 중심을 열 오른쪽 끝에서 띄우는 거리 }
  SORT_IDX_OFS_96 = 24;     { 다중 정렬 순번을 오른쪽 끝에서 띄우는 거리 }
  BLOB_PAD_96 = 6;          { BLOB 셀 텍스트 패딩 }
  FOOTER_BOX_V_96 = 3;      { 푸터 띠와 값 상자 사이 — 위아래 }
  FOOTER_BOX_H_96 = 1;      { 좌우 }
  FOOTER_TAG_GAP_96 = 12;   { 푸터에서 집계 이름과 값 사이 최소 간격 }
  ROW_ARROW_LEFT_96 = 3;    { 행 표시 화살표의 좌측 여백 }
  ROW_ARROW_MAX_96 = 12;    { 행 표시 화살표의 최대 크기 }
  CHANGE_BAR_W_96 = 3;      { 행 좌측 변경 표시 막대 폭 }
  SCROLL_MARK_H_96 = 2;     { 세로 스크롤바 위 마커 두께 }
  GROUPBOX_H_96 = 30;     { 그룹박스 밴드 높이 (96DPI 논리 픽셀) }
  FINDPANEL_H_96 = 30;    { 찾기 패널 높이 (96DPI 논리 픽셀) }
  FILTERROW_H_96 = 24;    { 필터 조건 행 높이 (96DPI 논리 픽셀) }
  FILTERPANEL_H_96 = 26;  { 하단 필터 요약 패널 높이 (96DPI 논리 픽셀) }
  CHIP_RADIUS_96 = 4;     { 그룹 칩 모서리 반지름 (96DPI) }
  CHIP_PAD_X_96 = 8;      { 칩 좌우 패딩 (96DPI) }
  CHIP_CLOSE_W_96 = 16;   { 칩 × 버튼 폭 (96DPI) }
  CHIP_ARROW_W_96 = 14;   { 칩 정렬 화살표 영역 폭 (96DPI) }
  AutoScrollTimerId = 1;
  AutoScrollInterval = 50;
  LoadingTimerId = 2;
  LoadingInterval = 70;      { 회전 표시 한 칸(30°) 간격 — 약 2.4초에 한 바퀴 }
  LOADING_SPINNER_R_96 = 12; { 회전 표시 반지름 (96DPI) }

  { UIA 요소 Id 공간 — 셀 Id 는 (가시행 * 컬럼수 + 컬럼) 이라 0..(행수*컬럼수-1) 범위를 쓴다.
    헤더 요소는 그 위쪽의 별도 대역을 사용해 셀 Id 와 절대 충돌하지 않게 한다(음수 Id 는
    ParentId<0 = "최상위" 규약과 충돌하므로 쓰지 않는다). }
  UIA_HEADER_BASE_ID = 2000000000;              { 헤더 컨테이너 요소 Id }
  UIA_HEADER_ITEM_BASE_ID = UIA_HEADER_BASE_ID + 1;  { 컬럼 헤더 아이템 = BASE + 1 + 컬럼인덱스 }

/// <summary>셀 버튼의 (열, 행) 좌표를 hover 전환용 부분 ID 하나로 접는다. 없으면 NO_PART.</summary>
function CellBtnPartId(ACol, ARow: Integer): Integer;
begin
  if (ACol < 0) or (ARow < 0) then
  begin
    Exit(NO_PART);
  end;

  Result := ARow * CGridColsPerRow + ACol;
end;

type
  TRowData = class
    { 주의: TArray<string> 로 선언한다 — `array of string` 은 익명 동적 배열 타입이라
      Delphi 12 에서는 TArray<string> 과 별개 타입으로 취급되고, SetRowCells 의
      `Cells := Copy(AValues)` 가 E2010(Incompatible types) 로 막힌다. 13 은 이 대입을
      허용하지만 거기에 기대면 12 에서만 깨진다. 런타임 표현은 동일하다. }
    Cells: TArray<string>;
    RowHeight: Integer;

    { 주의: 셀 서식은 <행 인덱스가 아니라 행 객체>에 매단다. 정렬·필터는 FSortMap 만 다시
      만들어 데이터 행 인덱스가 안정적이지만, InsertRow/DeleteRow 는 인덱스를 밀어
      (행, 열) 키 사전으로 들면 서식이 엉뚱한 행에 남는다. 여기 두면 둘 다 저절로 따라온다.
      비어 있으면 길이 0 으로 두어 서식 없는 행이 메모리를 쓰지 않게 한다. }
    Styles: TArray<TGridCellStyle>;

    { 셀에 딸린 바이너리와 디테일 펼침도 같은 까닭으로 여기 둔다 — (행, 열) 번호를 열쇠로 한 사전에 두면
      행을 끼우거나 지울 때 옆 행의 것이 된다. 비어 있으면 길이 0. }
    Blobs: TArray<TBytes>;
    DetailExpanded: Boolean;
  end;

  /// <summary>
  ///   그리드를 직접 순회하는 스트리밍 내보내기 소스.
  ///   전 행을 메모리에 적재(materialize)하지 않고, 보이는 컬럼 인덱스·이름만 스냅샷한 뒤
  ///   행 값은 MoveNext 시점에 그리드에서 직접 읽는다 — gdmVirtual 대용량에서 O(1) 메모리.
  ///   주의: Export 는 동기 호출이므로 소스 수명 동안 그리드 인스턴스가 살아있음을 전제한다.
  /// </summary>
  TGridExportSource = class(TInterfacedObject, IExportSource)
  private
    FColNames: TArray<string>;
    FDataRow: Integer;
    FGrid: TCustomGrid;
    FOptions: TGridExportOptions;
    FRowCache: TArray<string>;
    FRowCached: Boolean;
    { 합계 행은 데이터가 끝난 <b>뒤</b> 한 번 더 나간다 — 그리드에 그런 '행' 이 없기 때문이다. }
    FTotalsDone: Boolean;
    FViewRow: Integer;
    FVisCols: TArray<Integer>;
    { 열마다 필드의 값을 쓰는지(룩업 열은 명칭을 쓴다) }
    FKinds: TArray<TGridValueKind>;
    procedure EnsureRowCache;
    { 지금 가리키는 행이 데이터가 아니면(그룹 머리글·소계) 그 종류. }
    function  CurrentKind: TDisplayRowKind;
    procedure FillGroupHeaderCache;
    procedure FillGroupFooterCache;
    procedure FillTotalsCache;
  public
    constructor Create(AGrid: TCustomGrid);
    function  ColumnCount: Integer;
    function  ColumnName(AIndex: Integer): string;
    function  ColumnType(AIndex: Integer): TExportColType;
    function  IsNull(AIndex: Integer): Boolean;
    function  MoveNext: Boolean;
    procedure Reset;
    function  Value(AIndex: Integer): string;
  end;



{$REGION 'TGridExportSource'}

constructor TGridExportSource.Create(AGrid: TCustomGrid);
begin
  inherited Create;

  FGrid := AGrid;
  FOptions := AGrid.ExportOptions;
  FViewRow := -1;
  FDataRow := -1;
  FRowCached := False;
  FTotalsDone := False;

  { 보이는 컬럼 인덱스·이름만 스냅샷(가벼움) — 행 데이터는 순회 시점에 그리드에서 직접 읽는다 }
  SetLength(FVisCols, AGrid.Columns.Count);
  SetLength(FColNames, AGrid.Columns.Count);
  SetLength(FKinds, AGrid.Columns.Count);
  var LN := 0;
  for var I := 0 to AGrid.Columns.Count - 1 do
  begin
    if not AGrid.IsColumnDisplayed(I) then
    begin
      Continue;
    end;

    FVisCols[LN] := I;
    FColNames[LN] := AGrid.Columns[I].Title;
    FKinds[LN] := if AGrid.Columns[I].LookupList.Count > 0 then gvkText else AGrid.ColumnValueKind(I);
    Inc(LN);
  end;

  SetLength(FVisCols, LN);
  SetLength(FColNames, LN);
  SetLength(FRowCache, LN);
end;

function TGridExportSource.ColumnCount: Integer;
begin
  Result := Length(FVisCols);
end;

function TGridExportSource.ColumnName(AIndex: Integer): string;
begin
  Result := FColNames[AIndex];
end;

function TGridExportSource.ColumnType(AIndex: Integer): TExportColType;
begin
  // 컬럼 타입을 넘겨야 JSON·SQL 이 숫자를 숫자로 쓴다 — 안 넘기면 전부 텍스트라 "id": "1" 이 나온다.
  // 라이터는 값이 정규 숫자 표기일 때만 숫자로 쓰므로('00123' 같은 글자는 글자로 남는다) 넘겨도 안전하다.
  case FKinds[AIndex] of
    gvkDecimal, gvkReal:
      Exit(ectFloat);
    gvkDate:
      Exit(ectDateTime);
  end;

  case FGrid.Columns[FVisCols[AIndex]].ColumnType of
    ctNumber:
      begin
        Result := ectFloat;
      end;
    ctBoolean:
      begin
        Result := ectBoolean;
      end;
  else
    Result := ectText;
  end;
end;

procedure TGridExportSource.EnsureRowCache;
begin
  { 현재 행 값 지연 캐시 — Value/IsNull 이중 호출 시 GetCell 을 행당 1회로 제한 }
  if FRowCached then
  begin
    Exit;
  end;

  { 합계 행은 그리드에 실재하지 않는다 — MoveNext 가 만든 가상 행이다. }
  if FTotalsDone and (FViewRow >= FGrid.GetRowCount) then
  begin
    FillTotalsCache;
    FRowCached := True;
    Exit;
  end;

  case CurrentKind of
    drGroupHeader:
    begin
      FillGroupHeaderCache;
      FRowCached := True;
      Exit;
    end;

    drGroupFooter:
    begin
      FillGroupFooterCache;
      FRowCached := True;
      Exit;
    end;
  end;

  for var C := 0 to High(FVisCols) do
  begin
    { 필드의 값을 그대로 — 보이는 글은 서식에 맞춰 반올림되어 있다 }
    var LCell: TGridCellValue;
    if (FKinds[C] <> gvkText) and FGrid.ReadCellValue(FVisCols[C], FDataRow, LCell) then
    begin
      FRowCache[C] := if LCell.Kind = gvkEmpty then NullMarker else LCell.PlainText;
      Continue;
    end;

    var LValue := FGrid.GetCell(FVisCols[C], FDataRow);
    if LValue <> NullMarker then
    begin
      LValue := FGrid.CellTransferText(FVisCols[C], FDataRow);
    end;

    FRowCache[C] := LValue;
  end;

  FRowCached := True;
end;

procedure TGridExportSource.FillGroupHeaderCache;
begin
  for var C := 0 to High(FVisCols) do
  begin
    FRowCache[C] := '';
  end;

  if Length(FRowCache) = 0 then
  begin
    Exit;
  end;

  { 화면과 같은 글자를 첫 열에 넣는다 — 제목이 있으면 '제목: 값 (개수)'. }
  var LGR := FGrid.GroupRowAt(FViewRow);
  var LTitle := '';
  if (LGR.GroupCol >= 0) and (LGR.GroupCol < FGrid.Columns.Count) then
  begin
    LTitle := FGrid.Columns[LGR.GroupCol].Title;
  end;

  if LTitle <> '' then
  begin
    FRowCache[0] := LTitle + ': ' + LGR.GroupValue + '  (' + IntToStr(LGR.ChildCount) + ')';
  end
  else
  begin
    FRowCache[0] := LGR.GroupValue + '  (' + IntToStr(LGR.ChildCount) + ')';
  end;
end;

procedure TGridExportSource.FillGroupFooterCache;
begin
  var LGR := FGrid.GroupRowAt(FViewRow);
  var LAny := False;

  { 화면이 그리는 것과 함께 세어 둔 것을 읽는다 — 집계를 여기서 다시 세면 두 벌이 된다. }
  for var C := 0 to High(FVisCols) do
  begin
    var LText := '';
    if FGrid.FGroupAggPlain.TryGetValue(LGR.PathKey + #2 + IntToStr(FVisCols[C]), LText) then
    begin
      LAny := True;
    end;

    FRowCache[C] := LText;
  end;

  { 어느 열에도 집계가 없으면 빈 줄이 나간다 — 그 자리에 '소계' 라벨이라도 남긴다
    (화면에서는 왼쪽에 따로 그려지는 글자다). }
  if not LAny and (Length(FRowCache) > 0) then
  begin
    FRowCache[0] := SLangDef('grid.group.subtotal', '소계');
  end;
end;

procedure TGridExportSource.FillTotalsCache;
begin
  for var C := 0 to High(FVisCols) do
  begin
    FRowCache[C] := FGrid.PlainFooterValue(FVisCols[C]);
  end;
end;

function TGridExportSource.IsNull(AIndex: Integer): Boolean;
begin
  EnsureRowCache;
  Result := FRowCache[AIndex] = NullMarker;
end;

function TGridExportSource.CurrentKind: TDisplayRowKind;
begin
  Result := drData;

  if FGrid.IsGrouped and FGrid.IsGroupRow(FViewRow) then
  begin
    Result := FGrid.GroupRowAt(FViewRow).Kind;
  end;
end;

function TGridExportSource.MoveNext: Boolean;
begin
  Inc(FViewRow);

  { 주의: 옵션이 켜진 종류만 통과시킨다 — 그룹 행을 <b>무조건</b> 건너뛰면 화면에서
    묶고 소계까지 본 뒤 내보내도 평평한 목록만 나온다. }
  while FViewRow < FGrid.GetRowCount do
  begin
    case CurrentKind of
      drGroupHeader:
        if geoGroupHeaders in FOptions then
        begin
          Break;
        end;

      drGroupFooter:
        if geoGroupFooters in FOptions then
        begin
          Break;
        end;

      drData:
        { 주의: 디테일 행과 「새 항목」 행도 그룹 행이 아니라 이 갈래로 온다 — 데이터 행이 없으면(MapRow < 0) 건너뛴다.
          그대로 내보내면 펼친 자리마다, 그리고 표 끝에 빈 행이 들어간다. }
        if FGrid.MapRow(FViewRow) >= 0 then
        begin
          Break;
        end;
    else
      { 디테일 행은 컬럼 구성이 아예 다르다 — 같은 표에 섞으면 열이 어긋난다. }
    end;

    Inc(FViewRow);
  end;

  Result := FViewRow < FGrid.GetRowCount;

  if Result then
  begin
    FDataRow := FGrid.MapRow(FViewRow);
    FRowCached := False;
    Exit;
  end;

  { 데이터가 끝났다 — 합계 행을 한 번 더 낸다(그리드에 그런 '행' 이 없어 여기서 만든다). }
  if (geoTotals in FOptions) and not FTotalsDone then
  begin
    FTotalsDone := True;

    { 주의: 어느 열에도 집계 함수가 없으면 <b>내지 않는다</b> — 빈 줄 하나가 붙으면 받는
      쪽에서는 데이터인지 여백인지 알 수 없다. }
    var LHasAny := False;
    for var C := 0 to High(FVisCols) do
    begin
      if FGrid.CalcFooterValue(FVisCols[C]) <> '' then
      begin
        LHasAny := True;
        Break;
      end;
    end;

    if LHasAny then
    begin
      FDataRow := -1;
      FRowCached := False;
      Result := True;
    end;
  end;
end;

procedure TGridExportSource.Reset;
begin
  FViewRow := -1;
  FDataRow := -1;
  FRowCached := False;
  FTotalsDone := False;
end;

function TGridExportSource.Value(AIndex: Integer): string;
begin
  EnsureRowCache;
  { NULL 마커는 원문 노출 대신 빈 문자열 반환 — 라이터는 IsNull 을 먼저 보므로 안전 }
  if FRowCache[AIndex] = NullMarker then
  begin
    Result := '';
  end
  else
  begin
    Result := FRowCache[AIndex];
  end;
end;

{$ENDREGION}

{$REGION 'TIndicator'}

constructor TIndicator.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);

  FFont := TFont.Create;
  FFont.Name := 'Consolas';
  FFont.Size := 8;
  FFont.OnChange := FontChanged;
  FMode := imNone;
  FNumberInterval := 5;
  FNumberMode := inmAll;
  FSelectAllOnHeaderClick := True;
  FSelectColumnOnHeaderClick := True;
  FWidth := 40;
end;

destructor TIndicator.Destroy;
begin
  FFont.Free;

  inherited;
end;

procedure TIndicator.Assign(ASource: TPersistent);
begin
  if ASource is TIndicator then
  begin
    BeginUpdate;
    try
      FFont.Assign(TIndicator(ASource).Font);
      FMode := TIndicator(ASource).Mode;
      FNumberInterval := TIndicator(ASource).NumberInterval;
      FNumberMode := TIndicator(ASource).NumberMode;
      FWidth := TIndicator(ASource).Width;
    finally
      EndUpdate;
    end;
  end
  else
    inherited;
end;

procedure TIndicator.FontChanged(Sender: TObject);
begin
  Changed;
end;

procedure TIndicator.SetMode(AValue: TIndicatorMode);
begin
  if FMode <> AValue then
  begin
    FMode := AValue;
    Changed;
  end;
end;

procedure TIndicator.SetNumberInterval(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FNumberInterval <> AValue then
  begin
    FNumberInterval := AValue;
    Changed;
  end;
end;

procedure TIndicator.SetNumberMode(AValue: TIndicatorNumberMode);
begin
  if FNumberMode <> AValue then
  begin
    FNumberMode := AValue;
    Changed;
  end;
end;

procedure TIndicator.SetWidth(AValue: Integer);
begin
  if AValue < 20 then
  begin
    AValue := 20;
  end;

  if FWidth <> AValue then
  begin
    FWidth := AValue;
    Changed;
  end;
end;


{$ENDREGION}

{$REGION 'TGridGrouping'}
constructor TGridGrouping.Create(AGrid: TCustomGrid);
begin
  inherited Create(AGrid);
  FGrid := AGrid;
end;

function TGridGrouping.GetShowByBox: Boolean;
begin
  Result := FGrid.FShowGroupByBox;
end;

function TGridGrouping.GetShowByBoxCloseButton: Boolean;
begin
  Result := FGrid.FShowGroupByBoxClose;
end;

function TGridGrouping.GetShowMarkers: Boolean;
begin
  Result := FGrid.FShowGroupMarkers;
end;

function TGridGrouping.GetShowSummaries: Boolean;
begin
  Result := FGrid.FShowGroupSummaries;
end;

function TGridGrouping.GetStickyHeaders: Boolean;
begin
  Result := FGrid.FStickyGroupHeaders;
end;

procedure TGridGrouping.SetShowByBox(const AValue: Boolean);
begin
  FGrid.SetShowGroupByBox(AValue);
end;

procedure TGridGrouping.SetShowByBoxCloseButton(const AValue: Boolean);
begin
  // 원 프로퍼티가 세터 없이 필드 직접 write 였으므로 무효화 없이 동작 보존한다.
  FGrid.FShowGroupByBoxClose := AValue;
end;

procedure TGridGrouping.SetShowMarkers(const AValue: Boolean);
begin
  // 원 프로퍼티가 세터 없이 필드 직접 write 였으므로 무효화 없이 동작 보존한다.
  FGrid.FShowGroupMarkers := AValue;
end;

procedure TGridGrouping.SetShowSummaries(const AValue: Boolean);
begin
  FGrid.SetShowGroupSummaries(AValue);
end;

procedure TGridGrouping.SetStickyHeaders(const AValue: Boolean);
begin
  // 원 프로퍼티가 세터 없이 필드 직접 write 였으므로 무효화 없이 동작 보존한다.
  FGrid.FStickyGroupHeaders := AValue;
end;
{$ENDREGION}

{$REGION 'TGridColumn'}
{ TCellLimits }

procedure TCellLimits.Reset;
begin
  FMin := 0;
  FMax := 100;
  FMinGiven := False;
  FMaxGiven := False;
end;

procedure TCellLimits.SetMax(AValue: Double);
begin
  FMax := AValue;
  FMaxGiven := True;
end;

procedure TCellLimits.SetMin(AValue: Double);
begin
  FMin := AValue;
  FMinGiven := True;
end;

procedure TCellLimits.PutInto(var AContext: TInplaceEditContext);
begin
  { 이 라이브러리의 다른 범위처럼 둘이 같으면(0 과 0) 범위가 없다. 최솟값만 100 으로 정한 것은 그것과 다르다. }
  var LNone := FMaxGiven and (FMin = FMax);
  AContext.HasMaxValue := FMaxGiven and not LNone;
  AContext.HasMinValue := FMinGiven and not LNone;
  AContext.MaxValue := FMax;
  AContext.MinValue := FMin;
end;

constructor TGridColumn.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FAlignment := taLeftJustify;
  FAutoMerge := amNone;
  FCheckExclusive := False;
  FCheckKeyColumn := -1;
  FCanGroup := True;
  FColumnType := ctText;
  FEditorKind := ekText;
  FEditTrigger := etDefault;
  FFilterable := True;
  FSearchable := True;
  FFooterFunction := ffNone;
  FHeaderDiagonal := False;
  FHeaderGroup := '';
  FMinWidth := 30;
  FCellHintMode := chmNone;
  FSubTextColor := clNone;
  FSubTextColumn := -1;
  FSubTextFontDelta := -1;
  FLookupList := TStringList.Create;
  { 주의: Changing 도 건다 — BeginUpdate 는 Changing 만 부르고 Changed 는 EndUpdate 까지 미룬다. }
  TStringList(FLookupList).OnChanging := LookupListChanged;
  TStringList(FLookupList).OnChange := LookupListChanged;
  FLookupIndexCount := -1;
  FPickList := TStringList.Create;
  FReadOnly := False;
  FShowHeaderCheckBox := False;
  FCheckMode := cmEdit;
  FTitleAlignment := gtaAuto;
  FSortable := True;
  FSortOrder := soNone;
  FTitle := '';
  FVisible := True;
  FWidth := 100;
  FButtonCaption := '...';
  FIncrement := 1;
  FLimits.Reset;
end;

destructor TGridColumn.Destroy;
begin
  FLookupList.Free;
  FLookupIndex.Free;
  FPickList.Free;
  FCheckedKeys.Free;

  inherited;
end;

procedure TGridColumn.LookupListChanged(ASender: TObject);
begin
  FLookupIndexCount := -1;
end;

function TGridColumn.LookupIndexMode: string;
begin
  var LCaseSensitive := False;
  if FLookupList is TStringList then
  begin
    LCaseSensitive := TStringList(FLookupList).CaseSensitive;
  end;

  Result := IntToStr(Ord(LCaseSensitive)) + IntToStr(Ord(FLookupList.UseLocale)) + FLookupList.NameValueSeparator;
end;

function TGridColumn.LookupIndexKey(const AName: string): string;
begin
  { IndexOfName 이 쓰는 TStringList.CompareStrings 와 같은 갈래로 접는다. }
  if (FLookupList is TStringList) and TStringList(FLookupList).CaseSensitive then
  begin
    Result := AName;
  end
  else
  if FLookupList.UseLocale then
  begin
    Result := AnsiUpperCase(AName);
  end
  else
  begin
    Result := UpperCase(AName);
  end;
end;

function TGridColumn.FindLookupDisplay(const AValue: string; out ADisplay: string): Boolean;
begin
  ADisplay := '';

  var LMode := LookupIndexMode;
  if (FLookupIndex = nil) or (FLookupIndexCount <> FLookupList.Count) or (FLookupIndexMode <> LMode) then
  begin
    if FLookupIndex = nil then
    begin
      FLookupIndex := TDictionary<string, Integer>.Create;
    end;

    FLookupIndex.Clear;
    var LSep := FLookupList.NameValueSeparator;
    for var I := 0 to FLookupList.Count - 1 do
    begin
      var LItem := FLookupList[I];
      var LPos := AnsiPos(LSep, LItem);
      if LPos = 0 then
      begin
        Continue;
      end;

      var LKey := LookupIndexKey(Copy(LItem, 1, LPos - 1));
      if not FLookupIndex.ContainsKey(LKey) then
      begin
        FLookupIndex.Add(LKey, I);
      end;
    end;

    FLookupIndexCount := FLookupList.Count;
    FLookupIndexMode := LMode;
  end;

  var LIdx := -1;
  Result := FLookupIndex.TryGetValue(LookupIndexKey(AValue), LIdx);
  if Result then
  begin
    ADisplay := FLookupList.ValueFromIndex[LIdx];
  end;
end;

procedure TGridColumn.Assign(ASource: TPersistent);
var
  LSrc: TGridColumn;
begin
  if ASource is TGridColumn then
  begin
    LSrc := TGridColumn(ASource);
    FAlignment := LSrc.FAlignment;
    FAutoMerge := LSrc.FAutoMerge;
    FCheckExclusive := LSrc.FCheckExclusive;
    { 체크된 키는 옮기지 않는다 — 열의 모양이 아니라 그 그리드에서 사용자가 고른 것이다. }
    SetCheckKeyColumn(LSrc.FCheckKeyColumn);
    FCheckOnSpace := LSrc.FCheckOnSpace;
    FCommitOnPick := LSrc.FCommitOnPick;
    FCanGroup := LSrc.FCanGroup;
    FColumnType := LSrc.FColumnType;
    FDisplayFormat := LSrc.FDisplayFormat;
    FEditorKind := LSrc.FEditorKind;
    FEditorName := LSrc.FEditorName;
    FEditMask := LSrc.FEditMask;
    FEditTrigger := LSrc.FEditTrigger;
    FFilterable := LSrc.FFilterable;
    FSearchable := LSrc.FSearchable;
    FFooterFunction := LSrc.FFooterFunction;
    FFooterText := LSrc.FFooterText;
    FFooterBold := LSrc.FFooterBold;
    FPickList.Assign(LSrc.FPickList);
    FHeaderDiagonal := LSrc.FHeaderDiagonal;
    FHeaderGroup := LSrc.FHeaderGroup;
    FMinWidth := LSrc.FMinWidth;
    FReadOnly := LSrc.FReadOnly;
    FShowHeaderCheckBox := LSrc.FShowHeaderCheckBox;
  FCheckMode := LSrc.FCheckMode;
  FTitleAlignment := LSrc.FTitleAlignment;
    FSortable := LSrc.FSortable;
    FTitle := LSrc.FTitle;
    FVisible := LSrc.FVisible;
    FWidth := LSrc.FWidth;
    FButtonCaption := LSrc.FButtonCaption;
    FIncrement := LSrc.FIncrement;
    FLimits := LSrc.FLimits;

    { 주의: 룩업 설정도 함께 옮긴다 — 빠뜨리면 컬럼을 복사한 그리드에서 코드가 그대로 보인다.
      공급원(LookupCursor·필드명)까지 옮기고 적재 상태는 되돌린다 — 목록은 복사본이
      스스로 다시 읽어야 원본과 수명이 얽히지 않는다. }
    FLookupList.Assign(LSrc.FLookupList);
    FLookupCursor := LSrc.FLookupCursor;
    FLookupKeyField := LSrc.FLookupKeyField;
    FLookupDisplayField := LSrc.FLookupDisplayField;
    FLookupLoaded := False;
    FLookupOwned := False;
    Changed(False);
  end
  else
    inherited;
end;

function TGridColumn.ToEditContext: TInplaceEditContext;
begin
  Result := Default(TInplaceEditContext);

  Result.Alignment := FAlignment;
  Result.ColumnType := FColumnType;
  Result.DisplayFormat := FDisplayFormat;
  Result.EditMask := FEditMask;
  Result.EditorKind := FEditorKind;
  Result.EditorName := FEditorName;
  Result.CommitOnPick := FCommitOnPick;
  Result.Increment := FIncrement;
  Result.LookupList := FLookupList;
  FLimits.PutInto(Result);
  Result.PickList := FPickList;
end;

function TGridColumn.GetMaxValue: Double;
begin
  Result := FLimits.Max;
end;

function TGridColumn.GetMinValue: Double;
begin
  Result := FLimits.Min;
end;

function TGridColumn.IsMaxValueStored: Boolean;
begin
  Result := FLimits.MaxGiven;
end;

function TGridColumn.IsMinValueStored: Boolean;
begin
  Result := FLimits.MinGiven;
end;

procedure TGridColumn.SetMaxValue(AValue: Double);
begin
  FLimits.Max := AValue;
end;

procedure TGridColumn.SetMinValue(AValue: Double);
begin
  FLimits.Min := AValue;
end;

function TGridColumn.GetDisplayName: string;
begin
  if FTitle <> '' then
    Result := FTitle
  else
    Result := inherited GetDisplayName;
end;

procedure TGridColumn.SetIndex(AValue: Integer);
begin
  { 주의: 열의 자리를 바꾸는 길은 MoveColumn 하나여야 한다. Columns.Insert 나 Index 대입으로 자리만 바꾸면 셀 값·정렬·
    필터·그룹·변경 추적이 옛 번호에 남아 옆 열의 것이 된다. 여기로 온 자리 바꿈을 MoveColumn 으로 돌려보낸다
    (MoveColumn 이 마지막에 다시 이리로 오므로 그때는 그대로 지나간다). }
  var LGrid := GetGrid;
  if (LGrid <> nil) and not LGrid.FMovingColumn and (Index >= 0) and (AValue <> Index) and
     (AValue >= 0) and (AValue < Collection.Count) and
     not (csLoading in LGrid.ComponentState) and not (csDestroying in LGrid.ComponentState) then
  begin
    LGrid.MoveColumn(Index, AValue);

    Exit;
  end;

  inherited SetIndex(AValue);
end;

function TGridColumn.GetGrid: TCustomGrid;
begin
  if (Collection <> nil) and (Collection is TGridColumns) then
    Result := TCustomGrid(TOwnedCollection(Collection).Owner)
  else
    Result := nil;
end;

procedure TGridColumn.SetAlignment(AValue: TAlignment);
begin
  if FAlignment <> AValue then
  begin
    FAlignment := AValue;
    Changed(False);
  end;
end;

procedure TGridColumn.SetSubTextColor(AValue: TColor);
begin
  if FSubTextColor <> AValue then
  begin
    FSubTextColor := AValue;
    Changed(False);
  end;
end;

procedure TGridColumn.SetSubTextColumn(AValue: Integer);
begin
  if AValue < -1 then
  begin
    AValue := -1;
  end;

  if FSubTextColumn <> AValue then
  begin
    FSubTextColumn := AValue;

    { 행 높이 기본값이 두 줄 여부에 달려 있다 — 컬렉션에 구조 변경으로 알린다. }
    Changed(True);
  end;
end;

procedure TGridColumn.SetCheckKeyColumn(AValue: Integer);
begin
  if AValue < -1 then
  begin
    AValue := -1;
  end;

  if FCheckKeyColumn = AValue then
  begin
    Exit;
  end;

  FCheckKeyColumn := AValue;

  var LGrid := Grid;
  if Assigned(LGrid) then
  begin
    { 주의: 셀을 읽는 길목(GetCell)이 이 표시 하나로 갈린다 — 키로 기억하는 열이 없는 그리드는 한 번의 비교만 치른다.
      도로 끄지는 않는다(열마다 다시 확인하므로 틀린 답은 없다). }
    if AValue >= 0 then
    begin
      LGrid.FHasKeyedChecks := True;
    end;

    CheckedKeysChanged;
  end;
end;

function TGridColumn.StoreKeyCheck(const AKey: string; AChecked: Boolean): Boolean;
begin
  Result := False;

  if AKey = '' then
  begin
    Exit;
  end;

  if AChecked then
  begin
    if FCheckedKeys = nil then
    begin
      FCheckedKeys := TDictionary<string, Boolean>.Create;
    end;

    if not FCheckedKeys.ContainsKey(AKey) then
    begin
      FCheckedKeys.Add(AKey, True);
      Result := True;
    end;
  end
  else
  if Assigned(FCheckedKeys) and FCheckedKeys.ContainsKey(AKey) then
  begin
    FCheckedKeys.Remove(AKey);
    Result := True;
  end;
end;

procedure TGridColumn.CheckedKeysChanged;
begin
  var LGrid := Grid;
  if Assigned(LGrid) then
  begin
    LGrid.DataChanged;
    LGrid.Invalidate;
  end;
end;

function TGridColumn.GetKeyChecked(const AKey: string): Boolean;
begin
  Result := Assigned(FCheckedKeys) and FCheckedKeys.ContainsKey(AKey);
end;

procedure TGridColumn.SetKeyChecked(const AKey: string; AValue: Boolean);
begin
  if StoreKeyCheck(AKey, AValue) then
  begin
    CheckedKeysChanged;
  end;
end;

function TGridColumn.CheckedKeys: TArray<string>;
begin
  Result := nil;

  var LGrid := Grid;
  var LKeyCol: Integer;
  if (FCheckedKeys = nil) or (FCheckedKeys.Count = 0) or (LGrid = nil) or
     not LGrid.KeyedCheckColumn(Index, LKeyCol) then
  begin
    Exit;
  end;

  { 같은 키의 행이 둘이어도 키는 한 번만 낸다. }
  var LSeen := TDictionary<string, Boolean>.Create;
  try
    var LFound := TList<string>.Create;
    try
      for var I := 0 to LGrid.DataRowCount - 1 do
      begin
        var LKey := LGrid.GetCell(LKeyCol, I);
        if (LKey <> '') and FCheckedKeys.ContainsKey(LKey) and not LSeen.ContainsKey(LKey) then
        begin
          LSeen.Add(LKey, True);
          LFound.Add(LKey);
        end;
      end;

      Result := LFound.ToArray;
    finally
      LFound.Free;
    end;
  finally
    LSeen.Free;
  end;
end;

procedure TGridColumn.SetCheckedKeys(const AKeys: TArray<string>);
begin
  if Assigned(FCheckedKeys) then
  begin
    FCheckedKeys.Clear;
  end;

  for var I := 0 to High(AKeys) do
  begin
    StoreKeyCheck(AKeys[I], True);
  end;

  CheckedKeysChanged;
end;

procedure TGridColumn.ClearCheckedKeys;
begin
  if Assigned(FCheckedKeys) and (FCheckedKeys.Count > 0) then
  begin
    FCheckedKeys.Clear;
    CheckedKeysChanged;
  end;
end;

procedure TGridColumn.ForgetAbsentCheckedKeys;
begin
  if (FCheckedKeys = nil) or (FCheckedKeys.Count = 0) then
  begin
    Exit;
  end;

  { 지금 있는 것만 남기면 된다 — CheckedKeys 가 바로 그 목록이다. }
  var LPresent := CheckedKeys;
  if Length(LPresent) = FCheckedKeys.Count then
  begin
    Exit;
  end;

  FCheckedKeys.Clear;
  for var I := 0 to High(LPresent) do
  begin
    FCheckedKeys.Add(LPresent[I], True);
  end;

  CheckedKeysChanged;
end;

procedure TGridColumn.SetSubTextFontDelta(AValue: Integer);
begin
  if FSubTextFontDelta <> AValue then
  begin
    FSubTextFontDelta := AValue;
    Changed(False);
  end;
end;

procedure TGridColumn.SetLookupList(AValue: TStrings);
begin
  FLookupList.Assign(AValue);
  { 앱이 목록을 갈아 끼웠다 — 다음 조회에서 공급원 판정을 다시 한다.
    주의: 여기서 InvalidateLookup 을 부르면 방금 대입한 목록을 지울 수 있다
    (직전이 우리 소유였다면). 그래서 플래그만 내린다. }
  FLookupLoaded := False;
  FLookupOwned := False;
end;

procedure TGridColumn.SetLookupCursor(const AValue: IDataCursor);
begin
  if FLookupCursor = AValue then
  begin
    Exit;
  end;

  FLookupCursor := AValue;
  InvalidateLookup;
end;

procedure TGridColumn.SetLookupDisplayField(const AValue: string);
begin
  if FLookupDisplayField = AValue then
  begin
    Exit;
  end;

  FLookupDisplayField := AValue;
  InvalidateLookup;
end;

procedure TGridColumn.SetLookupKeyField(const AValue: string);
begin
  if FLookupKeyField = AValue then
  begin
    Exit;
  end;

  FLookupKeyField := AValue;
  InvalidateLookup;
end;

procedure TGridColumn.InvalidateLookup;
begin
  { 주의: 우리가 채운 목록만 지운다 — 앱이 손수 넣은 것을 컴포넌트가 버리면 안 된다. }
  if FLookupOwned and Assigned(FLookupList) then
  begin
    FLookupList.Clear;
  end;

  FLookupLoaded := False;
  FLookupOwned := False;

  { 주의: 이웃 setter 와 같이 컬렉션에 알린다 — 이것이 없으면 커서를 물려도 화면은 다음 우연한
    리페인트까지 옛 값을 보인다. }
  Changed(False);
end;

procedure TGridColumn.SetLookupLoaded(AOwned: Boolean);
begin
  FLookupLoaded := True;
  FLookupOwned := AOwned;
end;

procedure TGridColumn.SetPickList(AValue: TStrings);
begin
  FPickList.Assign(AValue);
end;

procedure TGridColumn.SetColumnType(AValue: TColumnType);
begin
  if FColumnType <> AValue then
  begin
    FColumnType := AValue;

    { 타입에 따라 정렬 자동 설정 }
    case AValue of
      ctNumber:
        FAlignment := taRightJustify;
      ctDate:
        FAlignment := taCenter;
      ctBoolean:
        FAlignment := taCenter;
    else
      FAlignment := taLeftJustify;
    end;

    Changed(False);
  end;
end;

procedure TGridColumn.SetDataField(const AValue: string);
begin
  if FDataField = AValue then
  begin
    Exit;
  end;

  FDataField := AValue;
  Changed(False);
end;

{ 푸터 글·굵기는 배치를 바꾸지 않는다: 다시 그리기만 한다(집계 캐시와도 무관) }
procedure TGridColumn.SetFooterText(const AValue: string);
begin
  if FFooterText <> AValue then
  begin
    FFooterText := AValue;
    var LGrid := GetGrid;
    if Assigned(LGrid) then
    begin
      LGrid.Invalidate;
    end;
  end;
end;

procedure TGridColumn.SetFooterBold(AValue: Boolean);
begin
  if FFooterBold <> AValue then
  begin
    FFooterBold := AValue;
    var LGrid := GetGrid;
    if Assigned(LGrid) then
    begin
      LGrid.Invalidate;
    end;
  end;
end;

procedure TGridColumn.SetDisplayFormat(const AValue: string);
begin
  if FDisplayFormat <> AValue then
  begin
    FDisplayFormat := AValue;
    // 합계의 글도 이 서식이다.
    Changed(False);
  end;
end;

procedure TGridColumn.SetFooterFunction(AValue: TFooterFunction);
begin
  if FFooterFunction <> AValue then
  begin
    FFooterFunction := AValue;
    Changed(False);
  end;
end;

procedure TGridColumn.SetAutoMerge(AValue: TGridAutoMerge);
begin
  if FAutoMerge <> AValue then
  begin
    FAutoMerge := AValue;
    Changed(False);
  end;
end;

procedure TGridColumn.SetHeaderGroup(const AValue: string);
begin
  if FHeaderGroup <> AValue then
  begin
    FHeaderGroup := AValue;
    Changed(False);
  end;
end;

procedure TGridColumn.SetTitle(const AValue: string);
begin
  if FTitle <> AValue then
  begin
    FTitle := AValue;
    Changed(False);
  end;
end;

procedure TGridColumn.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed(False);
  end;
end;

procedure TGridColumn.SetWidth(AValue: Integer);
begin
  if AValue < FMinWidth then
    AValue := FMinWidth;

  if FWidth <> AValue then
  begin
    FWidth := AValue;
    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TGridColumns'}

constructor TGridColumns.Create(AOwner: TCustomGrid; AColumnClass: TGridColumnClass);
begin
  if AColumnClass = nil then
  begin
    AColumnClass := TGridColumn;
  end;

  inherited Create(AOwner, AColumnClass);
end;

function TGridColumns.Add: TGridColumn;
begin
  Result := TGridColumn(inherited Add);
end;

function TGridColumns.AddColumn(const ATitle: string; AWidth: Integer): TGridColumn;
begin
  Result := Add;
  Result.FTitle := ATitle;
  Result.FWidth := AWidth;
end;

function TGridColumns.AddColumn(const ATitle: string; AColumnType: TColumnType; AWidth: Integer): TGridColumn;
begin
  Result := Add;
  Result.FTitle := ATitle;
  Result.FWidth := AWidth;
  Result.ColumnType := AColumnType;
end;

function TGridColumns.GetItem(AIndex: Integer): TGridColumn;
begin
  Result := TGridColumn(inherited Items[AIndex]);
end;

procedure TGridColumns.SetItem(AIndex: Integer; AValue: TGridColumn);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TGridColumns.Notify(AItem: TCollectionItem; AAction: TCollectionNotification);
begin
  inherited Notify(AItem, AAction);

  var LGrid := TCustomGrid(Owner);
  if (LGrid <> nil) and (AItem is TGridColumn) then
  begin
    LGrid.ColumnNotify(TGridColumn(AItem), AAction);
  end;
end;

procedure TGridColumns.Update(AItem: TCollectionItem);
var
  LGrid: TCustomGrid;
begin
  LGrid := TCustomGrid(Owner);
  if LGrid <> nil then
  begin
    { 주의: 컬럼 폭·표시·순서가 바뀌면 배치 슬롯이 낡는다. 집계 대상(FooterFunction)도 여기로 온다. }
    LGrid.InvalidateCellSlots;
    LGrid.DataChanged;

    { 주의: 디테일 컬럼이 0→N 이 되는 순간 HasDetails 가 켜져 행 매핑이 표시 행으로 넘어간다 —
      아직 만들어지지 않았으면 여기서 만든다(앱이 이벤트를 먼저 붙이고 컬럼을 나중에 더하는
      순서도 있다). 비어 있을 때만 보므로 컬럼 폭 드래그마다 재빌드하지는 않는다. }
    if LGrid.UseDisplayRows and (LGrid.FDisplayRows.Count = 0) then
    begin
      LGrid.RebuildRows;
    end;

    LGrid.UpdateMetrics;
    LGrid.UpdateScrollBars;
    LGrid.Invalidate;
  end;
end;

{$ENDREGION}

{$REGION 'TGridRowList'}
constructor TGridRowList.Create;
begin
  FCounts := TDictionary<Integer, Integer>.Create;
  inherited Create;
end;

destructor TGridRowList.Destroy;
begin
  // 주의: inherited 가 Clear 하며 Notify 를 부르므로 개수표는 그 뒤에 푼다.
  inherited;
  FCounts.Free;
end;

function TGridRowList.Contains(const AValue: Integer): Boolean;
begin
  Result := FCounts.ContainsKey(AValue);
end;

procedure TGridRowList.Notify(const AItem: Integer; AAction: TCollectionNotification);
begin
  inherited;

  case AAction of
    cnAdded:
      begin
        var LCount := 0;
        FCounts.TryGetValue(AItem, LCount);
        FCounts.AddOrSetValue(AItem, LCount + 1);
      end;

    cnRemoved,
    cnExtracted:
      begin
        var LCount := 0;
        if FCounts.TryGetValue(AItem, LCount) then
        begin
          if LCount <= 1 then
          begin
            FCounts.Remove(AItem);
          end
          else
          begin
            FCounts[AItem] := LCount - 1;
          end;
        end;
      end;
  end;
end;
{$ENDREGION}
{$REGION 'TCustomGrid'}

function TCustomGrid.IsDefaultColor(AValue: TColor): Boolean;
begin
  Result := inherited IsDefaultColor(AValue) or (AValue = clWindow);
end;

procedure TCustomGrid.ColorApplied;
begin
  inherited;
  if FThemeColorsKnown then
  begin
    InitThemeColors(FTheme);
  end;
end;

procedure TCustomGrid.FontApplied;
begin
  inherited;
  { 폼에서 받은 글꼴색은 셀의 글자색이다. 폼의 글꼴이 도로 비면 테마의 것으로 돌아간다 }
  if FThemeColorsKnown and (FontIsTaken or FHasFormText) then
  begin
    InitThemeColors(FTheme);
  end;
end;

function TCustomGrid.PaintsChosenColor: Boolean;
begin
  Result := True;
end;

constructor TCustomGrid.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  ControlStyle := ControlStyle + [csOpaque, csDoubleClicks];
  TabStop := True;
  Width := 400;
  Height := 300;

  FAutoFitMaxWidth := DefaultAutoFitMaxWidth;
  FAutoFitPadding := AUTOFIT_PAD_96;
  FCol := 0;
  FColumns := TGridColumns.Create(Self, ColumnClass);
  FDetailColumns := TGridColumns.Create(Self);
  FDetailIndent := 24;      // 96DPI 논리값
  FDetailRowHeight := 0;    // 0 = 마스터 행 높이와 동일
  FShowDetailHeader := True;
  FStyleRules := TGridStyleRules.Create(Self);
  FRuleStatsCache := TDictionary<Integer, TRuleStats>.Create;
  FFooterCache := TDictionary<Integer, TPair<string, Integer>>.Create;
  FFooterCacheRows := -1;
  FHeaderCheckCache := TDictionary<Integer, Integer>.Create;
  FHeaderCheckRows := -1;
  FGroupChildCounts := TDictionary<string, Integer>.Create;
  FRuleStatsRows := -1;
  FDataMode := gdmInternal;
  FDefaultColWidth := 100;
  FAlternateRowInterval := 1;
  FAlternateEmptyRows := True;
  FDefaultRowHeight := 24;
  FDraggingCol := -1;
  FDragInsertPos := -1;
  FDragX := 0;
  FDragY := 0;
  FHoverBtnCol := -1;
  FHoverBtnRow := -1;
  FHoverRow := -1;
  FPressBtnCol := -1;
  FPressBtnRow := -1;
  FEditing := False;
  FEditCol := -1;
  FEditRow := -1;
  FEditDataRow := -1;
  FFixedCols := 0;
  FFixedColsRight := 0;
  FCachedFixedRightStart := 0;
  FCachedFixedRightWidth := 0;
  FFooterHeight := 28;   { 값 상자와 그 위아래 여백이 들어가게 본문 행보다 조금 높다 }
  FHeaderClickCol := -1;
  FHeaderHeight := HEADER_HEIGHT;
  FHintRow := -1;
  ShowHint := True;
  ParentShowHint := False;
  FHoverHeaderCol := -1;
  FIndicator := TIndicator.Create(Self);
  FIndicator.OnChanged := IndicatorChanged;
  FMerges := TList<TMergeRange>.Create;
  FAutoMerges := TList<TMergeRange>.Create;
  FNullStyle := nsHighlight;
  FOptions := [goColResize, goAlternateRows, goGridLines, goIndicator, goRowPointer];
  FRowResizable := True;
  FResizing := False;
  FRowResizing := False;
  FSelectionMode := smCell;
  FShowFooter := False;
  FShowFooterFunction := False;
  FRowMoveFrom := -1;
  FRowMoveTo := -1;
  FShowEmptyText := True;
  FShowHeader := True;
  FFindHighlightColor := clRed;
  FRow := 0;
  FRows := TObjectList<TObject>.Create(True);
  FScrollLeft := 0;
  { 터치 끌기 스크롤은 기본으로 켠다 — 없던 동작이 생기는 것이라 기존 앱을 깨지 않는다. }
  FTouchScroll := True;
  { 주의: 기본은 영역 예약이다. 오버레이는 폭·높이를 아끼는 대신 그 자리의 콘텐츠를 가리는데,
    편집 가능한 그리드에서는 마지막 행을 편집할 때 가로바가 덮는 화면이 흔하다. }
  FHScrollBarStyle := sbsAuto;
  FVScrollBarStyle := sbsAuto;
  FSelection := TGridSelection.Create;
  FUndo := TGridUndoStack.Create;
  FUndoBatch := TList<TGridCellEdit>.Create;
  FUndoBatchSteps := TList<TGridUndoEntry>.Create;
  FUndoEnabled := True;
  FSelectedRows := TGridRowList.Create;
  FSortKeys := TList<TSortKey>.Create;
  FSortMap := TList<Integer>.Create;
  FFilters := TObjectDictionary<Integer, TColumnFilter>.Create([doOwnsValues]);
  FFilterExprs := TDictionary<Integer, string>.Create;
  FFilterEditCol := -1;
  { 루트는 항상 그룹이다 — 자식이 없으면 "필터 없음". }
  FFilterTree := TFilterNode.Create(fnkGroup);
  FFilteredMap := TList<Integer>.Create;
  FGroupColumns := TList<Integer>.Create;
  FDisplayRows := TList<TDisplayRow>.Create;
  FCollapsedGroups := TDictionary<string, Boolean>.Create;
  FGroupAggCache := TDictionary<string, string>.Create;
  FGroupAggPlain := TDictionary<string, string>.Create;
  FShowGroupSummaries := True;
  FStickyGroupHeaders := False;
  FShowGroupMarkers := True;
  FShowGroupByBoxClose := False;
  FGroupByCloseHover := False;
  FGrouping := TGridGrouping.Create(Self);
  FCustomMenuItems := TGridMenuItems.Create(Self, TGridMenuItem);
  FDefaultPopupMenus := True;
  FImageCache := TDictionary<string, ID2D1Bitmap>.Create;
  FImageCacheGen := 0;
  FCellBlobs := TDictionary<Int64, TBytes>.Create;
  // 전역 SC 테마에 맞춰 초기화한다. 테마 미초기화 시 IsDarkTheme 는 Light 로
  // 보므로(Vcl.Themes 규약), 다른 SC 컨트롤과 달리 그리드만 다크로 뜨던 문제를 막는다.
  if IsDarkTheme then
    FTheme := gtDark
  else
    FTheme := gtLight;

  FTopRow := 0;
  FUpdateCount := 0;
  FVisibleRowCount := 0;
  FVirtualRowCount := 0;

  CreateInplaceEditors;

  InitThemeColors(FTheme);
end;

{$REGION 'TGridEditors'}

class constructor TGridEditors.Create;
begin
  FItems := TDictionary<string, TGridEditorFactory>.Create;
end;

class destructor TGridEditors.Destroy;
begin
  FItems.Free;
end;

class procedure TGridEditors.Register(const AName: string; const AFactory: TGridEditorFactory);
begin
  if (Trim(AName) = '') or not Assigned(AFactory) then
  begin
    Exit;
  end;

  FItems.AddOrSetValue(LowerCase(Trim(AName)), AFactory);
end;

class procedure TGridEditors.Unregister(const AName: string);
begin
  FItems.Remove(LowerCase(Trim(AName)));
end;

class function TGridEditors.Find(const AName: string; out AFactory: TGridEditorFactory): Boolean;
begin
  Result := FItems.TryGetValue(LowerCase(Trim(AName)), AFactory);
end;

class function TGridEditors.Names: TArray<string>;
begin
  Result := FItems.Keys.ToArray;
end;

{$ENDREGION}

procedure TCustomGrid.CreateInplaceEditors;

  procedure Wire(AEditor: TCustomEdit);
  begin
    AEditor.Parent := Self;
    AEditor.Visible := False;
    AEditor.Standalone := False;      // 테두리 없음 + 사각 + 좁은 패딩(embedded)
    AEditor.ShowClearButton := False; // 셀에서 X 버튼 숨김
    AEditor.OnExit := EditorExit;
    AEditor.OnKeyDown := EditorKeyDown;
    AEditor.OnKeyPress := TellEditorChar;

    { 주의: Enter·Esc 를 편집기가 직접 받게 한다. 맡겨 두지 않으면 폼의 대화상자 키 처리가 먼저 가져가 편집기의
      키 처리(EditorKeyDown)에 닿지 않는다 — Enter 는 그리드의 CM_DIALOGKEY 가 삼켜 편집이 확정되지 않고,
      Esc 는 대화상자를 닫는다. Tab 은 편집을 열 때 그리드의 설정에 맞춰 정한다(ShowEditor). }
    AEditor.SpecialKeys := [eskReturn, eskEscape];
  end;

begin
  for var LKind := Low(TEditorKind) to High(TEditorKind) do
  begin
    FInplaceEditors[LKind] := nil;
  end;

  if FNamedEditors = nil then
  begin
    FNamedEditors := TDictionary<string, IGridInplaceEditor>.Create;
  end
  else
  begin
    FNamedEditors.Clear;
  end;

  { 텍스트 }
  var LText := TGridTextEdit.Create(Self);
  Wire(LText);
  LText.OnKeyPress := EditorKeyPress;   // ctNumber 숫자 필터
  FInplaceEditors[ekText] := LText;

  { 스핀 }
  var LSpin := TGridSpinInplaceEdit.Create(Self);
  Wire(LSpin);
  FInplaceEditors[ekSpin] := LSpin;

  { 콤보(자유입력) }
  var LCombo := TGridComboInplaceEdit.Create(Self);
  Wire(LCombo);
  LCombo.SelectionOnly := False;
  { 거르기는 <b>직접 친 글자</b>에만 걸린다(콤보의 DoChange) — 펼쳐서 열 때는 기존 값이 있어도 전체 목록이다. }
  LCombo.AutoFilter := True;
  FInplaceEditors[ekCombo] := LCombo;

  { 드롭다운(선택 전용) }
  var LDrop := TGridComboInplaceEdit.Create(Self);
  Wire(LDrop);
  LDrop.SelectionOnly := True;
  LDrop.AutoFilter := False;    // 선택 전용에서 기존값 일치 시 그 항목만 남아 변경 불가 → 필터 비활성
  FInplaceEditors[ekDropDown] := LDrop;

  { 날짜 }
  var LDate := TGridDateInplaceEdit.Create(Self);
  LDate.Parent := Self;
  LDate.Visible := False;
  LDate.ShowBorder := False;
  LDate.ShowSpinButtons := False;
  LDate.OnExit := EditorExit;
  LDate.OnKeyDown := EditorKeyDown;
  FInplaceEditors[ekDate] := LDate;

  { 메모(셀 아래 팝업 — 테두리 유지) }
  var LMemo := TGridMemoInplaceEdit.Create(Self);
  LMemo.Parent := Self;
  LMemo.Visible := False;
  LMemo.ScrollBars := ssBoth;
  LMemo.OnExit := EditorExit;
  LMemo.OnKeyDown := MemoEditorKeyDown;
  LMemo.OnKeyPress := TellEditorChar;
  FInplaceEditors[ekMemo] := LMemo;

  { 주의: 디자인 화면에서는 Visible = False 여도 컨트롤이 보인다(VCL 은 csNoDesignVisible 이 없으면 숨김을 무시한다) —
    칸 편집기는 셀을 편집할 때만 쓰는 부품이라 폼 디자이너에 빈 상자·▾ 로 드러나지 않게 한다. }
  for var LKind := Low(TEditorKind) to High(TEditorKind) do
  begin
    if Assigned(FInplaceEditors[LKind]) and ((FInplaceEditors[LKind] as TObject) is TControl) then
    begin
      var LCtl := TControl(FInplaceEditors[LKind] as TObject);
      LCtl.ControlStyle := LCtl.ControlStyle + [csNoDesignVisible];
    end;
  end;
end;

destructor TCustomGrid.Destroy;
begin
  TCrashReport.Breadcrumb('Grid.Destroy begin rows=' + IntToStr(FRows.Count));
  FOnScrollEnd := nil;
  FreeAndNil(FGrouping);
  FIndicator.Free;
  StopAutoScrollTimer;
  StopLoadingTimer;
  FChangeTracker.Free;
  FMerges.Free;
  FAutoMerges.Free;
  FSelection.Free;
  FUndoBatchSteps.Free;
  FUndoBatch.Free;
  FUndo.Free;
  FSortKeys.Free;
  FSortMap.Free;
  FFilteredMap.Free;
  FFilters.Free;
  FFilterExprs.Free;
  FreeAndNil(FFilterTree);
  FGroupColumns.Free;
  FDisplayRows.Free;
  FCollapsedGroups.Free;
  FGroupAggCache.Free;
  FGroupAggPlain.Free;
  FCustomMenuItems.Free;
  FImageCache.Free;
  FCellBlobs.Free;
  FGroupMarkerHint.Free;
  FSelectedRows.Free;
  FRows.Free;
  FColumns.Free;
  FDetailColumns.Free;
  FStyleRules.Free;
  FRuleStatsCache.Free;
  FFooterCache.Free;
  FreeAndNil(FHeaderCheckCache);
  FreeAndNil(FGroupChildCounts);
  FActiveEditor := nil;
  for var LKind := Low(TEditorKind) to High(TEditorKind) do
  begin
    FInplaceEditors[LKind] := nil;
  end;
  { 인터페이스 참조만 끊는다 — 편집기 컨트롤 자체는 Owner(=이 그리드)가 해제한다. }
  FreeAndNil(FNamedEditors);
  TCrashReport.Breadcrumb('Grid.Destroy calling inherited');
  inherited;
end;

procedure TCustomGrid.CloseEdit(AAccept: Boolean);
begin
  HideEditor(AAccept);
end;

procedure TCustomGrid.SetEditorMode(AValue: Boolean);
begin
  if AValue = FEditing then
    Exit;

  if AValue then
    ShowEditor
  else
    HideEditor(True);
end;

procedure TCustomGrid.AutoFitColumn(AColIndex: Integer);
var
  LMaxW, LW, LRowCount: Integer;
begin
  if (AColIndex < 0) or (AColIndex >= FColumns.Count) then
    Exit;

  { 헤더 타이틀 너비 — 정렬/필터 버튼이 호버 시 나타날 영역까지 감안해야
    헤더 텍스트가 아이콘에 가려지지 않는다. }
  var LHeaderW := MeasureTextWidth(FColumns[AColIndex].Title);
  if FColumns[AColIndex].Sortable and (goSorting in FOptions) then
    Inc(LHeaderW, SortBtnW);

  if FColumns[AColIndex].Filterable and (goFiltering in FOptions) then
    Inc(LHeaderW, FilterBtnW);
  LMaxW := LHeaderW;

  { 데이터 행 스캔 (최대 200행 샘플링 — 대용량 결과 성능 보장) }
  LRowCount := Min(GetRowCount, 200);
  for var R := 0 to LRowCount - 1 do
  begin
    var LText := GetCell(AColIndex, MapRow(R));
    if LText = NullMarker then
      LText := '<NULL>';
    if LText <> '' then
    begin
      LW := MeasureTextWidth(LText);
      if LW > LMaxW then
        LMaxW := LW;
    end;
  end;

  LMaxW := LMaxW + ScaledAutoFitPadding;
  LMaxW := Max(LMaxW, Sc96(FColumns[AColIndex].MinWidth));

  { 그리드 너비의 60%와 FAutoFitMaxWidth 중 작은 값으로 제한 }
  var LMaxLimit := Min(Sc96(FAutoFitMaxWidth), MulDiv(ClientWidth, 60, 100));
  LMaxW := Min(LMaxW, LMaxLimit);

  FColumns[AColIndex].Width := MulDiv(LMaxW, 96, FCurrentPPI);
  Invalidate;
end;

procedure TCustomGrid.InferColumnType(AColIndex: Integer);
const
  SAMPLE_LIMIT = 200;
var
  LCol: TGridColumn;
  LRowCount, LChecked, LNumeric, LDate, LBool: Integer;
  LDummyD: Double;
  LDummyDT: TDateTime;
  LFmt: TFormatSettings;
begin
  if (AColIndex < 0) or (AColIndex >= FColumns.Count) then
  begin
    Exit;
  end;

  LCol := FColumns[AColIndex];
  { DeclType 기반 판정이 이미 내려진 컬럼은 존중 }
  if LCol.ColumnType <> ctText then
  begin
    Exit;
  end;

  LFmt := TFormatSettings.Invariant;
  LRowCount := Min(GetRowCount, SAMPLE_LIMIT);
  if LRowCount = 0 then
  begin
    Exit;
  end;

  LChecked := 0;
  LNumeric := 0;
  LDate := 0;
  LBool := 0;

  for var R := 0 to LRowCount - 1 do
  begin
    var LText := GetCell(AColIndex, MapRow(R));
    if (LText = '') or (LText = NullMarker) then
    begin
      Continue;
    end;

    Inc(LChecked);

    { 숫자 (',' 천단위 구분자 허용) }
    if TryReadNumber(LText, LDummyD) then
      Inc(LNumeric);
    { 날짜/시간 — 다양한 구분자 허용 }
    if TryStrToDateTime(LText, LDummyDT) or
       TryStrToDateTime(LText, LDummyDT, LFmt) or
       TryStrToDate(LText, LDummyDT) or
       TryStrToDate(LText, LDummyDT, LFmt) then
      Inc(LDate);
    { 불리언 — 흔한 표현 }
    var LLower := LText.Trim.ToLower;
    if (LLower = 'true') or (LLower = 'false') or
       (LLower = 't') or (LLower = 'f') or
       (LLower = 'yes') or (LLower = 'no') or
       (LLower = '0') or (LLower = '1') then
      Inc(LBool);
  end;

  if LChecked = 0 then
  begin
    Exit;
  end;

  { 90% 이상 일관되면 타입 결정. 우선순위: number > date > boolean.
    숫자가 불리언(0/1)과 중복될 수 있으므로 숫자 우선. }
  if LNumeric * 10 >= LChecked * 9 then
    LCol.ColumnType := ctNumber
  else
  if LDate * 10 >= LChecked * 9 then
    LCol.ColumnType := ctDate
  else
  if LBool * 10 >= LChecked * 9 then
    LCol.ColumnType := ctBoolean;
end;

procedure TCustomGrid.InferTypeAndAutoFit(AColIndex: Integer);
const
  SAMPLE_LIMIT = 200;
var
  LCol: TGridColumn;
  LRowCount, LChecked, LNumeric, LDate, LBool: Integer;
  LMaxW, LW: Integer;
  LDoInfer: Boolean;
  LDummyD: Double;
  LDummyDT: TDateTime;
  LFmt: TFormatSettings;
begin
  if (AColIndex < 0) or (AColIndex >= FColumns.Count) then
    Exit;

  LCol := FColumns[AColIndex];

  { 타입 추론은 InferColumnType 과 동일하게 ctText 컬럼에서만 수행한다.
    AutoFitColumn 은 타입과 무관하게 항상 수행. }
  LDoInfer := LCol.ColumnType = ctText;

  { --- AutoFitColumn 의 헤더 너비 산출과 동일 --- }
  LMaxW := MeasureTextWidth(FColumns[AColIndex].Title);
  if FColumns[AColIndex].Sortable and (goSorting in FOptions) then
    Inc(LMaxW, SortBtnW);
  if FColumns[AColIndex].Filterable and (goFiltering in FOptions) then
    Inc(LMaxW, FilterBtnW);

  { 두 메서드 모두 Min(GetRowCount, 200) 동일 샘플 — InferColumnType 은
    SAMPLE_LIMIT, AutoFitColumn 은 리터럴 200 으로 같은 값. }
  LRowCount := Min(GetRowCount, SAMPLE_LIMIT);

  LFmt := TFormatSettings.Invariant;
  LChecked := 0;
  LNumeric := 0;
  LDate := 0;
  LBool := 0;

  for var R := 0 to LRowCount - 1 do
  begin
    var LText := GetCell(AColIndex, MapRow(R));

    { --- AutoFitColumn 의 셀 너비 측정 (NULL 마커는 '<NULL>' 로 치환) --- }
    var LFitText := LText;
    if LFitText = NullMarker then
      LFitText := '<NULL>';

    if LFitText <> '' then
    begin
      LW := MeasureTextWidth(LFitText);
      if LW > LMaxW then
        LMaxW := LW;
    end;

    { --- InferColumnType 의 타입 카운팅 (ctText 컬럼에서만) --- }
    if LDoInfer then
    begin
      if (LText = '') or (LText = NullMarker) then
        Continue;

      Inc(LChecked);

      if TryReadNumber(LText, LDummyD) then
        Inc(LNumeric);
      if TryStrToDateTime(LText, LDummyDT) or
         TryStrToDateTime(LText, LDummyDT, LFmt) or
         TryStrToDate(LText, LDummyDT) or
         TryStrToDate(LText, LDummyDT, LFmt) then
        Inc(LDate);

      var LLower := LText.Trim.ToLower;
      if (LLower = 'true') or (LLower = 'false') or
         (LLower = 't') or (LLower = 'f') or
         (LLower = 'yes') or (LLower = 'no') or
         (LLower = '0') or (LLower = '1') then
        Inc(LBool);
    end;
  end;

  { --- 타입 결정 — InferColumnType 과 동일 (LChecked = 0 이면 변경 없음) --- }
  if LDoInfer and (LChecked > 0) then
  begin
    if LNumeric * 10 >= LChecked * 9 then
      LCol.ColumnType := ctNumber
    else
    if LDate * 10 >= LChecked * 9 then
      LCol.ColumnType := ctDate
    else
    if LBool * 10 >= LChecked * 9 then
      LCol.ColumnType := ctBoolean;
  end;

  { --- 너비 확정 — AutoFitColumn 과 동일 --- }
  LMaxW := LMaxW + ScaledAutoFitPadding;
  LMaxW := Max(LMaxW, Sc96(FColumns[AColIndex].MinWidth));

  var LMaxLimit := Min(Sc96(FAutoFitMaxWidth), MulDiv(ClientWidth, 60, 100));
  LMaxW := Min(LMaxW, LMaxLimit);

  FColumns[AColIndex].Width := MulDiv(LMaxW, 96, FCurrentPPI);
  Invalidate;
end;

function TCustomGrid.AddRow: Integer;
var
  LRow: TRowData;
begin
  DataChanged;

  { 가상 모드는 셀 저장소(FRows)를 쓰지 않는다 — 여기에 추가하면 FVirtualRowCount 크기의 FSortMap 에
    엉뚱한 인덱스가 섞여 뷰 매핑이 중복된다. InsertRow/DeleteRow 와 동일하게 내부 모드에서만 허용. }
  if FDataMode <> gdmInternal then
    Exit(-1);

  LRow := TRowData.Create;
  LRow.RowHeight := 0;
  SetLength(LRow.Cells, FColumns.Count);
  FRows.Add(LRow);
  Result := FRows.Count - 1;

  FSortMap.Add(Result);

  { 주의: 표시 순서에 넣은 <b>뒤에</b> 기록한다 — 스냅샷이 화면 위치를 함께 담는다. }
  RecordRowInserted(Result);

  { 활성 필터가 있으면 FFilteredMap 을 재구성한다 — FSortMap 만 갱신하면 필터맵과 불일치해
    GetRowCount 과다·MapRow 오행이 된다(데이터 무결성). 배치 중(FUpdateCount>0)에는 EndUpdate 가
    1회 재구성하므로 여기서는 즉시 모드에서만 수행(대량 추가 O(n^2) 회피). }
  if HasActiveFilters and (FUpdateCount = 0) then
    RebuildFilterMap;

  if FUpdateCount = 0 then
  begin
    UpdateIndicatorOffset;
    if UseDisplayRows then
      RebuildRows;
    UpdateScrollBars;
    Invalidate;
  end;
end;

function TCustomGrid.AddEditableRow: Integer;
begin
  if FDataMode <> gdmInternal then
  begin
    Exit(-1);
  end;

  if FChangeTracker = nil then
  begin
    Exit(AddRow);
  end;

  InsertEditableRow(FRows.Count);
  Result := FRows.Count - 1;
end;

procedure TCustomGrid.SetRowCells(ARow: Integer; const AValues: TArray<string>);
var
  LRow: TRowData;
begin
  DataChanged;

  { 가상 모드는 셀 저장소가 없으므로 셀 단위 SetCell 과 동일하게 처리한다. }
  if FDataMode = gdmVirtual then
  begin
    if Assigned(FOnSetCellText) then
      for var J := 0 to High(AValues) do
        FOnSetCellText(Self, J, ARow, AValues[J]);
    Exit;
  end;

  if (ARow < 0) or (ARow >= FRows.Count) then
    Exit;

  LRow := TRowData(FRows[ARow]);

  { 셀 단위 SetCell 반복과 정확히 동일한 최종 상태:
    - 인덱스 0..High(AValues) 는 AValues 값
    - AValues 가 컬럼 수보다 짧으면 나머지는 빈 문자열 패딩 (SetCell 미호출 시와 동일)
    - AValues 가 컬럼 수보다 길면 SetCell 이 배열을 확장하던 것과 동일하게 더 긴 길이 유지 }
  LRow.Cells := Copy(AValues);
  if Length(LRow.Cells) < FColumns.Count then
    SetLength(LRow.Cells, FColumns.Count);

  if FUpdateCount = 0 then
    InvalidateRow(ARow);
end;

procedure TCustomGrid.BeginUpdate;
begin
  Inc(FUpdateCount);
end;

function TCustomGrid.CanToggleCheck(ACol, ARow: Integer): Boolean;
begin
  Result := False;

  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  if GetEffectiveEditorKind(ACol) <> ekCheckBox then
  begin
    Exit;
  end;

  if FColumns[ACol].CheckMode = cmNever then
  begin
    Exit;
  end;

  if (ARow < 0) or (ARow >= GetRowCount) then
  begin
    Exit;
  end;

  { 그룹 머리글·디테일·새 항목 줄에는 바꿀 값이 없다. }
  if (IsGrouped and IsGroupRow(ARow)) or IsDetailRow(ARow) or IsNewItemRow(ARow) then
  begin
    Exit;
  end;

  { 행별 관문 — cmAlways 보다 먼저 본다. 「마감된 행」은 조회 전용 그리드에서도 못 고른다. }
  if not CanCheckRow(ACol, MapRow(ARow)) then
  begin
    Exit;
  end;

  { 주의: cmAlways 는 goReadOnly·컬럼 ReadOnly 를 넘어선다 — 그것이 이 값의 목적이다. }
  if FColumns[ACol].CheckMode = cmAlways then
  begin
    Exit(Enabled);
  end;

  { cmEdit — 편집이 열려 있어야 바뀐다. }
  if goReadOnly in FOptions then
  begin
    Exit;
  end;

  Result := Enabled and not FColumns[ACol].ReadOnly;
end;

function TCustomGrid.KeyedCheckColumn(ACol: Integer; out AKeyCol: Integer): Boolean;
begin
  AKeyCol := -1;

  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit(False);
  end;

  var LKeyCol := FColumns[ACol].FCheckKeyColumn;
  { 자기 자신·범위 밖·키로 기억하는 다른 체크 열은 키가 될 수 없다(뒤의 둘은 끝없이 서로를 읽는다). }
  if (LKeyCol < 0) or (LKeyCol >= FColumns.Count) or (LKeyCol = ACol) or (FColumns[LKeyCol].FCheckKeyColumn >= 0) then
  begin
    Exit(False);
  end;

  AKeyCol := LKeyCol;
  Result := True;
end;

procedure TCustomGrid.DoCheckChange(ACol: Integer);
begin
  if Assigned(FOnCheckChange) then
  begin
    FOnCheckChange(Self, ACol);
  end;
end;

function TCustomGrid.CanCheckRow(ACol, ADataRow: Integer): Boolean;
begin
  Result := True;

  { 키로 기억하는 열: 키가 없는 행(합계 행 따위)은 기억할 것이 없다. }
  var LKeyCol: Integer;
  if FHasKeyedChecks and (ADataRow >= 0) and KeyedCheckColumn(ACol, LKeyCol) and (GetCell(LKeyCol, ADataRow) = '') then
  begin
    Exit(False);
  end;

  if (ADataRow >= 0) and Assigned(FOnCanCheck) then
  begin
    FOnCanCheck(Self, ACol, ADataRow, Result);
  end;
end;

function TCustomGrid.CanEdit: Boolean;
var
  LCanEdit: Boolean;
begin
  Result := False;

  { 그룹헤더 행에서는 편집 금지 }
  if IsGrouped and IsGroupRow(FRow) then
    Exit;

  { 디테일 행은 선택·이동만 되고 편집은 없다(설계 범위). }
  if IsDetailRow(FRow) then
  begin
    Exit;
  end;

  if goReadOnly in FOptions then
    Exit;

  if (FCol < 0) or (FCol >= FColumns.Count) then
    Exit;

  if FColumns[FCol].ReadOnly then
    Exit;

  if FColumns[FCol].ColumnType = ctBlob then
    Exit;

  if (FRow < 0) or (FRow >= GetRowCount) then
    Exit;

  if (FChangeTracker <> nil) and
     (FChangeTracker.GetRowState(MapRow(FRow)) = rsDeleted) then
    Exit;

  LCanEdit := True;
  if Assigned(FOnCanEdit) then
    // 다른 이벤트와 같이 데이터 행을 넘긴다 — 붙여넣기 경로(EditCellValue)도 데이터 행으로 묻는다.
    FOnCanEdit(Self, FCol, MapRow(FRow), LCanEdit);

  Result := LCanEdit;
end;

function TCustomGrid.CellRect(ACol, ARow: Integer): TRect;
var
  LX, LY, LH: Integer;
begin
  { 배치는 슬롯 하나가 답한다 — 이 규칙이 CellRect·MergedCellRect·ColAtX 에 따로 있으면
    하나만 놓쳐도 위치가 어긋난다. }
  LY := RowTop(ARow);
  { 주의: 미리보기 밴드는 셀이 아니다 — 행 높이에서 빼야 편집기·클릭 판정이 그 자리를 덮지 않는다. }
  LH := GetActualRowHeight(ARow) - PreviewBandHeight(ARow);

  var LW := Sc96(FColumns[ACol].Width);
  var LSlot: TGridCellSlot;

  if SlotOfColumnInRow(ACol, ARow, LSlot) then
  begin
    LX := SlotScreenX(LSlot);

    { 주의: 슬롯 폭을 쓴다 — 다중 줄에서 마지막 컬럼은 남는 폭만큼 늘어나 있다. }
    LW := LSlot.Width;

    if RowLineCount > 1 then
    begin
      var LLineTop: Integer;
      var LLineH: Integer;
      LineBounds(LH, LSlot.Line, LSlot.LineSpan, LLineTop, LLineH);

      LY := LY + LLineTop;
      LH := LLineH;
    end;
  end
  else
    LX := IndicatorOffset + ColLeft(ACol) - FScrollLeft;

  Result := Rect(LX, LY, LX + LW, LY + LH);

  { 머지 앵커이면 머지 영역 반환 }
  var LMergeC: TMergeRange;
  if (MergeCount > 0) and FindMerge(ACol, ARow, LMergeC) and
     (LMergeC.Col = ACol) and (LMergeC.Row = ARow) then
    Result := MergedCellRect(LMergeC);
end;

procedure TCustomGrid.Clear;
begin
  DataChanged;

  HideEditor(False);
  FRows.Clear;
  FMerges.Clear;
  FSortMap.Clear;
  FFilteredMap.Clear;   { 활성 필터가 있어도 빈 그리드로 — 미정리 시 GetRowCount 가 옛 필터 카운트로 유령 행 표시 }
  ClearSelectionAndNotify;
  if FChangeTracker <> nil then
    FChangeTracker.Clear;
  { 행 번호를 열쇠로 든 바이너리 — 비우지 않으면 다음에 채운 행이 앞 문서의 것을 제 것으로 내놓는다. }
  FCellBlobs.Clear;
  { 실행 취소 기록도 행 번호를 들고 있다 — 남기면 Ctrl+Z 가 앞 문서의 값을 새 문서의 같은 번호 행에 쓴다. }
  FUndo.Clear;
  FRow := 0;
  FCol := 0;
  FTopRow := 0;
  FScrollLeft := 0;

  if IsGrouped then
    FDisplayRows.Clear;
  FCollapsedGroups.Clear;

  if FUpdateCount = 0 then
  begin
    UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TCustomGrid.ClearMerges;
begin
  FMerges.Clear;
  Invalidate;
end;

function TCustomGrid.ColAtX(AX: Integer): Integer;
begin
  Result := -1;

  if AX >= DataRight then
  begin
    Exit;
  end;

  var LSlots := CellSlots;

  { 주의: 고정 영역을 먼저 본다 — 스크롤 셀이 그 밑을 지나가므로 순서를 뒤집으면
    눈에 보이는 것과 다른 컬럼이 잡힌다. }
  for var LPass := 0 to 2 do
  begin
    var LKind := gfkLeft;
    if LPass = 1 then
    begin
      LKind := gfkRight;
    end
    else
    if LPass = 2 then
    begin
      LKind := gfkNone;
    end;

    for var S := 0 to High(LSlots) do
    begin
      if LSlots[S].Fixed <> LKind then
      begin
        Continue;
      end;

      var LSX := SlotScreenX(LSlots[S]);
      if (AX >= LSX) and (AX < LSX + LSlots[S].Width) then
      begin
        Exit(LSlots[S].Col);
      end;
    end;
  end;
end;

function TCustomGrid.CellColAtPos(AX, AY: Integer): Integer;
begin
  var LLines := RowLineCount;
  if LLines <= 1 then
  begin
    { 평면 그리드는 줄이 하나라 X 만으로 충분하다. }
    Exit(ColAtX(AX));
  end;

  Result := -1;

  var LRow := RowAtY(AY);
  if LRow < 0 then
  begin
    Exit(ColAtX(AX));
  end;

  var LRowTop := RowTop(LRow);
  var LRowH := GetActualRowHeight(LRow);
  var LLine := LineAtOffset(LRowH, AY - LRowTop);

  var LSlots := SlotsForRow(LRow);
  for var S := 0 to High(LSlots) do
  begin
    { 이 줄을 덮는 슬롯만 본다 — 세로로 늘어난 컬럼은 여러 줄을 덮는다. }
    if (LLine < LSlots[S].Line) or (LLine >= LSlots[S].Line + LSlots[S].LineSpan) then
    begin
      Continue;
    end;

    var LSX := SlotScreenX(LSlots[S]);
    if (AX >= LSX) and (AX < LSX + LSlots[S].Width) then
    begin
      Exit(LSlots[S].Col);
    end;
  end;
end;

function TCustomGrid.NextCellCol(ACol, ADelta: Integer): Integer;
begin
  Result := ACol;

  var LCur: TGridCellSlot;
  if not SlotOfColumn(ACol, LCur) then
  begin
    { 슬롯이 없는 컬럼(숨김 등)은 옛 방식대로 인덱스로 움직인다. }
    Exit(Max(0, Min(FColumns.Count - 1, ACol + ADelta)));
  end;

  var LSlots := CellSlots;
  var LBest := -1;

  for var S := 0 to High(LSlots) do
  begin
    if LSlots[S].Col = ACol then
    begin
      Continue;
    end;

    { 줄이 겹치지 않으면 같은 줄이 아니다. }
    if (LSlots[S].Line >= LCur.Line + LCur.LineSpan) or
       (LCur.Line >= LSlots[S].Line + LSlots[S].LineSpan) then
    begin
      Continue;
    end;

    if ADelta > 0 then
    begin
      if LSlots[S].Col < ACol then
      begin
        Continue;
      end;

      if (LBest < 0) or (LSlots[S].Col < LBest) then
      begin
        LBest := LSlots[S].Col;
      end;
    end
    else
    begin
      if LSlots[S].Col > ACol then
      begin
        Continue;
      end;

      if (LBest < 0) or (LSlots[S].Col > LBest) then
      begin
        LBest := LSlots[S].Col;
      end;
    end;
  end;

  if LBest >= 0 then
  begin
    Result := LBest;
  end;
end;

function TCustomGrid.NearestColInLine(ACol, ATargetLine: Integer): Integer;
begin
  Result := -1;

  var LCur: TGridCellSlot;
  if not SlotOfColumn(ACol, LCur) then
  begin
    Exit;
  end;

  { 주의: 같은 패스끼리만 가로 거리를 비교한다 — 슬롯 X 는 패스마다 0 부터 다시 센다. }
  var LSlots := CellSlots;
  var LBestDist := 0;

  for var S := 0 to High(LSlots) do
  begin
    if LSlots[S].Fixed <> LCur.Fixed then
    begin
      Continue;
    end;

    if (ATargetLine < LSlots[S].Line) or
       (ATargetLine >= LSlots[S].Line + LSlots[S].LineSpan) then
    begin
      Continue;
    end;

    var LDist := Abs(LSlots[S].X - LCur.X);
    if (Result < 0) or (LDist < LBestDist) then
    begin
      LBestDist := LDist;
      Result := LSlots[S].Col;
    end;
  end;
end;

function TCustomGrid.NextCellLine(ACol, ADelta: Integer; out ANewCol: Integer): Boolean;
begin
  Result := False;
  ANewCol := ACol;

  var LLines := RowLineCount;
  if LLines <= 1 then
  begin
    Exit;
  end;

  var LCur: TGridCellSlot;
  if not SlotOfColumn(ACol, LCur) then
  begin
    Exit;
  end;

  var LTarget: Integer;
  if ADelta > 0 then
  begin
    LTarget := LCur.Line + LCur.LineSpan;
  end
  else
  begin
    LTarget := LCur.Line - 1;
  end;

  if (LTarget < 0) or (LTarget >= LLines) then
  begin
    Exit;
  end;

  var LBest := NearestColInLine(ACol, LTarget);
  if (LBest < 0) or (LBest = ACol) then
  begin
    Exit;
  end;

  ANewCol := LBest;
  Result := True;
end;

function TCustomGrid.GetCellBoundingRect(ACol, ARow: Integer): TRect;
begin
  Result := CellRect(ACol, ARow);
end;

function TCustomGrid.GetRowAt(AY: Integer): Integer;
begin
  Result := RowAtY(AY);
end;

function TCustomGrid.GetColAt(AX: Integer): Integer;
begin
  Result := ColAtX(AX);
end;

function TCustomGrid.ColLeft(AColIndex: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to AColIndex - 1 do
  begin
    if FColumns[I].Visible then
      Result := Result + Sc96(FColumns[I].Width);
  end;
end;

{ 값이 없는 셀 — 비었거나 공백뿐이거나 NULL 표시 }
function IsBlankCellText(const AText: string): Boolean;
begin
  Result := (AText = NullMarker) or (AText.Trim = '');
end;

function TCustomGrid.FooterValue(ACol: Integer): string;
begin
  Result := CalcFooterValue(ACol);
end;

procedure TCustomGrid.NotifyDataChanged;
begin
  DataChanged;
end;

function TCustomGrid.CalcFooterValue(ACol: Integer): string;
begin
  { 앱이 정한 글이 집계보다 먼저다 }
  if (ACol >= 0) and (ACol < FColumns.Count) and (FColumns[ACol].FooterText <> '') then
  begin
    Exit(FColumns[ACol].FooterText);
  end;

  var LUnread: Integer;
  Result := ReadFooter(ACol, LUnread);
end;

function TCustomGrid.FooterUnreadCount(ACol: Integer): Integer;
begin
  ReadFooter(ACol, Result);
end;

function TCustomGrid.ReadFooter(ACol: Integer; out AUnread: Integer): string;
begin
  if (FDataMode <> gdmInternal) and not FFooterCacheInVirtualMode then
  begin
    Exit(ComputeFooterValue(ACol, AUnread));
  end;

  var LRows := FSortMap.Count;
  if (FFooterCacheStamp <> FDataStamp) or (FFooterCacheRows <> LRows) then
  begin
    FFooterCache.Clear;
    FFooterCacheStamp := FDataStamp;
    FFooterCacheRows := LRows;
  end;

  var LCached: TPair<string, Integer>;
  if not FFooterCache.TryGetValue(ACol, LCached) then
  begin
    LCached.Key := ComputeFooterValue(ACol, LCached.Value);
    FFooterCache.Add(ACol, LCached);
  end;

  AUnread := LCached.Value;
  Result := LCached.Key;
end;

procedure TCustomGrid.DataChanged;
begin
  Inc(FDataStamp);
end;

function TCustomGrid.ComputeFooterValue(ACol: Integer; out AUnread: Integer): string;
begin
  Result := '';
  AUnread := 0;
  if (ACol < 0) or (ACol >= FColumns.Count) then
    Exit;

  var LFunc := FColumns[ACol].FooterFunction;
  if (LFunc = ffNone) or (FSortMap.Count = 0) then
    Exit;

  { 주의: 화면 행이 아니라 데이터 행(FSortMap — 필터를 지난 모든 행)을 돈다. 화면 행을 돌면 그룹을 접을 때마다
    전체 합계가 접은 만큼 작아진다. }
  if LFunc = ffCount then
  begin
    Exit(IntToStr(FSortMap.Count));
  end;

  { Sum/Average/Max/Min: 숫자 값 필요 }
  var LTotal := TotalOf(ACol);
  AUnread := LTotal.Unread;
  Result := LTotal.Text(LFunc, TotalFormat(ACol));
end;

function TCustomGrid.TotalOf(ACol: Integer): TGridTotal;
begin
  Result := Default(TGridTotal);
  Result.IsReal := IsRealColumn(ACol);
  for var I := 0 to FSortMap.Count - 1 do
  begin
    AddCellTo(Result, ACol, FSortMap[I]);
  end;
end;

function TCustomGrid.TotalFormat(ACol: Integer): string;
begin
  Result := if FColumns[ACol].ColumnType = ctNumber then FColumns[ACol].DisplayFormat else '';
  if Result = '' then
  begin
    Result := ShownFormat(ACol);
  end;
end;

function TCustomGrid.PlainFooterValue(ACol: Integer): string;
begin
  { 앱이 정한 글과 개수는 보이는 그대로, 합계는 서식 없는 수로 }
  Result := CalcFooterValue(ACol);
  if (Result <> '') and (FColumns[ACol].FooterText = '') and (FColumns[ACol].FooterFunction <> ffCount) then
  begin
    Result := TotalOf(ACol).Value(FColumns[ACol].FooterFunction).PlainText;
  end;
end;

procedure TCustomGrid.AddCellTo(var ATotal: TGridTotal; ACol, ADataRow: Integer);
begin
  var LValue: TGridCellValue;
  if ReadCellValue(ACol, ADataRow, LValue) then
  begin
    case LValue.Kind of
      gvkDecimal:
        ATotal.Exact.Add(LValue.Exact);
      gvkReal:
        if IsNan(LValue.Real) then
        begin
          Inc(ATotal.Unread);
        end
        else
        begin
          ATotal.IsReal := True;
          ATotal.Reals.Add(LValue.Real);
        end;
      gvkDate:
        Inc(ATotal.Unread);
    end;

    Exit;
  end;

  var LText := GetCell(ACol, ADataRow);
  if ATotal.IsReal then
  begin
    var LReal: Double;
    if TryReadNumber(LText, LReal) then
    begin
      ATotal.Reals.Add(LReal);
      Exit;
    end;
  end
  else
  if ATotal.Exact.TryAdd(LText) then
  begin
    Exit;
  end;

  if not IsBlankCellText(LText) then
  begin
    Inc(ATotal.Unread);
  end;
end;

function TCustomGrid.RowWriteError(ADataRow: Integer): string;
begin
  Result := '';
end;

function TCustomGrid.SavesRecords: Boolean;
begin
  Result := False;
end;

function TCustomGrid.IsAppendRow(ADataRow: Integer): Boolean;
begin
  Result := False;
end;

function TCustomGrid.WriteRows(var ACells: TArray<TGridCellWrite>; var ARefused: TArray<TGridRefusedCell>;
  ADroppedLines: Integer; AAsk: Boolean; out AChanged: Integer): Boolean;
begin
  AChanged := 0;
  Result := False;
end;

function TCustomGrid.WroteRows(var ACells: TArray<TGridCellWrite>; var ARefused: TArray<TGridRefusedCell>;
  ADroppedLines: Integer; AAsk: Boolean; out AChanged: Integer): Boolean;
begin
  AChanged := 0;
  var LManyRows := False;
  for var I := 1 to High(ACells) do
  begin
    if ACells[I].DataRow <> ACells[0].DataRow then
    begin
      LManyRows := True;

      Break;
    end;
  end;

  Result := LManyRows and SavesRecords and WriteRows(ACells, ARefused, ADroppedLines, AAsk, AChanged);
end;

function TCustomGrid.EditContext(ACol: Integer): TInplaceEditContext;
begin
  Result := FColumns[ACol].ToEditContext;
end;

function TCustomGrid.IsRealColumn(ACol: Integer): Boolean;
begin
  Result := False;
end;

function TCustomGrid.ColumnValueKind(ACol: Integer): TGridValueKind;
begin
  Result := gvkText;
end;

function TCustomGrid.ReadCellValue(ACol, ADataRow: Integer; out AValue: TGridCellValue): Boolean;
begin
  AValue := Default(TGridCellValue);
  Result := False;
end;

function TCustomGrid.ShownFormat(ACol: Integer): string;
begin
  Result := '';
end;

function TCustomGrid.CellValueText(ACol, ADataRow: Integer): string;
begin
  var LValue: TGridCellValue;
  Result := if (ColumnValueKind(ACol) <> gvkText) and ReadCellValue(ACol, ADataRow, LValue) then LValue.PlainText
    else GetCell(ACol, ADataRow);
end;

function TCustomGrid.TryGetFieldNumber(ACol, ADataRow: Integer; ADate: Boolean; out AValue: Double): Boolean;
begin
  AValue := 0;
  Result := False;
  var LKind := ColumnValueKind(ACol);
  if (LKind = gvkText) or ((LKind = gvkDate) <> ADate) then
  begin
    Exit;
  end;

  var LValue: TGridCellValue;
  Result := ReadCellValue(ACol, ADataRow, LValue) and LValue.TryToDouble(AValue);
end;

function TCustomGrid.TryGetCellNumber(ACol, ADataRow: Integer; out AValue: Double): Boolean;
begin
  var LValue: TGridCellValue;
  Result := if ReadCellValue(ACol, ADataRow, LValue) then (LValue.Kind <> gvkDate) and LValue.TryToDouble(AValue)
    else TryReadNumber(GetCell(ACol, ADataRow), AValue);
end;

function TGridCellValue.Format(const AFormat: string): string;
begin
  case Kind of
    gvkDecimal:
      Result := Exact.Format(AFormat);
    gvkReal:
      Result := FormatFloat(AFormat, Real);
    gvkDate:
      Result := FormatDateTime(AFormat, Real);
  else
    Result := '';
  end;
end;

function TGridCellValue.PlainText(ADecimalPoint: Char): string;
begin
  Result := '';
  case Kind of
    gvkDecimal:
      Result := Exact.ToText(0, ADecimalPoint);
    gvkReal:
      Result := if IsNan(Real) or IsInfinite(Real) then FloatToStr(Real)
        else TDecimal.FromDouble(Real).ToText(0, ADecimalPoint);
    gvkDate:
      begin
        Result := FormatDateTime('yyyy"-"mm"-"dd', Real);
        if Frac(Real) <> 0 then
        begin
          Result := Result + FormatDateTime(' hh":"nn":"ss', Real);
          { 초보다 잘게 적힌 시각도 잃지 않는다 }
          var LFraction := FormatDateTime('zzz', Real);
          if LFraction <> '000' then
          begin
            Result := Result + '.' + LFraction;
          end;
        end;
      end;
  end;
end;

function TGridCellValue.TryToDouble(out AValue: Double): Boolean;
begin
  AValue := Real;
  case Kind of
    gvkDecimal:
      Result := Exact.TryToDouble(AValue);
    gvkReal, gvkDate:
      Result := not IsNan(Real);
  else
    Result := False;
  end;
end;

procedure TGridTotal.Merge(const AOther: TGridTotal);
begin
  IsReal := IsReal or AOther.IsReal;
  Reals.Merge(AOther.Reals);
  Exact.Merge(AOther.Exact);
  Inc(Unread, AOther.Unread);
end;

function TGridTotal.Value(AFunction: TFooterFunction): TGridCellValue;
begin
  Result := Default(TGridCellValue);
  Result.Kind := gvkEmpty;
  if IsReal and (Reals.Count > 0) then
  begin
    Result.Kind := gvkReal;
    case AFunction of
      ffSum: Result.Real := Reals.Sum;
      ffAverage: Result.Real := Reals.Average;
      ffMax: Result.Real := Reals.Max;
      ffMin: Result.Real := Reals.Min;
    end;
  end;

  if not IsReal and (Exact.Count > 0) then
  begin
    Result.Kind := gvkDecimal;
    case AFunction of
      ffSum: Result.Exact := Exact.Sum;
      ffAverage: Result.Exact := Exact.Average;
      ffMax: Result.Exact := Exact.Max;
      ffMin: Result.Exact := Exact.Min;
    end;
  end;
end;

function TGridTotal.Text(AFunction: TFooterFunction; const AFormat: string): string;
begin
  Result := Value(AFunction).Format(if AFormat <> '' then AFormat else '#,##0.##');
end;

function TCustomGrid.FixedRowsTop: Integer;
begin
  { 필터 행은 헤더 바로 아래에 붙는다 — 데이터 시작점을 그만큼 더 내린다. }
  if FShowHeader then
    Result := HeaderTotalHeight + GetExtraTopHeight + FilterRowHeight
  else
    Result := GetExtraTopHeight;
end;

function TCustomGrid.EffectiveFixedRows: Integer;
begin
  if (FFixedRows <= 0) or IsGrouped then
  begin
    Exit(0);
  end;

  var LDataRows := GetRowCount;
  if NewItemRowEnabled then
  begin
    Dec(LDataRows);
  end;

  Result := Max(0, Min(FFixedRows, LDataRows));
end;

function TCustomGrid.FixedRowsHeight: Integer;
begin
  Result := 0;
  for var I := 0 to EffectiveFixedRows - 1 do
  begin
    Inc(Result, GetActualRowHeight(I));
  end;
end;

function TCustomGrid.FirstScrollRow: Integer;
begin
  Result := Max(FTopRow, EffectiveFixedRows);
end;

function TCustomGrid.MergeCount: Integer;
begin
  Result := FMerges.Count + FAutoMerges.Count;
end;

function TCustomGrid.MergeItem(AIndex: Integer): TMergeRange;
begin
  if AIndex < FMerges.Count then
  begin
    Result := FMerges[AIndex];
  end
  else
  begin
    Result := FAutoMerges[AIndex - FMerges.Count];
  end;
end;

function TCustomGrid.HasAnyAutoMerge: Boolean;
begin
  for var I := 0 to FColumns.Count - 1 do
  begin
    if FColumns[I].Visible and (FColumns[I].AutoMerge <> amNone) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function TCustomGrid.LeftAutoMergeColumn(ACol: Integer): Integer;
begin
  for var I := ACol - 1 downto 0 do
  begin
    if FColumns[I].Visible and (FColumns[I].AutoMerge <> amNone) then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

function TCustomGrid.AutoMergeEqual(ACol, ARow1, ARow2: Integer): Boolean;
begin
  Result := False;

  { 그룹 머리글·새 항목 행은 MapRow 가 -1 이라 묶음을 끊는다. }
  var LData1 := MapRow(ARow1);
  var LData2 := MapRow(ARow2);
  if (LData1 < 0) or (LData2 < 0) then
  begin
    Exit;
  end;

  var LText1 := GetCell(ACol, LData1);
  if (LText1 = '') or (LText1 <> GetCell(ACol, LData2)) then
  begin
    Exit;
  end;

  if FColumns[ACol].AutoMerge = amEqualWithinLeft then
  begin
    var LLeft := LeftAutoMergeColumn(ACol);
    if (LLeft >= 0) and not AutoMergeEqual(LLeft, ARow1, ARow2) then
    begin
      Exit;
    end;
  end;

  Result := True;
end;

procedure TCustomGrid.BuildAutoMergeBand(AFirst, ALast: Integer);
begin
  if ALast < AFirst then
  begin
    Exit;
  end;

  var LRowCount := GetRowCount;

  for var LCol := 0 to FColumns.Count - 1 do
  begin
    if not FColumns[LCol].Visible or (FColumns[LCol].AutoMerge = amNone) then
    begin
      Continue;
    end;

    var LStart := AFirst;
    for var LRow := AFirst to ALast do
    begin
      var LJoinsNext := (LRow < ALast) and AutoMergeEqual(LCol, LRow, LRow + 1);
      if LJoinsNext then
      begin
        Continue;
      end;

      { [LStart..LRow] 가 한 묶음. 화면 밖(위·아래)으로 이어지는지도 본다 — 그래야 맨 위 한 칸만
        보이는 묶음도 병합 칸으로 그려져 스크롤해도 모습이 이어진다. }
      var LLen := LRow - LStart + 1;
      var LExtendsUp := (LStart > 0) and (LStart = AFirst) and AutoMergeEqual(LCol, LStart - 1, LStart);
      var LExtendsDown := (LRow = ALast) and (LRow + 1 < LRowCount) and AutoMergeEqual(LCol, LRow, LRow + 1);

      if (LLen >= 2) or LExtendsUp or LExtendsDown then
      begin
        var LMerge: TMergeRange;
        LMerge.Col := LCol;
        LMerge.Row := LStart;
        LMerge.ColSpan := 1;
        LMerge.RowSpan := LLen;
        FAutoMerges.Add(LMerge);
      end;

      LStart := LRow + 1;
    end;
  end;
end;

procedure TCustomGrid.RebuildAutoMerges;
begin
  FAutoMerges.Clear;

  { 다중 줄 배치의 병합은 행 안의 격자 얘기라 여기 규칙과 맞지 않는다. }
  if (RowLineCount > 1) or not HasAnyAutoMerge then
  begin
    Exit;
  end;

  var LRowCount := GetRowCount;
  if LRowCount = 0 then
  begin
    Exit;
  end;

  { 고정 행 띠와 스크롤 띠를 따로 센다 — 한 묶음이 띠 경계를 넘으면 두 조각으로 그려진다. }
  var LFixed := EffectiveFixedRows;
  BuildAutoMergeBand(0, LFixed - 1);

  var LFirst := FirstScrollRow;
  var LLast := Min(LRowCount - 1, LFirst + FVisibleRowCount);   { 아래 잘린 행까지 }
  BuildAutoMergeBand(LFirst, LLast);
end;

function TCustomGrid.DoValidateEdit(ACol, ADataRow: Integer; const AValue: string;
  out AErrorText: string): Boolean;
begin
  AErrorText := '';
  Result := True;

  if Assigned(FOnValidateEdit) then
  begin
    FOnValidateEdit(Self, ACol, ADataRow, AValue, AErrorText, Result);
  end;
end;

function TCustomGrid.AcceptsValue(ACol, ADataRow: Integer; const AValue: string; out AError: string): Boolean;
begin
  AError := RowWriteError(ADataRow);
  Result := (AError = '') and AcceptsText(ACol, ADataRow, AValue, AError);
end;

function TCustomGrid.AcceptsText(ACol, ADataRow: Integer; const AValue: string; out AError: string): Boolean;
begin
  AError := '';

  { 비우는 것은 수가 아니다 }
  var LRule: IGridCellRule;
  if (AValue <> '') and (AValue <> NullMarker) and Supports(ResolveInplaceEditor(ACol), IGridCellRule, LRule) then
  begin
    AError := LRule.CellError(EditContext(ACol), AValue);
  end;

  Result := (AError = '') and DoValidateEdit(ACol, ADataRow, AValue, AError);
  if not Result and (AError = '') then
  begin
    AError := SLangDef('grid.edit.invalid', '값이 올바르지 않습니다');
  end;
end;

function TCustomGrid.RefusedText(const ACells: TArray<TGridRefusedCell>; AStopped: Boolean): string;
begin
  Result := Format(SLangDef('grid.paste.refused', '붙여넣지 못한 셀이 %d개 있습니다.'), [Length(ACells)]) +
    RefusedList(ACells, AStopped);
end;

function TCustomGrid.RefusedList(const ACells: TArray<TGridRefusedCell>; AStopped: Boolean): string;
const
  CShown = 10;
  CTextLength = 40;
begin
  Result := '';
  for var I := 0 to Min(Length(ACells), CShown) - 1 do
  begin
    { 멈춘 셀은 목록이 길어도 보인다 }
    var LCell := ACells[if AStopped and (I = CShown - 1) then High(ACells) else I];
    var LTitle := FColumns[LCell.Col].Title;
    if LTitle = '' then
    begin
      LTitle := Format(SLangDef('grid.paste.refused.column', '%d열'), [LCell.Col + 1]);
    end;

    var LText := LCell.Text.Replace(#13, ' ').Replace(#10, ' ');
    if Length(LText) > CTextLength then
    begin
      LText := LText.Substring(0, CTextLength) + '...';
    end;

    Result := Result + sLineBreak + Format(SLangDef('grid.paste.refused.cell', '%d행 %s: "%s" - %s'),
      [LCell.ViewRow + 1, LTitle, LText, LCell.Reason]);
  end;

  if Length(ACells) > CShown then
  begin
    Result := Result + sLineBreak + Format(SLangDef('grid.paste.refused.more', '외 %d개'), [Length(ACells) - CShown]);
  end;

  if AStopped then
  begin
    Result := Result + sLineBreak + SLangDef('grid.paste.refused.stopped', '여기서 붙여넣기를 멈췄습니다. 나머지는 붙이지 않았습니다.');
  end;
end;

constructor EGridPasteRefused.Create(const AMessage: string; const ACells: TArray<TGridRefusedCell>;
  AChanged, ADroppedLines: Integer);
begin
  inherited Create(AMessage);

  FCells := ACells;
  FChanged := AChanged;
  FDroppedLines := ADroppedLines;
end;

constructor EGridRowsNotSaved.Create(const AMessage: string; const ACells: TArray<TGridRefusedCell>;
  ADroppedLines, AViewRow: Integer);
begin
  inherited Create(AMessage, ACells, 0, ADroppedLines);

  FViewRow := AViewRow;
end;

procedure TCustomGrid.DoEditCommitted(ACol, ADataRow: Integer; const AOldValue, ANewValue: string);
begin
  if Assigned(FOnEditCommitted) then
  begin
    FOnEditCommitted(Self, ACol, ADataRow, AOldValue, ANewValue);
  end;
end;

procedure TCustomGrid.RefocusEditor;
begin
  { EditorExit(포커스 이탈) 안에서 불리면 SetFocus 가 다시 Exit 를 부를 수 있다 — 한 번만 되돌린다. }
  if FRefocusingEditor or (FActiveEditor = nil) then
  begin
    Exit;
  end;

  var LObj := FActiveEditor as TObject;
  if (LObj is TWinControl) and TWinControl(LObj).CanFocus then
  begin
    FRefocusingEditor := True;
    try
      TWinControl(LObj).SetFocus;
    finally
      FRefocusingEditor := False;
    end;
  end;
end;

procedure TCustomGrid.PaintEditError;
begin
  if not FEditing or (FEditErrorText = '') or (D2D = nil) or
     (FEditCol < 0) or (FEditCol >= FColumns.Count) or (FEditRow < 0) then
  begin
    Exit;
  end;

  var LCell := CellRect(FEditCol, FEditRow);
  var LPad := Sc96(PAD_SM_96);
  var LText := if FEditErrorHint = '' then FEditErrorText else FEditErrorText + ' ' + FEditErrorHint;
  var LH := D2D.TextHeight(LText) + 2 * LPad;
  var LW := Max(LCell.Width, D2D.TextWidth(LText) + 2 * LPad);

  { 편집기 바로 아래. 오른쪽·아래로 넘치면 안쪽으로 밀어 넣는다 — 잘리면 사유를 못 읽는다. }
  var LLeft := Min(LCell.Left, ClientWidth - LW);
  var LTop := LCell.Bottom;
  if LTop + LH > ClientHeight then
  begin
    LTop := LCell.Top - LH;
  end;

  var LBox := Rect(Max(0, LLeft), LTop, Max(0, LLeft) + LW, LTop + LH);
  D2D.FillRect(LBox, FColors.Background);
  D2D.DrawRect(LBox, clRed, 1.0, Sc96(LINE_W_96));
  D2D.DrawTextRect(LBox, LText, taLeftJustify, clRed, 1.0, LPad);
end;

function TCustomGrid.FindAutoMerge(ACol, ARow: Integer; out AMerge: TMergeRange): Boolean;
begin
  for var I := 0 to FAutoMerges.Count - 1 do
  begin
    var LM := FAutoMerges[I];
    if (LM.Col = ACol) and (ARow >= LM.Row) and (ARow < LM.Row + LM.RowSpan) then
    begin
      AMerge := LM;

      Exit(True);
    end;
  end;

  Result := False;
end;

function TCustomGrid.ContentTop: Integer;
begin
  { PERF: paint 프레임 캐시 — 프레임 내 불변 }
  if FPaintCacheValid then
    Exit(FCachedContentTop);

  { 주의: ContentTop 은 <b>스크롤 영역</b>의 시작이다. 고정 행 띠는 그 위(FixedRowsTop~)에 놓이므로
    「머리글 아래인가」를 물을 자리는 ContentTop 이 아니라 FixedRowsTop 이다. }
  Result := FixedRowsTop + FixedRowsHeight;
end;

function TCustomGrid.DataBottom: Integer;
begin
  { PERF: paint 프레임 캐시 — 프레임 내 불변 }
  if FPaintCacheValid then
    Exit(FCachedDataBottom);

  Result := ClientHeight - GetExtraBottomHeight - FilterPanelHeight -
    FooterAreaHeight - GetEffectiveHScrollHeight;
end;

function TCustomGrid.VScrollW: Integer;
begin
  Result := TScrollBarRenderer.BarThickness(CurrentPPI);
end;

function TCustomGrid.DataRight: Integer;
begin
  { sbsOverlay 는 콘텐츠 위에 떠서 그려지므로 너비를 차지하지 않는다. }
  if FVScrollBarStyle in [blsNone, sbsOverlay] then
    Result := ClientWidth
  else
  if (FVScrollBarStyle = sbsAuto) and (GetRowCount <= FVisibleRowCount) then
    Result := ClientWidth
  else
    Result := ClientWidth - VScrollW;
end;

function TCustomGrid.VScrollBarLeft: Integer;
begin
  { overlay 모드에서 수직 스크롤바는 클라이언트 오른쪽 끝 VScrollW 폭에 그려진다.
    비-overlay 는 DataRight(= ClientWidth - VScrollW) 에서 시작. }
  if FVScrollBarStyle = sbsOverlay then
    Result := ClientWidth - VScrollW
  else
    Result := DataRight;

  { 주의: 확장(호버·끌기) 중에는 띠가 안쪽으로 넓어져 내용 위에 겹친다 — 그 넓어진 자리로 재야
    넓어진 쪽으로 옮기는 순간 접히지 않고, 거기서 누른 클릭도 셀로 새지 않는다. }
  if FVScrollHover or FVScrollDragging then
  begin
    Result := System.Math.Min(Result, ClientWidth - TScrollBarRenderer.ExpandedThickness(CurrentPPI));
  end;
end;

procedure TCustomGrid.ScrollHorzTo(AValue: Integer);
begin
  var LMax := System.Math.Max(0, TotalColumnsWidth - (DataRight - IndicatorOffset));
  var LNew := EnsureRange(AValue, 0, LMax);

  if FScrollLeft <> LNew then
  begin
    FScrollLeft := LNew;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetHScrollBarStyle(AValue: TScrollBarStyle);
begin
  if FHScrollBarStyle = AValue then
  begin
    Exit;
  end;

  FHScrollBarStyle := AValue;

  { 주의: 배치를 다시 잡아야 한다 — 오버레이는 높이를 차지하지 않지만 그 외 방식은 띠를
    예약하므로 DataBottom 이 달라지고 보이는 행 수가 바뀐다. }
  UpdateMetrics;
  Invalidate;
end;

procedure TCustomGrid.SetVScrollBarStyle(AValue: TScrollBarStyle);
begin
  if FVScrollBarStyle = AValue then
  begin
    Exit;
  end;

  FVScrollBarStyle := AValue;

  { 폭이 달라지면 DataRight 가 바뀌어 가로 스크롤 한계도 함께 달라진다. }
  UpdateMetrics;
  ScrollHorzTo(FScrollLeft);
  Invalidate;
end;

function TCustomGrid.VScrollBarState: TScrollBarState;
begin
  Result := Default(TScrollBarState);

  var LLeft := DataRight;

  if FVScrollBarStyle = sbsOverlay then
  begin
    LLeft := ClientWidth - VScrollW;
  end;

  Result.Orientation := sboVertical;
  Result.Bounds := Rect(LLeft, ContentTop, ClientWidth, DataBottom);
  { 고정 행은 스크롤 대상이 아니다 — 길이·위치 모두 고정 행을 뺀 값으로 넘긴다. }
  var LFixed := EffectiveFixedRows;
  Result.ContentSize := GetRowCount - LFixed;
  Result.ViewSize := FVisibleRowCount;
  Result.Offset := FTopRow - LFixed;
  Result.PPI := CurrentPPI;
  Result.Expanded := FVScrollHover or FVScrollDragging;
  Result.ThumbHot := FVScrollHover;
  Result.Dragging := FVScrollDragging;
  Result.HotArrow := sbpNone;
  Result.ShowArrows := True;
end;

function TCustomGrid.HScrollBarState: TScrollBarState;
begin
  Result := Default(TScrollBarState);

  var LTop: Integer;
  var LBot: Integer;

  if FHScrollBarStyle = sbsOverlay then
  begin
    LBot := DataBottom;
    LTop := LBot - VScrollW;
  end
  else
  begin
    LTop := DataBottom + FooterAreaHeight;
    LBot := LTop + GetEffectiveHScrollHeight;
  end;

  Result.Orientation := sboHorizontal;
  Result.Bounds := Rect(0, LTop, DataRight, LBot);
  Result.ContentSize := TotalColumnsWidth;
  Result.ViewSize := DataRight;
  Result.Offset := FScrollLeft;
  Result.PPI := CurrentPPI;
  Result.Expanded := FHScrollHover or FHScrollDragging;
  Result.ThumbHot := FHScrollHover;
  Result.Dragging := FHScrollDragging;
  Result.HotArrow := sbpNone;
  Result.ShowArrows := True;
end;

function TCustomGrid.HScrollHitBounds(out ATop, ABot: Integer): Boolean;
begin
  { overlay/비overlay 공통으로 수평 스크롤바 띠의 Y 범위와 활성 여부를 반환.
    PaintHScrollBar 의 paint 좌표와 정확히 일치하도록 계산. }
  if FHScrollBarStyle = sbsOverlay then
  begin
    ABot := DataBottom;
    ATop := ABot - VScrollW;
    { 내용이 가시폭을 초과할 때만 히트 허용 (PaintHScrollBar: LNeedScroll 조건과 동일) }
    Result := TotalColumnsWidth > (DataRight - IndicatorOffset);
  end
  else
  begin
    ATop := DataBottom + FooterAreaHeight;
    ABot := ATop + GetEffectiveHScrollHeight;
    Result := GetEffectiveHScrollHeight > 0;
  end;

  { 세로바와 같은 까닭으로 확장 중에는 위쪽으로 넓어진 띠까지 판정한다. }
  if Result and (FHScrollHover or FHScrollDragging) then
  begin
    ATop := System.Math.Min(ATop, ABot - TScrollBarRenderer.ExpandedThickness(CurrentPPI));
  end;
end;

function TCustomGrid.GetEffectiveHScrollHeight: Integer;
begin
  { blsNone/sbsOverlay 는 높이를 차지하지 않는다(오버레이는 콘텐츠 위에 표시). }
  if FHScrollBarStyle in [blsNone, sbsOverlay] then
    Exit(0);

  if FHScrollBarStyle = sbsAuto then
  begin
    var LVisibleW := ClientWidth - VScrollW - IndicatorOffset;
    if TotalColumnsWidth <= LVisibleW then
      Exit(0);
  end;

  // 주의: 세로바 폭과 같은 값이어야 모서리가 맞는다. 생성 시점 DPI 로 굳힌 필드를 쓰던 때는
  //   배율을 바꾸면 가로바만 96DPI 폭으로 남았다.
  Result := VScrollW;
end;

function TCustomGrid.FindMerge(ACol, ARow: Integer; out AMerge: TMergeRange): Boolean;
begin
  Result := False;

  { 주의: 다중 줄에서는 RowSpan 의 뜻이 다르다 — "데이터 행 수"가 아니라 "행 안의 줄 수"다.
    머지는 한 데이터 행 <b>안의 격자</b>에서만 일어나므로 행은 정확히 일치해야 하고,
    세로 범위는 줄로 따진다. }
  var LLines := RowLineCount;

  if LLines > 1 then
  begin
    var LSlot: TGridCellSlot;
    if not SlotOfColumn(ACol, LSlot) then
    begin
      Exit;
    end;

    for var I := 0 to MergeCount - 1 do
    begin
      var LM := MergeItem(I);
      if ARow <> LM.Row then
      begin
        Continue;
      end;

      var LAnchor: TGridCellSlot;
      if not SlotOfColumn(LM.Col, LAnchor) then
      begin
        Continue;
      end;

      if LSlot.Fixed <> LAnchor.Fixed then
      begin
        Continue;
      end;

      { 주의: 범위를 <b>기하학적으로</b> 따진다. 세로로 합칠 때 아래 줄의 컬럼은 인덱스가 전혀
        다르므로(지역=0 아래가 담당자=2) 컬럼 인덱스 범위로 보면 덮인 셀을 놓친다. }
      if (LSlot.Line < LAnchor.Line) or (LSlot.Line >= LAnchor.Line + LM.RowSpan) then
      begin
        Continue;
      end;

      var LSpanW := MergeSpanWidth(LM);
      if (LSlot.X + LSlot.Width <= LAnchor.X) or (LSlot.X >= LAnchor.X + LSpanW) then
      begin
        Continue;
      end;

      AMerge := LM;

      Exit(True);
    end;

    Exit;
  end;

  { PERF-7: Row 범위 체크를 먼저 — PaintRow 내 컬럼 × 2 pass 반복 호출에서
    대부분의 머지가 다른 행 소속이므로 빠른 escape 로 Col 체크·out 할당을 생략. }
  for var I := 0 to MergeCount - 1 do
  begin
    var LM := MergeItem(I);
    if (ARow < LM.Row) or (ARow >= LM.Row + LM.RowSpan) then
      Continue;
    if (ACol >= LM.Col) and (ACol < LM.Col + LM.ColSpan) then
    begin
      AMerge := LM;
      Exit(True);
    end;
  end;
end;

function TCustomGrid.IsCellSelected(ACol, ARow: Integer): Boolean;
begin
  if FSelectionMode = smRow then
  begin
    Exit(False);
  end;

  { 명시적 셀 선택이 없으면 현재 셀(FCol/FRow) 하나가 선택이다. }
  if FSelection.RangeCount = 0 then
  begin
    Exit((ARow = FRow) and (ACol = FCol));
  end;

  Result := FSelection.Contains(ACol, ARow);
end;

function TCustomGrid.IsRangeActiveCell(ACol, ARow: Integer): Boolean;
begin
  Result := IsRangeSelect and (ACol = FCol) and (ARow = FRow) and (FSelection.CellCount > 1);
end;

function TCustomGrid.MergeSpanWidth(const AMerge: TMergeRange): Integer;
begin
  { 주의: 슬롯 폭을 쓴다. 다중 줄에서 마지막 컬럼은 남는 폭만큼 늘어나 있어 Columns[].Width 로
    더하면 머지 영역이 짧아진다. }
  Result := 0;

  for var C := AMerge.Col to AMerge.Col + AMerge.ColSpan - 1 do
  begin
    if (C >= FColumns.Count) or (C < 0) or not FColumns[C].Visible then
    begin
      Continue;
    end;

    var LCS: TGridCellSlot;
    if SlotOfColumn(C, LCS) then
      Result := Result + LCS.Width
    else
      Result := Result + Sc96(FColumns[C].Width);
  end;
end;

function TCustomGrid.MergedCellRect(const AMerge: TMergeRange): TRect;
var
  LX, LY, LW, LH: Integer;
begin
  { X 좌표 — 주의: CellRect 와 같은 규칙을 써야 한다. 좌·우 고정을 여기서 빠뜨리면
    고정 컬럼이 머지 앵커일 때만 위치가 어긋난다(평소에는 멀쩡해 더 늦게 드러난다). }
  var LSlot: TGridCellSlot;
  if SlotOfColumn(AMerge.Col, LSlot) then
    LX := SlotScreenX(LSlot)
  else
    LX := IndicatorOffset + ColLeft(AMerge.Col) - FScrollLeft;

  LW := MergeSpanWidth(AMerge);

  LY := RowTop(AMerge.Row);

  var LLines := RowLineCount;
  if LLines > 1 then
  begin
    { 다중 줄 — RowSpan 은 행 안의 줄 수다. }
    var LRowH := GetActualRowHeight(AMerge.Row);
    var LAnchorLine := 0;
    var LAnchorSlot: TGridCellSlot;
    if SlotOfColumn(AMerge.Col, LAnchorSlot) then
    begin
      LAnchorLine := LAnchorSlot.Line;
    end;

    var LLineTop: Integer;
    LineBounds(LRowH, LAnchorLine, AMerge.RowSpan, LLineTop, LH);
    LY := LY + LLineTop;
  end
  else
  begin
    { 전체 높이 — 평면은 데이터 행 수만큼 }
    LH := 0;
    for var R := AMerge.Row to AMerge.Row + AMerge.RowSpan - 1 do
      LH := LH + GetActualRowHeight(R);
  end;

  Result := Rect(LX, LY, LX + LW, LY + LH);
end;

function TCustomGrid.HasAnyCellStyle: Boolean;
begin
  Result := FHasCellStyles or Assigned(FOnGetCellStyle);
end;

class function TCustomGrid.ColumnLetter(AIndex: Integer): string;
begin
  Result := '';

  if AIndex < 0 then
  begin
    Exit;
  end;

  { 주의: 26진수가 아니다 — A 가 1 이라 0 자리가 없다. 자리를 넘길 때마다 1 을 더 빼야
    Z(25) 다음이 AA(26) 가 된다. 그냥 26으로 나누면 Z 다음이 BA 로 튄다. }
  var LN := AIndex;

  repeat
    Result := Char(Ord('A') + LN mod 26) + Result;
    LN := LN div 26 - 1;
  until LN < 0;
end;

class function TCustomGrid.CellReference(ACol, ADataRow: Integer): string;
begin
  Result := ColumnLetter(ACol) + IntToStr(ADataRow + 1);
end;

procedure TCustomGrid.SetHeaderStyle(AValue: TGridHeaderStyle);
begin
  if FHeaderStyle <> AValue then
  begin
    FHeaderStyle := AValue;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetCellStyle(ACol, ADataRow: Integer; const AStyle: TGridCellStyle);
begin
  { 가상 모드는 행 객체가 없다 — OnGetCellStyle 로 답해야 한다. }
  if FDataMode <> gdmInternal then
  begin
    Exit;
  end;

  if (ADataRow < 0) or (ADataRow >= FRows.Count) or (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  var LRow := TRowData(FRows[ADataRow]);

  { 서식이 처음 붙는 행에서만 배열을 만든다 — 서식 없는 행은 0 바이트로 둔다. }
  if Length(LRow.Styles) <= ACol then
  begin
    var LOld := Length(LRow.Styles);
    SetLength(LRow.Styles, FColumns.Count);
    for var I := LOld to High(LRow.Styles) do
    begin
      LRow.Styles[I].Clear;
    end;
  end;

  LRow.Styles[ACol] := AStyle;

  if not AStyle.IsEmpty then
  begin
    FHasCellStyles := True;
  end;

  Invalidate;
end;

function TCustomGrid.GetCellStyle(ACol, ADataRow: Integer): TGridCellStyle;
begin
  Result.Clear;

  if FDataMode <> gdmInternal then
  begin
    Exit;
  end;

  if (ADataRow < 0) or (ADataRow >= FRows.Count) or (ACol < 0) then
  begin
    Exit;
  end;

  var LRow := TRowData(FRows[ADataRow]);
  if ACol < Length(LRow.Styles) then
  begin
    Result := LRow.Styles[ACol];
  end;
end;

procedure TCustomGrid.ClearCellStyle(ACol, ADataRow: Integer);
begin
  var LEmpty: TGridCellStyle;
  LEmpty.Clear;
  SetCellStyle(ACol, ADataRow, LEmpty);
end;

procedure TCustomGrid.ClearCellStyles;
begin
  if FDataMode = gdmInternal then
  begin
    for var I := 0 to FRows.Count - 1 do
    begin
      TRowData(FRows[I]).Styles := nil;
    end;
  end;

  { 주의: 이벤트는 건드리지 않는다 — 그것은 앱이 건 것이지 이 API 가 지정한 서식이 아니다. }
  FHasCellStyles := False;
  Invalidate;
end;

function TCustomGrid.EnumSelectedCells(AProc: TProc<Integer, Integer>): Integer;
begin
  Result := 0;

  if (FDataMode <> gdmInternal) or not Assigned(AProc) then
  begin
    Exit;
  end;

  { 주의: 선택은 <뷰 좌표>다(정렬·필터·그룹이 끼면 데이터 행과 다르다). MapRow 로 옮긴다. }
  for var I := 0 to SelectedRangeCount - 1 do
  begin
    var LRange := SelectedRanges[I];

    for var LViewRow := LRange.Top to LRange.Bottom do
    begin
      var LDataRow := MapRow(LViewRow);
      if LDataRow < 0 then
      begin
        Continue;   { 그룹 머리글·소계 행 }
      end;

      for var LCol := LRange.Left to LRange.Right do
      begin
        AProc(LCol, LDataRow);
        Inc(Result);
      end;
    end;
  end;
end;

function TCustomGrid.SetSelectionStyle(const AStyle: TGridCellStyle): Integer;
var
  LStyle: TGridCellStyle;   { 주의: 클로저가 캡처하므로 var 블록에 둔다(인라인 변수 캡처 금지) }
begin
  LStyle := AStyle;

  Result := EnumSelectedCells(
    procedure(ACol, ADataRow: Integer)
    begin
      var LCur := GetCellStyle(ACol, ADataRow);
      LCur.Merge(LStyle);
      SetCellStyle(ACol, ADataRow, LCur);
    end);
end;

function TCustomGrid.ClearSelectionStyle: Integer;
begin
  Result := EnumSelectedCells(
    procedure(ACol, ADataRow: Integer)
    begin
      ClearCellStyle(ACol, ADataRow);
    end);
end;

procedure TCustomGrid.MergeCells(ACol, ARow, AColSpan, ARowSpan: Integer);
var
  LMerge: TMergeRange;
begin
  if (AColSpan < 1) or (ARowSpan < 1) then
    Exit;
  if (AColSpan = 1) and (ARowSpan = 1) then
    Exit;
  { 범위 밖 ACol/ARow 거부 — stale merge 가 PaintMergedCells 에서 OOB AV 유발 }
  if (ACol < 0) or (ACol >= FColumns.Count) or (ARow < 0) or (ARow >= FRows.Count) then
    Exit;

  LMerge.Col := ACol;
  LMerge.Row := ARow;
  LMerge.ColSpan := AColSpan;
  LMerge.RowSpan := ARowSpan;
  FMerges.Add(LMerge);
  Invalidate;
end;

procedure TCustomGrid.PaintMergedCells;
var
  LRect: TRect;
  LDataRow: Integer;
  LText: string;
  LBgColor: TColor;
  LSelected: Boolean;
  LCT, LDB: Integer;
  LCondBg, LCondFg: TColor;
  LCondStyle: TFontStyles;
begin
  { 고정 행 띠 안의 병합도 그린다 — 클립을 스크롤 영역(ContentTop)에 묶으면 거기가 빈칸이 된다. }
  LCT := FixedRowsTop;
  LDB := DataBottom;

  for var I := 0 to MergeCount - 1 do
  begin
    var LM := MergeItem(I);

    { 컬럼 축소(SetColumns/LoadFromFile/MoveColumn) 후 정리되지 않은 stale merge
      방어 — LM.Col 이 범위 밖이거나 컬럼이 숨김이면 건너뛴다 (OOB AV 차단). }
    if (LM.Col < 0) or (LM.Col >= FColumns.Count) or not FColumns[LM.Col].Visible then
      Continue;

    LRect := MergedCellRect(LM);

    { 가시 영역 체크 }
    if (LRect.Bottom <= LCT) or (LRect.Top >= LDB) then
      Continue;
    { 역전/0-크기 방어 — Merge 계산 실패 시 AV 차단 }
    if (LRect.Right <= LRect.Left) or (LRect.Bottom <= LRect.Top) then
      Continue;

    { 배경색 결정 — 주의: 셀 선택도 봐야 한다. 그리드 기본값이 smCell 이라 행 선택만 보면
      머지 셀은 어떤 선택도 그리지 않아 "클릭이 안 된다"로 보인다. }
    LSelected := ((FSelectionMode = smRow) and not MergeSpansRows(LM) and FSelectedRows.Contains(LM.Row) and
      SelectionCoversColumn(LM.Col)) or IsCellSelected(LM.Col, LM.Row);
    LSelected := LSelected and ((not FHideSelection) or Focused) and
      not IsRangeActiveCell(LM.Col, LM.Row);

    LDataRow := MapRow(LM.Row);
    var LCondMatch := EvalCellStyle(LM.Col, LDataRow, LCondBg, LCondFg, LCondStyle);

    if LSelected then
      LBgColor := FColors.Selection
    else if LCondMatch and (LCondBg <> clDefault) then
      LBgColor := LCondBg
    else if (goAlternateRows in FOptions) and (FAlternateRowInterval > 0) and
      ((LM.Row div FAlternateRowInterval) mod 2 = 1) then
      LBgColor := FColors.AltRow
    else
      LBgColor := FColors.Background;

    D2D.FillRect(LRect, LBgColor);

    { 폰트 색상 }
    var LFontColor: TColor;
    if LSelected then
      LFontColor := FColors.SelectionFont
    else if LCondMatch and (LCondFg <> clDefault) then
      LFontColor := LCondFg
    else
      LFontColor := FColors.FontColor;

    { 텍스트 그리기 }
    LText := GetCell(LM.Col, LDataRow);
    if LCondMatch and (LCondStyle <> []) then
      D2D.SetFont(Font.Name, Font.Size, fsBold in LCondStyle, fsItalic in LCondStyle);

    if (LText <> '') then
    begin
      if LText = NullMarker then
      begin
        // nsNone 은 빈 칸이다.
        if FNullStyle <> nsNone then
        begin
          if FNullStyle = nsHighlight then
            D2D.FillRect(LRect, FColors.NullBg);
          D2D.DrawTextRect(LRect, '<NULL>', FColumns[LM.Col].Alignment, FColors.NullFont);
        end;
      end
      else
      begin
        LText := FormatDisplayValue(LText, FColumns[LM.Col], LDataRow);
        D2D.DrawTextRect(LRect, LText, FColumns[LM.Col].Alignment, LFontColor);
      end;
    end;
    if LCondMatch and (LCondStyle <> []) then
      D2D.SetFont(Font.Name, Font.Size);

    { 테두리 그리드라인 — 가로만 켜는 선택지를 본다. }
    if goGridLines in FOptions then
    begin
      if not (goGridLinesHorzOnly in FOptions) then
      begin
        D2D.DrawVLine(LRect.Right - 1, LRect.Top, LRect.Bottom, FColors.GridLine);
      end;

      D2D.DrawHLine(LRect.Left, LRect.Right, LRect.Bottom - 1, FColors.GridLine);
    end;
  end;
end;

function TCustomGrid.CanShowFillHandle: Boolean;
begin
  Result := False;

  { 주의: 핸들을 띄우려면 채울 사람이 있어야 한다. 그리드는 값을 건드리지 않는다. }
  if not Assigned(FOnFillRange) then
  begin
    Exit;
  end;

  if (goReadOnly in FOptions) or FEditing then
  begin
    Exit;
  end;

  if FSelectionMode = smRow then
  begin
    Exit;
  end;

  { 불연속 선택에는 핸들을 띄우지 않는다 — 무엇을 늘릴지 규정할 수 없다. }
  Result := FSelection.RangeCount = 1;
end;

function TCustomGrid.FillHandleRect: TRect;
begin
  Result := TRect.Empty;

  if not CanShowFillHandle then
  begin
    Exit;
  end;

  var LRange := FSelection.Ranges[0];
  var LLastCol := FColumns.Count - 1;
  var LLastRow := GetRowCount - 1;

  if (LRange.Right > LLastCol) or (LRange.Bottom > LLastRow) then
  begin
    Exit;
  end;

  var LCell := CellRect(LRange.Right, LRange.Bottom);

  if LCell.IsEmpty then
  begin
    Exit;
  end;

  { 우하단 모서리에 걸치게 둔다 — 안쪽에만 두면 셀 내용과 겹쳐 읽기 나쁘다. }
  var LSize := MulDiv(FILL_HANDLE_SIZE_96, FCurrentPPI, 96);
  var LHalf := LSize div 2;

  Result := Rect(LCell.Right - 1 - LHalf, LCell.Bottom - 1 - LHalf,
    LCell.Right - 1 + LSize - LHalf, LCell.Bottom - 1 + LSize - LHalf);
end;

function TCustomGrid.FillTargetAt(AX, AY: Integer): TGridRange;
begin
  var LRow := RowAtY(AY);
  var LCol := CellColAtPos(AX, AY);

  if LCol < 0 then
  begin
    LCol := ColAtX(AX);
  end;

  var LLastRow := GetRowCount - 1;

  { 주의: 경계 밖으로 벗어나면 <b>화면 끝 칸</b>까지만 잡는다. 데이터 끝까지 뛰어 버리면
    자동 스크롤이 무의미해진다 — 한 칸씩 스크롤하며 범위가 따라 늘어나야 한다. }
  if LRow < 0 then
  begin
    if AY >= DataBottom then
    begin
      LRow := System.Math.Min(FTopRow + FVisibleRowCount, LLastRow);
    end
    else
    if AY < ContentTop then
    begin
      LRow := FTopRow;
    end
    else
      LRow := FFillSource.Top;
  end;

  if LCol < 0 then
  begin
    if AX >= DataRight then
    begin
      LCol := ColAtX(DataRight - 1);
    end
    else
    if AX < IndicatorOffset then
    begin
      LCol := ColAtX(IndicatorOffset);
    end
    else
      LCol := FFillSource.Right;

    { 화면에 컬럼이 안 잡히면 원본 자리를 유지한다. }
    if LCol < 0 then
    begin
      LCol := FFillSource.Right;
    end;
  end;

  LRow := EnsureRange(LRow, 0, LLastRow);
  LCol := EnsureRange(LCol, 0, FColumns.Count - 1);

  { 가로·세로를 함께 늘린다 — 원본과 지금 가리키는 칸을 모두 감싸는 사각형이다.
    엑셀은 축 하나로 잠그지만, 여기서는 대각선으로 끌어 한 번에 넓히는 쪽을 택했다. }
  Result := TGridRange.Create(
    System.Math.Min(FFillSource.Left, LCol), System.Math.Min(FFillSource.Top, LRow),
    System.Math.Max(FFillSource.Right, LCol), System.Math.Max(FFillSource.Bottom, LRow));
end;

procedure TCustomGrid.UpdateActiveDragTarget;
begin
  if FCellDragging then
  begin
    UpdateDragSelection;

    Exit;
  end;

  if not FFillDragging then
  begin
    Exit;
  end;

  var LNewTarget := FillTargetAt(FLastDragX, FLastDragY);

  if (LNewTarget.Left <> FFillTarget.Left) or (LNewTarget.Top <> FFillTarget.Top) or
     (LNewTarget.Right <> FFillTarget.Right) or (LNewTarget.Bottom <> FFillTarget.Bottom) then
  begin
    FFillTarget := LNewTarget;
    Invalidate;
  end;
end;

procedure TCustomGrid.DoFillRange(const ASource, ATarget: TGridRange; AShift: TShiftState);
begin
  if not Assigned(FOnFillRange) then
  begin
    Exit;
  end;

  { 주의: 앱이 채우는 값들을 묶음 하나로 감싼다. 그래야 200칸을 채워도 Ctrl+Z 한 번에
    돌아간다 — 앱이 실행취소를 신경 쓰지 않아도 되는 이유다. }
  BeginUndoBatch;
  try
    FOnFillRange(Self, ASource, ATarget, AShift);
  finally
    EndUndoBatch;
  end;
end;

procedure TCustomGrid.RecordUndo(ACol, ARow: Integer; const AOldValue, ANewValue: string);
begin
  if FUndoApplying or not FUndoEnabled or (FUndoBatchDepth = 0) then
  begin
    Exit;
  end;

  if AOldValue = ANewValue then
  begin
    Exit;
  end;

  var LEdit: TGridCellEdit;
  LEdit.Col := ACol;
  LEdit.Row := ARow;
  LEdit.OldValue := AOldValue;
  LEdit.NewValue := ANewValue;
  LEdit.HasBlob := False;

  FUndoBatch.Add(LEdit);
end;

procedure TCustomGrid.BeginUndoBatch;
begin
  if not FUndoEnabled or (FDataMode <> gdmInternal) then
  begin
    Exit;
  end;

  Inc(FUndoBatchDepth);

  if FUndoBatchDepth = 1 then
  begin
    FUndoBatch.Clear;
    FUndoBatchSteps.Clear;
  end;
end;

procedure TCustomGrid.EndUndoBatch;
begin
  if FUndoBatchDepth = 0 then
  begin
    Exit;
  end;

  Dec(FUndoBatchDepth);

  if FUndoBatchDepth > 0 then
  begin
    Exit;
  end;

  if FUndoBatchSteps.Count = 0 then
  begin
    FUndo.Push(FUndoBatch.ToArray);
    FUndoBatch.Clear;

    Exit;
  end;

  FlushUndoCells;

  if FUndoBatchSteps.Count = 1 then
  begin
    FUndo.Push(FUndoBatchSteps[0]);
  end
  else
  begin
    var LEntry := Default(TGridUndoEntry);
    LEntry.Kind := gukCompound;
    LEntry.Steps := FUndoBatchSteps.ToArray;
    FUndo.Push(LEntry);
  end;

  FUndoBatchSteps.Clear;
end;

procedure TCustomGrid.FlushUndoCells;
begin
  if FUndoBatch.Count = 0 then
  begin
    Exit;
  end;

  var LEntry := Default(TGridUndoEntry);
  LEntry.Kind := gukCells;
  LEntry.Cells := FUndoBatch.ToArray;
  FUndoBatchSteps.Add(LEntry);
  FUndoBatch.Clear;
end;

procedure TCustomGrid.PushUndoEntry(const AEntry: TGridUndoEntry);
begin
  if FUndoBatchDepth = 0 then
  begin
    FUndo.Push(AEntry);

    Exit;
  end;

  { 주의: 앞서 모인 셀 변경을 먼저 떼어 둔다 — 셀 변경은 그때의 데이터 위치를 담고 있어, 행 조작과
    순서가 섞이면 되돌릴 때 엉뚱한 행에 값이 들어간다. 되돌리기는 이 순서의 역순으로 돈다. }
  FlushUndoCells;
  FUndoBatchSteps.Add(AEntry);
end;

procedure TCustomGrid.AddToSortMap(ADataRow, AViewIndex: Integer);
begin
  var LPos := AViewIndex;

  { 정렬이 없으면 화면 순서 = 저장 순서다. 주의: 끝에 붙이면 가운데 끼운 행이 화면 맨 아래에
    나타나고 커서는 엉뚱한 행을 가리킨다(되살린 행도 마찬가지). 정렬 중이면 어디가 맞는지
    다음 정렬이 정하므로 끝에 둔다. }
  if (LPos < 0) and (FSortKeys.Count = 0) then
  begin
    LPos := ADataRow;
  end;

  if (LPos >= 0) and (LPos <= FSortMap.Count) then
  begin
    FSortMap.Insert(LPos, ADataRow);
  end
  else
  begin
    FSortMap.Add(ADataRow);
  end;
end;

function TCustomGrid.SnapshotRow(ADataRow: Integer): TGridRowSnapshot;
begin
  Result := Default(TGridRowSnapshot);
  Result.Index := ADataRow;
  Result.ViewIndex := -1;

  if (ADataRow < 0) or (ADataRow >= FRows.Count) then
  begin
    Exit;
  end;

  var LRow := TRowData(FRows[ADataRow]);
  { 주의: 배열을 <b>복사</b>해 둔다 — 참조만 들고 있으면 행이 해제될 때 같이 사라진다. }
  Result.Cells := Copy(LRow.Cells);
  Result.Blobs := Copy(LRow.Blobs);
  Result.RowHeight := LRow.RowHeight;

  { 주의: 화면 위치를 목록 앞에서부터 찾으면 행을 하나 붙일 때마다 목록 전체를 훑는다 — 수만 행을 채우면
    제곱 시간이다. 흔한 두 자리(방금 끝에 붙인 행, 정렬이 없어 번호가 곧 위치인 행)를 먼저 본다. }
  var LLast := FSortMap.Count - 1;
  if (LLast >= 0) and (FSortMap[LLast] = ADataRow) then
    Result.ViewIndex := LLast
  else
  if (ADataRow <= LLast) and (FSortMap[ADataRow] = ADataRow) then
    Result.ViewIndex := ADataRow
  else
    Result.ViewIndex := FSortMap.IndexOf(ADataRow);
  Result.TrackedInsert := Assigned(FChangeTracker) and (FChangeTracker.GetRowState(ADataRow) = rsInserted);
end;

procedure TCustomGrid.RestoreRow(const ASnapshot: TGridRowSnapshot);
begin
  DataChanged;

  var LIndex := ASnapshot.Index;
  if LIndex < 0 then
  begin
    LIndex := 0;
  end;

  if LIndex > FRows.Count then
  begin
    LIndex := FRows.Count;
  end;

  InsertRowAt(LIndex, ASnapshot.ViewIndex);

  if (LIndex >= 0) and (LIndex < FRows.Count) then
  begin
    var LRow := TRowData(FRows[LIndex]);
    LRow.Cells := Copy(ASnapshot.Cells);
    LRow.Blobs := Copy(ASnapshot.Blobs);
    LRow.RowHeight := ASnapshot.RowHeight;

    if ASnapshot.TrackedInsert and Assigned(FChangeTracker) then
    begin
      FChangeTracker.TrackRowInserted(LIndex);
    end;
  end;
end;

procedure TCustomGrid.RestoreRows(const ASnapshots: TArray<TGridRowSnapshot>);
begin
  { 주의: 행마다 RestoreRow 를 부르면 FSortMap 전체 시프트·FRows.Insert·추적기 딕셔너리 재구성이
    행마다 돌아 k 행 되살리기가 O(k·n) 이다(10만 행 중 1만 행이 3.6초).
    삭제(DeleteRowsCore)와 짝을 맞춰 한 번에 끼운다. 결과는 배열 순서대로 RestoreRow 를 부른 것과
    같아야 한다(되살린 행의 화면 위치까지). }
  DataChanged;

  if (FDataMode <> gdmInternal) or (Length(ASnapshots) = 0) then
  begin
    Exit;
  end;

  var LOldCount := FRows.Count;
  var LCount := Length(ASnapshots);

  { 빠른 길은 인덱스가 오름차순이고 그 시점 범위 안일 때만이다 — 그래야 각 행의 최종 위치가 곧
    스냅숏의 인덱스다. 아니면(손으로 만든 기록 등) 한 행씩 되살린다. }
  for var I := 0 to LCount - 1 do
  begin
    var LIdx := ASnapshots[I].Index;
    if (LIdx < 0) or (LIdx > LOldCount + I) or ((I > 0) and (LIdx <= ASnapshots[I - 1].Index)) then
    begin
      for var LSnap in ASnapshots do
      begin
        RestoreRow(LSnap);
      end;

      Exit;
    end;
  end;

  HideEditor(False);

  { 옛 행 j 의 새 번호 = j + (스냅숏 i 앞에 끼워질 옛 행 수 Index[i] - i 가 j 이하인 i 의 수).
    그 값은 i 를 따라 줄지 않으므로 한 번 훑어 구한다. }
  var LNewOf: TArray<Integer>;
  SetLength(LNewOf, LOldCount);
  var LBefore := 0;
  for var J := 0 to LOldCount - 1 do
  begin
    while (LBefore < LCount) and (ASnapshots[LBefore].Index - LBefore <= J) do
    begin
      Inc(LBefore);
    end;

    LNewOf[J] := J + LBefore;
  end;

  { FRows — 뒤에서부터 채워 옛 행을 제자리로 민다. }
  var LTotal := LOldCount + LCount;
  FRows.OwnsObjects := False;
  try
    FRows.Count := LTotal;
    var LSrc := LOldCount - 1;
    var LSnapIdx := LCount - 1;
    for var LDst := LTotal - 1 downto 0 do
    begin
      if (LSnapIdx >= 0) and (ASnapshots[LSnapIdx].Index = LDst) then
      begin
        var LRow := TRowData.Create;
        LRow.Cells := Copy(ASnapshots[LSnapIdx].Cells);
        LRow.Blobs := Copy(ASnapshots[LSnapIdx].Blobs);
        LRow.RowHeight := ASnapshots[LSnapIdx].RowHeight;
        FRows[LDst] := LRow;
        Dec(LSnapIdx);
      end
      else
      begin
        FRows[LDst] := FRows[LSrc];
        Dec(LSrc);
      end;
    end;
  finally
    FRows.OwnsObjects := True;
  end;

  { FSortMap — 옛 항목은 새 번호로 옮기고, 되살린 행은 한 행씩 끼웠을 때의 자리에 둔다.
    k 번째 삽입 위치는 그 시점 목록 기준이므로, 뒤의 삽입부터 거꾸로 「남은 빈칸 중 p 번째」를
    차지시키면 최종 자리가 나온다(빈칸 수는 펜윅 트리로 센다). }
  var LMapOld := FSortMap.Count;
  var LMapTotal := LMapOld + LCount;
  var LPositions: TArray<Integer>;
  SetLength(LPositions, LCount);
  for var I := 0 to LCount - 1 do
  begin
    var LPos := ASnapshots[I].ViewIndex;
    if (LPos < 0) and (FSortKeys.Count = 0) then
    begin
      LPos := ASnapshots[I].Index;
    end;

    if (LPos < 0) or (LPos > LMapOld + I) then
    begin
      LPos := LMapOld + I;
    end;

    LPositions[I] := LPos;
  end;

  var LFenwick: TArray<Integer>;
  SetLength(LFenwick, LMapTotal + 1);
  for var I := 1 to LMapTotal do
  begin
    Inc(LFenwick[I]);
    var LParent := I + (I and -I);
    if LParent <= LMapTotal then
    begin
      Inc(LFenwick[LParent], LFenwick[I]);
    end;
  end;

  var LTopBit := 1;
  while LTopBit * 2 <= LMapTotal do
  begin
    LTopBit := LTopBit * 2;
  end;

  var LSlotOwner: TArray<Integer>;
  SetLength(LSlotOwner, LMapTotal);
  for var I := 0 to LMapTotal - 1 do
  begin
    LSlotOwner[I] := -1;
  end;

  for var I := LCount - 1 downto 0 do
  begin
    // 빈칸 중 LPositions[I] 번째(0 부터) — 누적합이 그 값 이하인 가장 긴 접두사 바로 다음 칸.
    var LRemain := LPositions[I];
    var LPos := 0;
    var LBit := LTopBit;
    while LBit > 0 do
    begin
      var LNext := LPos + LBit;
      if (LNext <= LMapTotal) and (LFenwick[LNext] <= LRemain) then
      begin
        LPos := LNext;
        Dec(LRemain, LFenwick[LNext]);
      end;

      LBit := LBit shr 1;
    end;

    LSlotOwner[LPos] := I;
    var P := LPos + 1;
    while P <= LMapTotal do
    begin
      Dec(LFenwick[P]);
      P := P + (P and -P);
    end;
  end;

  var LNewMap: TArray<Integer>;
  SetLength(LNewMap, LMapTotal);
  var LOldPos := 0;
  for var I := 0 to LMapTotal - 1 do
  begin
    if LSlotOwner[I] >= 0 then
    begin
      LNewMap[I] := ASnapshots[LSlotOwner[I]].Index;
    end
    else
    begin
      var LData := FSortMap[LOldPos];
      Inc(LOldPos);
      if (LData >= 0) and (LData < LOldCount) then
      begin
        LData := LNewOf[LData];
      end
      else
      if LData >= LOldCount then
      begin
        // 옛 행 수 이상을 가리키는 항목은 모든 삽입 위치보다 뒤다(한 행씩 밀던 때와 같다).
        LData := LData + LCount;
      end;

      LNewMap[I] := LData;
    end;
  end;

  FSortMap.Clear;
  FSortMap.AddRange(LNewMap);

  { 머지 — 행마다 InsertRowAt 과 같은 규칙. 머지는 보통 몇 개라 행 수와 곱해도 싸다. }
  if FMerges.Count > 0 then
  begin
    for var LSnap in ASnapshots do
    begin
      var LIndex := LSnap.Index;
      for var I := 0 to FMerges.Count - 1 do
      begin
        var LM := FMerges[I];
        if (LIndex >= LM.Row) and (LIndex < LM.Row + LM.RowSpan) then
        begin
          Inc(LM.RowSpan);
          FMerges[I] := LM;
        end
        else
        if LIndex <= LM.Row then
        begin
          Inc(LM.Row);
          FMerges[I] := LM;
        end;
      end;
    end;
  end;

  if Assigned(FChangeTracker) then
  begin
    var LIndexes: TArray<Integer>;
    SetLength(LIndexes, LCount);
    for var I := 0 to LCount - 1 do
    begin
      LIndexes[I] := ASnapshots[I].Index;
    end;

    FChangeTracker.InsertRows(LIndexes);

    for var LSnap in ASnapshots do
    begin
      if LSnap.TrackedInsert then
      begin
        FChangeTracker.TrackRowInserted(LSnap.Index);
      end;
    end;
  end;

  if HasActiveFilters and (FUpdateCount = 0) then
  begin
    RebuildFilterMap;
  end;

  if FUpdateCount = 0 then
  begin
    if UseDisplayRows then
    begin
      RebuildRows;
    end;

    UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TCustomGrid.RecordRowsDeleted(const ARows: TArray<TGridRowSnapshot>);
begin
  if FUndoApplying or (not FUndoEnabled) or (FDataMode <> gdmInternal) then
  begin
    Exit;
  end;

  var LEntry := Default(TGridUndoEntry);
  LEntry.Kind := gukRowsDeleted;
  LEntry.Rows := ARows;
  PushUndoEntry(LEntry);
end;

procedure TCustomGrid.RecordRowInserted(ADataRow: Integer);
begin
  if FUndoApplying or (not FUndoEnabled) or (FDataMode <> gdmInternal) then
  begin
    Exit;
  end;

  { 주의: <b>묶음 갱신(BeginUpdate) 안에서 넣은 행은 쌓지 않는다</b> — 그것은 데이터를 채우는 코드다.
    쌓으면 적재 직후의 Ctrl+Z 가 방금 채운 행을 지운다. 사용자의 조작으로 여러 행을 넣는 경우(붙여넣기 등)는
    실행 취소 묶음(BeginUndoBatch)으로 감싸므로 그대로 쌓인다. }
  if (FUpdateCount > 0) and (FUndoBatchDepth = 0) then
  begin
    { 주의: 쌓지 않은 삽입이 <b>가운데</b>에 들어가면 그 뒤 행의 번호가 밀려, 쌓여 있던 기록이 다른 행을 가리킨다.
      맨 끝에 붙는 것은 앞의 번호를 건드리지 않으므로 그대로 둔다. }
    if ADataRow < FRows.Count - 1 then
    begin
      FUndo.Clear;
    end;

    Exit;
  end;

  var LEntry := Default(TGridUndoEntry);
  LEntry.Kind := gukRowsInserted;
  LEntry.Rows := [SnapshotRow(ADataRow)];
  PushUndoEntry(LEntry);
end;

procedure TCustomGrid.RecordRowMoved(AFrom, ATo: Integer);
begin
  if FUndoApplying or (not FUndoEnabled) or (FDataMode <> gdmInternal) then
  begin
    Exit;
  end;

  var LEntry := Default(TGridUndoEntry);
  LEntry.Kind := gukRowMoved;
  LEntry.FromIndex := AFrom;
  LEntry.ToIndex := ATo;
  PushUndoEntry(LEntry);
end;

procedure TCustomGrid.ApplyUndoEntry(const AEntry: TGridUndoEntry; AUndoing: Boolean);
begin
  case AEntry.Kind of
    gukCompound:
      begin
        BeginUpdate;
        try
          { 되돌릴 때는 일어난 역순, 다시할 때는 일어난 순서 그대로. }
          if AUndoing then
          begin
            for var I := High(AEntry.Steps) downto 0 do
            begin
              ApplyUndoEntry(AEntry.Steps[I], True);
            end;
          end
          else
          begin
            for var I := 0 to High(AEntry.Steps) do
            begin
              ApplyUndoEntry(AEntry.Steps[I], False);
            end;
          end;
        finally
          EndUpdate;
        end;
      end;

    gukCells:
      begin
        ApplyUndoBatch(AEntry.Cells, AUndoing);
      end;

    gukRowsDeleted:
      begin
        FUndoApplying := True;
        BeginUpdate;
        try
          if AUndoing then
          begin
            RestoreRows(AEntry.Rows);
          end
          else
          begin
            { 다시 지운다 — 한 번에 압축한다(행마다 DeleteRow 면 O(k·n)). 인덱스는 모두 삭제
              직전 기준이라 큰 것부터 하나씩 지운 결과와 같다. }
            var LIdx: TArray<Integer>;
            SetLength(LIdx, Length(AEntry.Rows));
            for var I := 0 to High(AEntry.Rows) do
            begin
              LIdx[I] := AEntry.Rows[I].Index;
            end;

            DeleteRowsCore(NormalizeDeleteRows(LIdx));
          end;
        finally
          EndUpdate;
          FUndoApplying := False;
        end;
      end;

    gukRowsInserted:
      begin
        FUndoApplying := True;
        BeginUpdate;
        try
          if AUndoing then
          begin
            for var I := High(AEntry.Rows) downto 0 do
            begin
              DeleteRow(AEntry.Rows[I].Index);
            end;
          end
          else
          begin
            for var I := 0 to High(AEntry.Rows) do
            begin
              RestoreRow(AEntry.Rows[I]);
            end;
          end;
        finally
          EndUpdate;
          FUndoApplying := False;
        end;
      end;

    gukRowMoved:
      begin
        FUndoApplying := True;
        try
          if AUndoing then
          begin
            MoveRow(AEntry.ToIndex, AEntry.FromIndex);
          end
          else
          begin
            MoveRow(AEntry.FromIndex, AEntry.ToIndex);
          end;
        finally
          FUndoApplying := False;
        end;
      end;
  end;
end;

procedure TCustomGrid.ApplyUndoCell(ACol, ARow: Integer; const AValue: string);
begin
  { 주의: 추적기를 맞추지 않으면 되돌린 셀이 여전히 「수정됨」으로 남아 저장 때 UPDATE 가 나간다.
    원래 값으로 돌아가면 추적기가 알아서 항목을 지운다. }
  if Assigned(FChangeTracker) and (ARow >= 0) then
  begin
    FChangeTracker.TrackCellChange(ACol, ARow, GetCell(ACol, ARow), AValue);
  end;

  SetCell(ACol, ARow, AValue);
end;

procedure TCustomGrid.ApplyUndoBlob(ACol, ARow: Integer; const AData: TBytes);
begin
  if (FDataMode <> gdmInternal) or (ARow < 0) or (ARow >= FRows.Count) or (ACol < 0) or
     (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  var LRow := TRowData(FRows[ARow]);
  if Length(LRow.Blobs) <= ACol then
  begin
    SetLength(LRow.Blobs, FColumns.Count);
  end;

  LRow.Blobs[ACol] := AData;
end;

procedure TCustomGrid.ApplyUndoBatch(const ABatch: TGridUndoBatch; AUseOld: Boolean);
begin
  FUndoApplying := True;
  BeginUpdate;
  try
    { 주의: 묶음 안에서 같은 셀이 여러 번 바뀌었을 수 있다 — 되돌릴 때는 역순으로 써야 맨 처음
      값이 남는다. }
    if AUseOld then
    begin
      for var I := High(ABatch) downto 0 do
      begin
        if ABatch[I].HasBlob then
        begin
          ApplyUndoBlob(ABatch[I].Col, ABatch[I].Row, ABatch[I].OldBlob);
        end;

        ApplyUndoCell(ABatch[I].Col, ABatch[I].Row, ABatch[I].OldValue);
      end;
    end
    else
    begin
      for var I := 0 to High(ABatch) do
      begin
        if ABatch[I].HasBlob then
        begin
          ApplyUndoBlob(ABatch[I].Col, ABatch[I].Row, ABatch[I].NewBlob);
        end;

        ApplyUndoCell(ABatch[I].Col, ABatch[I].Row, ABatch[I].NewValue);
      end;
    end;
  finally
    EndUpdate;
    FUndoApplying := False;
  end;
end;

function TCustomGrid.CanUndo: Boolean;
begin
  Result := FUndoEnabled and (FDataMode = gdmInternal) and FUndo.CanUndo;
end;

function TCustomGrid.CanRedo: Boolean;
begin
  Result := FUndoEnabled and (FDataMode = gdmInternal) and FUndo.CanRedo;
end;

procedure TCustomGrid.ClearUndo;
begin
  FUndo.Clear;
end;

function TCustomGrid.Undo: Boolean;
begin
  Result := False;

  if not CanUndo then
  begin
    Exit;
  end;

  if FEditing then
  begin
    HideEditor(False);
  end;

  var LEntry: TGridUndoEntry;

  if not FUndo.PopUndo(LEntry) then
  begin
    Exit;
  end;

  ApplyUndoEntry(LEntry, True);

  Result := True;
end;

procedure TCustomGrid.EditUndo;
begin
  Undo;
end;

procedure TCustomGrid.EditRedo;
begin
  Redo;
end;

function TCustomGrid.Redo: Boolean;
begin
  Result := False;

  if not CanRedo then
  begin
    Exit;
  end;

  if FEditing then
  begin
    HideEditor(False);
  end;

  var LEntry: TGridUndoEntry;

  if not FUndo.PopRedo(LEntry) then
  begin
    Exit;
  end;

  ApplyUndoEntry(LEntry, False);

  Result := True;
end;

procedure TCustomGrid.PaintFillHandle;
begin
  var LClip := Rect(0, FixedRowsTop, DataRight, DataBottom);

  if LClip.IsEmpty then
  begin
    Exit;
  end;

  D2D.PushClip(LClip);
  try
    { 드래그 중인 대상 범위 윤곽 — 어디까지 번질지 보여 준다. }
    if FFillDragging then
    begin
      var LA := CellRect(FFillTarget.Left, FFillTarget.Top);
      var LB := CellRect(FFillTarget.Right, FFillTarget.Bottom);
      var LRect := Rect(System.Math.Min(LA.Left, LB.Left), System.Math.Min(LA.Top, LB.Top),
        System.Math.Max(LA.Right, LB.Right), System.Math.Max(LA.Bottom, LB.Bottom));

      if not LRect.IsEmpty then
      begin
        D2D.DrawDashedRect(LRect, FColors.FocusRect, MulDiv(4, FCurrentPPI, 96), 1.0,
          System.Math.Max(1, MulDiv(1, FCurrentPPI, 96)));
      end;
    end;

    var LHandle := FillHandleRect;

    if not LHandle.IsEmpty then
    begin
      D2D.FillRect(LHandle, FColors.FocusRect);
      D2D.DrawRect(LHandle, FColors.Background, 1.0, 1.0);
    end;
  finally
    D2D.PopClip;
  end;
end;

procedure TCustomGrid.PaintFixedSeparators(ATop, ABottom: Integer);
begin
  if ABottom <= ATop then
  begin
    Exit;
  end;

  if HasFixedSlots(gfkLeft) then
  begin
    D2D.DrawVLine(IndicatorOffset + FixedColsWidth - 1, ATop, ABottom,
      FColors.HeaderLine, 1.0, Sc96(LINE_W_96));
  end;

  if HasFixedSlots(gfkRight) then
  begin
    { 좌측과 대칭 — 경계선을 안쪽(왼쪽)에 긋는다. }
    D2D.DrawVLine(DataRight - FixedColsRightWidth, ATop, ABottom,
      FColors.HeaderLine, 1.0, Sc96(LINE_W_96));
  end;
end;

procedure TCustomGrid.PaintDetailRow(ARow, AY: Integer);
begin
  var LD := D2D;
  var LH := GetActualRowHeight(ARow);
  var LDR := FDisplayRows[ARow];
  var LIsHeader := LDR.Kind = drDetailHeader;
  var LDR2 := DataRight;

  var LBg := FColors.Background;

  if LIsHeader then
  begin
    LBg := FColors.HeaderBg;
  end;

  LD.FillRect(Rect(0, AY, LDR2, AY + LH), LBg);

  { 들여쓴 왼쪽 여백에 세로선 — 디테일임을 알아보게 한다. }
  var LIndentX := IndicatorOffset + MulDiv(FDetailIndent, FCurrentPPI, 96);
  LD.DrawVLine(LIndentX - 1, AY, AY + LH, FColors.GridLine);

  var LSelVisible := (not FHideSelection) or Focused;

  for var LSlot in SlotsForRow(ARow) do
  begin
    var LX := IndicatorOffset - FScrollLeft + LSlot.X;

    if (LX + LSlot.Width <= IndicatorOffset) or (LX >= LDR2) then
    begin
      Continue;
    end;

    var LRect := Rect(LX, AY, LX + LSlot.Width, AY + LH);
    var LColor := FColors.FontColor;
    var LText := '';

    if LIsHeader then
    begin
      LText := FDetailColumns[LSlot.Col].Title;
      LColor := FColors.HeaderFont;
    end
    else
    begin
      LText := DetailCellText(LDR.DataRow, LDR.DetailRow, LSlot.Col);
    end;

    { 선택 표시는 마스터와 같은 규칙을 쓴다. }
    if not LIsHeader and IsCellSelected(LSlot.Col, ARow) and LSelVisible then
    begin
      LD.FillRect(LRect, FColors.Selection);
      LColor := FColors.SelectionFont;
    end;

    LD.DrawTextRect(LRect, LText, FDetailColumns[LSlot.Col].Alignment, LColor);

    if (goGridLines in FOptions) and not (goGridLinesHorzOnly in FOptions) then
    begin
      LD.DrawVLine(LRect.Right - 1, AY, AY + LH, FColors.GridLine);
    end;
  end;

  LD.DrawHLine(0, LDR2, AY + LH - 1, FColors.GridLine);
end;

function TCustomGrid.DetailToggleRect(AVisualRow: Integer): TRect;
begin
  Result := TRect.Empty;

  if not HasDetails or IsDetailRow(AVisualRow) then
  begin
    Exit;
  end;

  var LDataRow := MapRow(AVisualRow);

  if (LDataRow < 0) or (DetailRowCount(LDataRow) = 0) then
  begin
    Exit;
  end;

  var LSize := MulDiv(DETAIL_TOGGLE_SIZE_96, FCurrentPPI, 96);
  var LPad := MulDiv(2, FCurrentPPI, 96);
  var LTop := RowTop(AVisualRow);
  var LH := GetActualRowHeight(AVisualRow);

  Result := Rect(LPad, LTop + (LH - LSize) div 2, LPad + LSize, LTop + (LH + LSize) div 2);
end;

function TCustomGrid.DetailToggleAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  if not HasDetails or (AY < FixedRowsTop) or (AY >= DataBottom) then
  begin
    Exit;
  end;

  var LRow := RowAtY(AY);

  if LRow < 0 then
  begin
    Exit;
  end;

  var LR := DetailToggleRect(LRow);

  if not LR.IsEmpty and PtInRect(LR, Point(AX, AY)) then
  begin
    Result := LRow;
  end;
end;

function TCustomGrid.MergeSpansRows(const AMerge: TMergeRange): Boolean;
begin
  { 다중 줄 배치에서 RowSpan 은 한 행 안의 줄 수다. }
  Result := (AMerge.RowSpan > 1) and (RowLineCount = 1);
end;

function TCustomGrid.RowFrameParts(ARow: Integer): TArray<TRect>;
begin
  Result := nil;

  var LTop := RowTop(ARow);
  var LBottom := LTop + GetActualRowHeight(ARow) - PreviewBandHeight(ARow);
  var LScrollLeft := IndicatorOffset + FixedColsWidth;
  var LScrollRight := DataRight - FixedColsRightWidth;

  { 주의: 가로 끝은 <b>보이는 열의 양 끝</b>이다 — 클립 폭으로 잡으면 열 합계가 화면보다 좁을 때
    빈 자리까지 두르게 된다. 스크롤 열은 고정 열 밑으로 들어간 만큼 잘라, 병합 열이 만든 틈이
    고정 열 위에 생기지 않게 한다. }
  for var LSlot in CellSlots do
  begin
    var LMerge: TMergeRange;
    if (MergeCount > 0) and FindMerge(LSlot.Col, ARow, LMerge) and MergeSpansRows(LMerge) then
    begin
      Continue;
    end;

    var LLeft := SlotScreenX(LSlot);
    var LRight := LLeft + LSlot.Width;

    if LSlot.Fixed = gfkNone then
    begin
      LLeft := System.Math.Max(LLeft, LScrollLeft);
      if FixedColsRightWidth > 0 then
      begin
        LRight := System.Math.Min(LRight, LScrollRight);
      end;
    end;

    if LRight <= LLeft then
    begin
      Continue;
    end;

    { 앞 구간에 닿거나 겹치면(다중 줄의 다른 줄) 잇는다. }
    var LLast := High(Result);
    if (LLast >= 0) and (LLeft <= Result[LLast].Right) and (LRight >= Result[LLast].Left) then
    begin
      Result[LLast].Left := System.Math.Min(Result[LLast].Left, LLeft);
      Result[LLast].Right := System.Math.Max(Result[LLast].Right, LRight);
    end
    else
    begin
      Result := Result + [Rect(LLeft, LTop, LRight, LBottom)];
    end;
  end;
end;

procedure TCustomGrid.PaintFocusCell;
begin
  { 앱이 테두리를 끈 표 — smRow 처럼 선택 배경만으로 「지금 이 줄」이 전해지는 자리다.
    주의: 색으로는 끌 수 없어서(선택된 줄에서는 SelectionFont 를 쓰므로 배경색과 맞추면
    글자까지 사라진다) 스위치로 연다. }
  if goHideFocusRect in FOptions then
  begin
    Exit;
  end;

  { 편집 중이면 에디터가 그 자리를 덮는다. }
  if FEditing then
  begin
    Exit;
  end;

  { 선택 표시 규칙과 같게 간다 — 둘이 갈라지면 선택은 보이는데 포커스는 안 보이는 상태가 생긴다. }
  if FHideSelection and not Focused then
  begin
    Exit;
  end;

  if (FCol < 0) or (FCol >= FColumns.Count) or not FColumns[FCol].Visible then
  begin
    Exit;
  end;

  if (FRow < 0) or (FRow >= GetRowCount) then
  begin
    Exit;
  end;

  if IsGrouped and IsGroupRow(FRow) then
  begin
    Exit;
  end;

  { 주의: 테두리 두께만큼 들인 클립 — 이유는 <c>FrameClip</c> 설명 참고. }
  var LClip := FrameClip;

  if LClip.IsEmpty then
  begin
    Exit;
  end;

  { 줄을 고르는 표에서는 그 줄의 높이 — CellRect 는 병합의 첫 칸이면 병합 전체를 돌려준다. }
  var LRect := CellRect(FCol, FRow);

  if FSelectionMode = smRow then
  begin
    LRect.Top := RowTop(FRow);
    LRect.Bottom := LRect.Top + GetActualRowHeight(FRow) - PreviewBandHeight(FRow);
  end;

  if LRect.IsEmpty or (LRect.Bottom <= LClip.Top) or (LRect.Top >= LClip.Bottom) then
  begin
    Exit;
  end;

  { 주의: <b>고르는 단위가 줄이면 테두리도 줄을 두른다.</b> <c>smRow</c> 인데 칸 하나만
    둘러 두면 <b>고른 것</b>(행 전체)과 <b>표시된 것</b>(칸 하나)이 어긋나, 사용자는
    그 칸만 무슨 뜻이 있는 줄로 읽는다. }
  var LParts: TArray<TRect> := [LRect];

  if FSelectionMode = smRow then
  begin
    LParts := RowFrameParts(FRow);
  end;

  { 선택 배경 위에 그릴 때는 회색 테두리가 묻힌다 — 선택 글자색이 그 배경에서 읽히도록
    고른 색이므로 그것을 쓴다. }
  var LColor := FColors.FocusRect;

  if IsCellSelected(FCol, FRow) or
     ((FSelectionMode = smRow) and FSelectedRows.Contains(FRow) and SelectionCoversColumn(FCol)) then
  begin
    LColor := FColors.SelectionFont;
  end;

  D2D.PushClip(LClip);
  try
    for var LPart in LParts do
    begin
      { 주의: <b>네 변을 모두 테두리 안쪽으로 물린다.</b> 오른쪽·아래만 <c>-1</c> 로 당기면
        데이터 영역 경계에 닿는 왼쪽·위 변이 나중에 그려지는 컨트롤 테두리에 덮여 —
        첫 열에서 <b>왼쪽 변이 사라진다</b>. }
      D2D.DrawRect(Rect(
        System.Math.Max(LPart.Left, LClip.Left),
        System.Math.Max(LPart.Top, LClip.Top),
        System.Math.Min(LPart.Right - 1, LClip.Right),
        System.Math.Min(LPart.Bottom - 1, LClip.Bottom)), LColor, 1.0,
        System.Math.Max(1, MulDiv(1, FCurrentPPI, 96)));
    end;
  finally
    D2D.PopClip;
  end;
end;

function TCustomGrid.FrameClip: TRect;
begin
  { 테두리는 폭 1(논리)로 그린다 — DrawRect 가 반폭을 안으로 들이므로 실제로 먹는 것은
    1px 이다. DPI 를 따라 굵어지므로 여기서도 같은 식으로 잰다. }
  var LThick := System.Math.Max(1, MulDiv(1, FCurrentPPI, 96));
  var LEdges := FBorderEdges;

  if goBorder in FOptions then
  begin
    LEdges := [beTop, beBottom, beLeft, beRight];
  end;

  { 스크롤 막대·헤더·바닥줄이 사이에 있는 변은 테두리에 닿지 않으므로 들이지 않는다. }
  Result := Rect(0, FixedRowsTop, DataRight, DataBottom);

  if beLeft in LEdges then
  begin
    Result.Left := LThick;
  end;

  if beTop in LEdges then
  begin
    Result.Top := System.Math.Max(Result.Top, LThick);
  end;

  if beRight in LEdges then
  begin
    Result.Right := System.Math.Min(Result.Right, ClientWidth - LThick);
  end;

  if beBottom in LEdges then
  begin
    Result.Bottom := System.Math.Min(Result.Bottom, ClientHeight - LThick);
  end;
end;

procedure TCustomGrid.PaintSelectionBorder;
begin
  if not IsRangeSelect then
  begin
    Exit;
  end;

  { 셀 하나뿐이면 테두리가 오히려 지저분하다 — 선택 배경만으로 충분하다. }
  if FSelection.CellCount <= 1 then
  begin
    Exit;
  end;

  { 주의: 포커스 사각과 같은 이유로 테두리 두께만큼 들인다(<c>FrameClip</c> 설명 참고) —
    범위 선택도 첫 열·첫 행에 닿으면 그 변이 덮인다. }
  var LClip := FrameClip;

  if LClip.IsEmpty then
  begin
    Exit;
  end;

  var LThick := MulDiv(2, FCurrentPPI, 96);
  var LLastCol := FColumns.Count - 1;
  var LLastRow := GetRowCount - 1;

  D2D.PushClip(LClip);
  try
    for var I := 0 to FSelection.RangeCount - 1 do
    begin
      var LR := FSelection.Ranges[I];

      { 컬럼 범위는 실제 존재하는 것으로 좁힌다. 행은 화면 밖이어도 CellRect 가
        음수/큰 Y 를 돌려주므로 클립이 알아서 잘라 준다. }
      var LLeft := System.Math.Max(0, LR.Left);
      var LRight := System.Math.Min(LLastCol, LR.Right);
      var LTop := System.Math.Max(0, LR.Top);
      var LBottom := System.Math.Min(LLastRow, LR.Bottom);

      if (LLeft > LRight) or (LTop > LBottom) then
      begin
        Continue;
      end;

      var LA := CellRect(LLeft, LTop);
      var LB := CellRect(LRight, LBottom);

      var LRect := Rect(System.Math.Min(LA.Left, LB.Left), System.Math.Min(LA.Top, LB.Top),
        System.Math.Max(LA.Right, LB.Right), System.Math.Max(LA.Bottom, LB.Bottom));

      if LRect.IsEmpty then
      begin
        Continue;
      end;

      { 테두리에 닿는 변을 안쪽으로 물린다 — 굵기가 2 라 그만큼 더 들인다. }
      LRect.Left := System.Math.Max(LRect.Left, LClip.Left);
      LRect.Top := System.Math.Max(LRect.Top, LClip.Top);
      LRect.Right := System.Math.Min(LRect.Right, LClip.Right);
      LRect.Bottom := System.Math.Min(LRect.Bottom, LClip.Bottom);

      if (LRect.Right <= LRect.Left) or (LRect.Bottom <= LRect.Top) then
      begin
        Continue;
      end;

      D2D.DrawRect(LRect, FColors.FocusRect, 1.0, LThick);
    end;
  finally
    D2D.PopClip;
  end;
end;

procedure TCustomGrid.SetNullStyle(AValue: TNullStyle);
begin
  if FNullStyle <> AValue then
  begin
    FNullStyle := AValue;
    Invalidate;
  end;
end;

procedure TCustomGrid.UnmergeCells(ACol, ARow: Integer);
begin
  for var I := FMerges.Count - 1 downto 0 do
  begin
    if (FMerges[I].Col = ACol) and (FMerges[I].Row = ARow) then
    begin
      FMerges.Delete(I);
      Invalidate;
      Exit;
    end;
  end;
end;

function TCustomGrid.GroupedColumn(AIndex: Integer): Integer;
begin
  if (AIndex < 0) or (AIndex >= FGroupColumns.Count) then
  begin
    Exit(-1);
  end;

  Result := FGroupColumns[AIndex];
end;

function GridIsChecked(const AText: string): Boolean;
begin
  Result := (AText = '1') or SameText(AText, 'true') or SameText(AText, 'YES');
end;

{ 컬럼을 배치 저장에서 식별할 키. DataField 가 정본이고, 없으면 제목, 그것도 없으면
  위치로 떨어진다(위치 폴백은 컬럼 구성이 바뀌면 어긋날 수 있다 — DataField 를 권장). }
function GridColumnKey(AColumn: TGridColumn; AIndex: Integer): string;
begin
  if AColumn.DataField <> '' then
  begin
    Exit(AColumn.DataField);
  end;

  if AColumn.Title <> '' then
  begin
    Exit(AColumn.Title);
  end;

  Result := Format('#%d', [AIndex]);
end;

{ 주의: 루프 안에서 만드는 클로저는 이 팩토리를 거친다 — 루프 변수를 직접 캡처하면 반복마다
  같은 슬롯을 공유해 마지막 컬럼 하나에만 붙는다(D13 캡처 함정). }
function MakeColumnToggleProc(AColumn: TGridColumn): TMenuClickEvent;
begin
  Result :=
    procedure(ASender: TObject)
    begin
      AColumn.Visible := not AColumn.Visible;
    end;
end;

function TCustomGrid.SaveLayout: string;
begin
  var LRoot := TJsonObject.Create;
  try
    LRoot.I['version'] := 1;

    var LCols := LRoot.A['columns'];
    for var I := 0 to FColumns.Count - 1 do
    begin
      var LCol := FColumns[I];
      var LObj := LCols.AddObject;
      LObj.S['key'] := GridColumnKey(LCol, I);
      LObj.I['width'] := LCol.Width;
      LObj.B['visible'] := LCol.Visible;
      LObj.I['index'] := I;
    end;

    var LSort := LRoot.A['sort'];
    for var I := 0 to FSortKeys.Count - 1 do
    begin
      var LKey := FSortKeys[I];
      if (LKey.ColIndex < 0) or (LKey.ColIndex >= FColumns.Count) then
      begin
        Continue;
      end;

      var LObj := LSort.AddObject;
      LObj.S['key'] := GridColumnKey(FColumns[LKey.ColIndex], LKey.ColIndex);
      LObj.I['order'] := Ord(LKey.Order);
    end;

    var LGroups := LRoot.A['groups'];
    for var I := 0 to FGroupColumns.Count - 1 do
    begin
      var LIdx := FGroupColumns[I];
      if (LIdx >= 0) and (LIdx < FColumns.Count) then
      begin
        LGroups.Add(GridColumnKey(FColumns[LIdx], LIdx));
      end;
    end;

    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

procedure TCustomGrid.LoadLayout(const AJson: string);
begin
  if Trim(AJson) = '' then
  begin
    Exit;
  end;

  var LRoot := TJsonHelper.TryParseObj(AJson);
  if LRoot = nil then
  begin
    Exit;
  end;
  try
    { 키 → 현재 컬럼 인덱스. 저장 시점과 컬럼 구성이 달라도 이름으로 다시 맞춘다. }
    var LMap := TDictionary<string, Integer>.Create;
    try
      for var I := 0 to FColumns.Count - 1 do
      begin
        LMap.AddOrSetValue(GridColumnKey(FColumns[I], I), I);
      end;

      var LCols := LRoot.PathArr('columns');
      if Assigned(LCols) then
      begin
        { ①먼저 폭·표시 여부를 적용한다. 순서는 Index 를 옮기면서 컬렉션이 재배치되므로
          모든 값을 읽은 뒤 ②에서 따로 처리한다. }
        var LOrder := TList<TPair<Integer, Integer>>.Create;   { (원하는 자리, 현재 인덱스) }
        try
          for var LI := 0 to LCols.Count - 1 do
          begin
            if (LCols.Types[LI] <> jdtObject) then
            begin
              Continue;
            end;

            var LObj := LCols.O[LI];
            var LKey := LObj.Str('key');
            var LIdx: Integer;
            if (LKey = '') or not LMap.TryGetValue(LKey, LIdx) then
            begin
              Continue;   { 지금은 없는 컬럼 — 무시 }
            end;

            var LCol := FColumns[LIdx];
            var LWidth := LObj.Int('width', LCol.Width);
            if LWidth > 0 then
            begin
              LCol.Width := LWidth;
            end;

            LCol.Visible := LObj.Bool('visible', LCol.Visible);
            LOrder.Add(TPair<Integer, Integer>.Create(LObj.Int('index', LIdx), LIdx));
          end;

          { ②순서 — 저장된 자리 순으로 훑으며 컬렉션 Index 를 옮긴다. 옮길 때마다 다른
            항목의 인덱스가 밀리므로, 키로 현재 위치를 다시 찾아서 이동한다. }
          LOrder.Sort(TComparer<TPair<Integer, Integer>>.Construct(
            function(const L, R: TPair<Integer, Integer>): Integer
            begin
              Result := L.Key - R.Key;
            end));

          for var LTarget := 0 to LOrder.Count - 1 do
          begin
            var LSrcIdx := LOrder[LTarget].Value;
            if (LSrcIdx >= 0) and (LSrcIdx < FColumns.Count) and (LTarget < FColumns.Count) then
            begin
              var LCol := FColumns[LSrcIdx];
              if LCol.Index <> LTarget then
              begin
                LCol.Index := LTarget;

                { 이동으로 나머지 항목 위치가 바뀌었으니 키맵을 다시 만든다. }
                LMap.Clear;
                for var J := 0 to FColumns.Count - 1 do
                begin
                  LMap.AddOrSetValue(GridColumnKey(FColumns[J], J), J);
                end;

                for var J := 0 to LOrder.Count - 1 do
                begin
                  var LPair := LOrder[J];
                  var LNewIdx: Integer;
                  if LMap.TryGetValue(GridColumnKey(FColumns[LPair.Value], LPair.Value), LNewIdx) then
                  begin
                    LOrder[J] := TPair<Integer, Integer>.Create(LPair.Key, LNewIdx);
                  end;
                end;
              end;
            end;
          end;
        finally
          LOrder.Free;
        end;
      end;

      { 키맵 재구축 — 위에서 순서를 바꿨을 수 있다. }
      LMap.Clear;
      for var I := 0 to FColumns.Count - 1 do
      begin
        LMap.AddOrSetValue(GridColumnKey(FColumns[I], I), I);
      end;

      { 그룹 — 저장된 순서가 곧 그룹 계층이다. }
      ClearGrouping;
      var LGroups := LRoot.PathArr('groups');
      if Assigned(LGroups) then
      begin
        for var LI := 0 to LGroups.Count - 1 do
        begin
          var LIdx: Integer;
          if LMap.TryGetValue(LGroups.S[LI], LIdx) then
          begin
            GroupByColumn(LIdx);
          end;
        end;
      end;

      { 정렬 — 마지막에 적용한다(그룹화가 표시 행을 다시 만들기 때문). }
      var LSort := LRoot.PathArr('sort');
      if Assigned(LSort) and (LSort.Count > 0) then
      begin
        FSortKeys.Clear;
        for var I := 0 to FColumns.Count - 1 do
        begin
          FColumns[I].FSortOrder := soNone;
        end;

        for var LI := 0 to LSort.Count - 1 do
        begin
          if (LSort.Types[LI] <> jdtObject) then
          begin
            Continue;
          end;

          var LObj := LSort.O[LI];
          var LIdx: Integer;
          if not LMap.TryGetValue(LObj.Str('key'), LIdx) then
          begin
            Continue;
          end;

          var LKey: TSortKey;
          LKey.ColIndex := LIdx;
          LKey.Order := TSortOrder(LObj.Int('order', Ord(soAscending)));
          FSortKeys.Add(LKey);
          FColumns[LIdx].FSortOrder := LKey.Order;
        end;

        if FSortKeys.Count > 0 then
        begin
          DoSort;
        end;
      end;
    finally
      LMap.Free;
    end;
  finally
    LRoot.Free;
  end;

  UpdateMetrics;
  Invalidate;
end;

procedure TCustomGrid.ClearSorting;
begin
  if FSortKeys.Count = 0 then
  begin
    Exit;
  end;

  FSortKeys.Clear;

  for var I := 0 to FColumns.Count - 1 do
  begin
    FColumns[I].FSortOrder := soNone;
  end;

  { 뷰 순서가 바뀌므로 뷰 좌표 키인 선택을 정리하고 <알린다> — SortByColumn 과 같은 이유다. }
  FSelectedRows.Clear;
  FSelection.Clear;
  DoSelectionChanged;

  DoSort;
  Invalidate;
end;

procedure TCustomGrid.SortByColumn(AColIndex: Integer; AOrder: TSortOrder);
var
  LKey: TSortKey;
begin
  FSortKeys.Clear;
  LKey.ColIndex := AColIndex;
  LKey.Order := AOrder;
  FSortKeys.Add(LKey);

  if (AColIndex >= 0) and (AColIndex < FColumns.Count) then
  begin
    for var I := 0 to FColumns.Count - 1 do
      FColumns[I].FSortOrder := soNone;
    FColumns[AColIndex].FSortOrder := AOrder;
  end;

  { 뷰 순서가 바뀌므로 뷰 인덱스 기반 선택을 정리한다 — 미정리 시 정렬 후 Ctrl+C 가 엉뚱한 행을
    복사한다(FSelection/FSelectedRows 는 뷰 좌표 키, M3). }
  FSelectedRows.Clear;
  FSelection.Clear;

  { 주의: 비웠으면 <b>알려야 한다</b>. 이 통지를 빠뜨려서, 선택을 보고 버튼을 켜고 끄는
    앱은 정렬 뒤에도 버튼이 켜진 채 남았다. }
  DoSelectionChanged;

  DoSort;
  Invalidate;
end;

type
  TNumberCellKind = (nckBlank, nckNumber, nckText);

  /// <summary>정렬 키 한 개의 행별 사전 추출값 — 인덱스 = 데이터 행.</summary>
  /// <remarks>숫자 열의 순서: 빈 셀, 숫자(값 순), 숫자로 읽지 못한 글(글자 순).</remarks>
  TSortKeyColumn = record
    IsNumber: Boolean;
    Ascending: Boolean;
    Col: Integer;
    { 필드의 값으로 정렬하는 열에는 없다 }
    Texts: TArray<string>;
    Kinds: TArray<TNumberCellKind>;
    Nums: TArray<Double>;
    { Double 이 가리지 못할 만큼 긴 수가 있다 — Nums 가 같으면 십진수로 한 번 더 견준다 }
    HasLong: Boolean;
    Exacts: TArray<TDecimal>;
  end;

/// <summary>
///   정렬 비교자가 쓸 셀 글자·숫자를 행마다 <b>한 번만</b> 뽑아 둡니다(Schwartzian).
/// </summary>
/// <remarks>
///   주의: 비교할 때마다 GetCell 두 번 + TryReadNumber 두 번을 부르면 — 10만 행 숫자 정렬
///   한 번에 비교가 약 200만 번이다. 비교 결과는 셀을 직접 비교한 것과 <b>똑같이</b> 나오게
///   뽑으므로(같은 TryReadNumber·같은 CompareText) 같은 정렬 알고리즘이면 순서도 같다.
/// </remarks>
function BuildSortKeyColumns(AGrid: TCustomGrid; const AKeys: TArray<TSortKey>;
  AMap: TList<Integer>): TArray<TSortKeyColumn>;
const
  CDoubleDigits = 15;
begin
  var LSize := 0;
  for var I := 0 to AMap.Count - 1 do
  begin
    if AMap[I] >= LSize then
    begin
      LSize := AMap[I] + 1;
    end;
  end;

  SetLength(Result, Length(AKeys));
  for var K := 0 to High(AKeys) do
  begin
    var LCol := AKeys[K].ColIndex;
    Result[K].Col := LCol;
    Result[K].Ascending := AKeys[K].Order = soAscending;
    { 수나 날짜의 필드는 칸의 글이 아니라 값으로 — 글은 서식에 맞춰 반올림되어 있고 날짜는 적힌 순서도 다르다 }
    var LField := if LCol < AGrid.FColumns.Count then AGrid.ColumnValueKind(LCol) else gvkText;
    Result[K].IsNumber := (LField <> gvkText) or
      ((LCol < AGrid.FColumns.Count) and (AGrid.FColumns[LCol].ColumnType = ctNumber));
    if LField = gvkText then
    begin
      SetLength(Result[K].Texts, LSize);
    end
    else
    if LField = gvkDecimal then
    begin
      SetLength(Result[K].Exacts, LSize);
    end;

    if Result[K].IsNumber then
    begin
      SetLength(Result[K].Kinds, LSize);
      SetLength(Result[K].Nums, LSize);
    end;

    for var I := 0 to AMap.Count - 1 do
    begin
      var LRow := AMap[I];
      if LRow < 0 then
      begin
        Continue;
      end;

      if LField <> gvkText then
      begin
        var LValue: TGridCellValue;
        AGrid.ReadCellValue(LCol, LRow, LValue);
        Result[K].Kinds[LRow] := if LValue.TryToDouble(Result[K].Nums[LRow]) then nckNumber else nckBlank;
        if LField = gvkDecimal then
        begin
          Result[K].Exacts[LRow] := LValue.Exact;
          Result[K].HasLong := Result[K].HasLong or (LValue.Exact.SignificantDigits > CDoubleDigits);
        end;

        Continue;
      end;

      var LText := AGrid.GetCell(LCol, LRow);
      Result[K].Texts[LRow] := LText;
      if Result[K].IsNumber then
      begin
        Result[K].Kinds[LRow] := if TryReadNumber(LText, Result[K].Nums[LRow]) then nckNumber else
          if IsBlankCellText(LText) then nckBlank else nckText;
        Result[K].HasLong := Result[K].HasLong or ((Length(LText) > CDoubleDigits) and (Result[K].Kinds[LRow] = nckNumber));
      end;
    end;
  end;
end;

{ Double 로는 같은 두 수를 끝자리까지 }
function CompareLongNumbers(const AKey: TSortKeyColumn; ALeft, ARight: Integer): Integer;
begin
  if AKey.Exacts <> nil then
  begin
    Exit(TDecimal.Compare(AKey.Exacts[ALeft], AKey.Exacts[ARight]));
  end;

  Result := 0;
  var LLeft, LRight: TDecimal;
  if (AKey.Texts <> nil) and (AKey.Texts[ALeft] <> AKey.Texts[ARight]) and TryReadNumber(AKey.Texts[ALeft], LLeft) and
    TryReadNumber(AKey.Texts[ARight], LRight) then
  begin
    Result := TDecimal.Compare(LLeft, LRight);
  end;
end;

/// <summary>사전 추출값으로 한 키를 비교합니다 — 방향(오름·내림)은 적용하지 않습니다.</summary>
function CompareRowSortKey(const AKey: TSortKeyColumn; ALeft, ARight: Integer): Integer;
begin
  { 주의: 숫자끼리는 값으로, 글과는 글자로 견주면 순서가 돌아(9 < 10 < "1개" < 9) 숫자들까지 섞인다. }
  if AKey.IsNumber and (AKey.Kinds[ALeft] <> AKey.Kinds[ARight]) then
  begin
    Result := Ord(AKey.Kinds[ALeft]) - Ord(AKey.Kinds[ARight]);
  end
  else
  if AKey.IsNumber and (AKey.Kinds[ALeft] = nckNumber) then
  begin
    var LValA := AKey.Nums[ALeft];
    var LValB := AKey.Nums[ARight];
    if LValA < LValB then
    begin
      Result := -1;
    end
    else
    if LValA > LValB then
    begin
      Result := 1;
    end
    else
    begin
      Result := if AKey.HasLong then CompareLongNumbers(AKey, ALeft, ARight) else 0;
    end;
  end
  else
  if AKey.Texts = nil then
  begin
    Result := 0;
  end
  else
  begin
    Result := CompareText(AKey.Texts[ALeft], AKey.Texts[ARight]);
  end;
end;

procedure TCustomGrid.DoSort;
var
  LKeys: TArray<TSortKeyColumn>;
  LComparer: IComparer<Integer>;
begin
  { 행을 다른 방식으로 정렬하는 파생(트리)에게 먼저 묻는다 — CustomSort 참조. }
  var LSortedByDescendant := False;
  CustomSort(LSortedByDescendant);
  if LSortedByDescendant then
  begin
    Exit;
  end;

  FMerges.Clear;

  { Rebuild FSortMap from filters or full row set }
  FSortMap.Clear;
  if HasActiveFilters then
  begin
    for var I := 0 to FFilteredMap.Count - 1 do
      FSortMap.Add(FFilteredMap[I]);
  end
  else
  if FDataMode = gdmInternal then
  begin
    while FSortMap.Count < FRows.Count do
      FSortMap.Add(FSortMap.Count);
  end
  else
  begin
    while FSortMap.Count < FVirtualRowCount do
      FSortMap.Add(FSortMap.Count);
  end;

  if FSortKeys.Count = 0 then
  begin
    if UseDisplayRows then
      RebuildRows;
    Invalidate;
    Exit;
  end;

  { 주의: 앱이 정렬을 가져갈 기회를 <b>비교자를 만들기 전에</b> 준다. 서버 정렬이면
    여기서 끝나고, 그리드는 GetCell 을 한 번도 부르지 않는다. }
  if Assigned(FOnSortRows) then
  begin
    var LMap := FSortMap.ToArray;
    var LHandled := False;
    FOnSortRows(Self, FSortKeys.ToArray, LMap, LHandled);

    if LHandled then
    begin
      FSortMap.Clear;
      FSortMap.AddRange(LMap);

      if UseDisplayRows then
        RebuildRows;

      Invalidate;
      Exit;
    end;
  end;

  LKeys := BuildSortKeyColumns(Self, FSortKeys.ToArray, FSortMap);

  LComparer := TDelegatedComparer<Integer>.Create(
    function(const ALeft, ARight: Integer): Integer
    begin
      Result := 0;

      for var K := 0 to High(LKeys) do
      begin
        Result := CompareRowSortKey(LKeys[K], ALeft, ARight);

        if Assigned(FOnSortCompare) then
          FOnSortCompare(Self, LKeys[K].Col, ALeft, ARight, Result);

        if not LKeys[K].Ascending then
          Result := -Result;

        if Result <> 0 then
          Break;
      end;
    end
  );

  FSortMap.Sort(LComparer);
  if UseDisplayRows then
    RebuildRows;
  Invalidate;
end;


{$ENDREGION}

{$REGION 'TColumnFilter'}
constructor TColumnFilter.Create(AColIndex: Integer);
begin
  inherited Create;
  ColIndex := AColIndex;
  Active := False;
  ExcludedValues := TDictionary<string, Boolean>.Create;
end;

destructor TColumnFilter.Destroy;
begin
  ExcludedValues.Free;
  inherited;
end;

{ TCustomGrid - Filter methods }

{$ENDREGION}

{$REGION 'TCustomGrid'}
function TCustomGrid.HasActiveFilters: Boolean;
begin
  { PERF: 캐시된 플래그 반환. GetRowCount 가 paint 당 수십~수백 번 호출하며
    이전엔 매번 FFilters.Values 를 선형 스캔했다. 플래그는 필터가 변경되는
    모든 지점(UpdateActiveFiltersFlag 호출)에서 갱신된다. }
  Result := FHasActiveFilters;
end;

procedure TCustomGrid.UpdateActiveFiltersFlag;
begin
  { FFilters 또는 개별 필터의 Active/ExcludedValues 가 변경되는 모든 지점에서 호출.
    HasActiveFilters 의 과거 선형 스캔 로직과 동일한 판정을 1회 수행해 캐싱. }
  FHasActiveFilters := False;
  for var LFilter in FFilters.Values do
  begin
    if LFilter.Active and (LFilter.ExcludedValues.Count > 0) then
    begin
      FHasActiveFilters := True;
      Break;
    end;
  end;

  { 필터 행 조건도 '활성 필터' 다 — 이걸 빼면 조건을 넣어도 RebuildFilterMap 이
    early-exit 해서 아무 일도 일어나지 않는다. }
  if not FHasActiveFilters and Assigned(FFilterExprs) then
  begin
    for var LPair in FFilterExprs do
    begin
      if Trim(LPair.Value) <> '' then
      begin
        FHasActiveFilters := True;

        Break;
      end;
    end;
  end;

  { 빌더 트리도 '활성 필터' 다 — 빼면 조건을 넣어도 RebuildFilterMap 이 early-exit 해서
    아무 일도 일어나지 않는다(필터 행을 넣을 때와 같은 함정). }
  if not FHasActiveFilters and Assigned(FFilterTree) then
  begin
    FHasActiveFilters := FFilterTree.HasConditions;
  end;
end;

procedure TCustomGrid.ApplyFilters;
begin
  // 필터 기준 변경에 의한 재적용 — 맵 재구성 후 OnFilterChanged 를 통지한다.
  { 필터로 표시 집합·순서가 바뀌므로 뷰 인덱스 기반 선택을 정리(M3 — 필터 후 Ctrl+C 오행 방지). }
  FSelectedRows.Clear;
  FSelection.Clear;
  DoSelectionChanged;   { 주의: 비웠으면 알린다 — 정렬 쪽과 같은 이유 }

  RebuildFilterMap;

  if Assigned(FOnFilterChanged) then
    FOnFilterChanged(Self);
end;

{ 숫자로 못 읽으면 날짜로 한 번 더 본다 — ctDate 셀은 'yyyy-mm-dd hh:nn:ss' 같은 문자열로
  들어 있어 TryStrToFloat 만으로는 늘 실패한다(그러면 그 조건이 아무 행도 통과시키지 못한다).
  셀·기준값·범위 하한상한 모두 이 함수 하나를 거치게 해 규칙을 통일한다.
  주의: 날짜 폴백은 ctDate 에서만이다 — ctNumber 까지 태우면 품번 '3-5-2024' 가 날짜로 읽힌다
  (빌더 트리의 EvaluateFilterNode 와 같은 규칙). }
function TryParseNumericOrDate(const AInput: string; AColumnType: TColumnType; out AValue: Double): Boolean;
begin
  // 날짜 열은 날짜로 먼저 — 「> 2024」 가 일련번호로 읽히지 않게(빌더 트리와 같은 규칙).
  var LDate: TDateTime := 0;
  if (AColumnType = ctDate) and TryParseFilterDate(AInput, LDate) then
  begin
    AValue := LDate;
    Exit(True);
  end;

  // 숫자 열 판정(InferColumnType)과 같은 규칙으로 읽는다 — 천 단위 쉼표·점 소수.
  if TryParseFilterNumber(AInput, AValue) then
  begin
    Exit(True);
  end;

  Result := False;

  if AColumnType <> ctDate then
  begin
    Exit;
  end;

  Result := TryParseFilterDate(AInput, LDate);

  if Result then
  begin
    AValue := LDate;
  end;
end;

type
  { 필터 행의 조건식 하나를 읽어 둔 것 — 행마다 다시 읽지 않는다 }
  TFilterRowTest = record
    Column: Integer;
    ColumnType: TColumnType;
    IsNumeric: Boolean;
    IsRange: Boolean;
    Op: string;
    Rest: string;
    { 기준값(범위는 하한과 상한)을 읽었는지 }
    HasReference: Boolean;
    Low: Double;
    High: Double;
    LowText: string;
    HighText: string;
    constructor Create(AColumn: Integer; const AExpr: string; AColumnType: TColumnType);
    { 값이 이미 있어도 글이 있어야 판정할 수 있는지: 글자를 찾거나, Double 로는 기준값과 같아 보일 때 }
    function NeedsText(const ANumber: Double): Boolean;
    { AText: 칸의 글, AValueText: 숫자·날짜 열에서 견줄 값의 글. AHasNumber 면 그 값이 ANumber 다 }
    function Matches(const AText, AValueText: string; AHasNumber: Boolean; const ANumber: Double): Boolean;
  end;

constructor TFilterRowTest.Create(AColumn: Integer; const AExpr: string; AColumnType: TColumnType);
begin
  Self := Default(TFilterRowTest);
  Column := AColumn;
  ColumnType := AColumnType;
  { 숫자·날짜는 비교 연산자를 해석한다. 텍스트는 부분일치가 기본이고 '=' 로 완전일치. }
  IsNumeric := AColumnType in [ctNumber, ctDate];
  Rest := Trim(AExpr);

  { 범위 — 10..20 }
  var LDotPos := Pos('..', Rest);
  if IsNumeric and (LDotPos > 1) then
  begin
    IsRange := True;
    LowText := Trim(Copy(Rest, 1, LDotPos - 1));
    HighText := Trim(Copy(Rest, LDotPos + 2));
    HasReference := TryParseNumericOrDate(LowText, AColumnType, Low) and TryParseNumericOrDate(HighText, AColumnType, High);
    Exit;
  end;

  { 연산자 접두어 }
  for var LCandidate in TArray<string>.Create('>=', '<=', '<>', '>', '<', '=') do
  begin
    if Rest.StartsWith(LCandidate) then
    begin
      Op := LCandidate;
      Rest := Trim(Copy(Rest, Length(LCandidate) + 1));

      Break;
    end;
  end;

  HasReference := IsNumeric and TryParseNumericOrDate(Rest, AColumnType, Low);
end;

function TFilterRowTest.NeedsText(const ANumber: Double): Boolean;
begin
  Result := not HasReference or ((ColumnType = ctNumber) and
    (SameValue(ANumber, Low) or (IsRange and SameValue(ANumber, High))));
end;

function TFilterRowTest.Matches(const AText, AValueText: string; AHasNumber: Boolean; const ANumber: Double): Boolean;
begin
  if IsNumeric and not HasReference and IsRange then
  begin
    Exit(False);
  end;

  var LVal: Double := ANumber;
  var LHasValue := IsNumeric and HasReference and (AHasNumber or TryParseNumericOrDate(AValueText, ColumnType, LVal));
  if IsRange then
  begin
    if not LHasValue then
    begin
      Exit(False);
    end;

    if ColumnType = ctNumber then
    begin
      Exit((CompareFilterNumbers(AValueText, LowText, LVal, Low) >= 0) and
        (CompareFilterNumbers(AValueText, HighText, LVal, High) <= 0));
    end;

    { 상한이 시각 없는 날짜면 그날 끝까지 포함한다('=' · '<=' 와 같은 규칙). }
    if (ColumnType = ctDate) and SameValue(Frac(High), 0) then
    begin
      Exit((LVal >= Low) and (LVal < High + 1));
    end;

    Exit((LVal >= Low) and (LVal <= High));
  end;

  if IsNumeric then
  begin
    if not HasReference then
    begin
      { 기준값이 숫자가 아니면 사용자가 글자를 찾는 것으로 본다 — 텍스트 비교로 떨어진다. }
      Exit(ContainsText(AText, Rest));
    end;

    if not LHasValue then
    begin
      { 주의: 기준값은 숫자인데 셀을 못 읽었다(빈 셀·문자 혼입). 어떤 비교도 만족할 수 없지만
        '같지 않다'는 참이다 — 빈 셀이 섞인 숫자 컬럼에 <> 를 걸면 그 행들이야말로 조건을
        만족한다. ContainsText 로 떨어뜨리지 않는다(빌더 트리의 EvaluateFilterNode 와 같은 규칙). }
      Exit(Op = '<>');
    end;

    if ColumnType = ctNumber then
    begin
      var LOrder := CompareFilterNumbers(AValueText, Rest, LVal, Low);
      if Op = '>=' then
      begin
        Exit(LOrder >= 0);
      end;

      if Op = '<=' then
      begin
        Exit(LOrder <= 0);
      end;

      if Op = '<>' then
      begin
        Exit(LOrder <> 0);
      end;

      if Op = '>' then
      begin
        Exit(LOrder > 0);
      end;

      if Op = '<' then
      begin
        Exit(LOrder < 0);
      end;

      Exit(LOrder = 0);
    end;

    if Op = '>=' then
    begin
      Exit(LVal >= Low);
    end;

    if Op = '<=' then
    begin
      { 시각 없는 날짜의 상한은 그날 끝까지다 — '<=YYYY-MM-DD' 가 그날 13시 행을 빼면 안 된다. }
      if (ColumnType = ctDate) and SameValue(Frac(Low), 0) then
      begin
        Exit(LVal < Low + 1);
      end;

      Exit(LVal <= Low);
    end;

    { 주의: 날짜에 시각이 붙어 있으면 '=' 를 값 일치로 보면 안 된다. ctDate 셀은
      'yyyy-mm-dd hh:nn:ss' 로 들어 있어 =YYYY-MM-DD 가 45514.0 과 45514.54 를 견주게 되고
      그날 행이 하나도 안 걸린다. 기준값에 시각이 없으면 그날 하루 전체를 뜻하는 것으로 본다. }
    var LDayWide := (ColumnType = ctDate) and SameValue(Frac(Low), 0);

    if Op = '<>' then
    begin
      if LDayWide then
      begin
        Exit((LVal < Low) or (LVal >= Low + 1));
      end;

      Exit(not SameValue(LVal, Low));
    end;

    if Op = '>' then
    begin
      // 시각 없는 날짜보다 「뒤」는 그날이 끝난 뒤다 — 같은 날의 행이 '=' 와 '>' 에 함께 걸리면 안 된다.
      if LDayWide then
      begin
        Exit(LVal >= Low + 1);
      end;

      Exit(LVal > Low);
    end;

    if Op = '<' then
    begin
      Exit(LVal < Low);
    end;

    { '=' 또는 연산자 없음 }
    if LDayWide then
    begin
      Exit((LVal >= Low) and (LVal < Low + 1));
    end;

    Exit(SameValue(LVal, Low));
  end;

  if Op = '=' then
  begin
    Exit(SameText(AText, Rest));
  end;

  if Op = '<>' then
  begin
    Exit(not SameText(AText, Rest));
  end;

  Result := ContainsText(AText, Rest);
end;

function TCustomGrid.MatchesFilterExpr(const AText, AValueText, AExpr: string;
  AColumnType: TColumnType): Boolean;
begin
  Result := Trim(AExpr) = '';
  if not Result then
  begin
    var LTest := TFilterRowTest.Create(-1, AExpr, AColumnType);
    Result := LTest.Matches(AText, AValueText, False, 0);
  end;
end;

procedure TCustomGrid.RebuildFilterMap;
var
  LTotalRows, I: Integer;
  LPass: Boolean;
  LValue: string;

  function MatchesFilterRow(ARow: Integer; const ATest: TFilterRowTest): Boolean;
  begin
    { 주의: 숫자·날짜는 저장값으로 견준다(DisplayFormat 의 쉼표·서식이 끼면 숫자로 못 읽는다).
      그 외에는 화면에 보이는 글자로 — 룩업 컬럼에서 '우수'로 거를 수 있어야 한다. }
    var LNumber: Double := 0;
    var LHasNumber := ATest.IsNumeric and TryGetFieldNumber(ATest.Column, ARow, ATest.ColumnType = ctDate, LNumber);
    if LHasNumber and not ATest.NeedsText(LNumber) then
    begin
      Exit(ATest.Matches('', '', True, LNumber));
    end;

    var LText := GetCell(ATest.Column, ARow);
    if not ATest.IsNumeric then
    begin
      Exit(ATest.Matches(FormatDisplayValue(LText, FColumns[ATest.Column]), '', False, 0));
    end;

    var LValueText := if ColumnValueKind(ATest.Column) = gvkText then LText else CellValueText(ATest.Column, ARow);
    Result := ATest.Matches(LText, LValueText, LHasNumber, LNumber);
  end;

begin
  DataChanged;

  // FFilteredMap 을 현재 FRows/필터 기준으로 재구성한다(OnFilterChanged 는 발화하지 않음 —
  // 행 삽입/삭제 등 필터 기준이 바뀌지 않은 경우에도 안전하게 호출할 수 있도록 분리).
  FFilteredMap.Clear;

  { 캐시 플래그를 먼저 재계산 — 아래 HasActiveFilters 분기와 GetRowCount 모두 갱신값 사용. }
  UpdateActiveFiltersFlag;

  if not HasActiveFilters then
  begin
    DoSort;
    Invalidate;
    Exit;
  end;

  if FDataMode = gdmInternal then
    LTotalRows := FRows.Count
  else
    LTotalRows := FVirtualRowCount;

  { 주의: 루프 밖에서 한 번만 판정한다 — HasConditions 는 트리 전체를 재귀로 훑으므로 행마다
    부르면 행 수 × 노드 수가 된다(값은 루프 도중 바뀌지 않는다). }
  var LTreeActive := Assigned(FFilterTree) and FFilterTree.HasConditions;

  if LTreeActive then
  begin
    EnsureFilterEvalProcs;
  end;

  var LTests: TArray<TFilterRowTest> := nil;
  if Assigned(FFilterExprs) then
  begin
    for var LPair in FFilterExprs do
    begin
      if (Trim(LPair.Value) <> '') and (LPair.Key >= 0) and (LPair.Key < FColumns.Count) then
      begin
        LTests := LTests + [TFilterRowTest.Create(LPair.Key, LPair.Value, FColumns[LPair.Key].ColumnType)];
      end;
    end;
  end;

  for I := 0 to LTotalRows - 1 do
  begin
    LPass := True;

    for var LFilter in FFilters.Values do
    begin
      if not LFilter.Active or (LFilter.ExcludedValues.Count = 0) then
        Continue;

      LValue := GetCell(LFilter.ColIndex, I);
      if LFilter.ExcludedValues.ContainsKey(LValue) then
      begin
        LPass := False;
        Break;
      end;
    end;

    { 필터 행 조건 — 체크리스트와 AND 로 결합한다. }
    if LPass then
    begin
      for var T := 0 to High(LTests) do
      begin
        if not MatchesFilterRow(I, LTests[T]) then
        begin
          LPass := False;

          Break;
        end;
      end;
    end;

    { 빌더 트리 — 체크리스트·필터 행과 AND 로 결합한다. 트리가 비면 EvaluateFilterNode 가
      곧바로 True 라 기존 경로와 같다. }
    if LPass and LTreeActive then
    begin
      LPass := EvaluateFilterTreeRow(I);
    end;

    if LPass then
      FFilteredMap.Add(I);
  end;

  TLog.Instance.Debug(SRes(@SGridFilterRebuildFormat, [FFilterExprs.Count, LTotalRows, FFilteredMap.Count]), 'GRID');

  { 커서/스크롤 클램프는 GetRowCount 기준 — grouped 모드에서 FRow 는 FDisplayRows 인덱스(그룹 헤더
    포함)라 FFilteredMap.Count 로 클램프하면 커서가 부당하게 위로 당겨진다(M5). }
  var LRowCount := GetRowCount;
  if FRow >= LRowCount then
    FRow := LRowCount - 1;
  if FRow < 0 then
    FRow := 0;
  if FTopRow >= LRowCount then
    FTopRow := 0;

  DoSort;
  Invalidate;
end;

function TCustomGrid.EvaluateFilterTreeRow(ARow: Integer): Boolean;
begin
  EnsureFilterEvalProcs;

  { 주의: 클로저는 행 번호를 캡처하지 않는다 — 필드로 넘긴다. 행마다 클로저를 새로 만들면
    캡처 프레임이 행 수만큼 할당되고, 루프 변수를 캡처하면 슬롯을 공유하는 함정도 있다.
    주의: 행 번호가 필드라 재진입에 약하다 — 가상 모드의 OnGetCellText 가 필터를 다시 돌리면
    바깥 루프의 행 번호가 덮여 엉뚱한 행을 판정한다. 저장·복원으로 막는다. }
  var LSaved := FFilterEvalRow;
  try
    FFilterEvalRow := ARow;
    Result := EvaluateFilterNode(FFilterTree, FFilterEvalValueProc, FFilterEvalKindProc, FFilterEvalNumberProc);
  finally
    FFilterEvalRow := LSaved;
  end;
end;

procedure TCustomGrid.EnsureFilterEvalProcs;
begin
  if Assigned(FFilterEvalValueProc) then
  begin
    Exit;
  end;

  { 세 클로저가 캡처하는 것은 Self 뿐이다 — 그리드가 사는 동안 그대로 재사용한다. }
  FFilterEvalValueProc :=
    function(ACol: Integer): string
    begin
      Result := '';

      if (ACol < 0) or (ACol >= FColumns.Count) then
      begin
        Exit;
      end;

      { 주의: 숫자·날짜는 저장값, 그 외는 화면 글자 — 필터 행과 같은 규칙이다. }
      Result := if FColumns[ACol].ColumnType in [ctNumber, ctDate] then CellValueText(ACol, FFilterEvalRow)
        else FormatDisplayValue(GetCell(ACol, FFilterEvalRow), FColumns[ACol]);
    end;

  FFilterEvalNumberProc :=
    function(ACol: Integer; out AValue: Double): Boolean
    begin
      Result := (ACol >= 0) and (ACol < FColumns.Count) and
        TryGetFieldNumber(ACol, FFilterEvalRow, FColumns[ACol].ColumnType = ctDate, AValue);
    end;

  FFilterEvalKindProc :=
    function(ACol: Integer): TFilterColumnKind
    begin
      Result := FilterColumnKind(ACol);
    end;
end;

function TCustomGrid.FilterColumnKind(ACol: Integer): TFilterColumnKind;
begin
  Result := fckText;

  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  { 주의: ctNumber 와 ctDate 를 나눠 넘긴다 — 날짜 폴백을 숫자 컬럼까지 태우면 품번 '3-5-2024'
    같은 값이 날짜로 오인된다. }
  case FColumns[ACol].ColumnType of
    ctNumber:
      begin
        Result := fckNumber;
      end;
    ctDate:
      begin
        Result := fckDate;
      end;
  end;
end;

function TCustomGrid.FilterColumnName(ACol: Integer): string;
begin
  Result := '';

  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  Result := FColumns[ACol].Title;
end;

procedure TCustomGrid.ResetFilterTreeNodes;
begin
  if not Assigned(FFilterTree) then
  begin
    Exit;
  end;

  FFilterTree.Children.Clear;

  { 주의: 루트 결합 방식도 되돌린다 — OR 로 바꿔 둔 채 비우면 다음에 넣는 조건들이 OR 루트에
    붙어 "하나만 맞아도 통과"가 된다. }
  FFilterTree.GroupKind := fgkAnd;
end;

procedure TCustomGrid.SetColumnFilter(ACol: Integer; const AExcluded: TArray<string>);
var
  LFilter: TColumnFilter;
begin
  if not FFilters.TryGetValue(ACol, LFilter) then
  begin
    LFilter := TColumnFilter.Create(ACol);
    FFilters.Add(ACol, LFilter);
  end;

  LFilter.ExcludedValues.Clear;
  for var I := 0 to High(AExcluded) do
    LFilter.ExcludedValues.AddOrSetValue(AExcluded[I], True);

  LFilter.Active := LFilter.ExcludedValues.Count > 0;
  ApplyFilters;
end;

procedure TCustomGrid.ClearFilter(ACol: Integer);
begin
  var LChanged := FFilters.ContainsKey(ACol);

  if LChanged then
  begin
    FFilters.Remove(ACol);
  end;

  { 주의: 빌더 트리의 조건도 지워야 한다 — IsColumnFiltered 가 트리까지 보고 헤더에 표시를
    붙이므로, 여기서 체크리스트만 지우면 '필터 지우기' 메뉴가 눌러도 아무 일이 없는
    죽은 메뉴가 된다(표시는 그대로, 행 수도 그대로). }
  if Assigned(FFilterTree) and FFilterTree.RemoveColumn(ACol) then
  begin
    LChanged := True;
  end;

  if LChanged then
  begin
    ApplyFilters;
  end;
end;

procedure TCustomGrid.ClearAllFilters;
begin
  { 주의: 이름 그대로 세 필터를 모두 지운다 — 체크리스트만 지우고 나면 빌더 트리가 남아
    HasActiveFilters 는 True 인데 FFilteredMap 은 비어 있어 화면이 통째로 빈다.
    필터 행 편집기가 열려 있으면 함께 닫는다 — 화면에 남은 조건과 상태가 어긋나면 안 된다
    (SetShowFilterRow 과 같은 순서). }
  EndFilterEdit(False);

  FFilters.Clear;
  FFilterExprs.Clear;
  ResetFilterTreeNodes;

  { 선택 정리(M3)·맵 재구성·OnFilterChanged 통지는 ApplyFilters 가 한다. }
  ApplyFilters;
end;

procedure TCustomGrid.ClearFilterTree;
begin
  if not Assigned(FFilterTree) then
  begin
    Exit;
  end;

  ResetFilterTreeNodes;
  ApplyFilters;
end;

function TCustomGrid.SaveFilterTree: string;
begin
  Result := FilterNodeToJson(FFilterTree);
end;

procedure TCustomGrid.LoadFilterTree(const AJson: string);
begin
  { 주의: 임시 트리로 먼저 읽는다 — 실패했을 때 걸어 둔 필터가 날아가면 안 된다. }
  var LNew := FilterNodeFromJson(AJson);

  if not Assigned(LNew) then
  begin
    Exit;
  end;

  try
    { 주의: 최상위가 그룹이 아니면 기존 트리를 손대지 않고 빠져나간다 — Assign 은 종류가 다르면
      조용히 무시하므로, 로그 없이 ApplyFilters 까지 하면 "성공한 척"이 된다. }
    if LNew.Kind <> fnkGroup then
    begin
      TLog.Instance.Warn(SRes(@SGridFilterTreeRootNotGroup), 'GRID');

      Exit;
    end;

    FFilterTree.Assign(LNew);
  finally
    LNew.Free;
  end;

  ApplyFilters;
end;

function TCustomGrid.ShowFilterBuilder: Boolean;
begin
  var LNames := TStringList.Create;
  try
    { 인덱스가 곧 ColIndex 다 — 숨긴 컬럼도 자리를 지켜야 인덱스가 밀리지 않는다. }
    for var I := 0 to FColumns.Count - 1 do
    begin
      LNames.Add(FColumns[I].Title);
    end;

    Result := EditFilterTree(FFilterTree, LNames,
      function(ACol: Integer): TFilterColumnKind
      begin
        Result := FilterColumnKind(ACol);
      end,
      { 숨긴 컬럼·제목 없는 컬럼은 고르게 두지 않는다 — 화면에 없는 컬럼 때문에 행이
        사라지면 사용자가 원인을 찾을 방법이 없다. 이름은 그대로 넘겨 두므로 이미 그
        컬럼을 보고 있던 조건은 제 이름으로 보인다. }
      function(ACol: Integer): Boolean
      begin
        // 주의: 화면에 있는지는 IsColumnDisplayed 로 본다 — Visible 만 보면 밴드 그리드가 접은 밴드의 열도 골랐다.
        Result := (ACol >= 0) and (ACol < FColumns.Count) and
          IsColumnDisplayed(ACol) and (Trim(FColumns[ACol].Title) <> '');
      end);
  finally
    LNames.Free;
  end;

  if Result then
  begin
    ApplyFilters;
  end;
end;

function TCustomGrid.IsColumnFiltered(ACol: Integer): Boolean;
var
  LFilter: TColumnFilter;
begin
  Result := FFilters.TryGetValue(ACol, LFilter) and LFilter.Active and (LFilter.ExcludedValues.Count > 0);

  if Result then
  begin
    Exit;
  end;

  { 주의: 빌더 트리도 헤더에 표시가 붙어야 한다 — 행이 걸러졌는데 어느 컬럼 때문인지 화면에
    아무 단서가 없으면 사용자는 필터가 아니라 데이터가 사라졌다고 여긴다. }
  Result := Assigned(FFilterTree) and FFilterTree.UsesColumn(ACol);
end;

function TCustomGrid.GetDistinctValues(ACol: Integer): TArray<string>;
begin
  var LTruncated: Boolean;
  Result := GetDistinctValues(ACol, LTruncated);
end;

function TCustomGrid.GetDistinctValues(ACol: Integer; out ATruncated: Boolean): TArray<string>;
var
  LSet: TDictionary<string, Boolean>;
  LTotalRows, I: Integer;
  LValue: string;
begin
  ATruncated := False;

  { 앱이 공급하면 그리드는 모으지 않는다 — 데이터를 들고 있는 쪽이 언제나 싸다. }
  if Assigned(FOnGetFilterValues) then
  begin
    var LList := TStringList.Create;
    try
      var LHandled := False;
      FOnGetFilterValues(Self, ACol, LList, LHandled);
      if LHandled then
      begin
        Result := LList.ToStringArray;

        Exit;
      end;
    finally
      LList.Free;
    end;
  end;

  LSet := TDictionary<string, Boolean>.Create;
  try
    if FDataMode = gdmInternal then
      LTotalRows := FRows.Count
    else
      LTotalRows := FVirtualRowCount;

    for I := 0 to LTotalRows - 1 do
    begin
      LValue := GetCell(ACol, I);
      LSet.TryAdd(LValue, True);

      { 주의: 상한에 걸리면 <b>거기서 멈춘다</b> — 끝까지 훑는 것 자체가 비용이다.
        (가상 모드면 이 한 번이 OnGetCellText 호출 한 번이다.) }
      if (FFilterValueLimit > 0) and (LSet.Count >= FFilterValueLimit) then
      begin
        ATruncated := True;
        Break;
      end;
    end;

    Result := LSet.Keys.ToArray;
    TArray.Sort<string>(Result);
  finally
    LSet.Free;
  end;
end;

procedure TCustomGrid.ShowFilterPopup(ACol: Integer; const AScreenPt: TPoint);
var
  LValues: TArray<string>;
  LExcluded: TArray<string>;
  LFilter: TColumnFilter;
  LPopup: TGridFilterPopup;
begin
  if FShowingFilterPopup then
    Exit;
  FShowingFilterPopup := True;
  try

  var LTruncated: Boolean;
  LValues := GetDistinctValues(ACol, LTruncated);
  if Length(LValues) = 0 then
    Exit;

  { 현재 제외된 값 목록 }
  LExcluded := nil;
  if FFilters.TryGetValue(ACol, LFilter) and LFilter.Active then
    LExcluded := LFilter.ExcludedValues.Keys.ToArray;

  LPopup := TGridFilterPopup.Create;
  try
    { 콜백은 그리드(Self)를 참조로 캡처한다. 팝업이 열린 동안 호스트 폼이 닫히면
      해제된 그리드에서 SetColumnFilter/ClearFilter → ApplyFilters → Invalidate 가
      실행되므로, 그리드 생존 여부를 먼저 확인한다. }
    LPopup.Show(ACol, LValues, LExcluded, AScreenPt.X, AScreenPt.Y,
      procedure(AFilterCol: Integer; const AExcludedValues: TArray<string>)
      begin
        if csDestroying in ComponentState then
        begin
          Exit;
        end;

        { 주의: 값이 많아 목록이 잘린 열에서는 팝업이 실은 값만 돌려준다. 그대로 갈아 끼우면 목록에 실리지 못한 값의
          제외가 조용히 풀린다(아무것도 바꾸지 않고 「적용」만 눌러도). 목록에 없던 기존 제외는 그대로 지킨다. }
        var LMerged := TList<string>.Create;
        try
          LMerged.AddRange(AExcludedValues);

          if LTruncated then
          begin
            var LShown := TDictionary<string, Boolean>.Create;
            try
              for var LShownValue in LValues do
              begin
                LShown.AddOrSetValue(LShownValue, True);
              end;

              for var LOldExcluded in LExcluded do
              begin
                if not LShown.ContainsKey(LOldExcluded) then
                begin
                  LMerged.Add(LOldExcluded);
                end;
              end;
            finally
              LShown.Free;
            end;
          end;

          SetColumnFilter(AFilterCol, LMerged.ToArray);
        finally
          LMerged.Free;
        end;
      end,
      procedure(AFilterCol: Integer)
      begin
        if not (csDestroying in ComponentState) then
          ClearFilter(AFilterCol);
      end,
      LTruncated);
  finally
    LPopup.Free;
  end;

  finally
    FShowingFilterPopup := False;
  end;
end;

procedure TCustomGrid.EnsureLookupLoaded(AColumn: TGridColumn);
begin
  if not Assigned(AColumn) or AColumn.LookupLoaded then
  begin
    Exit;
  end;

  { ① 앱이 직접 채운 목록이 이긴다 — 이 변경 전부터 그렇게 쓰던 코드가 그대로 돌아야 한다. }
  if AColumn.LookupList.Count > 0 then
  begin
    AColumn.SetLookupLoaded(False);

    Exit;
  end;

  { ② 커서 }
  if Assigned(AColumn.LookupCursor) and (AColumn.LookupKeyField <> '') then
  begin
    { 주의: 실패해도 확정한다 — 안 그러면 셀을 그릴 때마다 같은 예외가 되풀이된다.
      예외 자체는 삼키지 않고 그대로 올려 보낸다. }
    try
      LoadLookupFromCursor(AColumn);
    finally
      { 주의: 빈 결과는 소유권을 주장하지 않는다 — 안 그러면 나중에 앱이 LookupList 를 직접
        채우고 RefreshLookup 을 불러도 InvalidateLookup 이 FLookupOwned 를 보고 그 목록을 지운다. }
      AColumn.SetLookupLoaded(AColumn.LookupList.Count > 0);
    end;

    Exit;
  end;

  { ③ 이벤트 }
  if Assigned(FOnGetLookupValues) then
  begin
    FOnGetLookupValues(Self, AColumn.Index, AColumn.LookupList);

    { 주의: 빈 결과는 소유권을 주장하지 않는다 — 위 ②와 같은 이유. }
    AColumn.SetLookupLoaded(AColumn.LookupList.Count > 0);

    Exit;
  end;

  { ④ 공급원이 없다 — 다시 묻지 않도록 확정만 해 둔다. }
  AColumn.SetLookupLoaded(False);
end;

function TCustomGrid.FormatDisplayValue(const AValue: string;
  AColumn: TGridColumn; ADataRow: Integer = -1): string;
var
  LFloat: Double;
begin
  { 주의: nil 이면 여기서 끝낸다 — EnsureLookupLoaded 는 nil 을 막지만 바로 아래에서
    AColumn.LookupList 를 무방비로 쓰므로, 신호만 주는 게 아니라 실제로 막아야 한다. }
  if not Assigned(AColumn) then
  begin
    Exit(AValue);
  end;

  { 룩업 목록이 아직 없으면 여기서 한 번 채운다 — 이미 확정됐으면 즉시 반환이라 핫패스에서도 싸다. }
  EnsureLookupLoaded(AColumn);

  Result := AValue;

  { 주의: 룩업이 DisplayFormat 보다 먼저다 — 저장값(코드)을 표시값(명칭)으로 바꾼 뒤에는
    숫자 서식을 적용할 이유가 없다. 목록에 없는 코드는 그대로 둔다(값을 감추지 않는다). }
  if (AColumn.LookupList.Count > 0) and (AValue <> '') and (AValue <> NullMarker) then
  begin
    var LDisplay: string;
    if AColumn.FindLookupDisplay(AValue, LDisplay) then
    begin
      Exit(LDisplay);
    end;

    Exit;
  end;

  { 셀 지정 서식이 컬럼 서식을 덮는다. 빈 문자열로 지정하면 <서식을 끄는> 뜻이다. }
  var LFormat := AColumn.DisplayFormat;

  if (ADataRow >= 0) and HasAnyCellStyle then
  begin
    var LStyle := ResolveCellStyle(AColumn.Index, ADataRow);
    if csfNumberFormat in LStyle.Flags then
    begin
      LFormat := LStyle.NumberFormat;
    end;
  end;

  if (LFormat = '') or (AValue = '') or (AValue = NullMarker) then
    Exit;

  { 칸의 글에 이미 입혀진 서식이 있으면 그 글을 되읽지 않는다 — 반올림된 자리를 되살릴 수 없다 }
  if ADataRow >= 0 then
  begin
    var LShown := ShownFormat(AColumn.Index);
    if LShown = LFormat then
    begin
      Exit;
    end;

    var LValue: TGridCellValue;
    if (LShown <> '') and ReadCellValue(AColumn.Index, ADataRow, LValue) and
      ((LValue.Kind = gvkDate) = (AColumn.ColumnType = ctDate)) then
    begin
      Exit(LValue.Format(LFormat));
    end;
  end;

  case AColumn.ColumnType of
    ctNumber:
    begin
      { 실수 필드가 아니면 적힌 자릿수대로 — 같은 금액이 숫자 입력칸·필드의 표시와 같은 글이 된다 }
      if IsRealColumn(AColumn.Index) then
      begin
        if TryReadNumber(AValue, LFloat) then
          Result := FormatFloat(LFormat, LFloat);
      end
      else
      begin
        var LExact: TDecimal;
        if TryReadNumber(AValue, LExact) then
          Result := LExact.Format(LFormat);
      end;
    end;

    ctDate:
    begin
      { SQLite 날짜 형식: ISO 8601 (YYYY-MM-DD HH:NN:SS) }
      var LDT: TDateTime;
      if TryStrToDateTime(AValue, LDT) then
        Result := FormatDateTime(LFormat, LDT);
    end;
  end;
end;

procedure TCustomGrid.LoadLookupFromCursor(AColumn: TGridColumn);
const
  { 끝을 모르는 소스가 끝없이 흐를 때의 안전판. 넘으면 잘라내고 로그로 알린다. }
  MAX_LOOKUP_ROWS = 10000;
begin
  var LCursor := AColumn.LookupCursor;
  var LKey := LCursor.IndexOfField(AColumn.LookupKeyField);

  if LKey < 0 then
  begin
    TLog.Instance.Warn(SRes(@SGridLookupKeyFieldNotFoundFormat, [AColumn.LookupKeyField, AColumn.Index]), 'GRID');

    Exit;
  end;

  var LDisp := LKey;

  if AColumn.LookupDisplayField <> '' then
  begin
    LDisp := LCursor.IndexOfField(AColumn.LookupDisplayField);

    if LDisp < 0 then
    begin
      TLog.Instance.Warn(SRes(@SGridLookupDisplayFieldFallbackFormat, [AColumn.LookupDisplayField]), 'GRID');
      LDisp := LKey;
    end;
  end;

  { 주의: 정렬 안 된 TStringList.IndexOfName 은 선형 탐색이라 상한(MAX_LOOKUP_ROWS)까지 차면
    최악 O(n²)로 페인트 도중(FormatDisplayValue 지연 로드) 화면이 굳는다. 스캔 동안만
    쓰는 사전으로 중복 판정을 O(1)로 낮춘다. TStringList 기본이 대소문자 무시 비교라
    사전 키도 ToUpper 로 정규화해 기존 판정 결과와 맞춘다. }
  var LSeen := TDictionary<string, Boolean>.Create;
  try
    { 주의: 스캔은 BeginScan/EndScan 으로 감싼다 — 위치 복원뿐 아니라 훑는 동안 같은 커서를 보는
      다른 컨트롤이 따라다니지 않게 막아 준다(DisableControls). 수동으로 RecNo 만 되돌리면
      그 사이 다른 화면의 현재 행이 1만 번 튄다. }
    LCursor.BeginScan;
    try
      AColumn.LookupList.BeginUpdate;
      try
        AColumn.LookupList.Clear;

        { 주의: RecordCount 는 -1(모름)일 수 있다 — 스트리밍 소스다. 그때는 MoveTo 뒤 RecNo 가
          요청한 값과 같은지로 끝을 판단한다. }
        var LCount := LCursor.RecordCount;
        var I := 0;
        { 주의: 상한을 넘어 잘렸으면 그쪽 로그로 이미 원인이 남는다 — 아래 dsEdit/dsInsert 경고와
          중복되지 않도록 구분해 둔다. }
        var LCapped := False;

        while (LCount < 0) or (I < LCount) do
        begin
          if I >= MAX_LOOKUP_ROWS then
          begin
            TLog.Instance.Warn(SRes(@SGridLookupListTruncatedFormat, [MAX_LOOKUP_ROWS, AColumn.Index]), 'GRID');

            LCapped := True;
            Break;
          end;

          LCursor.MoveTo(I);

          if LCursor.RecNo <> I then
          begin
            Break;
          end;

          { 주의: 같은 코드가 둘이면 첫 것만 담는다 — 표시 변환(FormatDisplayValue)은 IndexOfName 이라
            어차피 첫 것이 이기지만, 걸러 두지 않으면 드롭다운에는 두 줄이 그대로 뜬다. }
          var LCode := LCursor.GetAsString(LKey);
          var LCodeKey := LCode.ToUpper;

          if not LSeen.ContainsKey(LCodeKey) then
          begin
            LSeen.Add(LCodeKey, True);
            AColumn.LookupList.Add(LCode + '=' + LCursor.GetAsString(LDisp));
          end;

          Inc(I);
        end;

        { 주의: 로그조차 없으면 원인을 찾을 단서가 0이다 — 데이터셋 미오픈(RecordCount=0)이거나
          dsEdit/dsInsert 중이라 커서 이동이 거부돼 목록이 비거나 잘렸을 때를 알린다.
          주의: 비교는 중복 제거 뒤의 LookupList.Count 가 아니라 실제로 훑은 행 수(I)로 한다 —
          소스에 중복 코드가 있어 목록이 줄어든 정상 상황을 오탐하지 않기 위해서다. }
        if AColumn.LookupList.Count = 0 then
        begin
          TLog.Instance.Warn(SRes(@SGridLookupListEmptyFormat, [AColumn.Index, AColumn.LookupKeyField]), 'GRID');
        end
        else
        if (not LCapped) and (LCount > 0) and (I < LCount) then
        begin
          TLog.Instance.Warn(SRes(@SGridLookupListStoppedFormat, [LCount, I, AColumn.Index]), 'GRID');
        end;
      finally
        AColumn.LookupList.EndUpdate;
      end;
    finally
      LCursor.EndScan;
    end;
  finally
    LSeen.Free;
  end;
end;

procedure TCustomGrid.EditorExit(Sender: TObject);
begin
  if not FEditing then
  begin
    Exit;
  end;

  { 주의: 편집기가 자기 팝업을 띄워 포커스를 넘긴 것뿐이면 편집을 끝내지 않는다.
    여기서 닫으면 드롭다운이 열리자마자 주인이 사라진다. }
  if EditorHasPopup then
  begin
    Exit;
  end;

  { 주의: 포커스가 이미 다른 컨트롤로 가는 중이다. 편집을 닫으며 그리드가 포커스를 도로 가져오면 사용자가 누른
    컨트롤이 포커스를 받지 못한다(다른 입력 칸을 눌렀는데 그리드에 남는다). 검증이 거부한 경우에만 편집기가
    포커스를 되찾는다(RefocusEditor). }
  FEditorLosingFocus := True;
  try
    HideEditor(True);
  finally
    FEditorLosingFocus := False;
  end;
end;

function TCustomGrid.EditorHasPopup: Boolean;
begin
  Result := (FActiveEditor <> nil) and FActiveEditor.IsModalActive;
end;

procedure TCustomGrid.NamedEditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  { 다른 키는 그 편집기의 것이다(목록을 넘기는 화살표). Enter·Esc 는 스스로 알리거나 TakesChildKey 로 온다. }
  if Key = VK_TAB then
  begin
    EditorKeyDown(Sender, Key, Shift);
  end;
end;

procedure TCustomGrid.MemoEditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if EditorHasPopup then
  begin
    Exit;
  end;

  case Key of
    VK_RETURN:
    begin
      if ssCtrl in Shift then
      begin
        { Ctrl+Enter: 확정 }
        HideEditor(True);
        Key := 0;
      end;
      { 일반 Enter: 줄바꿈 — TMemo 기본 처리에 위임 }
    end;

    VK_ESCAPE:
    begin
      { Esc: 취소 }
      HideEditor(False);
      Key := 0;
    end;
  end;
end;

type
  { where Enter moves after an edit (the application's setting grid.editEnterAction: 0, 1, 2) }
  TEditEnterAction = (eaNone, eaRight, eaDown);

function GridEditEnterAction: TEditEnterAction;
begin
  var Value := TAppConfig.Default.ReadInteger('grid.editEnterAction', Ord(eaDown));
  { a damaged file's number out of range: the default }
  Result := if (Value >= Ord(Low(TEditEnterAction))) and (Value <= Ord(High(TEditEnterAction))) then
    TEditEnterAction(Value) else eaDown;
end;

procedure TCustomGrid.EditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  { 열린 목록을 둔 채 Tab: 목록부터 Enter 처럼 마치고, 칸을 확정하고 옮긴다. }
  if (Key = VK_TAB) and EditorHasPopup and (Sender is Vcl.Base.Controls.TControl) and
    not Vcl.Base.Controls.TControl(Sender).LeaveByKey then
  begin
    Key := 0;

    Exit;
  end;

  { 주의: 팝업이 열려 있으면 Enter·Esc 는 그 목록의 것이다. Key 를 건드리지 않고 넘겨
    편집기가 처리하게 둔다 — 여기서 삼키면 목록에서 아무것도 고를 수 없다. }
  if EditorHasPopup then
  begin
    Exit;
  end;

  var LRowBefore := FRow;
  var LColBefore := FCol;

  { 치던 것이 값이 되지 않으면(연도를 두 자리만 친 날짜) 닫지 않는다 — 되돌아온 앞의 값을 보고 다시 친다. }
  if (Key in [VK_RETURN, VK_TAB]) and FEditing and not FinishEditor then
  begin
    Key := 0;

    Exit;
  end;

  case Key of
    VK_RETURN:
    begin
      HideEditor(True);

      { 검증이 거부해 편집기가 남아 있으면 옮기지 않는다. }
      if FEditing then
      begin
        Key := 0;

        Exit;
      end;

      StepByKey(VK_RETURN, Shift);
      Key := 0;
    end;

    { 주의: <b>편집 중 ↑/↓ 는 확정하고 그 칸으로 옮긴다</b>(엑셀과 같다). 편집기가 키를
      먹게 두면 한 열을 죽 채워 넣는 입력이 칸마다 Enter → 방향키 → 다시 편집으로 세 동작이 된다.
      주의: <b>첫 행에서 ↑ · 마지막 행에서 ↓ 는 확정만</b> 한다 — 갈 곳이 없을 때 Enter 와
      같아지는 것이 자연스럽다(가장자리에서 아무 반응이 없으면 확정됐는지 알 수 없다).
      주의: <b>편집기가 화살표를 <u>제 뜻으로</u> 쓰는 종류는 건드리지 않는다</b> — 스핀은
      값을 올리고 내리며, 날짜는 연·월·일 조각을 바꾼다. 그 둘에서 행이 움직이면 값을
      고칠 방법이 사라진다. 목록(콤보)은 팝업이 열려 있을 때만 목록의 것인데, 그 판정은
      맨 위 <c>EditorHasPopup</c> 가 이미 하고 있다. }
    VK_UP,
    VK_DOWN:
    begin
      if (FEditCol >= 0) and (FEditCol < FColumns.Count)
        and (FColumns[FEditCol].EditorKind in [ekSpin, ekDate]) then
      begin
        Exit;
      end;

      HideEditor(True);

      if FEditing then
      begin
        Key := 0;

        Exit;
      end;

      if Key = VK_DOWN then
      begin
        if FRow < GetRowCount - 1 then
        begin
          SetRow(FRow + 1);
        end;
      end
      else
      begin
        if FRow > 0 then
        begin
          SetRow(FRow - 1);
        end;
      end;

      Key := 0;
    end;

    VK_ESCAPE:
    begin
      HideEditor(False);
      Key := 0;
    end;

    VK_TAB:
    begin
      HideEditor(True);

      if FEditing then
      begin
        Key := 0;

        Exit;
      end;

      if (FTabNavigatesOut or (ssCtrl in Shift)) and LeaveByTab(Shift + [ssCtrl]) then
      begin
        Key := 0;

        Exit;
      end;

      StepByKey(VK_TAB, Shift);
      Key := 0;
    end;
  end;

  { 주의: 확정하고 옮긴 것도 사용자가 고른 칸이 바뀐 것이다 — 그리드에서 방향키로 옮길 때처럼 알린다. 알리지 않으면
    고른 행의 상세를 보이는 화면이 앞 행에 머문다. }
  if (FRow <> LRowBefore) or (FCol <> LColBefore) then
  begin
    DoSelectionChanged;
  end;
end;

procedure TCustomGrid.TellEditorChar(Sender: TObject; var Key: Char);
begin
  var LTold := FToldChar;
  FToldChar := #0;
  if (LTold = #0) or (LTold <> Key) then
  begin
    KeyPress(Key);
  end;
end;

procedure TCustomGrid.EditorKeyPress(Sender: TObject; var Key: Char);
begin
  TellEditorChar(Sender, Key);
  if Key = #0 then
  begin
    Exit;
  end;

  { 숫자 컬럼: 숫자/부호/소수점만 허용 }
  if (FEditCol >= 0) and (FEditCol < FColumns.Count) then
  begin
    if FColumns[FEditCol].ColumnType = ctNumber then
    begin
      if not CharInSet(Key, ['0'..'9', '-', '.', ',', #8]) then
      begin
        Key := #0;
      end;
    end;
  end;
end;

procedure TCustomGrid.EditorCommit;
begin
  if not FEditing then
  begin
    Exit;
  end;

  { 편집기가 자기 팝업(드롭다운·달력·팔레트)을 띄워 포커스를 넘긴 것뿐이면 끝내지 않는다 —
    EditorExit 와 같은 판단이다. 여기서 닫으면 목록이 열리자마자 주인이 사라진다. }
  if EditorHasPopup then
  begin
    Exit;
  end;

  { 주의: 포커스가 이미 다른 컨트롤로 가는 중이다. 편집을 닫으며 그리드가 포커스를 도로 가져오면 사용자가 누른
    컨트롤이 포커스를 받지 못한다(다른 입력 칸을 눌렀는데 그리드에 남는다). 검증이 거부한 경우에만 편집기가
    포커스를 되찾는다(RefocusEditor). }
  FEditorLosingFocus := True;
  try
    HideEditor(True);
  finally
    FEditorLosingFocus := False;
  end;
end;

procedure TCustomGrid.EditorCancel;
begin
  if not FEditing then
  begin
    Exit;
  end;

  HideEditor(False);
end;

function TCustomGrid.ResolveInplaceEditor(ACol: Integer): IGridInplaceEditor;
begin
  Result := nil;
  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  var LName := Trim(FColumns[ACol].EditorName);
  if LName <> '' then
  begin
    var LKey := LowerCase(LName);

    { 이 그리드가 이미 만들어 둔 것이 없으면 지금 만든다(그리드당 1회). }
    if not FNamedEditors.TryGetValue(LKey, Result) then
    begin
      Result := nil;

      var LFactory: TGridEditorFactory;
      if TGridEditors.Find(LName, LFactory) then
      begin
        Result := LFactory(Self);

        { 편집 종료를 알릴 통로를 넘긴다(선택 구현). 구현하지 않은 편집기는 Enter·Esc·
          포커스 이탈로 닫히지 않는다 — 다른 셀 클릭·스크롤 등 그리드 자신의 이벤트로만 닫힌다. }
        var LAware: IGridEditorHostAware;
        if Supports(Result, IGridEditorHostAware, LAware) then
        begin
          LAware.SetEditorHost(Self);
        end;

        { 편집을 열 때 이 편집기의 Tab 을 달라고 한다(ShowEditor). 받을 곳이 없으면 삼켜져 칸에 갇힌다. }
        var LEditorObject := Result as TObject;
        if (LEditorObject is TCustomEdit) and not Assigned(TEdit(LEditorObject).OnKeyDown) then
        begin
          TEdit(LEditorObject).OnKeyDown := NamedEditorKeyDown;
        end;
      end;

      { 주의: nil 도 캐시한다 — 등록되지 않은 이름이면 편집을 시도할 때마다 등록소를 다시
        뒤지게 되는데, 그 결과는 바뀌지 않는다. }
      FNamedEditors.AddOrSetValue(LKey, Result);
    end;

    if Result <> nil then
    begin
      Exit;
    end;

    { 주의: 등록되지 않은 이름 — 조용히 기본 편집기로 되돌아간다. }
  end;

  Result := FInplaceEditors[GetEffectiveEditorKind(ACol)];
end;

function TCustomGrid.GetEffectiveEditorKind(ACol: Integer): TEditorKind;
begin
  if (ACol < 0) or (ACol >= FColumns.Count) then
    Result := ekText
  else
  if FColumns[ACol].EditorKind <> ekText then
    Result := FColumns[ACol].EditorKind
  else
  if FColumns[ACol].ColumnType = ctBoolean then
    Result := ekCheckBox
  else
    Result := ekText;
end;

procedure TCustomGrid.SetEditTracking(AValue: Boolean);
begin
  if FEditTracking = AValue then
    Exit;

  FEditTracking := AValue;
  if AValue then
  begin
    if FChangeTracker = nil then
      FChangeTracker := TChangeTracker.Create;
  end
  else
  begin
    FreeAndNil(FChangeTracker);
  end;
end;

procedure TCustomGrid.ToggleBoolean;
begin
  ToggleCheckAt(FCol, FRow);
end;

function TCustomGrid.ToggleCheckAt(ACol, ARow: Integer): Boolean;
var
  LDataRow: Integer;
  LOldValue, LNewValue: string;
  LNow: UInt64;
begin
  Result := False;

  { 주의: <b>여기가 맞는 관문이다.</b> <c>CanEdit</c> 는 <b>글자를 고칠 수 있는가</b>를
    묻는다 — 체크 토글은 편집이 아니다. <c>CanEdit</c> 를 보면 <c>CheckMode</c> 를
    <c>cmAlways</c> 로 열어도 <c>goReadOnly</c> 그리드에서는 여기서 다시 막힌다.
    판정을 두 곳에 두면 한쪽만 여는 일이 반드시 생긴다 — 관문은 하나여야 한다. }
  if not CanToggleCheck(ACol, ARow) then
    Exit;

  { 더블클릭 시 2회 토글 방지 (300ms 디바운스) }
  LNow := GetTickCount64;
  if (LNow - FLastToggleTick) < 300 then
    Exit;
  FLastToggleTick := LNow;

  LDataRow := MapRow(ARow);
  LOldValue := GetCell(ACol, LDataRow);

  { 키로 기억하는 체크는 고른 표시다 — 데이터의 변경으로 치지 않는다(변경 추적·실행 취소 없음, SetCell 참조). }
  var LKeyCol: Integer;
  var LTracked := (FChangeTracker <> nil) and not KeyedCheckColumn(ACol, LKeyCol);

  { 주의: <b>판정은 <see cref="GridIsChecked"/> 하나로 한다.</b> 여기 판정이 그리기·머리글보다
    <b>좁으면</b>, 셀 값을 'YES' 로 주는 데이터 원본에서 <b>켤 수는 있는데 끌 수가
    없다</b> — 'YES' 를 못 알아보고 매번 "꺼짐"으로 판단해 다시 '1' 을 쓴다.
    주의: 쓰는 값은 <b>'1'/'0' 그대로</b> 둔다 — 이 값을 문자 그대로 저장해 온 앱이 있을 수 있다.
    읽는 쪽만 넓다. }
  if GridIsChecked(LOldValue) then
    LNewValue := '0'
  else
    LNewValue := '1';

  { 라디오 열 — 켜진 행을 다시 눌러도 꺼지지 않고, 켜면 나머지를 끈다(실행취소 한 번). }
  var LExclusive := FColumns[ACol].CheckExclusive;
  if LExclusive and (LNewValue = '0') then
  begin
    Exit;
  end;

  if LTracked then
    FChangeTracker.TrackCellChange(ACol, LDataRow, LOldValue, LNewValue);

  BeginUndoBatch;
  try
    SetCell(ACol, LDataRow, LNewValue);
    DoEditCommitted(ACol, LDataRow, LOldValue, LNewValue);

    if LExclusive then
    begin
      { 주의: 보이는 행만 돌면 필터에 가려진 행의 체크가 남아, 필터를 풀었을 때 둘이 켜져 있다.
        내부 모드는 저장된 행 전부를 돈다. 가상 모드는 그리드가 가려진 행을 알 수 없어 보이는 행만 돈다. }
      var LTotal := GetRowCount;
      if FDataMode = gdmInternal then
      begin
        LTotal := FRows.Count;
      end;

      for var LRow := 0 to LTotal - 1 do
      begin
        var LOtherRow := LRow;
        if FDataMode <> gdmInternal then
        begin
          LOtherRow := MapRow(LRow);
        end;

        if (LOtherRow < 0) or (LOtherRow = LDataRow) then
        begin
          Continue;
        end;

        var LOtherOld := GetCell(ACol, LOtherRow);
        if not GridIsChecked(LOtherOld) then
        begin
          Continue;
        end;

        if LTracked then
          FChangeTracker.TrackCellChange(ACol, LOtherRow, LOtherOld, '0');

        SetCell(ACol, LOtherRow, '0');
        DoEditCommitted(ACol, LOtherRow, LOtherOld, '0');
      end;
    end;
  finally
    EndUndoBatch;
  end;
  Invalidate;

  Result := True;
  DoCheckChange(ACol);
end;

procedure TCustomGrid.InsertEditableRow(AIndex: Integer);
var
  LRow: TRowData;
begin
  DataChanged;

  if FDataMode <> gdmInternal then
    Exit;

  if FChangeTracker = nil then
    Exit;

  if AIndex < 0 then
    AIndex := 0;
  if AIndex > FRows.Count then
    AIndex := FRows.Count;

  { 편집 중 삽입은 데이터 인덱스를 시프트시켜 FEditDataRow 가 다른 행을 가리키게 된다 —
    커밋 전에 편집을 먼저 종료한다(DeleteRow 와 동일 패턴, H1 계열). }
  HideEditor(False);

  { 실제 행 추가 }
  LRow := TRowData.Create;
  LRow.RowHeight := 0;
  SetLength(LRow.Cells, FColumns.Count);
  FRows.Insert(AIndex, LRow);

  { SortMap 조정 }
  for var I := 0 to FSortMap.Count - 1 do
  begin
    if FSortMap[I] >= AIndex then
      FSortMap[I] := FSortMap[I] + 1;
  end;
  AddToSortMap(AIndex, -1);

  { ChangeTracker 키 인덱스 조정 — Row >= AIndex 항목을 +1 시프트(FChanges/FRowStates/FModifiedRows 일괄) }
  FChangeTracker.ShiftRows(AIndex, 1);

  { 새 행을 rsInserted로 마킹 }
  FChangeTracker.TrackRowInserted(AIndex);

  { 주의: 표시 위치·삽입 표시가 정해진 <b>뒤에</b> 기록한다 — 다시하기가 둘 다 되살린다. }
  RecordRowInserted(AIndex);

  { 활성 필터 시 FFilteredMap 재구성(삽입 시프트 + 신규 행 판정). 배치 중엔 EndUpdate. }
  if HasActiveFilters and (FUpdateCount = 0) then
    RebuildFilterMap;

  if FUpdateCount = 0 then
  begin
    UpdateIndicatorOffset;
    if UseDisplayRows then
      RebuildRows;   { 표시 행 모드: FDisplayRows.DataRow 재계산(삽입 후 셀 밀림 방지) }
    UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TCustomGrid.DeleteEditableRow(AIndex: Integer);
begin
  if FChangeTracker = nil then
    Exit;

  if (AIndex < 0) or (AIndex >= FRows.Count) then
    Exit;

  { 주의: 아직 저장된 적 없는 새 행은 「지움 표시」가 아니라 그냥 없앤다. 표시만 하면 삽입 상태가 삭제 상태에 덮여,
    저장할 때 있지도 않은 행의 DELETE 가 나가고, 되살리면 INSERT 가 빠진다. }
  if FChangeTracker.GetRowState(AIndex) = rsInserted then
  begin
    DeleteRow(AIndex);

    Exit;
  end;

  FChangeTracker.TrackRowDeleted(AIndex);
  Invalidate;
end;

procedure TCustomGrid.UndeleteRow(AIndex: Integer);
begin
  if FChangeTracker = nil then
    Exit;

  if FChangeTracker.GetRowState(AIndex) = rsDeleted then
  begin
    FChangeTracker.ClearRowState(AIndex);
    Invalidate;
  end;
end;

procedure TCustomGrid.DiscardAllChanges;
var
  LChanges: TArray<TCellChange>;
  LInserted: TArray<Integer>;
  I: Integer;
begin
  DataChanged;

  if FChangeTracker = nil then
    Exit;

  // 편집 중인 칸이 사라질 행에 있을 수 있다 — 받아들이지 않고 닫는다.
  if FEditing then
  begin
    HideEditor(False);
  end;

  BeginUpdate;
  try
    { 수정된 셀들의 OldValue 복원 }
    LChanges := FChangeTracker.GetAllChanges;
    for I := 0 to High(LChanges) do
      SetCell(LChanges[I].Col, LChanges[I].Row, LChanges[I].OldValue);
  finally
    EndUpdate;
  end;

  { 삽입된 행들을 역순으로 제거 }
  LInserted := FChangeTracker.GetInsertedRows;
  for I := High(LInserted) downto 0 do
  begin
    if (LInserted[I] >= 0) and (LInserted[I] < FRows.Count) then
    begin
      FRows.Delete(LInserted[I]);

      { SortMap 조정 }
      for var J := FSortMap.Count - 1 downto 0 do
      begin
        if FSortMap[J] = LInserted[I] then
          FSortMap.Delete(J)
        else
        if FSortMap[J] > LInserted[I] then
          FSortMap[J] := FSortMap[J] - 1;
      end;
    end;
  end;

  FChangeTracker.Clear;

  { 주의: 행을 직접 뺐으므로 그 행 번호를 든 것들을 여기서 다시 맞춘다. 맞추지 않으면 필터 중에는 빈 유령 행이 남고,
    그룹·디테일 중에는 표시 행이 다른 데이터를 가리켜 그 뒤의 편집이 다른 행에 쓰인다.
    실행 취소 기록과 병합·선택도 옛 번호를 들고 있어 함께 비운다. }
  if Length(LInserted) > 0 then
  begin
    FUndo.Clear;
    FMerges.Clear;
    ClearSelectionAndNotify;

    if HasActiveFilters then
    begin
      RebuildFilterMap;
    end;

    DoSort;
  end;

  if FUpdateCount = 0 then
  begin
    UpdateIndicatorOffset;
    UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TCustomGrid.EndUpdate;
begin
  Dec(FUpdateCount);
  if FUpdateCount <= 0 then
  begin
    FUpdateCount := 0;

    { 배치 중 행 삽입/삭제·셀 변경으로 FFilteredMap 이 어긋났을 수 있어, 필터 활성 시 1회 재구성한다
      (개별 뮤테이션은 배치 중 재구성을 건너뛰어 O(n^2) 를 피하고 여기서 한 번에 정리). }
    if HasActiveFilters then
      RebuildFilterMap
    else
    if FSortPending then
      DoSort;

    FSortPending := False;

    if FSelectionNotifyPending then
    begin
      FSelectionNotifyPending := False;
      DoSelectionChanged;
    end;

    UpdateIndicatorOffset;
    if UseDisplayRows then
      RebuildRows;
    UpdateMetrics;
    UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TCustomGrid.InvalidateRow(ARow: Integer);
var
  LY, LH: Integer;
  LR: TRect;
begin
  if FUpdateCount > 0 then
  begin
    Exit;
  end;

  { 고정 행은 언제나 보인다 — 스크롤 범위 밖이어도 걸러 내지 않는다. }
  if (ARow >= EffectiveFixedRows) and
     ((ARow < FTopRow) or (ARow >= FTopRow + FVisibleRowCount + 1)) then
  begin
    Exit;
  end;

  LY := RowTop(ARow);
  LH := GetActualRowHeight(ARow);
  LR := Rect(0, LY, ClientWidth, LY + LH);

  if HandleAllocated then
    Invalidate;  { the control's own: Handle is a message-only window (windowless SC), InvalidateRect on it paints nothing }
end;

procedure TCustomGrid.InvalidateCell(ACol, ARow: Integer);
var
  LR: TRect;
begin
  if FUpdateCount > 0 then
  begin
    Exit;
  end;

  { 고정 행은 언제나 보인다 — 스크롤 범위 밖이어도 걸러 내지 않는다. }
  if (ARow >= EffectiveFixedRows) and
     ((ARow < FTopRow) or (ARow >= FTopRow + FVisibleRowCount + 1)) then
  begin
    Exit;
  end;

  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  LR := CellRect(ACol, ARow);
  if LR.IsEmpty then
  begin
    Exit;
  end;

  if HandleAllocated then
    Invalidate;  { the control's own: Handle is a message-only window (windowless SC), InvalidateRect on it paints nothing }
end;

procedure TCustomGrid.InvalidateHeaderBand;
var
  LR: TRect;
begin
  { 헤더 호버 컬럼 변경 시 헤더 띠만 다시 그린다 — 전체 Invalidate 회피.
    PaintHeader 가 칠하는 영역과 정확히 동일한 사각형. }
  if FUpdateCount > 0 then
  begin
    Exit;
  end;

  if not FShowHeader then
  begin
    Exit;
  end;

  if not HandleAllocated then
  begin
    Exit;
  end;

  LR := Rect(0, GetExtraTopHeight, ClientWidth, GetExtraTopHeight + HeaderTotalHeight);
  Invalidate;  { the control's own: Handle is a message-only window (windowless SC), InvalidateRect on it paints nothing }
end;

procedure TCustomGrid.InvalidateHScrollBand;
var
  LR: TRect;
  LTop: Integer;
begin
  { 수평 스크롤바 호버 변경 시 스크롤바 띠만 다시 그린다 — PaintHScrollBar 가
    칠하는 영역과 정확히 동일한 사각형. }
  if FUpdateCount > 0 then
  begin
    Exit;
  end;

  if not HandleAllocated then
  begin
    Exit;
  end;

  if GetEffectiveHScrollHeight <= 0 then
  begin
    Exit;
  end;

  LTop := DataBottom + FooterAreaHeight;
  LR := Rect(0, LTop, DataRight, LTop + GetEffectiveHScrollHeight);
  // 확장된 띠는 위쪽 내용에 겹친다 — 접힐 때 그 자리도 다시 그려야 잔상이 남지 않는다.
  LR.Top := System.Math.Min(LR.Top, LR.Bottom - TScrollBarRenderer.ExpandedThickness(CurrentPPI));
  Invalidate;  { the control's own: Handle is a message-only window (windowless SC), InvalidateRect on it paints nothing }
end;

procedure TCustomGrid.InvalidateVScrollBand;
var
  LR: TRect;
begin
  { 수직 스크롤바 호버 변경 시 스크롤바 띠만 다시 그린다 — PaintVScrollBar 가
    칠하는 영역과 정확히 동일한 사각형. }
  if FUpdateCount > 0 then
  begin
    Exit;
  end;

  if not HandleAllocated then
  begin
    Exit;
  end;

  LR := Rect(DataRight, 0, ClientWidth, DataBottom);
  // 확장된 띠는 왼쪽 내용에 겹친다 — 접힐 때 그 자리도 다시 그려야 잔상이 남지 않는다.
  LR.Left := System.Math.Min(LR.Left, ClientWidth - TScrollBarRenderer.ExpandedThickness(CurrentPPI));
  Invalidate;  { the control's own: Handle is a message-only window (windowless SC), InvalidateRect on it paints nothing }
end;

function TCustomGrid.SubTextRowHeight: Integer;
begin
  Result := 0;

  for var I := 0 to FColumns.Count - 1 do
  begin
    if FColumns[I].Visible and (FColumns[I].SubTextColumn >= 0) then
    begin
      { 한 줄 + 작은 한 줄 ≈ 기본의 1.4배. 24 → 34 로, 앱이 손으로 박던 값과 같아진다. }
      Result := Sc96(FDefaultRowHeight) + MulDiv(Sc96(FDefaultRowHeight), 40, 100);
      Exit;
    end;
  end;
end;

function TCustomGrid.CellTextAvailWidth(ACol, ARow: Integer): Integer;
begin
  Result := 0;
  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  { 기본 그리기(DrawTextRect)의 좌우 패딩 4 씩 — 헤더 툴팁 판정이 쓰는 8 과 같은 값이다. }
  Result := Sc96(FColumns[ACol].Width) - 8;
end;

function TCustomGrid.CellTextLeft(ACol, ARow: Integer): Integer;
begin
  Result := 0;
  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  { 기본 그리기(DrawTextRect)의 좌측 패딩 — CellTextAvailWidth 가 빼는 8 의 절반이다. }
  Result := CellRect(ACol, ARow).Left + 4;
end;

procedure TCustomGrid.ShowCellHintAt(ACol, ARow: Integer; const AText: string);
begin
  { 같은 셀·같은 글이면 그대로 둔다 — 매 마우스 이동마다 다시 띄우면 깜빡인다. }
  if (AText = FCellHintText) and (ACol = FCellHintCol) and (ARow = FHintRow) then
  begin
    Exit;
  end;

  FCellHintText := AText;
  FCellHintCol := ACol;
  FHintRow := ARow;

  if AText = '' then
  begin
    if Assigned(FCellHint) then
    begin
      { a hint that fits in the form is drawn on its overlay and has no window: this takes either away }
      FCellHint.ReleaseHandle;
    end;

    if Assigned(FCellHintWatch) then
    begin
      Vcl.Timers.TTimer(FCellHintWatch).Enabled := False;
    end;

    Exit;
  end;

  { 주의: 풍선은 따로 뜬 창이라 표가 가려져도 남는다 — 마우스가 움직이지 않은 채 표가 든 쪽(탭)이 숨으면 떠날 때의
    통지(CMMouseLeave)가 오지 않는다. 떠 있는 동안만 표가 보이는지 살핀다. }
  if FCellHintWatch = nil then
  begin
    var LWatch := Vcl.Timers.TTimer.Create(Self);
    LWatch.Interval := 200;
    LWatch.OnTimer := CellHintWatchTick;
    FCellHintWatch := LWatch;
  end;

  Vcl.Timers.TTimer(FCellHintWatch).Enabled := True;

  if FCellHint = nil then
  begin
    FCellHint := THintWindow.Create(Self);
  end;

  { 테마 색·글꼴 — 그리드와 같은 글꼴이라야 툴팁이 <b>셀 글자의 연장</b>으로 읽힌다. }
  var LHintStyle := ResolvedPartStyle('hint', ssNormal);
  var LHintBg: TColor;
  ResolveStyleColor(LHintStyle.Bg, Vcl.Themes.Theme('bg'), LHintBg);
  FCellHint.Color := LHintBg;
  FCellHint.Font.Name := Canvas.Font.Name;
  FCellHint.Font.Size := Canvas.Font.Size;

  { 주의: <b>커서가 아니라 셀 자리에 띄운다.</b> 이 툴팁은 잘린 글자의 <b>연장</b>이라,
    커서를 따라다니면 눈이 원래 글자와 이어 읽지 못하고 셀 안에서 움직일 때마다 툴팁이
    같이 흔들린다. 글자가 시작하는 자리에 맞추면 잘린 부분만 이어 보인다. }
  var LCell := CellRect(ACol, ARow);
  var LRect := FCellHint.CalcHintRect(Width * 2, AText, nil);
  var LTopLeft := ClientToScreen(Point(CellTextLeft(ACol, ARow) - 4, LCell.Top));
  OffsetRect(LRect, LTopLeft.X, LTopLeft.Y);

  FCellHint.ActivateHint(LRect, AText);
end;

procedure TCustomGrid.CellHintWatchTick(ASender: TObject);
begin
  if not Showing then
  begin
    ShowCellHintAt(-1, -1, '');
  end;
end;

function TCustomGrid.TruncatedCellHint(ACol, ARow: Integer): string;
begin
  Result := '';

  var LAvail := CellTextAvailWidth(ACol, ARow);
  if LAvail <= 0 then
  begin
    Exit;
  end;

  var LDataRow := MapRow(ARow);
  if LDataRow < 0 then
  begin
    Exit;
  end;

  var LMain := FormatDisplayValue(GetCell(ACol, LDataRow), FColumns[ACol], LDataRow);

  { 둘째 줄(SubTextColumn)이 있으면 그 줄도 잰다 — 위는 들어가는데 아래만 잘리는 경우가 흔하다. }
  var LSub := '';
  var LSubCol := FColumns[ACol].SubTextColumn;
  if (LSubCol >= 0) and (LSubCol < FColumns.Count) and (LSubCol <> ACol) then
  begin
    LSub := FormatDisplayValue(GetCell(LSubCol, LDataRow), FColumns[LSubCol], LDataRow);
  end;

  { 주의: <b>여기는 그리기 <u>밖</u>이다</b> — <c>MouseMove</c> 가 부른다. 그때 <c>D2D</c> 는
    아직 <c>nil</c> 일 수 있는데(첫 <c>Paint</c> 전, 또는 디바이스 재생성 직후) 그대로 쓰면
    <b>마우스를 올리는 순간 AV</b> 다.
    주의: <c>InitD2D</c> 로 <b>깨워서</b> 쓴다 — 재기만 하고 나가면 첫 이동에서는 툴팁이 영영
    안 뜬다. 그래도 없으면 잘렸는지 알 수 없으므로 <b>띄우지 않는다</b>(빈 문자열). }
  InitD2D;
  if D2D = nil then
  begin
    Exit;
  end;

  { 주의: <b>줄마다 제 글꼴로 잰다.</b> 둘째 줄은 작은 글씨라 같은 글자라도 더 들어간다 —
    한 글꼴로 재면 아래 줄에 툴팁이 잘못 뜬다. }
  var LCut := False;

  D2D.SetFont(Canvas.Font.Name, Canvas.Font.Size);
  if (LMain <> '') and (D2D.TextWidth(LMain) > LAvail) then
  begin
    LCut := True;
  end;

  if LSub <> '' then
  begin
    var LSubSize := Canvas.Font.Size + FColumns[ACol].SubTextFontDelta;
    if LSubSize < 6 then
    begin
      LSubSize := 6;
    end;

    D2D.SetFont(Canvas.Font.Name, LSubSize);
    if D2D.TextWidth(LSub) > LAvail then
    begin
      LCut := True;
    end;

    { 주의: 글꼴을 되돌린다 — 이 캔버스는 곧이어 셀을 그리는 데 그대로 쓰인다. }
    D2D.SetFont(Canvas.Font.Name, Canvas.Font.Size);
  end;

  if not LCut then
  begin
    Exit;
  end;

  { 잘린 줄이 하나라도 있으면 <b>그 셀의 전부</b>를 보여 준다 — 어느 줄이 잘렸는지 따져
    한 줄만 내면 사용자는 나머지를 보려고 다시 마우스를 옮겨야 한다. }
  Result := LMain;
  if LSub <> '' then
  begin
    if Result <> '' then
    begin
      Result := Result + sLineBreak;
    end;

    Result := Result + LSub;
  end;
end;

function TCustomGrid.GetActualRowHeight(ARow: Integer): Integer;
begin
  // 주의: 행 높이 프로퍼티는 96DPI 논리값이고 여기서 화면 px 로 올린다. 맨값을 쓰면
  //   고배율에서 글자만 커지고 행·머리글·열 폭은 96DPI 크기로 남는다(열 폭도 같은 규칙 — Sc96).
  if (FDataMode = gdmInternal) and (ARow >= 0) and (ARow < FRows.Count) then
  begin
    Result := Sc96(TRowData(FRows[ARow]).RowHeight);
    if Result <= 0 then
      Result := Sc96(FDefaultRowHeight);
  end
  else
    Result := Sc96(FDefaultRowHeight);

  { 주의: 두 줄 컬럼이 있으면 기본 높이를 <b>자동으로</b> 늘린다 — 앱이 숫자를 박게 두면
    글꼴·배율이 바뀔 때마다 어긋난다. 행별로 명시한 높이와 OnGetRowHeight 는 그대로 이긴다. }
  if Result = Sc96(FDefaultRowHeight) then
  begin
    var LNeed := SubTextRowHeight;
    if LNeed > Result then
    begin
      Result := LNeed;
    end;
  end;

  { 이벤트로 오버라이드 가능 (virtual/internal 모두) }
  if Assigned(FOnGetRowHeight) then
    FOnGetRowHeight(Self, ARow, Result);

  { 주의: 줄 수를 <b>마지막에</b> 곱한다 — 앱이 이벤트로 준 높이도 줄 수만큼 늘어나야 한다.
    평면 그리드는 RowLineCount = 1 이라 결과가 같다. }
  var LLines := RowLineCount;
  if LLines > 1 then
  begin
    Result := Result * LLines;
  end;

  { 주의: 디테일 행은 자체 높이를 쓸 수 있다. 줄 수를 곱한 <b>뒤</b>에 덮어쓴다 —
    디테일은 다중 줄이 아니므로 곱셈이 끼면 안 된다. }
  if IsDetailRow(ARow) and (FDetailRowHeight > 0) then
  begin
    Result := MulDiv(FDetailRowHeight, FCurrentPPI, 96);
  end;

  { 미리보기 밴드 — 데이터 행 아래에 한 칸을 더 붙인다(긴 설명·비고를 컬럼 폭에 묶이지
    않고 행 전체 폭으로 보여 주는 자리). 주의: 셀 사각형은 이만큼 <b>빼고</b> 잡는다
    (PreviewBandHeight 참조) — 안 그러면 편집기와 클릭 판정이 미리보기까지 덮는다. }
  Inc(Result, PreviewBandHeight(ARow));
end;

function TCustomGrid.PreviewBandHeight(ARow: Integer): Integer;
begin
  Result := 0;
  if FRowPreviewHeight <= 0 then
  begin
    Exit;
  end;

  { 데이터 행에만 붙인다 — 그룹 머리글·디테일 행에는 미리보기가 없다. }
  if IsDetailRow(ARow) then
  begin
    Exit;
  end;

  if IsGrouped and (ARow >= 0) and (ARow < FDisplayRows.Count) and
    (FDisplayRows[ARow].Kind <> drData) then
  begin
    Exit;
  end;

  Result := MulDiv(FRowPreviewHeight, FCurrentPPI, 96);
end;

function TCustomGrid.RowPreviewText(ARow: Integer): string;
begin
  Result := '';
  if not Assigned(FOnGetRowPreview) then
  begin
    Exit;
  end;

  var LDataRow := MapRow(ARow);
  if LDataRow < 0 then
  begin
    Exit;
  end;

  FOnGetRowPreview(Self, LDataRow, Result);
end;

function TCustomGrid.GetCell(ACol, ARow: Integer): string;
var
  LRow: TRowData;
begin
  Result := '';

  { 키로 기억하는 체크 열: 값은 셀이 아니라 「이 행의 키가 체크됐는가」다. 읽는 길이 여기 하나라 그리기·머리글·
    정렬·내보내기가 모두 같은 답을 본다. }
  if FHasKeyedChecks then
  begin
    var LKeyCol: Integer;
    if KeyedCheckColumn(ACol, LKeyCol) then
    begin
      Exit(if FColumns[ACol].GetKeyChecked(GetCell(LKeyCol, ARow)) then '1' else '0');
    end;
  end;

  if FDataMode = gdmVirtual then
  begin
    { ARow < 0 (MapRow 이 매핑 불가로 -1 반환)이면 콜백에 음수 행을 넘기지 않는다 — 사용자 코드의
      음수 배열 인덱스 방지. }
    if (ARow >= 0) and Assigned(FOnGetCellText) then
      FOnGetCellText(Self, ACol, ARow, Result);
    Exit;
  end;

  if (ARow >= 0) and (ARow < FRows.Count) then
  begin
    LRow := TRowData(FRows[ARow]);
    if (ACol >= 0) and (ACol < Length(LRow.Cells)) then
      Result := LRow.Cells[ACol];
  end;
end;

function TCustomGrid.DataRowCount: Integer;
begin
  if FDataMode = gdmInternal then
  begin
    Result := FRows.Count;
  end
  else
  begin
    Result := FVirtualRowCount;
  end;
end;

function TCustomGrid.GetRowCount: Integer;
begin
  if UseDisplayRows then
    Result := FDisplayRows.Count
  else
  if HasActiveFilters then
    Result := FFilteredMap.Count
  else
  if FDataMode = gdmInternal then
    Result := FRows.Count
  else
    Result := FVirtualRowCount;

  { 새 항목 행은 데이터가 없는 한 줄을 맨 아래에 더한다. MapRow 는 이 인덱스를
    범위 밖으로 보고 -1(데이터 없음)을 돌려주므로 셀 조회·트래커가 그대로 안전하다. }
  if NewItemRowEnabled then
  begin
    Inc(Result);
  end;
end;

function TCustomGrid.IsColumnDisplayed(ACol: Integer): Boolean;
begin
  Result := (ACol >= 0) and (ACol < FColumns.Count) and FColumns[ACol].Visible;
end;

function TCustomGrid.DisplayedColFrom(ACol, ADelta: Integer): Integer;
begin
  { 주의: 키로 옮겨 가는 칸은 보이는 열이어야 한다. 숨긴 열에 서면 편집기가 옆 칸 자리에 뜨고, 친 값과 Delete 가
    보이지 않는 열에 써진다. }
  Result := ACol + ADelta;
  while (Result >= 0) and (Result < FColumns.Count) and not IsColumnDisplayed(Result) do
  begin
    Inc(Result, ADelta);
  end;

  if (Result < 0) or (Result >= FColumns.Count) then
  begin
    Result := -1;
  end;
end;

procedure TCustomGrid.SyncSelectionToCurrent;
begin
  { 주의: 현재 칸을 코드로 옮기는 길(Row·Col 대입, 편집기 안의 Enter·Tab·방향키, 증분 검색)도 키보드 이동과 같은
    선택 상태를 남겨야 한다. 행 목록만 채우면 칸 모드에서 강조와 복사가 옛 칸에 남고(복사는 행 전체로 바뀐다),
    앵커를 두면 다음 Shift+이동이 옛 자리에서 범위를 잡는다. }
  FSelectedRows.Clear;

  if FSelectionMode = smRow then
  begin
    FSelection.Clear;
    if FRow >= 0 then
    begin
      FSelectedRows.Add(FRow);
    end;
  end
  else
  if (FCol >= 0) and (FCol < FColumns.Count) and (FRow >= 0) then
  begin
    FSelection.SelectRange(TGridRange.Cell(FCol, FRow));
  end
  else
  begin
    FSelection.Clear;
  end;

  FSelAnchorCol := FCol;
  FSelAnchorRow := FRow;
end;

function TCustomGrid.FirstVisibleColumn: Integer;
begin
  for var I := 0 to FColumns.Count - 1 do
  begin
    if FColumns[I].Visible then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

function TCustomGrid.CanMoveRows: Boolean;
begin
  { 화면 순서 = 저장 순서일 때만 옮긴다. 정렬·필터·그룹 중 하나라도 걸리면 두 순서가
    갈라져, 사용자가 놓은 자리와 실제로 들어가는 자리가 달라진다. }
  { 주의: 마스터-디테일도 막는다 — 디테일 행이 끼면 화면 행 번호가 데이터 행 번호와 갈라지는데, 이동 경로는 모두
    Row 를 데이터 행으로 쓴다(펼친 디테일 위에서 「위로」를 누르면 다른 마스터가 옮겨졌다). }
  Result := FAllowRowMove and not IsGrouped and not HasActiveFilters and
    (FSortKeys.Count = 0) and not UseDisplayRows;

  if not Result then
  begin
    Exit;
  end;

  { 주의: 가상 모드는 행을 그리드가 소유하지 않아 <b>직접 옮길 수 없다</b>. 그렇다고 끌기를
    막아 두면 소유자가 대신 옮길 창구까지 사라진다 — OnRowMoveRequest 가 붙어 있으면
    「요청만 하는」 이동을 허용한다. }
  if FDataMode <> gdmInternal then
  begin
    Result := Assigned(FOnRowMoveRequest);
  end;
end;

procedure TCustomGrid.DoRowMoveRequest(AFrom, ATo: Integer; var AHandled: Boolean);
begin
  if Assigned(FOnRowMoveRequest) then
  begin
    FOnRowMoveRequest(Self, AFrom, ATo, AHandled);
  end;
end;

function TCustomGrid.RowAtPos(AX, AY: Integer): Integer;
begin
  Result := -1;

  { 주의: 자료 영역 밖은 걸러 낸다 — 인디케이터·스크롤바 위에서도 행 번호를 돌려주면
    앱이 엉뚱한 자리에 놓는다. 가로 범위는 AutoWidth·TotalColumnsWidth 와 <b>같은
    두 값</b>으로 잰다(IndicatorOffset ~ DataRight) — 셈을 새로 만들지 않는다. }
  if (AX < IndicatorOffset) or (AX >= DataRight) then
  begin
    Exit;
  end;

  Result := RowAtY(AY);
end;

function TCustomGrid.MoveRow(AFrom, ATo: Integer): Boolean;
begin
  DataChanged;

  Result := False;

  if not CanMoveRows or (AFrom = ATo) then
  begin
    Exit;
  end;

  { 가상 모드는 자료가 앱의 것이다 — 옮겨 달라고 요청하고 결과를 그대로 돌려준다.
    내부 배열(FRows)은 건드리지 않으며 실행 취소 이력에도 남기지 않는다. }
  if FDataMode <> gdmInternal then
  begin
    if (AFrom < 0) or (AFrom >= GetRowCount) or (ATo < 0) or (ATo >= GetRowCount) then
    begin
      Exit;
    end;

    DoRowMoveRequest(AFrom, ATo, Result);
    if Result then
    begin
      Invalidate;
      RowWasMoved(AFrom, ATo);
    end;

    Exit;
  end;

  if (AFrom < 0) or (AFrom >= FRows.Count) or (ATo < 0) or (ATo >= FRows.Count) then
  begin
    Exit;
  end;

  FRows.Move(AFrom, ATo);
  RecordRowMoved(AFrom, ATo);

  // 변경 추적의 표시도 행을 따라 옮긴다(TChangeTracker.MoveRow 의 주의 참조).
  if FChangeTracker <> nil then
  begin
    FChangeTracker.MoveRow(AFrom, ATo);
  end;

  { 뷰 인덱스 기반 선택은 순서가 바뀌면 엉뚱한 행을 가리킨다 — 정렬·필터와 같은 규칙. }
  ClearSelectionAndNotify;
  FMerges.Clear;

  DoSort;   { FSortMap 재구성(정렬키가 없으므로 항등 매핑이 다시 만들어진다) }
  FRow := ATo;
  Invalidate;

  Result := True;
  RowWasMoved(AFrom, ATo);
end;

function TCustomGrid.PointerAction: TGridPointerAction;
begin
  if FResizing then
  begin
    Result := gpaSizeColumn;
  end
  else
  if FRowResizing then
  begin
    Result := gpaSizeRow;
  end
  else
  if FDraggingCol >= 0 then
  begin
    Result := gpaMoveColumn;
  end
  else
  if FRowMoveFrom >= 0 then
  begin
    Result := gpaMoveRow;
  end
  else
  if FCellDragging or FIndicatorDragging then
  begin
    Result := gpaSelectCells;
  end
  else
  begin
    Result := gpaNone;
  end;
end;

procedure TCustomGrid.PointerActionStarted;
begin
end;

function TCustomGrid.CanMoveColumn(ACol: Integer): Boolean;
begin
  Result := True;
end;

procedure TCustomGrid.StartSizingColumn(ACol, AX: Integer);
begin
  FResizing := True;
  FResizeColIndex := ACol;
  FResizeStartX := AX;
  FResizeStartWidth := Sc96(FColumns[ACol].Width);
  PointerActionStarted;
end;

procedure TCustomGrid.StartSizingRow(ARow, AY: Integer);
begin
  FRowResizing := True;
  FResizeRowIndex := ARow;
  FResizeStartY := AY;
  FResizeStartHeight := GetActualRowHeight(ARow);
  PointerActionStarted;
end;

procedure TCustomGrid.StartMovingColumn(ACol, AX, AY: Integer);
begin
  FDraggingCol := ACol;
  FDragStartX := AX;
  FDragX := AX;
  FDragY := AY;
  FDragInsertPos := ACol;
  PointerActionStarted;
end;

procedure TCustomGrid.StartMovingRow(ARow: Integer);
begin
  FRowMoveFrom := ARow;
  FRowMoveTo := ARow;
  PointerActionStarted;
end;

procedure TCustomGrid.RowWasMoved(AFrom, ATo: Integer);
begin
end;

procedure TCustomGrid.RowHeightWasSet(ARow: Integer);
begin
end;

procedure TCustomGrid.LayoutMayHaveChanged;
begin
end;

procedure TCustomGrid.MoveCurrentTo(ACol, ARow: Integer; AKeepAnchor, AShow: Boolean);
begin
  if FEditing then
  begin
    HideEditor(True);
    if FEditing then
    begin
      Exit;   { 검증 거부 — 편집기가 남아 있는 동안은 옮기지 않는다 }
    end;
  end;

  var LAnchorCol := FSelAnchorCol;
  var LAnchorRow := FSelAnchorRow;
  FCol := ACol;
  FRow := ARow;
  SyncSelectionToCurrent;

  if AKeepAnchor and IsRangeSelect and (LAnchorCol >= 0) and (LAnchorRow >= 0) then
  begin
    FSelAnchorCol := LAnchorCol;
    FSelAnchorRow := LAnchorRow;

    if FSelectionMode = smRow then
    begin
      FSelectedRows.Clear;
      for var I := Min(LAnchorRow, ARow) to Max(LAnchorRow, ARow) do
      begin
        FSelectedRows.Add(I);
      end;
    end
    else
    begin
      FSelection.SelectRange(TGridRange.Create(LAnchorCol, LAnchorRow, ACol, ARow));
    end;
  end;

  if AShow then
  begin
    MakeCellVisible(ACol, ARow);
  end;

  Invalidate;
end;

function TCustomGrid.NewItemRowEnabled: Boolean;
begin
  { 주의: 그룹 모드에서는 넣지 않는다 — 표시 행이 그룹 헤더·푸터와 섞여 있어 '맨 아래 한 줄'이
    어느 그룹에 속하는지 정할 수 없다. 가상 모드도 행을 그리드가 소유하지 않아 제외. }
  Result := FShowNewItemRow and (FDataMode = gdmInternal) and not IsGrouped;
end;

function TCustomGrid.IsNewItemRow(ARow: Integer): Boolean;
begin
  Result := NewItemRowEnabled and (ARow >= 0) and (ARow = GetRowCount - 1);
end;

procedure TCustomGrid.AddSelectedRange(ALeft, ATop, ARight, ABottom: Integer);
begin
  FSelection.AddRange(TGridRange.Create(ALeft, ATop, ARight, ABottom));
  Invalidate;

  DoSelectionChanged;
end;

function TCustomGrid.UseDisplayRows: Boolean;
begin
  { 그룹화든 마스터-디테일이든 화면 행이 데이터 행과 1:1 이 아니면 표시 행을 쓴다. }
  Result := IsGrouped or HasDetails;
end;

function TCustomGrid.DetailPathKey(AMasterDataRow: Integer): string;
begin
  { 주의: 데이터 행 기준이다. 뷰 인덱스로 잡으면 정렬 한 번에 엉뚱한 행이 펼쳐진다. }
  Result := 'D:' + IntToStr(AMasterDataRow);
end;

function TCustomGrid.IsDetailExpanded(AMasterDataRow: Integer): Boolean;
begin
  { 주의: 그룹은 <b>접힌</b> 것을 사전에 담지만 디테일은 <b>펼친</b> 것을 담는다 —
    디테일은 닫혀 있는 것이 기본이라 담는 쪽을 뒤집는다. 같은 사전을 쓰되 키 접두어로 가른다. }
  { 주의: 내부 모드에서는 <b>행 객체</b>에 적는다 — 행 번호 열쇠는 행을 끼우거나 지우면 옆 행을 가리킨다.
    가상 모드는 행의 정체를 앱이 쥐고 있어 번호 말고는 열쇠가 없다. }
  if FDataMode = gdmInternal then
  begin
    Result := (AMasterDataRow >= 0) and (AMasterDataRow < FRows.Count) and
      TRowData(FRows[AMasterDataRow]).DetailExpanded;
    Exit;
  end;

  Result := FCollapsedGroups.ContainsKey(DetailPathKey(AMasterDataRow));
end;

function TCustomGrid.IsDetailRow(AVisualRow: Integer): Boolean;
begin
  Result := False;

  if not UseDisplayRows or (AVisualRow < 0) or (AVisualRow >= FDisplayRows.Count) then
  begin
    Exit;
  end;

  Result := FDisplayRows[AVisualRow].Kind in [drDetailHeader, drDetail];
end;

procedure TCustomGrid.ToggleDetail(AMasterDataRow: Integer);
begin
  if AMasterDataRow < 0 then
  begin
    Exit;
  end;

  if FDataMode = gdmInternal then
  begin
    if AMasterDataRow >= FRows.Count then
    begin
      Exit;
    end;

    var LMaster := TRowData(FRows[AMasterDataRow]);
    LMaster.DetailExpanded := not LMaster.DetailExpanded;
  end
  else
  begin
    var LKey := DetailPathKey(AMasterDataRow);

    if FCollapsedGroups.ContainsKey(LKey) then
    begin
      FCollapsedGroups.Remove(LKey);
    end
    else
    begin
      FCollapsedGroups.AddOrSetValue(LKey, True);
    end;
  end;

  RebuildRows;
  UpdateMetrics;
  Invalidate;
end;

procedure TCustomGrid.AppendDetailRows(AMasterDataRow: Integer);
begin
  if not HasDetails or not IsDetailExpanded(AMasterDataRow) then
  begin
    Exit;
  end;

  var LCount := DetailRowCount(AMasterDataRow);

  if LCount = 0 then
  begin
    Exit;
  end;

  if FShowDetailHeader then
  begin
    var LHdr := Default(TDisplayRow);
    LHdr.Kind := drDetailHeader;
    LHdr.DataRow := AMasterDataRow;
    LHdr.GroupCol := -1;
    LHdr.DetailRow := -1;
    FDisplayRows.Add(LHdr);
  end;

  for var D := 0 to LCount - 1 do
  begin
    var LDet := Default(TDisplayRow);
    LDet.Kind := drDetail;
    LDet.DataRow := AMasterDataRow;
    LDet.GroupCol := -1;
    LDet.DetailRow := D;
    FDisplayRows.Add(LDet);
  end;
end;

procedure TCustomGrid.RebuildRows;
begin
  DataChanged;

  { 주의: 수동 병합은 <b>화면 행</b> 번호로 적혀 있다. 그룹 머리글이나 펼친 디테일이 사이에 끼면 그 번호가 다른 줄을
    가리켜, 병합이 머리글·디테일 줄을 덮거나 엉뚱한 데이터 행을 묶는다. 정렬·필터 때와 같이 비운다. }
  if (FMerges.Count > 0) and (IsGrouped or HasDetails) then
  begin
    FMerges.Clear;
  end;

  if IsGrouped then
  begin
    { 그룹 경로 — 데이터행 emit 안에서 디테일도 함께 넣는다. }
    BuildDisplayRows;

    Exit;
  end;

  FDisplayRows.Clear;

  if not HasDetails then
  begin
    Exit;
  end;

  { 주의: 보이는 행의 출처는 FSortMap 하나다 — MapRow 의 비-그룹 경로가 그것만 본다.
    필터·정렬을 여기서 다시 해석하면 두 곳이 갈라진다. }
  for var I := 0 to FSortMap.Count - 1 do
  begin
    var LDataRow := FSortMap[I];

    var LRow := Default(TDisplayRow);
    LRow.Kind := drData;
    LRow.DataRow := LDataRow;
    LRow.GroupCol := -1;
    LRow.DetailRow := -1;
    FDisplayRows.Add(LRow);

    AppendDetailRows(LDataRow);
  end;
end;

function TCustomGrid.HasDetails: Boolean;
begin
  { 주의: 스위치를 따로 두지 않는다 — 채울 사람이 없으면 펼칠 것도 없다. }
  Result := Assigned(FOnGetDetailCount) and (FDetailColumns.Count > 0);
end;

function TCustomGrid.DetailRowCount(AMasterDataRow: Integer): Integer;
begin
  Result := 0;

  if not HasDetails or (AMasterDataRow < 0) then
  begin
    Exit;
  end;

  FOnGetDetailCount(Self, AMasterDataRow, Result);

  if Result < 0 then
  begin
    Result := 0;
  end;
end;

function TCustomGrid.DetailCellText(AMasterDataRow, ADetailRow, ACol: Integer): string;
begin
  Result := '';

  if not Assigned(FOnGetDetailText) then
  begin
    Exit;
  end;

  FOnGetDetailText(Self, AMasterDataRow, ADetailRow, ACol, Result);
end;

function TCustomGrid.IsColumnsStored: Boolean;
begin
  Result := FColumns.Count > 0;
end;

function TCustomGrid.IsCustomMenuItemsStored: Boolean;
begin
  Result := FCustomMenuItems.Count > 0;
end;

function TCustomGrid.IsDetailColumnsStored: Boolean;
begin
  Result := FDetailColumns.Count > 0;
end;

function TCustomGrid.IsThemeStored: Boolean;
begin
  if IsDarkTheme then
  begin
    Result := FTheme <> gtDark;
  end
  else
  begin
    Result := FTheme <> gtLight;
  end;
end;

procedure TCustomGrid.SetDetailColumns(AValue: TGridColumns);
begin
  FDetailColumns.Assign(AValue);
  InvalidateCellSlots;
  { 주의: 컬럼이 0→N 이 되면 HasDetails 가 켜져 행 매핑이 표시 행으로 넘어간다 —
    여기서 다시 만들지 않으면 FDisplayRows 가 빈 채로 남아 그리드가 통째로 빈다. }
  RebuildRows;
  Invalidate;
end;

procedure TCustomGrid.SetDetailIndent(AValue: Integer);
begin
  if FDetailIndent = AValue then
  begin
    Exit;
  end;

  FDetailIndent := AValue;
  InvalidateCellSlots;
  Invalidate;
end;

procedure TCustomGrid.SetDetailRowHeight(AValue: Integer);
begin
  if FDetailRowHeight = AValue then
  begin
    Exit;
  end;

  FDetailRowHeight := AValue;
  Invalidate;
end;

procedure TCustomGrid.SetShowDetailHeader(AValue: Boolean);
begin
  if FShowDetailHeader = AValue then
  begin
    Exit;
  end;

  FShowDetailHeader := AValue;
  { 제목 줄 자체가 표시 행 하나이므로 행 목록을 다시 만들어야 한다. }
  RebuildRows;
  Invalidate;
end;

procedure TCustomGrid.SetOnGetDetailCount(AValue: TGridDetailCountEvent);
begin
  FOnGetDetailCount := AValue;
  InvalidateCellSlots;
  { 주의: 이 이벤트가 붙는 순간 마스터-디테일이 켜진다(HasDetails). 데모·앱이 대개 행을 먼저 채우고
    이벤트를 나중에 붙이므로, 여기서 다시 만들지 않으면 빈 그리드로 보인다. }
  RebuildRows;
  Invalidate;
end;

function TCustomGrid.IsMultiSelect: Boolean;
begin
  case FSelectionMode of
    smRow:
      Result := goMultiSelect in FOptions;
    smRange:
      Result := True;
  else
    { smCell — 언제나 셀 하나. 다중이 필요하면 smRange 를 쓴다. }
    Result := False;
  end;
end;

function TCustomGrid.IsRangeSelect: Boolean;
begin
  Result := FSelectionMode = smRange;
end;

procedure TCustomGrid.SelectColumnRange(ACol: Integer; AShift: TShiftState);
begin
  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  var LLastRow := GetRowCount - 1;

  if LLastRow < 0 then
  begin
    Exit;
  end;

  FSelectedRows.Clear;

  if IsRangeSelect and (ssShift in AShift) then
  begin
    FSelection.SelectRange(TGridRange.Create(FSelAnchorCol, 0, ACol, LLastRow));
  end
  else
  if IsRangeSelect and (ssCtrl in AShift) then
  begin
    var LColRange := TGridRange.Create(ACol, 0, ACol, LLastRow);

    { 이미 통째로 들어 있으면 빼는 것이 자연스럽다(토글). }
    if FSelection.Contains(ACol, 0) and FSelection.Contains(ACol, LLastRow) then
    begin
      FSelection.RemoveRange(LColRange);
    end
    else
    begin
      FSelection.AddRange(LColRange);
    end;
  end
  else
  begin
    { 이미 그 컬럼만 선택돼 있으면 해제 — 기존 헤더 클릭 토글 동작을 유지한다. }
    var LBounds := FSelection.Bounds;
    var LOnlyThisCol := (FSelection.RangeCount = 1) and (LBounds.Left = ACol) and
      (LBounds.Right = ACol) and (LBounds.Top = 0) and (LBounds.Bottom = LLastRow);

    if LOnlyThisCol then
    begin
      FSelection.Clear;
    end
    else
    begin
      FSelection.SelectRange(TGridRange.Create(ACol, 0, ACol, LLastRow));
    end;
  end;

  FCol := ACol;

  if not (ssShift in AShift) then
  begin
    FSelAnchorCol := ACol;
  end;
end;

function TCustomGrid.GetSelectedCell(AIndex: Integer): TCellCoord;
begin
  { 범위를 순서대로 훑어 AIndex 번째 셀을 찾는다. 반복 순회에는
    GetSelectedCellsSnapshot 이나 SelectedRanges 를 쓸 것. }
  if AIndex >= 0 then
  begin
    var LSeen := 0;

    for var I := 0 to FSelection.RangeCount - 1 do
    begin
      var LR := FSelection.Ranges[I];

      if AIndex < LSeen + LR.CellCount then
      begin
        var LOffset := AIndex - LSeen;
        var LWidth := LR.Right - LR.Left + 1;

        Exit(TCellCoord.Create(LR.Left + LOffset mod LWidth, LR.Top + LOffset div LWidth));
      end;

      LSeen := LSeen + LR.CellCount;
    end;
  end;

  Result := TCellCoord.Create(-1, -1);
end;

function TCustomGrid.GetSelectedCellCount: Integer;
begin
  Result := FSelection.CellCount;
end;

function TCustomGrid.GetSelectedCellsSnapshot: TArray<TCellCoord>;
begin
  Result := FSelection.ToArray;
end;

function TCustomGrid.GetSelectedRange(AIndex: Integer): TGridRange;
begin
  Result := FSelection.Ranges[AIndex];
end;

function TCustomGrid.GetSelectedRangeCount: Integer;
begin
  Result := FSelection.RangeCount;
end;

function TCustomGrid.GetSelectionBounds: TGridRange;
begin
  Result := FSelection.Bounds;
end;

procedure TCustomGrid.SelectRange(ALeft, ATop, ARight, ABottom: Integer);
begin
  FSelectedRows.Clear;
  FSelection.SelectRange(TGridRange.Create(ALeft, ATop, ARight, ABottom));
  Invalidate;

  DoSelectionChanged;
end;

function TCustomGrid.GetSelectedRow(AIndex: Integer): Integer;
begin
  if (AIndex >= 0) and (AIndex < FSelectedRows.Count) then
    Result := FSelectedRows[AIndex]
  else
    Result := -1;
end;

function TCustomGrid.GetSelectedRowCount: Integer;
begin
  Result := FSelectedRows.Count;
end;

function TCustomGrid.IsRowSelected(ARow: Integer): Boolean;
begin
  Result := FSelectedRows.Contains(ARow);
end;

procedure TCustomGrid.SetRowSelected(ARow: Integer; AValue: Boolean);
begin
  if (ARow < 0) or (ARow >= RowCount) then
  begin
    Exit;
  end;

  if AValue then
  begin
    if not FSelectedRows.Contains(ARow) then
    begin
      FSelectedRows.Add(ARow);
    end;
  end
  else
  begin
    FSelectedRows.Remove(ARow);
  end;
end;

procedure TCustomGrid.EditorTextWasSet;
begin
  if FEditing and (FActiveEditor <> nil) then
  begin
    var LAccepted := False;
    FEditInitialValue := FActiveEditor.GetValue(LAccepted);
    FEditInitialKnown := True;
  end;
end;

procedure TCustomGrid.HideEditor(AAccept: Boolean);
var
  LDataRow: Integer;
  LOldValue, LNewValue: string;
  LAccepted: Boolean;
begin
  var LStays := FEditorStays;
  FEditorStays := False;
  if not FEditing or (AAccept and FTypedKeptBack) then
  begin
    FEditEnded := FEditEnded or not FEditing;
    Exit;
  end;

  FEditErrorHint := '';

  FEditEnded := False;

  { 재진입 방지: EditorExit → HideEditor(True) 가 다시 호출되지 않도록 }
  FEditing := False;

  { 주의: <b>커밋 도중에 앱 코드가 돈다</b>(검증·OnSetCellText·OnEditCommitted). 그 안에서 앱이 다음 칸의 편집을
    시작하는 것은 흔한 꼴이다(입력 뒤 자동 이동). 그러면 편집 상태 필드들은 이미 <b>새 편집</b>의 것이다 —
    그것을 읽어 커밋을 이어 가면 다른 칸에 쓰고, 끝에서 정리하면 방금 연 편집기를 닫아 버린다.
    이 편집의 칸·행·편집기를 여기서 집어 두고, 끝에서는 그 사이 새 편집이 시작됐는지부터 본다. }
  var LSession := FEditSession;
  var LEditor := FActiveEditor;
  var LCol := FEditCol;
  var LViewRow := FEditRow;

  SettleEditorComposition(LEditor, AAccept);

  if AAccept and (LCol >= 0) and (LViewRow >= 0) and (LEditor <> nil) then
  begin
    LAccepted := True;
    LNewValue := LEditor.GetValue(LAccepted);

    { 편집기가 까닭을 대며 값을 내놓지 않는다(숫자 칸의 틀린 식). 닫으면 친 것이 말없이 사라지므로 앱의 검증이
      거부했을 때처럼 열어 둔다. }
    var LState: IErrorState;
    if not LAccepted and not (csDestroying in ComponentState) and Supports(LEditor, IErrorState, LState) and
      (LState.GetErrorText <> '') then
    begin
      FEditing := True;
      FEditErrorText := LState.GetErrorText;
      RefocusEditor;
      Invalidate;

      Exit;
    end;

    { 주의: 손대지 않고 닫은 편집은 아무것도 쓰지 않는다. 편집기는 셀 값을 제 표현으로 바꿔 든다 — 못 읽은 날짜는
      오늘, 빈 숫자는 최솟값, 범위 밖 숫자는 잘린 값, NULL 은 빈 글자, 서식 있는 날짜는 그 서식. 그대로 받아들이면
      열었다 닫기만 해도 값이 바뀌고 변경으로 잡힌다. 열 때의 표현과 같으면 손대지 않은 것이다. }
    { 주의: 룩업 컬럼에서는 명칭이 같아도 고른 코드가 다를 수 있다(같은 이름의 두 항목) — 글자만 견주면 다른 항목을
      고른 것이 「손대지 않음」 으로 버려진다. 목록에서 고른 항목의 코드가 셀의 코드와 다르면 바뀐 것이다. }
    var LPickedOther := False;
    if LAccepted and FEditInitialKnown and (LNewValue = FEditInitialValue) and
      (LCol < FColumns.Count) and (FColumns[LCol].LookupList.Count > 0) and
      ((LEditor as TObject) is TGridComboInplaceEdit) then
    begin
      var LIndex := TGridComboInplaceEdit(LEditor as TObject).ItemIndex;
      LPickedOther := (LIndex >= 0) and (LIndex < FColumns[LCol].LookupList.Count) and
        (FColumns[LCol].LookupList.Names[LIndex] <> GetCell(LCol, MapRow(LViewRow)));
    end;

    if LAccepted and FEditInitialKnown and (LNewValue = FEditInitialValue) and not LPickedOther then
    begin
      LAccepted := False;
    end;

    { 룩업 컬럼은 화면에서 명칭을 고른다 — 저장은 코드로 되돌린다.
      주의: 대응표에 없는 글자를 직접 입력했다면 그대로 저장한다. 임의로 버리면
      사용자가 친 값이 조용히 사라진다(그런 코드가 정말 없는지는 앱이 판단할 몫이다). }
    if LAccepted and (LCol >= 0) and (LCol < FColumns.Count) and
      (FColumns[LCol].LookupList.Count > 0) then
    begin
      var LList := FColumns[LCol].LookupList;

      { 주의: 명칭이 같은 코드가 둘 있을 수 있다(「영업부」 가 두 지점에). 명칭으로 앞에서부터 찾으면 언제나 첫 코드가
        저장된다 — 목록에서 고른 <b>자리</b>를 먼저 본다. 목록은 대응표의 차례 그대로 채워진다. }
      var LPicked := -1;
      var LEditorObject := LEditor as TObject;
      if LEditorObject is TGridComboInplaceEdit then
      begin
        LPicked := TGridComboInplaceEdit(LEditorObject).ItemIndex;
      end;

      if (LPicked >= 0) and (LPicked < LList.Count) and (LList.ValueFromIndex[LPicked] = LNewValue) then
      begin
        LNewValue := LList.Names[LPicked];
      end
      else
      begin
        for var I := 0 to LList.Count - 1 do
        begin
          if SameText(LList.ValueFromIndex[I], LNewValue) then
          begin
            LNewValue := LList.Names[I];

            Break;
          end;
        end;
      end;
    end;

    if LAccepted then
    begin
      { 편집 시작 시 고정한 데이터 행에 커밋한다 — 편집 중 정렬/필터가 뷰 매핑을 바꿨어도
        (MapRow(LViewRow)를 다시 조회하면 다른 행을 가리킴) 원래 셀에 쓴다. SetCell/GetCell 이
        경계를 방어하므로 삭제된 행이어도 안전. }
      LDataRow := FEditDataRow;

      { 앱 검증 — 거부되면 편집기를 열어 둔 채 사유를 보인다. 파괴 중이면 묻지 않는다(닫히는
        창을 막을 수는 없다). 값이 그대로면 묻지 않는다 — 안 바꾼 것을 거부할 이유가 없다. }
      if not (csDestroying in ComponentState) and (LCol >= 0) and (LCol < FColumns.Count) and
         (LDataRow >= 0) and (GetCell(LCol, LDataRow) <> LNewValue) then
      begin
        var LError: string;
        if not DoValidateEdit(LCol, LDataRow, LNewValue, LError) then
        begin
          FEditing := True;
          if LError = '' then
          begin
            LError := SLangDef('grid.edit.invalid', '값이 올바르지 않습니다');
          end;

          FEditErrorText := LError;
          RefocusEditor;
          Invalidate;

          Exit;
        end;
      end;

      { 데이터 행 범위 가드 — InsertRow/InsertEditableRow/SetRowCount 는 진입 시 HideEditor(False)를
        먼저 호출해 이 분기에 도달하지 않는 것이 정상 경로이지만, 방어적으로 현재 존재하는 데이터
        행에만 커밋한다(경합·누락 경로로 인한 유령 UPDATE 재유입 방지). }
      { 주의: <b>컬럼</b>도 같은 이유로 검사한다 — 편집 중 컬럼이 지워지면 LCol 이 범위를 벗어나는데,
        SetCell 은 그것을 막지 않는다. 내부 모드는 행 배열을 늘려 <b>유령 셀</b>을 만들고(나중에
        컬럼이 늘면 그 값이 되살아난다), 가상 모드는 낡은 인덱스를 그대로 앱 콜백에 넘겨
        <b>다른 필드</b>에 쓴다(db 그리드). 행만 보고 컬럼을 안 본 것은 빠진 차원이다. }
      if (LCol >= 0) and (LCol < FColumns.Count) and
         (((FDataMode = gdmInternal) and (LDataRow >= 0) and (LDataRow < FRows.Count)) or
          ((FDataMode = gdmVirtual) and (LDataRow >= 0) and (LDataRow < FVirtualRowCount))) then
      begin
        { 변경 추적 }
        LOldValue := GetCell(LCol, LDataRow);

        BeginUndoBatch;
        try
          { 값이 들어가지 않으면(필드의 OnValidate, 앱의 OnSetCellText) 검증이 거부했을 때처럼 편집기를 친 글과 함께
            열어 둔다. 닫으면 친 것이 말없이 사라진다. }
          try
            SetCell(LCol, LDataRow, LNewValue);
          except
            on E: Exception do
            begin
              if (FEditSession = LSession) and (FActiveEditor = LEditor) and not (csDestroying in ComponentState) then
              begin
                FEditing := True;
                FEditErrorText := E.Message;
                RefocusEditor;
                Invalidate;
              end;

              raise;
            end;
          end;

          if FChangeTracker <> nil then
          begin
            FChangeTracker.TrackCellChange(LCol, LDataRow, LOldValue, LNewValue);
          end;

          DoEditCommitted(LCol, LDataRow, LOldValue, LNewValue);

          { 주의: 자동 병합된 칸은 <b>범위의 모든 행</b>에 같은 값을 쓴다 — 앵커만 바꾸면 그 순간
            묶음이 갈라져 나머지 행이 옛 값으로 드러난다. 같은 실행취소 묶음에 넣는다. }
          var LAuto: TMergeRange;
          if (FColumns[LCol].AutoMerge <> amNone) and FindAutoMerge(LCol, LViewRow, LAuto) then
          begin
            for var LRow := LAuto.Row to LAuto.Row + LAuto.RowSpan - 1 do
            begin
              var LOtherRow := MapRow(LRow);
              if (LOtherRow < 0) or (LOtherRow = LDataRow) then
              begin
                Continue;
              end;

              var LOtherOld := GetCell(LCol, LOtherRow);
              if FChangeTracker <> nil then
              begin
                FChangeTracker.TrackCellChange(LCol, LOtherRow, LOtherOld, LNewValue);
              end;

              SetCell(LCol, LOtherRow, LNewValue);
              DoEditCommitted(LCol, LOtherRow, LOtherOld, LNewValue);
            end;
          end;
        finally
          EndUndoBatch;
        end;
      end;
    end;
  end;

  if FEditSession <> LSession then
  begin
    { 커밋 도중 새 편집이 시작됐다 — 지금의 편집 상태는 그 편집의 것이니 건드리지 않는다.
      옛 편집기가 새 편집에 다시 쓰이지 않았다면 그것만 닫는다. }
    if (LEditor <> nil) and (LEditor <> FActiveEditor) then
    begin
      LEditor.Deactivate;
    end;

    Invalidate;
    Exit;
  end;

  FEditErrorText := '';

  { 값은 들어갔고 치던 칸은 그대로다: 커서, 선택, 되돌리기가 남는다 }
  if LStays and not FEditEnded and Assigned(LEditor) and (LEditor = FActiveEditor) and (LCol < FColumns.Count) and
    (MapRow(LViewRow) = FEditDataRow) and not (csDestroying in ComponentState) then
  begin
    FEditing := True;
    var LKept := False;
    FEditInitialValue := LEditor.GetValue(LKept);
    Invalidate;
    Exit;
  end;

  if FActiveEditor <> nil then
  begin
    FActiveEditor.Deactivate;
  end;
  FActiveEditor := nil;
  FEditCol := -1;
  FEditRow := -1;
  FEditDataRow := -1;

  if CanFocus and not FEditorLosingFocus then
  begin
    SetFocus;
  end;

  Invalidate;
end;

procedure TCustomGrid.PushPartFont(const APart: TResolvedStyle);
begin
  var LBold := -1;
  var LItalic := -1;
  if APart.FontStyleSet then
  begin
    LBold := Ord(fsBold in APart.FontStyle);
    LItalic := Ord(fsItalic in APart.FontStyle);
  end;
  var LSize := -1;
  if APart.FontSize > 0 then
    LSize := APart.FontSize;
  D2D.PushStyleFont(APart.FontName, LSize, LBold, LItalic);
  D2D.SetFont(Font.Name, Font.Size);
end;

procedure TCustomGrid.PopPartFont;
begin
  D2D.PopStyleFont;
  D2D.SetFont(Font.Name, Font.Size);
end;

procedure TCustomGrid.InitThemeColors(ATheme: TGridTheme);
begin
  { 각 색상은 캐스케이드(부분 스타일)가 명시 지정했으면 그 값을, 아니면 기존과 똑같이
    ThemeColorOr(로드된 테마가 grid.*/scrollbar.* 토큰을 명시 정의했으면 그 값, 아니면
    아래 기본 팔레트)를 쓴다 — ResolveStyleColor 의 2번째 인자(ADefault)에 원래의 ThemeColorOr
    호출을 그대로 넣어 폴백 자리에 남겨 뒀으므로, 스타일시트가 해당 부분을 지정하지 않는 한
    오늘과 정확히 같은 값이 나온다(무회귀). wave3 의 다른 유닛 40여 곳과 같은 관용구
    (task-7-findings-r1.md §1).
    주의: InitThemeColors 는 생성자·ThemeChanged·SetTheme 에서만(테마 변경 시 1회) 호출되고
    Paint 마다 호출되지 않으므로, 여기서 ResolvedPartStyle 을 매번 다시 읽어도 핫패스
    비용이 없다 — FColors 자체가 이미 그 결과를 캐시하는 자리다.
    주의: 부분 이름은 가능한 한 3파 어휘를 재사용한다: 격자선은 그 어휘가 만들어진 이유 그대로
    `line`, 헤더 3색(Bg/Fg/BorderColor)은 `header`, 셀 기본/선택 텍스트·배경은 `item`
    (ssNormal/ssSelected/ssDisabled), 교대행은 `altrow`. 그리드에만 있는 개념(포커스/필터
    아이콘·변경 표시기·삽입/NULL 마커·그룹 내비게이션 밴드·자체 스크롤바)만 새 부분
    `focus`/`modified`/`inserted`/`null`/`navbar`/`scrollbar` 로 좁게 새로 도입한다. }
  var LBodyStyle := ResolvedStyle(ssNormal);
  var LAltRowStyle := ResolvedPartStyle('altrow', ssNormal);
  var LItemStyle := ResolvedPartStyle('item', ssNormal);
  var LItemDisabledStyle := ResolvedPartStyle('item', ssDisabled);
  var LItemSelectedStyle := ResolvedPartStyle('item', ssSelected);
  var LLineStyle := ResolvedPartStyle('line', ssNormal);
  var LHeaderStyle := ResolvedPartStyle('header', ssNormal);
  var LFocusStyle := ResolvedPartStyle('focus', ssNormal);
  { 앱이 정한 Color — 셀의 바탕이고 교대행도 그 색이다. Colors 로 따로 정한 색은 아래에서 다시 이긴다 }
  var LChosenBg: TColor;
  if ChosenBackground(ssNormal, LChosenBg) then
  begin
    LBodyStyle.Bg := LChosenBg;
    LAltRowStyle.Bg := LChosenBg;
  end;
  { 폼에서 받은 글꼴색 }
  FHasFormText := FontIsTaken;
  if FHasFormText then
  begin
    var LFormText: TColor;
    if ChosenTextColor(ssNormal, LFormText, 'item') then
    begin
      LItemStyle.Fg := LFormText;
    end;
  end;
  FHeaderPartStyle := LHeaderStyle;
  FItemPartStyle := LItemStyle;
  FGridLineWidth := 1.0;
  var LModifiedStyle := ResolvedPartStyle('modified', ssNormal);
  var LInsertedStyle := ResolvedPartStyle('inserted', ssNormal);
  var LNavBarStyle := ResolvedPartStyle('navbar', ssNormal);
  var LNullStyle := ResolvedPartStyle('null', ssNormal);
  var LScrollStyle := ResolvedPartStyle('scrollbar', ssNormal);
  var LScrollHoverStyle := ResolvedPartStyle('scrollbar', ssHover);

  case ATheme of
    gtDark:
    begin
      ResolveStyleColor(LAltRowStyle.Bg, ThemeColorOr('grid.row.alt.bg', $252525), FColors.AltRow);
      ResolveStyleColor(LBodyStyle.Bg, ThemeColorOr('grid.bg', $1E1E1E), FColors.Background);
      ResolveStyleColor(LItemDisabledStyle.Fg, ThemeColorOr('grid.cell.deleted.fg', $666666), FColors.DeletedFont);
      ResolveStyleColor(LFocusStyle.BorderColor, ThemeColorOr('grid.focus.border', $666666), FColors.FocusRect);
      ResolveStyleColor(LItemStyle.Fg, ThemeColorOr('grid.cell.fg', $CCCCCC), FColors.FontColor);
      ResolveStyleColor(LLineStyle.BorderColor, ThemeColorOr('grid.line', $333333), FColors.GridLine);
      FGridLineWidth := 1.0;
      if LLineStyle.BorderWidth > 0 then
        FGridLineWidth := LLineStyle.BorderWidth;
      ResolveStyleColor(LHeaderStyle.Bg, ThemeColorOr('grid.header.bg', $333333), FColors.HeaderBg);
      ResolveStyleColor(LModifiedStyle.BorderColor, ThemeColorOr('grid.indicator.modified', $0088FF), FColors.IndicatorModified);
      ResolveStyleColor(LInsertedStyle.Bg, ThemeColorOr('grid.row.inserted.bg', $224400), FColors.InsertedBg);
      ResolveStyleColor(LHeaderStyle.Fg, ThemeColorOr('grid.header.fg', $CCCCCC), FColors.HeaderFont);
      ResolveStyleColor(LHeaderStyle.BorderColor, ThemeColorOr('grid.header.line', $444444), FColors.HeaderLine);
      ResolveStyleColor(LModifiedStyle.Bg, ThemeColorOr('grid.cell.modified.bg', $002244), FColors.ModifiedBg);
      ResolveStyleColor(LNavBarStyle.Bg, ThemeColorOr('grid.navbar.bg', $2D2D2D), FColors.NavBarBg);
      ResolveStyleColor(LNavBarStyle.BorderColor, ThemeColorOr('grid.navbar.border', $444444), FColors.NavBarBorder);
      ResolveStyleColor(LNavBarStyle.Fg, ThemeColorOr('grid.navbar.fg', $AAAAAA), FColors.NavBarText);
      ResolveStyleColor(LNullStyle.Bg, ThemeColorOr('grid.cell.null.bg', $3333CC), FColors.NullBg);
      ResolveStyleColor(LNullStyle.Fg, ThemeColorOr('grid.cell.null.fg', $AAAAFF), FColors.NullFont);
      { 앱의 테마가 밝은데 그리드만 어두우면 앱의 흐린 글자색은 이 바탕에서 읽히지 않는다 }
      FColors.HintFont := if IsThemeStored then TColor($9A9A9A) else ThemeColorOr('text.secondary', $808080);
      ResolveStyleColor(LScrollStyle.Fg, ThemeColorOr('scrollbar.thumb', $555555), FColors.ScrollThumb);
      ResolveStyleColor(LScrollHoverStyle.Fg, ThemeColorOr('scrollbar.thumb.hover', $777777), FColors.ScrollThumbHover);
      ResolveStyleColor(LScrollStyle.Bg, ThemeColorOr('scrollbar.track', $383838), FColors.ScrollTrack);
      ResolveStyleColor(LItemSelectedStyle.Bg, ThemeColorOr('grid.row.selected.bg', $78502A), FColors.Selection);
      ResolveStyleColor(LItemSelectedStyle.Fg, ThemeColorOr('grid.row.selected.fg', $FFFFFF), FColors.SelectionFont);
    end;

    gtLight:
    begin
      ResolveStyleColor(LAltRowStyle.Bg, ThemeColorOr('grid.row.alt.bg', $F5F5F5), FColors.AltRow);
      ResolveStyleColor(LBodyStyle.Bg, ThemeColorOr('grid.bg', $FFFFFF), FColors.Background);
      ResolveStyleColor(LItemDisabledStyle.Fg, ThemeColorOr('grid.cell.deleted.fg', $AAAAAA), FColors.DeletedFont);
      ResolveStyleColor(LFocusStyle.BorderColor, ThemeColorOr('grid.focus.border', $999999), FColors.FocusRect);
      ResolveStyleColor(LItemStyle.Fg, ThemeColorOr('grid.cell.fg', $222222), FColors.FontColor);
      ResolveStyleColor(LLineStyle.BorderColor, ThemeColorOr('grid.line', $E0E0E0), FColors.GridLine);
      if LLineStyle.BorderWidth > 0 then
        FGridLineWidth := LLineStyle.BorderWidth;
      ResolveStyleColor(LHeaderStyle.Bg, ThemeColorOr('grid.header.bg', $F0F0F0), FColors.HeaderBg);
      ResolveStyleColor(LModifiedStyle.BorderColor, ThemeColorOr('grid.indicator.modified', $0066CC), FColors.IndicatorModified);
      ResolveStyleColor(LInsertedStyle.Bg, ThemeColorOr('grid.row.inserted.bg', $D0FFD0), FColors.InsertedBg);
      ResolveStyleColor(LHeaderStyle.Fg, ThemeColorOr('grid.header.fg', $222222), FColors.HeaderFont);
      ResolveStyleColor(LHeaderStyle.BorderColor, ThemeColorOr('grid.header.line', $CCCCCC), FColors.HeaderLine);
      ResolveStyleColor(LModifiedStyle.Bg, ThemeColorOr('grid.cell.modified.bg', $D0E8FF), FColors.ModifiedBg);
      ResolveStyleColor(LNavBarStyle.Bg, ThemeColorOr('grid.navbar.bg', $F0F0F0), FColors.NavBarBg);
      ResolveStyleColor(LNavBarStyle.BorderColor, ThemeColorOr('grid.navbar.border', $CCCCCC), FColors.NavBarBorder);
      ResolveStyleColor(LNavBarStyle.Fg, ThemeColorOr('grid.navbar.fg', $444444), FColors.NavBarText);
      ResolveStyleColor(LNullStyle.Bg, ThemeColorOr('grid.cell.null.bg', $8080FF), FColors.NullBg);
      ResolveStyleColor(LNullStyle.Fg, ThemeColorOr('grid.cell.null.fg', $0000CC), FColors.NullFont);
      FColors.HintFont := if IsThemeStored then TColor($6E6E6E) else ThemeColorOr('text.secondary', $6E6E6E);
      ResolveStyleColor(LScrollStyle.Fg, ThemeColorOr('scrollbar.thumb', $BBBBBB), FColors.ScrollThumb);
      ResolveStyleColor(LScrollHoverStyle.Fg, ThemeColorOr('scrollbar.thumb.hover', $999999), FColors.ScrollThumbHover);
      ResolveStyleColor(LScrollStyle.Bg, ThemeColorOr('scrollbar.track', $E0E0E0), FColors.ScrollTrack);
      ResolveStyleColor(LItemSelectedStyle.Bg, ThemeColorOr('grid.row.selected.bg', $F0DDC8), FColors.Selection);
      ResolveStyleColor(LItemSelectedStyle.Fg, ThemeColorOr('grid.row.selected.fg', $000000), FColors.SelectionFont);
    end;
  end;

  { 테마 계산 결과를 기준값으로 남긴다 — 다음 SetColors 가 '앱이 어느 멤버를 바꾸었나'
    를 이것과 비교해 판별한다. }
  FThemeColors := FColors;
  FThemeColorsKnown := True;

  { 앱이 일부러 지정한 멤버는 테마가 바뀌어도 유지한다 — FColors 를 통째로 덮어쓰면
    Colors 대입이 다음 테마 변경 때 조용히 사라진다. }
  for var I := 0 to GRID_COLOR_COUNT - 1 do
  begin
    if FHasColorOverride[I] then
    begin
      PGridColorArray(@FColors)^[I] := PGridColorArray(@FColorOverrides)^[I];
    end;
  end;
end;

procedure TCustomGrid.InsertRow(AIndex: Integer);
begin
  InsertRowAt(AIndex, -1);
end;

procedure TCustomGrid.InsertRowAt(AIndex, AViewIndex: Integer);
var
  LRow: TRowData;
  I: Integer;
begin
  DataChanged;

  if FDataMode <> gdmInternal then
    Exit;

  if AIndex < 0 then
    AIndex := 0;
  if AIndex > FRows.Count then
    AIndex := FRows.Count;

  { 편집 중 삽입은 데이터 인덱스를 시프트시켜 FEditDataRow 가 다른 행을 가리키게 된다 —
    커밋 전에 편집을 먼저 종료한다(DeleteRow 와 동일 패턴, H1 계열). }
  HideEditor(False);

  LRow := TRowData.Create;
  SetLength(LRow.Cells, FColumns.Count);
  FRows.Insert(AIndex, LRow);

  for I := 0 to FSortMap.Count - 1 do
  begin
    if FSortMap[I] >= AIndex then
      FSortMap[I] := FSortMap[I] + 1;
  end;
  AddToSortMap(AIndex, AViewIndex);

  { 머지 범위 조정 }
  for I := 0 to FMerges.Count - 1 do
  begin
    var LM := FMerges[I];
    if (AIndex >= LM.Row) and (AIndex < LM.Row + LM.RowSpan) then
    begin
      Inc(LM.RowSpan);
      FMerges[I] := LM;
    end
    else
    if AIndex <= LM.Row then
    begin
      Inc(LM.Row);
      FMerges[I] := LM;
    end;
  end;

  { ChangeTracker 키 시프트 — 미적용 시 삽입 이후 행들의 변경마커/저장이 잘못된 행을 가리킨다(H1). }
  if FChangeTracker <> nil then
    FChangeTracker.ShiftRows(AIndex, 1);

  { 주의: 표시 순서·추적기 키를 맞춘 <b>뒤에</b> 기록한다 — 스냅샷이 화면 위치와 추적 상태를
    읽는데, 그 전에 읽으면 밀려나기 전의 옛 행 상태를 담는다. }
  RecordRowInserted(AIndex);

  { 활성 필터 시 FFilteredMap 재구성(삽입 인덱스 이후 데이터 인덱스 시프트 + 신규 행 필터 판정).
    배치 중에는 EndUpdate 가 재구성. }
  if HasActiveFilters and (FUpdateCount = 0) then
    RebuildFilterMap;

  if FUpdateCount = 0 then
  begin
    if UseDisplayRows then
      RebuildRows;   { 표시 행 모드: FDisplayRows.DataRow 재계산(누락 시 삽입 후 모든 셀 한 칸 밀림) }
    UpdateScrollBars;
    Invalidate;
  end;
end;

function TCustomGrid.FindSortKeyIndex(AColIndex: Integer): Integer;
begin
  for var I := 0 to FSortKeys.Count - 1 do
  begin
    if FSortKeys[I].ColIndex = AColIndex then
      Exit(I);
  end;
  Result := -1;
end;

function TCustomGrid.FindInsertCol(AX: Integer): Integer;
var
  LX: Integer;
begin
  LX := IndicatorOffset - FScrollLeft;
  for var I := 0 to FColumns.Count - 1 do
  begin
    if not FColumns[I].Visible then
      Continue;

    if AX < LX + Sc96(FColumns[I].Width) div 2 then
      Exit(I);

    LX := LX + Sc96(FColumns[I].Width);
  end;
  Result := FColumns.Count;
end;

function TCustomGrid.IsFixedCol(AColIndex: Integer): Boolean;
var
  I, LCount: Integer;
begin
  Result := False;
  if FFixedCols = 0 then
    Exit;

  LCount := 0;
  for I := 0 to FColumns.Count - 1 do
  begin
    if FColumns[I].Visible then
    begin
      Inc(LCount);
      if I = AColIndex then
        Exit(LCount <= FFixedCols);
    end;
  end;
end;

function TCustomGrid.FixedRightStartIndex: Integer;
var
  I, LCount, LVisible: Integer;
begin
  { PERF: paint 프레임 캐시 — 프레임 내 불변 }
  if FPaintCacheValid then
    Exit(FCachedFixedRightStart);

  { FColumns.Count = "우측 고정 없음" — 이 값보다 작은 인덱스만 고정 대상이 된다. }
  Result := FColumns.Count;
  if FFixedColsRight <= 0 then
    Exit;

  { 주의: 좌우 고정의 합이 보이는 컬럼을 다 먹으면 스크롤할 것이 남지 않는다.
    그 경우 우측 고정을 포기한다 — 좌측이 먼저 선언된 의도다. }
  LVisible := 0;
  for I := 0 to FColumns.Count - 1 do
  begin
    if FColumns[I].Visible then
      Inc(LVisible);
  end;

  if FFixedCols + FFixedColsRight >= LVisible then
    Exit;

  LCount := 0;
  for I := FColumns.Count - 1 downto 0 do
  begin
    if not FColumns[I].Visible then
      Continue;

    Inc(LCount);
    Result := I;

    if LCount >= FFixedColsRight then
      Break;
  end;
end;

function TCustomGrid.FixedColsRightWidth: Integer;
begin
  { PERF: paint 프레임 캐시 — 프레임 내 불변 }
  if FPaintCacheValid then
    Exit(FCachedFixedRightWidth);

  { 좌측과 같은 이유로 슬롯에서 뽑는다. }
  Result := 0;

  for var LSlot in CellSlots do
  begin
    if (LSlot.Fixed = gfkRight) and (LSlot.X + LSlot.Width > Result) then
    begin
      Result := LSlot.X + LSlot.Width;
    end;
  end;
end;

procedure TCustomGrid.SetFixedCols(AValue: Integer);
begin
  if FFixedCols = AValue then
  begin
    Exit;
  end;

  FFixedCols := AValue;
  FPaintCacheValid := False;
  InvalidateCellSlots;
  Invalidate;
end;

procedure TCustomGrid.SetFixedRows(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FFixedRows = AValue then
  begin
    Exit;
  end;

  FFixedRows := AValue;
  FPaintCacheValid := False;

  { 고정 행 수 아래로 내려가 있던 TopRow 를 끌어올리고 보이는 행 수를 다시 센다. }
  if HandleAllocated then
  begin
    SetTopRow(FTopRow);
    UpdateMetrics;
  end;

  Invalidate;
end;

procedure TCustomGrid.SetFixedColsRight(AValue: Integer);
begin
  if FFixedColsRight = AValue then
  begin
    Exit;
  end;

  FFixedColsRight := AValue;
  FPaintCacheValid := False;
  InvalidateCellSlots;
  Invalidate;
end;

procedure TCustomGrid.BuildCellSlots(var ASlots: TArray<TGridCellSlot>);
begin
  ASlots := nil;

  var LFixedRightStart := FixedRightStartIndex;
  var LVisCount := 0;

  { 패스별 기준점부터의 오프셋을 각각 누적한다. }
  var LScrollX := 0;
  var LLeftX := 0;
  var LRightX := 0;

  for var I := 0 to FColumns.Count - 1 do
  begin
    if not FColumns[I].Visible then
    begin
      Continue;
    end;

    Inc(LVisCount);

    var LSlot := Default(TGridCellSlot);
    LSlot.Col := I;
    LSlot.Line := 0;
    LSlot.LineSpan := 1;
    LSlot.Width := Sc96(FColumns[I].Width);

    if LVisCount <= FFixedCols then
    begin
      LSlot.Fixed := gfkLeft;
      LSlot.X := LLeftX;
      LLeftX := LLeftX + LSlot.Width;
    end
    else
    if I >= LFixedRightStart then
    begin
      LSlot.Fixed := gfkRight;
      LSlot.X := LRightX;
      LRightX := LRightX + LSlot.Width;
    end
    else
    begin
      LSlot.Fixed := gfkNone;
      LSlot.X := LScrollX;
      LScrollX := LScrollX + LSlot.Width;
    end;

    ASlots := ASlots + [LSlot];
  end;

  { 주의: 스크롤 영역 오프셋은 <b>좌측 고정 폭을 포함</b>해야 한다 — LX 를
    IndicatorOffset - FScrollLeft 에서 시작해 고정 컬럼 폭까지 더해 나간 누적과 같다. 빠뜨리면 좌측 고정이 있을 때 가운데 컬럼이
    통째로 왼쪽으로 밀린다. }
  for var I := 0 to High(ASlots) do
  begin
    if ASlots[I].Fixed = gfkNone then
    begin
      ASlots[I].X := ASlots[I].X + LLeftX;
    end;
  end;
end;

procedure TCustomGrid.InvalidateCellSlots;
begin
  { 주의: 한쪽만 비우면 갈라진다 — 디테일 컬럼도 같은 사건(컬럼 변경·DPI·고정)에 영향을 받는다. }
  FCellSlotsValid := False;
  FDetailSlotsValid := False;
end;

function TCustomGrid.CellSlots: TArray<TGridCellSlot>;
begin
  { 주의: 배율이 바뀌는 길(모니터 이동·시스템 배율 변경)이 여럿이고 전부가 무효화를 부르지는 않는다 —
    읽는 자리에서 배율을 대조해, 달라졌으면 디테일 쪽까지 함께 버린다. }
  if FCellSlotsPPI <> FCurrentPPI then
  begin
    InvalidateCellSlots;
    FCellSlotsPPI := FCurrentPPI;
  end;

  if not FCellSlotsValid then
  begin
    BuildCellSlots(FCellSlots);
    FCellSlotsValid := True;
  end;

  Result := FCellSlots;
end;

procedure TCustomGrid.SetRowCtxLine(var ACtx: TRowPaintCtx; ARowY, ARowHeight: Integer;
  const ASlot: TGridCellSlot; AMultiLine: Boolean);
begin
  if not AMultiLine then
  begin
    ACtx.Y := ARowY;
    ACtx.Height := ARowHeight;

    Exit;
  end;

  var LTop: Integer;
  var LH: Integer;
  LineBounds(ARowHeight, ASlot.Line, ASlot.LineSpan, LTop, LH);

  ACtx.Y := ARowY + LTop;
  ACtx.Height := LH;
end;

procedure TCustomGrid.LineBounds(ARowHeight, ALine, ASpan: Integer;
  out AOffset, AHeight: Integer);
begin
  var LLines := RowLineCount;

  if LLines <= 1 then
  begin
    AOffset := 0;
    AHeight := ARowHeight;

    Exit;
  end;

  { 균등 분할. 나머지를 버리지 않도록 경계마다 비례식을 다시 쓴다 — div 로 줄 높이를
    구해 곱하면 마지막 줄 아래에 자투리가 남는다. }
  var LStart := EnsureRange(ALine, 0, LLines);
  var LEnd := EnsureRange(ALine + ASpan, LStart, LLines);

  AOffset := MulDiv(ARowHeight, LStart, LLines);
  AHeight := MulDiv(ARowHeight, LEnd, LLines) - AOffset;

  if AHeight < 1 then
  begin
    AHeight := 1;
  end;
end;

function TCustomGrid.LineAtOffset(ARowHeight, AOffset: Integer): Integer;
begin
  var LLines := RowLineCount;

  if (LLines <= 1) or (ARowHeight <= 0) then
  begin
    Exit(0);
  end;

  { LineBounds 의 역이다 — 줄마다 경계를 훑어 찾는다. 규칙을 나눠 갖지 않으려는 것이다. }
  for var I := 0 to LLines - 1 do
  begin
    var LTop: Integer;
    var LH: Integer;
    LineBounds(ARowHeight, I, 1, LTop, LH);

    if AOffset < LTop + LH then
    begin
      Exit(I);
    end;
  end;

  Result := LLines - 1;
end;

function TCustomGrid.RowLineCount: Integer;
begin
  Result := 1;
end;

function TCustomGrid.HeaderTotalHeight: Integer;
begin
  Result := Sc96(FHeaderHeight);
end;

function TCustomGrid.ColumnHeaderTop(ACol, ABandTop, AColTop: Integer): Integer;
begin
  { 묶음이 없는 컬럼은 묶음 줄까지 합친 한 칸이다 — 제목이 세로 가운데에 오고 세로선이 끝까지 간다. }
  if (ABandTop < AColTop) and (FColumns[ACol].HeaderGroup = '') then
  begin
    Exit(ABandTop);
  end;

  Result := AColTop;
end;

function TCustomGrid.ColumnHeaderBottom(ACol, AColTop, AColBot: Integer): Integer;
begin
  { 평면 그리드는 컬럼 헤더가 한 줄뿐이라 헤더 바닥까지 쓴다. }
  Result := AColBot;
end;

function TCustomGrid.IsBandAreaPos(AX, AY: Integer): Boolean;
begin
  Result := False;

  var LBandsH := HeaderBandsHeight;
  if LBandsH <= 0 then
  begin
    Exit;
  end;

  var LTop := GetExtraTopHeight;
  if (AY < LTop) or (AY >= LTop + LBandsH) then
  begin
    Exit;
  end;

  { 헤더가 밴드 영역까지 올라온 컬럼(밴드 없는 컬럼)은 그 자리가 실제로 컬럼 헤더다. }
  var LCol := ColAtX(AX);
  if (LCol >= 0) and (ColumnHeaderTop(LCol, LTop, LTop + LBandsH) <= AY) then
  begin
    Exit;
  end;

  Result := True;
end;

function TCustomGrid.HeaderBandsHeight: Integer;
begin
  { 평면 그리드의 밴드는 HeaderGroup 한 줄뿐이고, 헤더 높이 <b>안에서</b> 절반을 쓴다
    (기존 동작 유지 — 헤더가 높아지지 않는다). }
  if HasHeaderGroups then
  begin
    Result := Sc96(FHeaderHeight) div 2;
  end
  else
  begin
    Result := 0;
  end;
end;

procedure TCustomGrid.PaintHeaderBandArea(ATop, ABottom: Integer;
  AKind: TGridFixedKind; ABaseX, AClipLeft, AClipRight: Integer);

  { 묶음 하나 — 제목 칸과 그 아래 가로선. 묶음 없는 열은 헤더 전체 높이를 쓰므로(ColumnHeaderTop) 선이 없다. }
  procedure PaintGroup(const AGroup: string; ALeft, ARight: Integer);
  begin
    if (AGroup = '') or (ARight <= AClipLeft) or (ALeft >= AClipRight) then
    begin
      Exit;
    end;

    D2D.FillRect(Rect(ALeft, ATop, ARight, ABottom), FColors.HeaderBg);
    D2D.DrawTextRect(Rect(ALeft + Sc96(PAD_SM_96), ATop, ARight - Sc96(PAD_SM_96), ABottom), AGroup, taCenter,
      FColors.HeaderFont);
    D2D.DrawHLine(ALeft, ARight, ABottom - 1, FColors.HeaderLine);

    if goGridLines in FOptions then
    begin
      D2D.DrawVLine(ARight - 1, ATop, ABottom, FColors.HeaderLine);
    end;
  end;

begin
  if not HasHeaderGroups then
  begin
    Exit;
  end;

  var LSlots := CellSlots;
  var LGroupStartX := ABaseX;
  var LCurGroup := '';
  var LX := ABaseX;
  var LStarted := False;

  for var S := 0 to High(LSlots) do
  begin
    if LSlots[S].Fixed <> AKind then
    begin
      Continue;
    end;

    LX := ABaseX + LSlots[S].X;
    var LGroup := FColumns[LSlots[S].Col].HeaderGroup;

    if not LStarted then
    begin
      LGroupStartX := LX;
      LCurGroup := LGroup;
      LStarted := True;
    end
    else
    if LGroup <> LCurGroup then
    begin
      { 그룹이 바뀌는 지점에서 앞 그룹을 그린다. }
      PaintGroup(LCurGroup, LGroupStartX, LX);
      LGroupStartX := LX;
      LCurGroup := LGroup;
    end;

    LX := LX + LSlots[S].Width;
  end;

  { 마지막 그룹 }
  PaintGroup(LCurGroup, LGroupStartX, LX);
end;

procedure TCustomGrid.BuildDetailCellSlots(var ASlots: TArray<TGridCellSlot>);
begin
  ASlots := nil;

  var LX := MulDiv(FDetailIndent, FCurrentPPI, 96);

  for var I := 0 to FDetailColumns.Count - 1 do
  begin
    if not FDetailColumns[I].Visible then
    begin
      Continue;
    end;

    var LSlot := Default(TGridCellSlot);
    LSlot.Col := I;
    LSlot.Line := 0;
    LSlot.LineSpan := 1;
    LSlot.X := LX;
    LSlot.Width := Sc96(FDetailColumns[I].Width);
    LSlot.Fixed := gfkNone;

    ASlots := ASlots + [LSlot];
    LX := LX + LSlot.Width;
  end;
end;

function TCustomGrid.DetailCellSlots: TArray<TGridCellSlot>;
begin
  if FCellSlotsPPI <> FCurrentPPI then
  begin
    InvalidateCellSlots;
    FCellSlotsPPI := FCurrentPPI;
  end;

  if not FDetailSlotsValid then
  begin
    BuildDetailCellSlots(FDetailSlots);
    FDetailSlotsValid := True;
  end;

  Result := FDetailSlots;
end;

function TCustomGrid.SlotsForRow(AVisualRow: Integer): TArray<TGridCellSlot>;
begin
  if IsDetailRow(AVisualRow) then
  begin
    Exit(DetailCellSlots);
  end;

  Result := CellSlots;
end;

function TCustomGrid.SlotOfColumnInRow(ACol, AVisualRow: Integer;
  out ASlot: TGridCellSlot): Boolean;
begin
  Result := False;

  for var LSlot in SlotsForRow(AVisualRow) do
  begin
    if LSlot.Col = ACol then
    begin
      ASlot := LSlot;

      Exit(True);
    end;
  end;
end;

function TCustomGrid.SlotOfColumn(ACol: Integer; out ASlot: TGridCellSlot): Boolean;
begin
  Result := False;

  var LSlots := CellSlots;
  for var S := 0 to High(LSlots) do
  begin
    if LSlots[S].Col = ACol then
    begin
      ASlot := LSlots[S];

      Exit(True);
    end;
  end;
end;

function TCustomGrid.HasFixedSlots(AKind: TGridFixedKind): Boolean;
begin
  for var LSlot in CellSlots do
  begin
    if LSlot.Fixed = AKind then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function TCustomGrid.HeaderColAtPos(AX, AY: Integer): Integer;
begin
  Result := -1;

  var LTop := GetExtraTopHeight;
  var LBot := LTop + HeaderTotalHeight;

  if (AY < LTop) or (AY >= LBot) then
  begin
    Exit;
  end;

  var LColTop := LTop + HeaderBandsHeight;

  for var LSlot in CellSlots do
  begin
    var LX := SlotScreenX(LSlot);

    if (AX < LX) or (AX >= LX + LSlot.Width) then
    begin
      Continue;
    end;

    var LCTop := ColumnHeaderTop(LSlot.Col, LTop, LColTop);
    var LCBot := ColumnHeaderBottom(LSlot.Col, LCTop, LBot);

    if (AY >= LCTop) and (AY < LCBot) then
    begin
      Exit(LSlot.Col);
    end;
  end;
end;

function TCustomGrid.HeaderColRect(ACol: Integer): TRect;
begin
  Result := TRect.Empty;

  var LSlot: TGridCellSlot;

  if not SlotOfColumn(ACol, LSlot) then
  begin
    Exit;
  end;

  var LTop := GetExtraTopHeight;
  var LBot := LTop + HeaderTotalHeight;
  var LColTop := ColumnHeaderTop(ACol, LTop, LTop + HeaderBandsHeight);
  var LColBot := ColumnHeaderBottom(ACol, LColTop, LBot);
  var LX := SlotScreenX(LSlot);

  Result := Rect(LX, LColTop, LX + LSlot.Width, LColBot);
end;

function TCustomGrid.SlotScreenX(const ASlot: TGridCellSlot): Integer;
begin
  { 패스 기준점 + 슬롯 오프셋. 스크롤은 가운데 영역에만 적용된다. }
  case ASlot.Fixed of
    gfkLeft:
      Result := IndicatorOffset + ASlot.X;

    gfkRight:
      Result := DataRight - FixedColsRightWidth + ASlot.X;
  else
    Result := IndicatorOffset - FScrollLeft + ASlot.X;
  end;
end;

function TCustomGrid.FixedColsWidth: Integer;
begin
  { PERF: paint 프레임 캐시 — 프레임 내 불변 }
  if FPaintCacheValid then
    Exit(FCachedFixedColsWidth);

  { 주의: 슬롯에서 뽑는다. "앞에서 FFixedCols 개"라는 컬럼 개수 규칙으로 따로 세면,
    파생 그리드가 다른 규칙으로 고정을 정할 때(밴드 단위 고정) 이 폭만 다른 규칙을
    따라 화면이 어긋난다. 배치를 아는 것은 슬롯 하나뿐이다. }
  Result := 0;

  for var LSlot in CellSlots do
  begin
    if (LSlot.Fixed = gfkLeft) and (LSlot.X + LSlot.Width > Result) then
    begin
      Result := LSlot.X + LSlot.Width;
    end;
  end;
end;

function TCustomGrid.FooterAreaHeight: Integer;
begin
  if FShowFooter then
    Result := Sc96(FFooterHeight)
  else
    Result := 0;
end;

function TCustomGrid.HasHeaderGroups: Boolean;
begin
  for var I := 0 to FColumns.Count - 1 do
  begin
    if FColumns[I].HeaderGroup <> '' then
      Exit(True);
  end;

  Result := False;
end;

function TCustomGrid.IndicatorOffset: Integer;
begin
  { PERF: paint 프레임 캐시 — 프레임 내 불변 }
  if FPaintCacheValid then
    Exit(FCachedIndicatorOffset);

  if goIndicator in FOptions then
    Result := Sc96(FIndicator.Width)
  else
    Result := 0;
end;

procedure TCustomGrid.MoveColumn(AFromIndex, AToIndex: Integer);
var
  LRow: TRowData;
  LTemp: string;
begin
  DataChanged;

  if AFromIndex = AToIndex then
    Exit;
  if (AFromIndex < 0) or (AFromIndex >= FColumns.Count) then
    Exit;
  if (AToIndex < 0) or (AToIndex >= FColumns.Count) then
    Exit;

  { 편집 중인 칸은 옛 열 번호를 쥐고 있다 — 받아들이고 닫은 뒤에 옮긴다. }
  if FEditing then
  begin
    HideEditor(True);
  end;

  { 행 데이터 이동 }
  if FDataMode = gdmInternal then
  begin
    for var I := 0 to FRows.Count - 1 do
    begin
      LRow := TRowData(FRows[I]);

      { 주의: 칸 배열이 열 수보다 짧을 수 있다(열을 늘린 뒤 아직 값을 넣지 않은 행). 그대로 두면 그 행은 옮기지 않고
        지나가, 끝에 더한 열을 가운데로 끼울 때 값이 옆 열에 남는다. 열 수에 맞춰 놓고 옮긴다. }
      if Length(LRow.Cells) < FColumns.Count then
      begin
        SetLength(LRow.Cells, FColumns.Count);
      end;

      if Length(LRow.Cells) > Max(AFromIndex, AToIndex) then
      begin
        LTemp := LRow.Cells[AFromIndex];
        if AFromIndex < AToIndex then
        begin
          for var J := AFromIndex to AToIndex - 1 do
            LRow.Cells[J] := LRow.Cells[J + 1];
        end
        else
        begin
          for var J := AFromIndex downto AToIndex + 1 do
            LRow.Cells[J] := LRow.Cells[J - 1];
        end;
        LRow.Cells[AToIndex] := LTemp;
      end;

      { 칸마다 딸린 서식과 바이너리도 같은 자리로 옮긴다 — 값만 옮기면 서식이 옆 열에 남는다. }
      if Length(LRow.Styles) > Max(AFromIndex, AToIndex) then
      begin
        var LStyle := LRow.Styles[AFromIndex];
        if AFromIndex < AToIndex then
        begin
          for var J := AFromIndex to AToIndex - 1 do
            LRow.Styles[J] := LRow.Styles[J + 1];
        end
        else
        begin
          for var J := AFromIndex downto AToIndex + 1 do
            LRow.Styles[J] := LRow.Styles[J - 1];
        end;
        LRow.Styles[AToIndex] := LStyle;
      end
      else
      if Length(LRow.Styles) > Min(AFromIndex, AToIndex) then
      begin
        { 서식 배열이 옮기는 구간보다 짧다 — 열 수만큼 늘린 뒤 같은 규칙으로 옮긴다. }
        var LOldLen := Length(LRow.Styles);
        SetLength(LRow.Styles, FColumns.Count);
        for var J := LOldLen to High(LRow.Styles) do
          LRow.Styles[J].Clear;

        var LStyle := LRow.Styles[AFromIndex];
        if AFromIndex < AToIndex then
        begin
          for var J := AFromIndex to AToIndex - 1 do
            LRow.Styles[J] := LRow.Styles[J + 1];
        end
        else
        begin
          for var J := AFromIndex downto AToIndex + 1 do
            LRow.Styles[J] := LRow.Styles[J - 1];
        end;
        LRow.Styles[AToIndex] := LStyle;
      end;

      if Length(LRow.Blobs) > 0 then
      begin
        if Length(LRow.Blobs) < FColumns.Count then
          SetLength(LRow.Blobs, FColumns.Count);

        var LBlob := LRow.Blobs[AFromIndex];
        if AFromIndex < AToIndex then
        begin
          for var J := AFromIndex to AToIndex - 1 do
            LRow.Blobs[J] := LRow.Blobs[J + 1];
        end
        else
        begin
          for var J := AFromIndex downto AToIndex + 1 do
            LRow.Blobs[J] := LRow.Blobs[J - 1];
        end;
        LRow.Blobs[AToIndex] := LBlob;
      end;
    end;
  end
  else
  if FCellBlobs.Count > 0 then
  begin
    { 가상 모드의 바이너리는 (열, 행) 열쇠의 사전에 있다 — 열 번호를 따라 열쇠를 다시 짠다. }
    var LBlobPairs := FCellBlobs.ToArray;
    FCellBlobs.Clear;
    for var LPair in LBlobPairs do
    begin
      var LCoord := TCellCoord.FromKey(LPair.Key);
      LCoord.Col := MovedColumnIndex(LCoord.Col, AFromIndex, AToIndex);
      FCellBlobs.AddOrSetValue(LCoord.ToKey, LPair.Value);
    end;
  end;

  { 주의: <b>열 번호로 묶인 것은 전부 따라 옮긴다.</b> 하나라도 빠뜨리면 그것은 옛 자리에 들어온
    <b>다른 열</b>을 가리킨다 — 「고친 셀」 표시가 옆 열에 붙고, 저장할 변경이 엉뚱한 컬럼으로 나가고,
    필터와 그룹이 다른 열의 값으로 계산된다. 화면은 멀쩡해 보여서 데이터가 틀어진 뒤에야 드러난다. }

  { 정렬 }
  for var K := 0 to FSortKeys.Count - 1 do
  begin
    var LKey := FSortKeys[K];
    LKey.ColIndex := MovedColumnIndex(LKey.ColIndex, AFromIndex, AToIndex);
    FSortKeys[K] := LKey;
  end;

  { 변경 추적(편집을 켠 적이 있을 때만 있다)·실행 취소 }
  if Assigned(FChangeTracker) then
  begin
    FChangeTracker.MoveColumn(AFromIndex, AToIndex);
  end;

  FUndo.MoveColumn(AFromIndex, AToIndex);

  { 값 목록 필터 — 열쇠가 열 번호라 사전을 다시 짠다. 필터 객체는 그대로 옮긴다. }
  if FFilters.Count > 0 then
  begin
    var LFilterPairs := FFilters.ToArray;
    for var LPair in LFilterPairs do
    begin
      FFilters.ExtractPair(LPair.Key);
    end;

    for var LPair in LFilterPairs do
    begin
      LPair.Value.ColIndex := MovedColumnIndex(LPair.Key, AFromIndex, AToIndex);
      FFilters.Add(LPair.Value.ColIndex, LPair.Value);
    end;
  end;

  { 조건식 필터 }
  if FFilterExprs.Count > 0 then
  begin
    var LExprPairs := FFilterExprs.ToArray;
    FFilterExprs.Clear;
    for var LPair in LExprPairs do
    begin
      FFilterExprs.AddOrSetValue(MovedColumnIndex(LPair.Key, AFromIndex, AToIndex), LPair.Value);
    end;
  end;

  if FFilterEditCol >= 0 then
  begin
    FFilterEditCol := MovedColumnIndex(FFilterEditCol, AFromIndex, AToIndex);
  end;

  { 필터 빌더의 조건 트리 }
  if Assigned(FFilterTree) then
  begin
    FFilterTree.MoveColumn(AFromIndex, AToIndex);
  end;

  { 조건부 서식 — 규칙이 검사하는 열 번호도 따라간다(그대로 두면 다른 열을 검사해 칠한다). }
  if Assigned(FStyleRules) then
  begin
    for var LRuleIndex := 0 to FStyleRules.Count - 1 do
    begin
      FStyleRules[LRuleIndex].TestColumn :=
        MovedColumnIndex(FStyleRules[LRuleIndex].TestColumn, AFromIndex, AToIndex);
    end;
  end;

  { 그룹 기준 }
  for var K := 0 to FGroupColumns.Count - 1 do
  begin
    FGroupColumns[K] := MovedColumnIndex(FGroupColumns[K], AFromIndex, AToIndex);
  end;

  { 병합 — 한 열짜리는 따라 옮긴다. 여러 열에 걸친 병합은 옮긴 구간과 겹치면 더는 한 덩어리가 아니므로 푼다. }
  var LLow := Min(AFromIndex, AToIndex);
  var LHigh := Max(AFromIndex, AToIndex);
  for var K := FMerges.Count - 1 downto 0 do
  begin
    var LMerge := FMerges[K];
    if LMerge.ColSpan <= 1 then
    begin
      LMerge.Col := MovedColumnIndex(LMerge.Col, AFromIndex, AToIndex);
      FMerges[K] := LMerge;
    end
    else
    if (LMerge.Col <= LHigh) and (LMerge.Col + LMerge.ColSpan - 1 >= LLow) then
    begin
      FMerges.Delete(K);
    end;
  end;

  { 포커스는 같은 데이터를 따라간다. 범위 선택은 열이 섞여 뜻을 잃으므로 지운다. }
  FCol := MovedColumnIndex(FCol, AFromIndex, AToIndex);
  FSelAnchorCol := MovedColumnIndex(FSelAnchorCol, AFromIndex, AToIndex);
  FSelection.Clear;

  { 체크의 키 열을 가리키는 번호도 같은 데이터를 따라간다. }
  for var I := 0 to FColumns.Count - 1 do
  begin
    if FColumns[I].FCheckKeyColumn >= 0 then
    begin
      FColumns[I].FCheckKeyColumn := MovedColumnIndex(FColumns[I].FCheckKeyColumn, AFromIndex, AToIndex);
    end;
  end;

  { 열 번호를 열쇠로 쓰는 캐시 }
  FFooterCache.Clear;
  FHeaderCheckCache.Clear;
  FGroupAggCache.Clear;
  FGroupAggPlain.Clear;

  { 컬럼 컬렉션에서 이동 }
  FMovingColumn := True;
  try
    FColumns[AFromIndex].Index := AToIndex;
  finally
    FMovingColumn := False;
  end;

  Invalidate;
end;

function TCustomGrid.PasteFromClipboard: Integer;
begin
  Result := if goReadOnly in FOptions then 0 else PasteText(Clipboard.AsText);
end;

function TCustomGrid.PasteText(const AText: string; AAsk: Boolean): Integer;
var
  LRefused: TArray<TGridRefusedCell>;
  LStopped: Boolean;

  procedure Refuse(const AWrite: TGridCellWrite; const AReason: string);
  begin
    var LCell: TGridRefusedCell;
    LCell.Col := AWrite.Col;
    LCell.DataRow := AWrite.DataRow;
    LCell.ViewRow := AWrite.ViewRow;
    LCell.Text := AWrite.Text;
    LCell.Reason := AReason;
    LRefused := LRefused + [LCell];
  end;

  { 줄마다 대상 행 하나 — 시작 열부터 화면 차례로 }
  function CellWrites(ATargets, AViewRows, AVisCols: TList<Integer>; AStartColPos: Integer;
    const ALines: TArray<TArray<string>>): TArray<TGridCellWrite>;
  begin
    Result := nil;
    var LCount := 0;
    for var I := 0 to High(ALines) do
    begin
      for var J := 0 to Min(High(ALines[I]), AVisCols.Count - 1 - AStartColPos) do
      begin
        if LCount = Length(Result) then
        begin
          SetLength(Result, Max(16, LCount * 2));
        end;

        Result[LCount].Col := AVisCols[AStartColPos + J];
        Result[LCount].DataRow := ATargets[I];
        Result[LCount].ViewRow := AViewRows[I];
        Result[LCount].Text := ALines[I][J];
        Result[LCount].Value := PastedToStored(Result[LCount].Col, ALines[I][J]);
        Inc(LCount);
      end;
    end;

    SetLength(Result, LCount);
  end;

begin
  Result := 0;
  LRefused := nil;
  LStopped := False;
  var LDropped := 0;

  if goReadOnly in FOptions then
  begin
    Exit;
  end;

  if AText = '' then
  begin
    Exit;
  end;

  { 편집 중이면 먼저 확정한다 — 그러지 않으면 붙여넣은 값을 에디터가 도로 덮어쓴다. }
  if FEditing then
  begin
    HideEditor(True);
    if FEditing then
    begin
      Exit;   { 검증 거부 — 편집기가 남아 있으면 붙여넣지 않는다 }
    end;
  end;

  { 주의: 줄·탭으로 그냥 자르지 않는다 — 엑셀은 줄바꿈·탭이 든 셀을 큰따옴표로 감싸 내보내므로,
    그렇게 자르면 여러 줄 셀 하나가 여러 행으로 흩어지고 따옴표가 값에 남는다. }
  var LLines := TCsv.ReadAll(AText, TCsvOptions.Tsv);

  { 줄 끝의 빈 줄은 버린다 — 엑셀은 범위 끝에 개행을 하나 더 붙인다. }
  var LLineCount := Length(LLines);
  while (LLineCount > 0) and (Length(LLines[LLineCount - 1]) <= 1) and
        ((Length(LLines[LLineCount - 1]) = 0) or (LLines[LLineCount - 1][0] = '')) do
  begin
    Dec(LLineCount);
  end;

  if LLineCount = 0 then
  begin
    Exit;
  end;

  { 붙여넣기 전체가 실행취소 한 번이다 — 셀 하나씩 되돌리게 두면 쓸 수 없다. 늘린 행도 함께 묶인다. }
  BeginUndoBatch;
  try

    { 붙여넣기 시작 위치 — 현재 셀. 보이는 컬럼만 화면 차례로 채운다(숨긴 컬럼을 건너뛴다). }
    var LVisCols := TList<Integer>.Create;
    try
      LVisCols.AddRange(ColumnsInScreenOrder);

      var LStartColPos := LVisCols.IndexOf(FCol);
      if LStartColPos < 0 then
      begin
        LStartColPos := 0;
      end;

      { 이 그리드에서 행 단위로 복사하면 첫 줄이 컬럼 제목이다 — 그것을 데이터로 붙이지 않는다. }
      var LFirstLine := 0;
      if Length(LLines[0]) = LVisCols.Count then
      begin
        var LIsHeader := LVisCols.Count > 0;
        for var LC := 0 to LVisCols.Count - 1 do
        begin
          if LLines[0][LC] <> FColumns[LVisCols[LC]].Title then
          begin
            LIsHeader := False;

            Break;
          end;
        end;

        if LIsHeader then
        begin
          LFirstLine := 1;
        end;
      end;

      var LWanted := LLineCount - LFirstLine;
      if LWanted <= 0 then
      begin
        Exit;
      end;

      { 주의: 쓸 <b>데이터 행</b>을 쓰기 전에 모두 정한다. 쓰는 도중에는 행의 화면 자리가 움직인다 — 그룹 열을 바꾸면
        그 자리에서 다시 정렬되고, 행을 늘리면 필터·정렬이 다시 돈다. 줄마다 화면 행을 다시 읽으면 남의 행에 쓰거나
        방금 붙인 행이 걸러져 나머지 줄이 버려진다. 그룹 머리글·디테일 행은 줄을 쓰지 않고 건너뛰고, 「새 항목」 행은
        데이터의 끝으로 본다. }
      var LTargets := TList<Integer>.Create;
      var LViewRows := TList<Integer>.Create;
      try
        var LRowCount := GetRowCount;
        var LView := FRow;
        while (LTargets.Count < LWanted) and (LView >= 0) and (LView < LRowCount) do
        begin
          if IsNewItemRow(LView) then
          begin
            Break;
          end;

          var LDataRow := MapRow(LView);
          if LDataRow >= 0 then
          begin
            LTargets.Add(LDataRow);
            LViewRows.Add(LView);
          end;

          Inc(LView);
        end;

        { 이미 있는 레코드 아래의 새 행에는 이어 쓰지 않는다 — 값을 넣으면 앞의 레코드가 말없이 저장되고 새 레코드가 생긴다. }
        if (LTargets.Count > 1) and IsAppendRow(LTargets.Last) then
        begin
          LTargets.Delete(LTargets.Count - 1);
        end;

        var LMissing := LWanted - LTargets.Count;
        var LWrites: TArray<TGridCellWrite> := nil;

        if SavesRecords then
        begin
          if (LMissing > 0) and Assigned(FOnPasteOverflow) then
          begin
            var LIgnored := False;
            FOnPasteOverflow(Self, LMissing, LIgnored);
          end;

          LWrites := CellWrites(LTargets, LViewRows, LVisCols, LStartColPos, Copy(LLines, LFirstLine, LTargets.Count));
          if WroteRows(LWrites, LRefused, LMissing, AAsk, Result) then
          begin
            LRefused := nil;   { 저장하기 전에 알렸다 }

            Exit;
          end;

          { 알릴 처리기가 없으면 끝에 함께 알린다 }
          LDropped := if Assigned(FOnPasteOverflow) then 0 else LMissing;
          LMissing := 0;
        end;

        BeginUpdate;
        try
          if LMissing > 0 then
          begin
            { 주의: 조용히 자르지 않는다 — 100줄을 붙여도 20줄만 들어간 것을 사용자가 알 방법이 없다. 한 번 물어보고,
              앱이 원하면 행을 만들어 마저 붙인다. }
            var LAddRows := False;
            if Assigned(FOnPasteOverflow) then
            begin
              FOnPasteOverflow(Self, LMissing, LAddRows);
            end
            else
            begin
              TLog.Instance.Warn(SRes(@SGridPasteOverflowDroppedFormat, [LMissing]), 'Grid');
            end;

            { 행을 만들 수 없는 모드면 앱이 원해도 늘릴 수 없다. }
            if LAddRows and (FDataMode = gdmInternal) then
            begin
              { 주의: 변경 추적 중이면 늘린 행을 「삽입된 행」으로 남긴다 — AddRow 로 늘리면 화면에는 보이는데
                저장할 때 INSERT 가 빠진다(AddEditableRow 가 가른다). }
              for var K := 1 to LMissing do
              begin
                var LNewRow := AddEditableRow;
                if LNewRow < 0 then
                begin
                  Break;
                end;

                LTargets.Add(LNewRow);
                LViewRows.Add(LRowCount + K - 1);
              end;
            end;
          end;

          if not SavesRecords then
          begin
            LWrites := CellWrites(LTargets, LViewRows, LVisCols, LStartColPos, Copy(LLines, LFirstLine, LTargets.Count));
          end;

          for var LWrite in LWrites do
          begin
            { 받지 않는 값은 자르거나 바꾸지 않는다. 그 셀만 두고 나머지를 마저 붙인 뒤 한 번에 알린다. }
            var LReason: string;
            try
              if EditCellValue(LWrite.Col, LWrite.DataRow, LWrite.Value, LReason) then
              begin
                Inc(Result);
              end
              else
              if LReason <> '' then
              begin
                Refuse(LWrite, LReason);
              end;
            except
              on E: EConvertError do
              begin
                Refuse(LWrite, E.Message);
              end;

              on E: EAbort do
              begin
                if LRefused = nil then
                begin
                  raise;
                end;

                LStopped := True;

                Break;
              end;

              { 값의 잘못인지 알 수 없다(데이터셋이 앞 행을 저장하지 못했을 수도 있다) — 여기서 멈춘다 }
              on E: Exception do
              begin
                Refuse(LWrite, E.Message);
                E.Message := RefusedText(LRefused, True);

                raise;
              end;
            end;
          end;
        finally
          EndUpdate;
        end;
      finally
        LViewRows.Free;
        LTargets.Free;
      end;
    finally
      LVisCols.Free;
    end;
  finally
    EndUndoBatch;
  end;

  if Result > 0 then
  begin
    Invalidate;
  end;

  TLog.Instance.Debug(SRes(@SGridPasteCellsChangedFormat, [Result]), 'GRID');

  if (LRefused <> nil) or (LDropped > 0) then
  begin
    var LText := if LRefused <> nil then RefusedText(LRefused, LStopped) else '';
    if LDropped > 0 then
    begin
      LText := (if LText = '' then '' else LText + sLineBreak) +
        Format(SLangDef('grid.paste.dropped', '행이 모자라 %d줄은 붙여넣지 않았습니다.'), [LDropped]);
    end;

    raise EGridPasteRefused.Create(LText, LRefused, Result, LDropped);
  end;
end;

function TCustomGrid.CellTransferText(ACol, ADataRow: Integer): string;
begin
  Result := GetCell(ACol, ADataRow);
  if Result = NullMarker then
  begin
    Exit('');
  end;

  { 룩업 컬럼은 화면에 보이는 명칭을 내보낸다 — 코드를 내보내면 엑셀에서 「A」 만 보이고 인쇄(명칭)와 어긋난다.
    붙여넣기(PastedToStored)가 명칭을 코드로 되돌린다. }
  if (ACol >= 0) and (ACol < FColumns.Count) and (FColumns[ACol].LookupList.Count > 0) then
  begin
    var LDisplay: string;
    if FColumns[ACol].FindLookupDisplay(Result, LDisplay) then
    begin
      Result := LDisplay;
    end;
  end;
end;

function TCustomGrid.CellCopyText(ACol, ADataRow: Integer): string;
begin
  { 보이는 글을 복사하면 서식이 버린 자리가 붙인 곳에서 사라진다 }
  var LValue: TGridCellValue;
  Result := if (FColumns[ACol].LookupList.Count = 0) and (ColumnValueKind(ACol) <> gvkText) and
    ReadCellValue(ACol, ADataRow, LValue) then
    LValue.PlainText(FormatSettings.DecimalSeparator) else CellTransferText(ACol, ADataRow);
end;

function TCustomGrid.ColumnsInScreenOrder: TArray<Integer>;
begin
  { 주의: 컬럼 인덱스 차례와 화면 차례는 다를 수 있다 — 밴드 그리드는 밴드를 왼쪽·오른쪽에 고정하거나 여러 줄로 놓아 인덱스가
    큰 열을 앞에 둔다. 복사·붙여넣기가 인덱스 차례로 열을 세면 붙인 값이 화면의 오른쪽 이웃이 아닌 엉뚱한 열에 들어간다.
    배치를 아는 것은 슬롯뿐이다 — 슬롯을 화면 차례로 늘어놓는다. }
  var LSlots := CellSlots;
  var LOrder: TArray<Integer>;
  SetLength(LOrder, Length(LSlots));
  for var I := 0 to High(LSlots) do
  begin
    LOrder[I] := I;
  end;

  TArray.Sort<Integer>(LOrder, TComparer<Integer>.Construct(
    function(const A, B: Integer): Integer

      function Rank(AFixed: TGridFixedKind): Integer;
      begin
        case AFixed of
          gfkLeft:
            Result := 0;
          gfkRight:
            Result := 2;
        else
          Result := 1;
        end;
      end;

    begin
      Result := LSlots[A].Line - LSlots[B].Line;
      if Result = 0 then
      begin
        Result := Rank(LSlots[A].Fixed) - Rank(LSlots[B].Fixed);
      end;

      if Result = 0 then
      begin
        Result := LSlots[A].X - LSlots[B].X;
      end;

      if Result = 0 then
      begin
        Result := A - B;
      end;
    end));

  Result := nil;
  for var I in LOrder do
  begin
    var LCol := LSlots[I].Col;
    if IsColumnDisplayed(LCol) and not TArray.Contains<Integer>(Result, LCol) then
    begin
      Result := Result + [LCol];
    end;
  end;
end;

function TCustomGrid.PastedToStored(ACol: Integer; const AText: string): string;
begin
  Result := AText;

  if (ACol < 0) or (ACol >= FColumns.Count) or (FColumns[ACol].LookupList.Count = 0) then
  begin
    Exit;
  end;

  { 이미 코드면 그대로 둔다. 명칭이면 코드로 — 코드 대신 명칭이 저장되면 화면에는 그 글이 그대로 보여 드러나지 않고
    DB 에 명칭이 들어간다. 대응표에 없는 글은 그대로 둔다(그런 코드가 정말 없는지는 앱이 판단할 몫이다). }
  var LDisplay: string;
  if FColumns[ACol].FindLookupDisplay(AText, LDisplay) then
  begin
    Exit;
  end;

  var LList := FColumns[ACol].LookupList;
  for var I := 0 to LList.Count - 1 do
  begin
    if SameText(LList.ValueFromIndex[I], AText) then
    begin
      Exit(LList.Names[I]);
    end;
  end;
end;

function TCustomGrid.EditCellValue(ACol, ADataRow: Integer; const AValue: string): Boolean;
begin
  var LError: string;
  Result := EditCellValue(ACol, ADataRow, AValue, LError);
end;

function TCustomGrid.CellWriteBlocked(ACol, ADataRow: Integer): Boolean;
begin
  Result := True;

  if (goReadOnly in FOptions) or (ACol < 0) or (ACol >= FColumns.Count) or (ADataRow < 0) then
  begin
    Exit;
  end;

  if (FDataMode = gdmInternal) and (ADataRow >= FRows.Count) then
  begin
    Exit;
  end;

  if FColumns[ACol].ReadOnly then
  begin
    Exit;
  end;

  { 표시 전용 에디터는 값을 손으로 넣을 자리가 아니다. }
  if GetEffectiveEditorKind(ACol) in [ekProgress, ekButton, ekImage] then
  begin
    Exit;
  end;

  { 앱이 셀 단위로 막을 기회를 준다 — 인플레이스 편집과 같은 규칙. }
  if Assigned(FOnCanEdit) then
  begin
    var LCanEdit := True;
    FOnCanEdit(Self, ACol, ADataRow, LCanEdit);
    if not LCanEdit then
    begin
      Exit;
    end;
  end;

  Result := False;
end;

function TCustomGrid.EditCellValue(ACol, ADataRow: Integer; const AValue: string; out AError: string): Boolean;
begin
  AError := '';
  Result := False;

  if CellWriteBlocked(ACol, ADataRow) then
  begin
    Exit;
  end;

  var LOld := GetCell(ACol, ADataRow);
  if LOld = AValue then
  begin
    Exit;
  end;

  { 주의: 편집기의 규칙(열의 범위)과 앱의 검증(OnValidateEdit)은 인플레이스 편집만 지키는 문이 아니다. 붙여넣기도
    값을 쓰는 길이므로 여기서도 묻는다 — 묻지 않으면 필수값·범위를 막아 둔 열에 Ctrl+V 로 아무 값이나 들어간다. }
  if not AcceptsValue(ACol, ADataRow, AValue, AError) then
  begin
    Exit;
  end;

  { 인플레이스 편집 커밋과 같은 순서 — 값 → 추적 → 커밋 통지. 들어가지 않은 값은 변경으로 남지 않는다. 묶음은
    호출측 묶음에 합쳐진다. }
  BeginUndoBatch;
  try
    SetCell(ACol, ADataRow, AValue);
  finally
    EndUndoBatch;
  end;

  if Assigned(FChangeTracker) then
  begin
    FChangeTracker.TrackCellChange(ACol, ADataRow, LOld, AValue);
  end;

  DoEditCommitted(ACol, ADataRow, LOld, AValue);
  Result := True;
end;

procedure TCustomGrid.CopyToClipboard;

  { 주의: 붙여넣기는 따옴표를 푸는 TSV 로 읽는다(엑셀과 같다) — 탭·줄바꿈·따옴표가 든 값을 감싸지 않고 내보내면 여러
    줄 메모 하나가 다음 행을 덮어쓴다. 같은 규칙으로 쓴다. }
  procedure Put(const ARows: TArray<TArray<string>>; ATrimLast: Boolean);
  begin
    var LText := TCsv.WriteAll(ARows, TCsvOptions.Tsv);
    if ATrimLast and LText.EndsWith(#13#10) then
    begin
      SetLength(LText, Length(LText) - 2);
    end;

    Clipboard.AsText := LText;
  end;

begin
  var LRows: TArray<TArray<string>>;

  { 셀 선택 모드: 다중 셀 선택 시 해당 셀만, 아니면 현재 셀만 }
  if (FSelectionMode <> smRow) and (FSelectedRows.Count = 0) then
  begin
    if FSelection.RangeCount > 0 then
    begin
      { 선택 전체를 감싸는 사각형을 훑는다. 주의: 화면에 없는 열(숨김·접힌 밴드)과 데이터가 없는 행(그룹 머리글·
        디테일·새 항목)은 담지 않는다 — 붙여넣기는 보이는 열에만 쓰므로, 담으면 값이 한 칸씩 밀린다. }
      var LBounds := FSelection.Bounds;
      var LScreenCols := ColumnsInScreenOrder;
      for var R := LBounds.Top to LBounds.Bottom do
      begin
        var LDataRow := MapRow(R);
        if LDataRow < 0 then
        begin
          Continue;
        end;

        var LCells: TArray<string> := nil;
        for var C in LScreenCols do
        begin
          if FSelection.Contains(C, R) then
          begin
            LCells := LCells + [CellCopyText(C, LDataRow)];
          end;
        end;

        if Length(LCells) > 0 then
        begin
          LRows := LRows + [LCells];
        end;
      end;

      Put(LRows, False);

      Exit;
    end;

    { 단일 셀 }
    if (FCol >= 0) and (FCol < FColumns.Count) and (FRow >= 0) and (MapRow(FRow) >= 0) then
    begin
      Put([[CellCopyText(FCol, MapRow(FRow))]], True);
    end;

    Exit;
  end;

  { 행 단위: 첫 줄은 컬럼 제목(엑셀에 붙였을 때 읽히게). 이 그리드에 다시 붙이면 붙여넣기가 그 줄을 건너뛴다. }
  var LHeader: TArray<string> := nil;
  var LRowCols := ColumnsInScreenOrder;
  for var J in LRowCols do
  begin
    LHeader := LHeader + [FColumns[J].Title];
  end;

  LRows := [LHeader];

  { 주의: 고른 행이 있으면 그것만 담는다 — goMultiSelect 가 꺼져 있어도 현재 행은 고른 행이다(SyncSelectionToCurrent).
    다중 선택을 조건으로 걸면 한 행을 복사하려 해도 표 전체가 담기고, 잘라내기는 전체를 복사해 둔 채 한 행만 지운다. }
  for var I := 0 to GetRowCount - 1 do
  begin
    { 고른 행이 없으면 현재 행이다 — 현재 행을 코드로 정하면(같은 번호를 다시 대입하는 것 포함) 고른 행 목록이 빈 채로
      남을 수 있고, 그때 표 전체를 담으면 Ctrl+C 한 번에 모든 행이 붙는다. }
    if FSelectedRows.Count > 0 then
    begin
      if not FSelectedRows.Contains(I) then
      begin
        Continue;
      end;
    end
    else
    if I <> FRow then
    begin
      Continue;
    end;

    var LDataRow := MapRow(I);
    if LDataRow < 0 then
    begin
      Continue;
    end;

    var LCells: TArray<string> := nil;
    for var J in LRowCols do
    begin
      LCells := LCells + [CellCopyText(J, LDataRow)];
    end;

    LRows := LRows + [LCells];
  end;

  Put(LRows, False);
end;

procedure TCustomGrid.CMDialogKey(var AMsg: TCMDialogKey);
begin
  { 주의: <b>포커스가 이 그리드(또는 그 셀 편집기) 안에 있을 때만</b> Enter 를 삼킨다.
    CM_DIALOGKEY 는 폼의 <b>모든</b> 자식에게 뿌려지므로, 조건 없이 삼키면 폼에 그리드가 하나만
    있어도(숨어 있어도) 다른 입력 칸·기본 단추의 Enter 가 사라진다. }
  if (AMsg.CharCode = VK_RETURN) and
     (Focused or (Assigned(Screen.ActiveControl) and ContainsControl(Screen.ActiveControl))) then
  begin
    AMsg.Result := 1;
    Exit;
  end;

  inherited;
end;

procedure TCustomGrid.CMMouseLeave(var AMsg: TMessage);
begin
  { 주의: <b>우리가 띄운 창은 우리가 감춘다</b> — <c>Application.CancelHint</c> 는 VCL 힌트만
    닫는다. 안 감추면 마우스가 그리드를 떠나도 툴팁이 화면에 남는다. }
  ShowCellHintAt(-1, -1, '');

  { PERF: 호버 상태 해제 시 영향받는 띠만 무효화 — 전체 grid repaint 회피.
    각 호버 플래그는 해당 paint 메서드(헤더/스크롤바)에서만 읽히므로
    그 띠만 다시 그려도 렌더 결과는 전체 무효화와 픽셀 동일. }
  if FHoverRow >= 0 then
  begin
    FHoverRow := -1;
    Invalidate;
  end;

  if FHoverHeaderCol >= 0 then
  begin
    FHoverHeaderCol := -1;
    InvalidateHeaderBand;
  end;

  if FHScrollHover then
  begin
    FHScrollHover := False;
    InvalidateHScrollBand;
  end;

  if FVScrollHover then
  begin
    FVScrollHover := False;
    InvalidateVScrollBand;
  end;

  { 그리드 이탈 — sbsOverlay 스크롤바 자동 숨김 }
  if FMouseOver then
  begin
    FMouseOver := False;
    if (FVScrollBarStyle = sbsOverlay) or (FHScrollBarStyle = sbsOverlay) then
      Invalidate;
  end;

  { ekButton 호버/눌림 해제 }
  if (FHoverBtnCol >= 0) or (FPressBtnCol >= 0) then
  begin
    FHoverBtnCol := -1;
    FHoverBtnRow := -1;
    ChangeHotPart(NO_PART);
    FPressBtnCol := -1;
    FPressBtnRow := -1;
    Invalidate;
  end;

  { group-by-box 닫기 버튼 호버 해제 }
  if FGroupByCloseHover then
  begin
    FGroupByCloseHover := False;
    Invalidate;
  end;

  { 스크롤바 그룹 마커 힌트 숨김 }
  if FGroupMarkerHintText <> '' then
  begin
    FGroupMarkerHintText := '';
    if Assigned(FGroupMarkerHint) then
      FGroupMarkerHint.ReleaseHandle;
  end;

  inherited;
end;

procedure TCustomGrid.CreateParams(var Params: TCreateParams);
begin
  inherited;
end;

procedure TCustomGrid.DblClick;
var
  LPt: TPoint;
  LColX, I: Integer;
begin
  if FLoading then
  begin
    inherited;
    Exit;
  end;

  LPt := DblClickPos;

  { 헤더 컬럼 경계 더블클릭 → 자동 너비 조정 }
  if (goColResize in FOptions) and (LPt.Y < FixedRowsTop) then
  begin
    LColX := IndicatorOffset - FScrollLeft;
    for I := 0 to FColumns.Count - 1 do
    begin
      if not FColumns[I].Visible then
        Continue;

      LColX := LColX + Sc96(FColumns[I].Width);
      if Abs(LPt.X - LColX) <= ResizeHitZone then
      begin
        AutoFitColumn(I);
        FResizing := False;
        FDraggingCol := -1;
        FHeaderClickCol := -1;
        Exit;
      end;
    end;
  end;

  { BLOB 셀 더블클릭 → 콘텐츠 종류별 뷰어 팝업(부모폼 중앙, 읽기전용 반영) }
  if (LPt.Y >= FixedRowsTop) and (LPt.Y < DataBottom) then
  begin
    var LBCol := ColAtX(LPt.X);
    var LBVisRow := RowAtY(LPt.Y);
    if (LBCol >= 0) and (LBCol < FColumns.Count) and (LBVisRow >= 0) and
       (not (IsGrouped and IsGroupRow(LBVisRow))) and
       (FColumns[LBCol].ColumnType = ctBlob) then
    begin
      OpenBlobViewer(LBCol, MapRow(LBVisRow));
      inherited;
      Exit;
    end;
  end;

  { 데이터 영역 더블클릭 → 셀 편집 (PostMessage로 지연)
    주의: 누른 자리가 <b>현재 칸</b>일 때만이다. 스크롤바를 빠르게 두 번 누르거나 인디케이터·그룹 머리·빈 영역을
    두 번 눌러도 더블클릭이 온다 — 자리를 보지 않으면 누른 곳과 무관한 칸의 편집이 열리고 체크 칸이 뒤집힌다. }
  if (LPt.Y >= FixedRowsTop) and (LPt.Y < DataBottom) and
     (CellColAtPos(LPt.X, LPt.Y) = FCol) and (RowAtY(LPt.Y) = FRow) and CanEdit then
  begin
    PostMessage(Handle, WM_GRID_SHOWEDITOR, 0, 0);
  end;

  inherited;
end;

procedure TCustomGrid.DeleteRow(AIndex: Integer);
var
  LDataRow, I: Integer;
begin
  DataChanged;

  if FDataMode <> gdmInternal then
    Exit;

  if (AIndex < 0) or (AIndex >= FRows.Count) then
    Exit;

  HideEditor(False);

  { 주의: 지우기 <b>전에</b> 통째로 담아 둔다 — 지운 뒤에는 되살릴 재료가 없다. }
  RecordRowsDeleted([SnapshotRow(AIndex)]);

  LDataRow := AIndex;
  FSortMap.Remove(LDataRow);
  for I := 0 to FSortMap.Count - 1 do
  begin
    if FSortMap[I] > LDataRow then
      FSortMap[I] := FSortMap[I] - 1;
  end;

  FRows.Delete(AIndex);

  { 머지 범위 조정 }
  for I := FMerges.Count - 1 downto 0 do
  begin
    var LM := FMerges[I];
    if (AIndex >= LM.Row) and (AIndex < LM.Row + LM.RowSpan) then
    begin
      Dec(LM.RowSpan);
      if LM.RowSpan < 1 then
        FMerges.Delete(I)
      else
        FMerges[I] := LM;
    end
    else
    if AIndex < LM.Row then
    begin
      Dec(LM.Row);
      FMerges[I] := LM;
    end;
  end;

  { ChangeTracker — 삭제 행의 항목 제거 후 이후 행 키를 -1 시프트(미적용 시 변경마커/저장이 잘못된 행 지목). }
  if FChangeTracker <> nil then
  begin
    FChangeTracker.DropRow(AIndex);
    FChangeTracker.ShiftRows(AIndex + 1, -1);
  end;

  { 선택 정리 — FSelectedRows/FSelection 는 뷰 인덱스 기반이라 데이터 인덱스로 Remove 하면
    엉뚱한 행이 선택 해제되고 나머지도 시프트되지 않는다(H4). 구조 변경 시 선택을 비워 오행 복사/표시 방지. }
  ClearSelectionAndNotify;

  { 활성 필터 시 FFilteredMap 재구성(삭제된 데이터 인덱스가 맵에 잔존해 GetRowCount 과다·MapRow
    오행·DoSort 오손 방지). 배치 중에는 EndUpdate 가 재구성. }
  if HasActiveFilters and (FUpdateCount = 0) then
    RebuildFilterMap;

  if FRow >= GetRowCount then
    FRow := GetRowCount - 1;
  if FRow < 0 then
    FRow := 0;

  if FUpdateCount = 0 then
  begin
    if UseDisplayRows then
      RebuildRows;
    UpdateScrollBars;
    Invalidate;
  end;
end;

function TCustomGrid.DeleteCurrentRow: Boolean;
begin
  Result := False;

  { 주의: DeleteRow 가 조용히 빠져나가는 조건을 여기서 먼저 본다 — 그러지 않으면 아무것도 지우지
    않고도 True 를 돌려주어, 반환값을 믿는 호출자가 지워진 줄 안다. }
  if FDataMode <> gdmInternal then
  begin
    Exit;
  end;

  var LDataRow := MapRow(FRow);

  if (LDataRow < 0) or (LDataRow >= FRows.Count) then
  begin
    Exit;
  end;

  DeleteRow(LDataRow);
  Result := True;
end;

procedure TCustomGrid.DeleteRows(const ADataRows: TArray<Integer>);
begin
  if (FDataMode <> gdmInternal) or (Length(ADataRows) = 0) then
  begin
    Exit;
  end;

  var LRows := NormalizeDeleteRows(ADataRows);

  BeginUndoBatch;
  BeginUpdate;
  try
    DeleteRowsCore(LRows);
  finally
    EndUpdate;
    EndUndoBatch;
  end;
end;

function TCustomGrid.NormalizeDeleteRows(const ADataRows: TArray<Integer>): TArray<Integer>;
begin
  var LSorted := Copy(ADataRows);
  TArray.Sort<Integer>(LSorted);

  { 범위 밖·중복을 걸러 오름차순 유일 목록으로 — DeleteRow 가 조용히 건너뛰던 것과 같다. }
  SetLength(Result, Length(LSorted));
  var LCount := 0;
  for var I := 0 to High(LSorted) do
  begin
    var LIdx := LSorted[I];
    if (LIdx < 0) or (LIdx >= FRows.Count) then
    begin
      Continue;
    end;

    if (LCount > 0) and (Result[LCount - 1] = LIdx) then
    begin
      Continue;
    end;

    Result[LCount] := LIdx;
    Inc(LCount);
  end;

  SetLength(Result, LCount);
end;

procedure TCustomGrid.DeleteRowsCore(const ARows: TArray<Integer>);
begin
  { 주의: 행마다 DeleteRow 를 부르면 FSortMap.IndexOf·Remove·전체 시프트·FRows.Delete 가 행마다
    돌아 k 행 삭제가 O(k·n) 이다(10만 행 중 1만 행이 4.9초, 정렬 중 7.8초).
    여기서는 표시(mask)를 한 번 만들고 FRows·FSortMap·머지·추적기를 한 번씩만 압축한다.
    결과(남는 행·순서·실행취소로 되살린 모습)는 큰 인덱스부터 DeleteRow 를 반복한 것과 같다. }
  DataChanged;

  if Length(ARows) = 0 then
  begin
    Exit;
  end;

  HideEditor(False);

  var LTotal := FRows.Count;
  var LDeleted: TArray<Boolean>;
  SetLength(LDeleted, LTotal);
  for var LIdx in ARows do
  begin
    LDeleted[LIdx] := True;
  end;

  { LBelow[i] = i 보다 작은 삭제 행 수 — 인덱스 재매핑(새 인덱스 = i - LBelow[i])에 쓴다. }
  var LBelow: TArray<Integer>;
  SetLength(LBelow, LTotal + 1);
  for var I := 0 to LTotal - 1 do
  begin
    LBelow[I + 1] := LBelow[I] + Ord(LDeleted[I]);
  end;

  { 실행취소 스냅숏 — 큰 인덱스부터 하나씩 지우던 때와 같은 ViewIndex 를 담아야 되살릴 때
    화면 위치가 같다. 그때 행 r 의 ViewIndex 는 「원래 위치 - r 보다 큰 삭제 행 중 앞에 있던 수」
    이므로, 큰 것부터 훑으며 앞선 위치를 펜윅 트리로 센다. }
  var LPosOf: TArray<Integer>;
  SetLength(LPosOf, LTotal);
  for var I := 0 to LTotal - 1 do
  begin
    LPosOf[I] := -1;
  end;

  for var I := 0 to FSortMap.Count - 1 do
  begin
    var LData := FSortMap[I];
    if (LData >= 0) and (LData < LTotal) and (LPosOf[LData] < 0) then
    begin
      LPosOf[LData] := I;
    end;
  end;

  var LSnaps: TArray<TGridRowSnapshot>;
  SetLength(LSnaps, Length(ARows));
  var LFenwick: TArray<Integer>;
  SetLength(LFenwick, FSortMap.Count + 1);
  for var K := High(ARows) downto 0 do
  begin
    var LIdx := ARows[K];
    var LRow := TRowData(FRows[LIdx]);
    var LSnap := Default(TGridRowSnapshot);
    LSnap.Index := LIdx;
    LSnap.Cells := Copy(LRow.Cells);
    // 바이너리도 함께 — 빠뜨리면 되돌렸을 때 표시 글자만 돌아오고 내용은 없다(한 행 삭제의 SnapshotRow 와 같아야 한다).
    LSnap.Blobs := Copy(LRow.Blobs);
    LSnap.RowHeight := LRow.RowHeight;
    LSnap.TrackedInsert := Assigned(FChangeTracker) and (FChangeTracker.GetRowState(LIdx) = rsInserted);
    LSnap.ViewIndex := -1;

    var LPos := LPosOf[LIdx];
    if LPos >= 0 then
    begin
      var LBefore := 0;
      var P := LPos;
      while P > 0 do
      begin
        Inc(LBefore, LFenwick[P]);
        P := P and (P - 1);
      end;

      LSnap.ViewIndex := LPos - LBefore;

      P := LPos + 1;
      while P <= FSortMap.Count do
      begin
        Inc(LFenwick[P]);
        P := P + (P and -P);
      end;
    end;

    LSnaps[K] := LSnap;
  end;

  RecordRowsDeleted(LSnaps);

  var LWrite := 0;
  for var I := 0 to FSortMap.Count - 1 do
  begin
    var LData := FSortMap[I];
    if (LData >= 0) and (LData < LTotal) then
    begin
      if LDeleted[LData] then
      begin
        Continue;
      end;

      LData := LData - LBelow[LData];
    end
    else
    if LData >= LTotal then
    begin
      LData := LData - LBelow[LTotal];
    end;

    FSortMap[LWrite] := LData;
    Inc(LWrite);
  end;

  FSortMap.Count := LWrite;

  { 주의: 소유 리스트라 항목 대입·축소가 해제를 부른다 — 압축하는 동안만 소유를 내려 두고
    지울 행은 직접 해제한다. }
  FRows.OwnsObjects := False;
  try
    LWrite := 0;
    for var I := 0 to LTotal - 1 do
    begin
      if LDeleted[I] then
      begin
        FRows[I].Free;
        FRows[I] := nil;
        Continue;
      end;

      FRows[LWrite] := FRows[I];
      Inc(LWrite);
    end;

    FRows.Count := LWrite;
  finally
    FRows.OwnsObjects := True;
  end;

  { 머지 — 걸친 삭제 행만큼 줄이고, 위쪽 삭제 행만큼 올린다(모두 걸치면 없앤다). }
  for var I := FMerges.Count - 1 downto 0 do
  begin
    var LM := FMerges[I];
    var LStart := System.Math.Min(System.Math.Max(LM.Row, 0), LTotal);
    var LEnd := System.Math.Min(System.Math.Max(LM.Row + LM.RowSpan, 0), LTotal);
    var LInside := 0;
    if LEnd > LStart then
    begin
      LInside := LBelow[LEnd] - LBelow[LStart];
    end;

    if (LInside > 0) and (LInside >= LM.RowSpan) then
    begin
      FMerges.Delete(I);

      Continue;
    end;

    var LAbove := LBelow[LStart];
    if (LInside = 0) and (LAbove = 0) then
    begin
      Continue;
    end;

    LM.RowSpan := LM.RowSpan - LInside;
    LM.Row := LM.Row - LAbove;
    FMerges[I] := LM;
  end;

  if FChangeTracker <> nil then
  begin
    FChangeTracker.DropRows(ARows);
  end;

  { 선택은 뷰 인덱스 기반이라 구조가 바뀌면 비운다 — DeleteRow 와 같은 이유(H4). }
  ClearSelectionAndNotify;

  if HasActiveFilters and (FUpdateCount = 0) then
  begin
    RebuildFilterMap;
  end;

  if FRow >= GetRowCount then
  begin
    FRow := GetRowCount - 1;
  end;

  if FRow < 0 then
  begin
    FRow := 0;
  end;

  if FUpdateCount = 0 then
  begin
    if UseDisplayRows then
    begin
      RebuildRows;
    end;

    UpdateScrollBars;
    Invalidate;
  end;
end;

function TCustomGrid.SelectedDataRows: TArray<Integer>;
begin
  var LViewRows := TList<Integer>.Create;
  try
    if FSelectedRows.Count > 0 then
    begin
      LViewRows.AddRange(FSelectedRows.ToArray);
    end
    else
    if FSelection.RangeCount > 0 then
    begin
      for var I := 0 to FSelection.RangeCount - 1 do
      begin
        var LRange := FSelection.Ranges[I];
        for var R := LRange.Top to LRange.Bottom do
        begin
          LViewRows.Add(R);
        end;
      end;
    end
    else
    if FRow >= 0 then
    begin
      LViewRows.Add(FRow);
    end;

    var LDataRows := TList<Integer>.Create;
    try
      for var LViewRow in LViewRows do
      begin
        var LDataRow := MapRow(LViewRow);
        if (LDataRow >= 0) and not LDataRows.Contains(LDataRow) then
        begin
          LDataRows.Add(LDataRow);
        end;
      end;

      LDataRows.Sort;
      Result := LDataRows.ToArray;
    finally
      LDataRows.Free;
    end;
  finally
    LViewRows.Free;
  end;
end;

procedure TCustomGrid.DoEnter;
begin
  inherited;
  { 포커스 테두리/선택 강조(HideSelection) 갱신 }
  Invalidate;
end;

procedure TCustomGrid.DoExit;
begin
  inherited;
  Invalidate;
end;

procedure TCustomGrid.WMGestureNotify(var AMsg: TMessage);
var
  LConfig: GESTURECONFIG;
begin
  inherited;

  if not FTouchScroll then
  begin
    Exit;
  end;

  { 주의: 이 메시지에 응답해 "무엇을 받겠다"고 알려야 팬이 온다 — 응답하지 않으면 손가락 끌기가
    마우스 드래그로 변환돼 셀 범위 선택이 되어 버린다. }
  FillChar(LConfig, SizeOf(LConfig), 0);
  LConfig.dwID := GID_PAN;
  LConfig.dwWant := GC_PAN or GC_PAN_WITH_INERTIA or
    GC_PAN_WITH_SINGLE_FINGER_VERTICALLY or GC_PAN_WITH_SINGLE_FINGER_HORIZONTALLY;
  LConfig.dwBlock := GC_PAN_WITH_GUTTER;

  SetGestureConfig(Handle, 0, 1, @LConfig, SizeOf(GESTURECONFIG));

  AMsg.Result := 0;
end;

procedure TCustomGrid.WMGesture(var AMsg: TMessage);
var
  LInfo: GESTUREINFO;
begin
  if not FTouchScroll then
  begin
    inherited;

    Exit;
  end;

  FillChar(LInfo, SizeOf(LInfo), 0);
  LInfo.cbSize := SizeOf(GESTUREINFO);

  if not GetGestureInfo(HGESTUREINFO(AMsg.LParam), LInfo) then
  begin
    inherited;

    Exit;
  end;

  try
    if LInfo.dwID <> GID_PAN then
    begin
      inherited;

      Exit;
    end;

    if (LInfo.dwFlags and GF_BEGIN) <> 0 then
    begin
      FPanActive := True;
      FPanLastX := LInfo.ptsLocation.x;
      FPanLastY := LInfo.ptsLocation.y;
      FPanRestY := 0;
    end
    else
    if FPanActive then
    begin
      { 가로는 픽셀 그대로. 손가락을 왼쪽으로 끌면 내용이 왼쪽으로 가야 하므로 반대 부호. }
      ScrollHorzTo(FScrollLeft - (LInfo.ptsLocation.x - FPanLastX));

      { 세로는 행 단위다 — 픽셀을 모았다가 한 행을 넘을 때 옮기고 나머지는 남겨 둔다. }
      Inc(FPanRestY, LInfo.ptsLocation.y - FPanLastY);

      { 현재 맨 위 행의 실제 높이를 기준 삼는다(가변 행높이 대응). ActualRowHeight 는
        행 인덱스를 받는 배열형 프로퍼티다. }
      var LRowH := System.Math.Max(1, ActualRowHeight[FTopRow]);
      var LSteps := FPanRestY div LRowH;
      if LSteps <> 0 then
      begin
        SetTopRow(FTopRow - LSteps);
        Dec(FPanRestY, LSteps * LRowH);
      end;

      FPanLastX := LInfo.ptsLocation.x;
      FPanLastY := LInfo.ptsLocation.y;
    end;

    if (LInfo.dwFlags and GF_END) <> 0 then
    begin
      FPanActive := False;
      FPanRestY := 0;
    end;

    AMsg.Result := 0;
  finally
    CloseGestureInfoHandle(HGESTUREINFO(AMsg.LParam));
  end;
end;

function TCustomGrid.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
var
  LDelta: Integer;
begin
  { 이벤트가 먼저다(OnMouseWheel, 이어서 OnMouseWheelDown·Up) — 처리했다고 하면 굴리지 않는다. }
  if inherited DoMouseWheel(Shift, WheelDelta, MousePos) then
  begin
    Exit(True);
  end;

  Result := True;
  LDelta := System.Math.IfThen(WheelDelta > 0, -3, 3);

  { 주의: 편집 중에 화면을 굴리면 편집을 먼저 확정한다. 편집기는 열 때의 자리에 떠 있어, 그대로 굴리면 다른 행
    위에 겹쳐 남의 행을 고치는 것처럼 보인다. 확정이 거절되면(검증 실패) 굴리지 않는다. }
  if FEditing then
  begin
    HideEditor(True);
    if FEditing then
    begin
      Exit;
    end;
  end;

  if ssShift in Shift then
  begin
    FScrollLeft := Max(0, Min(FScrollLeft + LDelta * 20,
      TotalColumnsWidth - (DataRight - IndicatorOffset)));
    UpdateScrollBars;
    Invalidate;
  end
  else
    SetTopRow(FTopRow + LDelta);
end;

{$REGION 'TGridMenuItem'}
constructor TGridMenuItem.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FEnabled := True;
  FLocations := [gmlBody];
  FTag := 0;
end;

procedure TGridMenuItem.Assign(ASource: TPersistent);
begin
  if ASource is TGridMenuItem then
  begin
    FCaption := TGridMenuItem(ASource).FCaption;
    FEnabled := TGridMenuItem(ASource).FEnabled;
    FLocations := TGridMenuItem(ASource).FLocations;
    FTag := TGridMenuItem(ASource).FTag;
    FOnClick := TGridMenuItem(ASource).FOnClick;
    Exit;
  end;

  inherited Assign(ASource);
end;

function TGridMenuItem.GetDisplayName: string;
begin
  if FCaption <> '' then
    Result := FCaption
  else
    Result := inherited GetDisplayName;
end;
{$ENDREGION}

{$REGION 'TGridMenuItems'}
function TGridMenuItems.Add: TGridMenuItem;
begin
  Result := TGridMenuItem(inherited Add);
end;

function TGridMenuItems.Add(const ACaption: string; AOnClick: TGridMenuClickEvent;
  ALocations: TGridMenuLocations): TGridMenuItem;
begin
  Result := Add;
  Result.Caption := ACaption;
  Result.OnClick := AOnClick;
  Result.Locations := ALocations;
end;

function TGridMenuItems.GetItem(AIndex: Integer): TGridMenuItem;
begin
  Result := TGridMenuItem(inherited Items[AIndex]);
end;

procedure TGridMenuItems.SetItem(AIndex: Integer; AValue: TGridMenuItem);
begin
  inherited Items[AIndex] := AValue;
end;
{$ENDREGION}

const
  // 그림 셀 비트맵 캐시의 상한(경로 수). 한 화면에 보이는 그림 칸보다 넉넉하게 잡는다.
  GRID_IMAGE_CACHE_MAX = 512;

function TCustomGrid.GetImageBitmap(const APath: string): ID2D1Bitmap;
begin
  Result := nil;
  if (APath = '') or (D2D = nil) then
    Exit;

  { 디바이스 로스/재생성 감지 → 캐시 무효화(비트맵은 렌더타깃 종속) }
  if D2D.DeviceGeneration <> FImageCacheGen then
  begin
    FImageCacheGen := D2D.DeviceGeneration;
    FImageCache.Clear;
  end;

  if FImageCache.TryGetValue(APath, Result) then
    Exit;

  { 주의: 상한 없이 쌓으면 그림이 많은 목록을 훑는 동안 지나간 그림의 GPU 비트맵을 전부 쥐고 있게 된다.
    넘치면 통째로 비운다 — 화면에 보이는 것은 이번 그리기에서 곧바로 다시 올라오므로, 보이는 칸 수보다
    넉넉한 상한이면 다시 읽는 것은 넘칠 때 한 번뿐이다. }
  if FImageCache.Count >= GRID_IMAGE_CACHE_MAX then
  begin
    FImageCache.Clear;
  end;

  { 최초 1회만 로드. 실패해도 nil 을 캐시해 반복 로드 시도 방지 }
  try
    Result := D2D.CreateBitmapFromFile(APath);
  except
    Result := nil;
  end;
  FImageCache.AddOrSetValue(APath, Result);
end;

procedure TCustomGrid.SetCellBlob(ACol, ARow: Integer; const AData: TBytes);
begin
  if (ACol < 0) or (ACol >= FColumns.Count) then
    Exit;

  { 주의: 내부 모드에서는 <b>행 객체</b>에 매단다(TRowData 의 설명 참조). 행 번호를 열쇠로 한 사전에 두면
    행을 끼우거나 지운 뒤 바이너리가 옆 행의 것이 된다. 가상 모드는 행의 정체를 앱이 쥐고 있어 사전에 둔다. }
  if FDataMode = gdmInternal then
  begin
    if (ARow < 0) or (ARow >= FRows.Count) then
      Exit;

    var LRow := TRowData(FRows[ARow]);

    { 주의: 실행 취소에 <b>바이너리도</b> 남긴다. 글자((BLOB n bytes))만 남기면 되돌린 칸이 글자는 옛것인데
      바이너리는 새것이라, 저장하면 새 바이너리가 그대로 나간다. }
    var LOldBlob: TBytes := nil;
    if ACol < Length(LRow.Blobs) then
    begin
      LOldBlob := LRow.Blobs[ACol];
    end;

    var LOldText := GetCell(ACol, ARow);
    var LNewText := '';
    if Length(AData) > 0 then
    begin
      LNewText := Format('(BLOB %d bytes)', [Length(AData)]);
    end;

    BeginUndoBatch;
    try
      if Length(AData) = 0 then
      begin
        if ACol < Length(LRow.Blobs) then
          LRow.Blobs[ACol] := nil;
      end
      else
      begin
        if Length(LRow.Blobs) <= ACol then
          SetLength(LRow.Blobs, FColumns.Count);
        LRow.Blobs[ACol] := AData;
      end;

      SetCell(ACol, ARow, LNewText);

      if FUndoEnabled and (not FUndoApplying) and (FUndoBatchDepth > 0) then
      begin
        var LEdit: TGridCellEdit;
        LEdit.Col := ACol;
        LEdit.Row := ARow;
        LEdit.OldValue := LOldText;
        LEdit.NewValue := LNewText;
        LEdit.HasBlob := True;
        LEdit.OldBlob := LOldBlob;
        LEdit.NewBlob := AData;
        FUndoBatch.Add(LEdit);
      end;
    finally
      EndUndoBatch;
    end;

    Exit;
  end;

  var LKey := TCellCoord.Create(ACol, ARow).ToKey;
  if Length(AData) = 0 then
  begin
    FCellBlobs.Remove(LKey);
    SetCell(ACol, ARow, '');
    Exit;
  end;

  FCellBlobs.AddOrSetValue(LKey, AData);
  SetCell(ACol, ARow, Format('(BLOB %d bytes)', [Length(AData)]));
end;

function TCustomGrid.GetCellBlob(ACol, ARow: Integer): TBytes;
begin
  if FDataMode = gdmInternal then
  begin
    Result := nil;
    if (ARow >= 0) and (ARow < FRows.Count) and (ACol >= 0) then
    begin
      var LRow := TRowData(FRows[ARow]);
      if ACol < Length(LRow.Blobs) then
        Result := LRow.Blobs[ACol];
    end;
    Exit;
  end;

  if not FCellBlobs.TryGetValue(TCellCoord.Create(ACol, ARow).ToKey, Result) then
    SetLength(Result, 0);
end;

function TCustomGrid.HasCellBlob(ACol, ARow: Integer): Boolean;
begin
  if FDataMode = gdmInternal then
  begin
    Exit(Length(GetCellBlob(ACol, ARow)) > 0);
  end;

  Result := FCellBlobs.ContainsKey(TCellCoord.Create(ACol, ARow).ToKey);
end;

procedure TCustomGrid.OpenBlobViewer(ACol, ADataRow: Integer);
begin
  if (ACol < 0) or (ACol >= FColumns.Count) then
    Exit;

  var LData := GetCellBlob(ACol, ADataRow);

  { 주의: 뷰어에서 고칠 수 있는지는 칸 편집과 같은 관문을 따른다 — 조회 전용 그리드·열뿐 아니라 지움 표시가 붙은
    행과 앱이 막은 칸(OnCanEdit)에서도 읽기만 한다. }
  var LReadOnly := (goReadOnly in FOptions) or FColumns[ACol].ReadOnly;
  if (not LReadOnly) and (FChangeTracker <> nil) and (FChangeTracker.GetRowState(ADataRow) = rsDeleted) then
  begin
    LReadOnly := True;
  end;

  if (not LReadOnly) and Assigned(FOnCanEdit) then
  begin
    var LCanEdit := True;
    FOnCanEdit(Self, ACol, ADataRow, LCanEdit);
    LReadOnly := not LCanEdit;
  end;

  var LTitle := FColumns[ACol].Title;
  if LTitle = '' then
    LTitle := 'BLOB';

  var LOut: TBytes;
  if ShowBlobViewer(GetParentForm(Self), LTitle, LData, LReadOnly, LOut) then
  begin
    { 텍스트 편집 확정 — 새 바이트 반영 + 변경 추적 }
    var LOld := GetCell(ACol, ADataRow);
    SetCellBlob(ACol, ADataRow, LOut);

    { 주의: 칸의 글은 「(BLOB n bytes)」 라 길이가 같으면 내용이 달라져도 그대로다. 글로 견주면 바뀐 것을 놓쳐
      저장에서 빠진다 — 바이트가 달라졌으면 글과 무관하게 변경으로 적는다. }
    if FChangeTracker <> nil then
    begin
      var LSame := Length(LOut) = Length(LData);
      if LSame and (Length(LOut) > 0) then
      begin
        LSame := CompareMem(@LOut[0], @LData[0], Length(LOut));
      end;

      if not LSame then
      begin
        FChangeTracker.TrackCellTouched(ACol, ADataRow, LOld, GetCell(ACol, ADataRow));
      end;
    end;

    DoEditCommitted(ACol, ADataRow, LOld, GetCell(ACol, ADataRow));

    Invalidate;
  end;
end;

{ Virtual extension points - base implementations }

function TCustomGrid.GetExtraTopHeight: Integer;
begin
  Result := GroupBoxHeight + FindPanelHeight;
end;

function TCustomGrid.HeightForLines(ACount: Integer): Integer;
begin
  { ContentTop 까지가 머리 부분, DataBottom 아래가 바닥 부분이다 — 옆으로 넘치면 가로 막대도 든다. }
  Result := ContentTop + ACount * Sc96(FDefaultRowHeight) + GetExtraBottomHeight + FilterPanelHeight +
    FooterAreaHeight + GetEffectiveHScrollHeight + 1;
end;

function TCustomGrid.UsualLines: Integer;
begin
  Result := 6;
end;

function TCustomGrid.FindPanelHeight: Integer;
begin
  if FShowFindPanel then
  begin
    Exit(MulDiv(FINDPANEL_H_96, FCurrentPPI, 96));
  end;

  Result := 0;
end;

function TCustomGrid.IsFindMatch(ACol, ARow: Integer): Boolean;
begin
  if FFindText = '' then
  begin
    Exit(False);
  end;

  if (ACol < 0) or (ACol >= FColumns.Count) or (ARow < 0) then
  begin
    Exit(False);
  end;

  if not FColumns[ACol].Searchable then
  begin
    Exit(False);
  end;

  { 주의: ARow 는 화면에 보이는 순서(뷰 행)다. GetCell 은 원본 데이터 행을 받으므로 반드시
    MapRow 로 옮겨야 한다 — 정렬·필터·그룹이 걸리면 두 값이 갈라져 엉뚱한 셀을 검사한다.
    그룹 헤더 행은 MapRow 가 -1 을 돌려주므로 일치가 아니다. }
  var LDataRow := MapRow(ARow);
  if LDataRow < 0 then
  begin
    Exit(False);
  end;

  { 주의: 화면에 보이는 글자로 찾는다 — 룩업 컬럼에서 사용자는 '우수'를 검색하지 코드 'A'를
    검색하지 않는다. DisplayFormat 이 걸린 컬럼도 마찬가지다. }
  Result := ContainsText(FormatDisplayValue(GetCell(ACol, LDataRow), FColumns[ACol], LDataRow),
    FFindText);
end;

function TCustomGrid.FindStep(AForward: Boolean): Boolean;
begin
  Result := False;

  if FFindText = '' then
  begin
    Exit;
  end;

  var LRows := GetRowCount;
  if (LRows <= 0) or (FColumns.Count = 0) then
  begin
    Exit;
  end;

  { 보이는 컬럼만 훑는다 — 숨긴 컬럼으로 이동하면 커서가 사라진 것처럼 보인다. }
  var LCols := TList<Integer>.Create;
  try
    for var I := 0 to FColumns.Count - 1 do
    begin
      if FColumns[I].Visible then
      begin
        LCols.Add(I);
      end;
    end;

    if LCols.Count = 0 then
    begin
      Exit;
    end;

    { 현재 위치를 (행, 보이는컬럼순번) 선형 좌표로 바꿔 한 칸씩 옮긴다. }
    var LColPos := LCols.IndexOf(FCol);
    if LColPos < 0 then
    begin
      LColPos := 0;
    end;

    var LTotal := LRows * LCols.Count;
    var LStart := FRow * LCols.Count + LColPos;

    for var LStep := 1 to LTotal do
    begin
      var LPos: Integer;
      if AForward then
      begin
        LPos := (LStart + LStep) mod LTotal;
      end
      else
      begin
        LPos := ((LStart - LStep) mod LTotal + LTotal) mod LTotal;
      end;

      var LRow := LPos div LCols.Count;
      var LCol := LCols[LPos mod LCols.Count];

      if IsFindMatch(LCol, LRow) then
      begin
        SetCol(LCol);
        SetRow(LRow);
        MakeCellVisible(LCol, LRow);
        UpdateFindMatchInfo;
        Invalidate;

        Exit(True);
      end;
    end;
  finally
    LCols.Free;
  end;
end;

function TCustomGrid.FindNext: Boolean;
begin
  Result := FindStep(True);
end;

function TCustomGrid.FindPrevious: Boolean;
begin
  Result := FindStep(False);
end;

procedure TCustomGrid.UpdateFindMatchInfo;
begin
  FFindMatchInfo := '';
  if FFindText = '' then
  begin
    Exit;
  end;

  { 주의: 전수 집계에 상한을 둔다 — 가상 모드나 수십만 행에서 매 입력마다 전부 세면
    타이핑이 끊긴다. 상한을 넘으면 '999+' 로 알린다. }
  const LMaxScan = 20000;

  var LCount := 0;
  var LCurrent := 0;
  var LScanned := 0;
  var LRows := GetRowCount;

  for var LRow := 0 to LRows - 1 do
  begin
    for var LCol := 0 to FColumns.Count - 1 do
    begin
      if not FColumns[LCol].Visible then
      begin
        Continue;
      end;

      Inc(LScanned);
      if LScanned > LMaxScan then
      begin
        Break;
      end;

      if IsFindMatch(LCol, LRow) then
      begin
        Inc(LCount);
        if (LRow = FRow) and (LCol = FCol) then
        begin
          LCurrent := LCount;
        end;
      end;
    end;

    if LScanned > LMaxScan then
    begin
      Break;
    end;
  end;

  if LScanned > LMaxScan then
  begin
    FFindMatchInfo := Format('%d+', [LCount]);

    Exit;
  end;

  if LCount = 0 then
  begin
    FFindMatchInfo := SLangDef('grid.find.nomatch', 'No match');

    Exit;
  end;

  FFindMatchInfo := Format('%d / %d', [LCurrent, LCount]);
end;

function TCustomGrid.FilterRowHeight: Integer;
begin
  if FShowFilterRow and FShowHeader then
  begin
    Exit(MulDiv(FILTERROW_H_96, FCurrentPPI, 96));
  end;

  Result := 0;
end;

function TCustomGrid.FilterPanelHeight: Integer;
begin
  { 조건이 없으면 자리를 차지하지 않는다 — 빈 띠가 늘 떠 있으면 눈에 거슬린다. }
  if FShowFilterPanel and (FilterSummary <> '') then
  begin
    Exit(MulDiv(FILTERPANEL_H_96, FCurrentPPI, 96));
  end;

  Result := 0;
end;


function TCustomGrid.CellHighlightText(ACol: Integer): string;
begin
  { 찾기가 우선 — 지금 찾고 있는 것이 눈에 먼저 들어와야 한다. }
  if FFindText <> '' then
  begin
    Exit(FFindText);
  end;

  Result := '';

  if not FShowFilterRow or not Assigned(FFilterExprs) then
  begin
    Exit;
  end;

  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  var LExpr := '';
  if not FFilterExprs.TryGetValue(ACol, LExpr) then
  begin
    Exit;
  end;

  LExpr := Trim(LExpr);
  if LExpr = '' then
  begin
    Exit;
  end;

  { 숫자·날짜는 값을 견주는 것이라 셀 안에 강조할 글자가 없다. }
  if FColumns[ACol].ColumnType in [ctNumber, ctDate] then
  begin
    Exit;
  end;

  { 연산자로 시작하는 조건도 마찬가지 — '=영업' 의 '영업' 만 강조하면 완전일치라는
    뜻이 흐려지고, '<>' 는 오히려 일치하지 않는 것을 찾는 조건이다. }
  for var LOp in TArray<string>.Create('>=', '<=', '<>', '>', '<', '=') do
  begin
    if LExpr.StartsWith(LOp) then
    begin
      Exit;
    end;
  end;

  Result := LExpr;
end;

function TCustomGrid.FilterSummary: string;
begin
  Result := '';

  if Assigned(FFilterExprs) then
  begin
    for var LPair in FFilterExprs do
    begin
      if Trim(LPair.Value) = '' then
      begin
        Continue;
      end;

      if (LPair.Key < 0) or (LPair.Key >= FColumns.Count) then
      begin
        Continue;
      end;

      if Result <> '' then
      begin
        Result := Result + '  AND  ';
      end;

      Result := Result + Format('%s %s', [FColumns[LPair.Key].Title, Trim(LPair.Value)]);
    end;
  end;

  { 주의: 빌더 트리 요약도 넣는다 — 여기가 비면 FilterPanelHeight 가 0 이라 요약 패널 자체가
    안 뜬다. 행이 사라졌는데 이유도 되돌릴 버튼도 화면에 없게 된다.
    문구는 다이얼로그 트리와 같은 함수(DescribeFilterTree)로 만든다. }
  var LTree := DescribeFilterTree(FFilterTree,
    function(ACol: Integer): string
    begin
      Result := FilterColumnName(ACol);
    end);

  if LTree = '' then
  begin
    Exit;
  end;

  if Result <> '' then
  begin
    Result := Result + '  AND  ';
  end;

  Result := Result + LTree;
end;

procedure TCustomGrid.AddColumnChooserMenu(AMenu: TObject);
begin
  var LMenu := AMenu as TPopupMenu;
  if not Assigned(LMenu) or (FColumns.Count = 0) then
  begin
    Exit;
  end;

  var LSub := LMenu.AddSubmenu(SLangDef('grid.menu.columns', '열 선택'));

  for var I := 0 to FColumns.Count - 1 do
  begin
    var LCol := FColumns[I];
    var LCaption := LCol.Title;
    if LCaption = '' then
    begin
      LCaption := Format('#%d', [I]);
    end;

    { 주의: 클로저가 캡처하는 것은 팩토리 파라미터(LCol)뿐이다 — 루프 변수(I)를 직접
      캡처하면 반복마다 같은 슬롯을 공유해 마지막 컬럼만 토글된다. }
    var LItem := LSub.AddItem(LCaption, MakeColumnToggleProc(LCol));
    LItem.Checked := LCol.Visible;
  end;
end;

function TFooterFunctionHelper.ToString: string;
begin
  case Self of
    ffCount:
      Result := 'CNT';
    ffSum:
      Result := 'SUM';
    ffAverage:
      Result := 'AVG';
    ffMax:
      Result := 'MAX';
    ffMin:
      Result := 'MIN';
  else
    { ffNone }
    Result := '';
  end;
end;

procedure TCustomGrid.SetShowNewItemRow(AValue: Boolean);
begin
  if FShowNewItemRow <> AValue then
  begin
    FShowNewItemRow := AValue;
    UpdateMetrics;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetShowFooterFunction(AValue: Boolean);
begin
  if FShowFooterFunction <> AValue then
  begin
    FShowFooterFunction := AValue;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetShowFilterRow(AValue: Boolean);
begin
  if FShowFilterRow = AValue then
  begin
    Exit;
  end;

  FShowFilterRow := AValue;

  if not FShowFilterRow then
  begin
    EndFilterEdit(False);
    FFilterExprs.Clear;
    ApplyFilters;
  end;

  FPaintCacheValid := False;
  UpdateMetrics;
  Invalidate;
end;

procedure TCustomGrid.SetShowFilterPanel(AValue: Boolean);
begin
  if FShowFilterPanel = AValue then
  begin
    Exit;
  end;

  FShowFilterPanel := AValue;
  FPaintCacheValid := False;
  UpdateMetrics;
  Invalidate;
end;

procedure TCustomGrid.PaintFilterRow;
begin
  var LH := FilterRowHeight;
  if LH <= 0 then
  begin
    Exit;
  end;

  var LD := D2D;
  if LD = nil then
  begin
    Exit;
  end;

  var LTop := GetExtraTopHeight + HeaderTotalHeight;

  LD.FillRect(Rect(0, LTop, ClientWidth, LTop + LH), FColors.NavBarBg);
  LD.DrawHLine(0, ClientWidth, LTop + LH - 1, FColors.HeaderLine);

  { 컬럼 칸 — 헤더와 같은 x 레이아웃(고정/비고정·스크롤). }
  var LPad := MulDiv(4, FCurrentPPI, 96);
  var LX := IndicatorOffset - FScrollLeft;
  var LFixedRight := IndicatorOffset + FixedColsWidth;

  for var I := 0 to FColumns.Count - 1 do
  begin
    var LCol := FColumns[I];
    if not LCol.Visible then
    begin
      Continue;
    end;

    var LW := Sc96(LCol.Width);
    var LCellX := LX;
    if IsFixedCol(I) then
    begin
      LCellX := LX + FScrollLeft;
    end;

    if (LCellX + LW > IndicatorOffset) and (LCellX < ClientWidth) then
    begin
      var LRect := Rect(LCellX, LTop, LCellX + LW, LTop + LH - 1);

      { 고정 컬럼 영역을 침범하지 않도록 클립 }
      if not IsFixedCol(I) and (LRect.Left < LFixedRight) then
      begin
        LRect.Left := LFixedRight;
      end;

      if LRect.Right > LRect.Left then
      begin
        LD.DrawVLine(LRect.Right - 1, LTop, LTop + LH - 1, FColors.HeaderLine);

        var LExpr := '';
        if Assigned(FFilterExprs) then
        begin
          FFilterExprs.TryGetValue(I, LExpr);
        end;

        if not LCol.Filterable then
        begin
          { 필터를 걸 수 없는 컬럼은 칸을 비워 둔다(입력 가능한 것처럼 보이지 않게). }
          Continue;
        end;

        if LExpr <> '' then
        begin
          LD.DrawTextRect(Rect(LRect.Left + LPad, LRect.Top, LRect.Right - LPad, LRect.Bottom),
            LExpr, LCol.Alignment, FColors.NavBarText);
        end
        else
        begin
          LD.DrawTextRect(Rect(LRect.Left + LPad, LRect.Top, LRect.Right - LPad, LRect.Bottom),
            SLangDef('grid.filterrow.hint', '...'), taLeftJustify, FColors.HintFont);
        end;
      end;
    end;

    Inc(LX, LW);
  end;
end;

procedure TCustomGrid.PaintFilterPanel;
begin
  var LH := FilterPanelHeight;
  if LH <= 0 then
  begin
    { 주의: 패널이 사라졌으면 '지우기' 자리도 지운다 — 남겨 두면 그 띠(데이터 하단)를 클릭할 때
      MouseDown 이 삼켜 행 선택이 안 된다. }
    FFilterPanelClearRect := TRect.Empty;

    Exit;
  end;

  var LD := D2D;
  if LD = nil then
  begin
    Exit;
  end;

  var LTop := ClientHeight - GetExtraBottomHeight - LH;

  LD.FillRect(Rect(0, LTop, ClientWidth, LTop + LH), FColors.NavBarBg);
  LD.DrawHLine(0, ClientWidth, LTop, FColors.HeaderLine);

  var LPad := MulDiv(8, FCurrentPPI, 96);
  var LClearText := SLangDef('grid.filterpanel.clear', 'Clear');
  var LClearW := LD.TextWidth(LClearText) + LPad * 2;

  FFilterPanelClearRect := Rect(ClientWidth - LPad - LClearW, LTop + Sc96(PAD_XS_96),
    ClientWidth - LPad, LTop + LH - Sc96(PAD_XS_96));
  LD.DrawTextRect(FFilterPanelClearRect, LClearText, taCenter, FColors.Selection);

  LD.DrawTextRect(Rect(LPad, LTop, FFilterPanelClearRect.Left - LPad, LTop + LH),
    FilterSummary, taLeftJustify, FColors.NavBarText);
end;

procedure TCustomGrid.BeginFilterEdit(ACol: Integer);
begin
  if (ACol < 0) or (ACol >= FColumns.Count) or not FColumns[ACol].Filterable then
  begin
    Exit;
  end;

  if not Assigned(FFilterEdit) then
  begin
    var LEdit := TEdit.Create(Self);
    LEdit.Parent := Self;      { Parent 먼저 — 핸들 확보 }
    LEdit.Standalone := False; { 셀 안에 들어가는 입력란 — 테두리 없이 좁은 패딩 }
    { 주의: 클리어(×) 버튼은 남긴다 — 셀 편집기와 달리 필터 칸에서는 "조건을 지운다" 가
      잦은 동작이라, 글자를 지우는 것보다 한 번에 비우는 편이 빠르다.
      누르면 OnChange 가 돌아 필터도 곧바로 풀린다. }
    LEdit.ShowClearButton := True;
    { 주의: 조건은 <b>치는 즉시</b> 반영한다. Enter 를 기다리면 안 된다 —
      한글은 조합 중 Enter 를 IME 가 확정에 써 버려 OnKeyDown 까지 오지 않는다.
      사용자에게는 "값을 넣었는데 아무 일도 안 일어나는" 상태로 보인다.
      OnCompositionChange 도 함께 걸어 조합 중인 글자까지 즉시 반영한다. }
    LEdit.OnChange := FilterEditChanged;
    LEdit.OnCompositionChange := FilterEditChanged;
    LEdit.OnKeyDown := FilterEditKeyDown;
    { 주의: 포커스를 잃을 때도 확정한다 — Enter 를 눌러야만 반영되면, 조건을 치고 그리드를
      클릭한 사용자에게는 "필터가 동작하지 않는다" 로 보인다. }
    LEdit.OnExit := FilterEditExit;
    FFilterEdit := LEdit;
  end;

  FFilterEditCol := ACol;

  var LExpr := '';
  if Assigned(FFilterExprs) then
  begin
    FFilterExprs.TryGetValue(ACol, LExpr);
  end;

  { 칸 위치 계산 — PaintFilterRow 와 같은 x 규칙. }
  var LTop := GetExtraTopHeight + HeaderTotalHeight;
  var LX := IndicatorOffset - FScrollLeft;
  for var I := 0 to ACol - 1 do
  begin
    if FColumns[I].Visible then
    begin
      Inc(LX, Sc96(FColumns[I].Width));
    end;
  end;

  if IsFixedCol(ACol) then
  begin
    LX := LX + FScrollLeft;
  end;

  var LEditCtl := TEdit(FFilterEdit);
  LEditCtl.Text := LExpr;
  LEditCtl.SetBounds(LX, LTop, Sc96(FColumns[ACol].Width), FilterRowHeight - 1);
  LEditCtl.Visible := True;
  if LEditCtl.CanFocus then
  begin
    LEditCtl.SetFocus;
    LEditCtl.SelectAll;
  end;
end;

procedure TCustomGrid.EndFilterEdit(AAccept: Boolean);
begin
  if not Assigned(FFilterEdit) or not TEdit(FFilterEdit).Visible then
  begin
    Exit;
  end;

  { 주의: 조합 중인 글자까지 읽는다 — 한글을 치고 Enter 를 누르면 IME 가 그 Enter 로 조합을
    확정하는데, Text 만 보면 확정 직전 값이라 마지막 글자가 빠진다. }
  var LText := Trim(TEdit(FFilterEdit).TextWithComposition);
  var LCol := FFilterEditCol;

  TLog.Instance.Debug(SRes(@SGridFilterCommitFormat, [LCol, BoolToStr(AAccept, True), LText]), 'GRID');

  TEdit(FFilterEdit).Visible := False;
  FFilterEditCol := -1;

  if not AAccept then
  begin
    Invalidate;

    Exit;
  end;

  if LText = '' then
  begin
    FFilterExprs.Remove(LCol);
  end
  else
  begin
    FFilterExprs.AddOrSetValue(LCol, LText);
  end;

  ApplyFilters;
  Invalidate;
end;

procedure TCustomGrid.FilterEditKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  case AKey of
    VK_RETURN:
      begin
        EndFilterEdit(True);
        AKey := 0;
      end;

    VK_ESCAPE:
      begin
        EndFilterEdit(False);
        AKey := 0;
      end;
  end;
end;

procedure TCustomGrid.FilterEditChanged(ASender: TObject);
begin
  if not Assigned(FFilterEdit) or (FFilterEditCol < 0) then
  begin
    Exit;
  end;

  { 조합 중인 글자까지 읽는다 — '영'만 쳤을 때도 바로 걸러져야 한다. }
  var LText := Trim(TEdit(FFilterEdit).TextWithComposition);

  var LOld := '';
  FFilterExprs.TryGetValue(FFilterEditCol, LOld);
  if LOld = LText then
  begin
    Exit;
  end;

  if LText = '' then
  begin
    FFilterExprs.Remove(FFilterEditCol);
  end
  else
  begin
    FFilterExprs.AddOrSetValue(FFilterEditCol, LText);
  end;

  TLog.Instance.Debug(SRes(@SGridFilterInputFormat, [FFilterEditCol, LText]), 'GRID');

  { 주의: 입력란은 닫지 않는다 — 계속 타이핑하는 중이다. }
  ApplyFilters;
end;

procedure TCustomGrid.FilterEditExit(ASender: TObject);
begin
  EndFilterEdit(True);
end;

procedure TCustomGrid.CMGridFilterEdit(var AMsg: TMessage);
begin
  BeginFilterEdit(AMsg.WParam);
end;

procedure TCustomGrid.PaintFindPanel;
begin
  var LH := FindPanelHeight;
  if LH <= 0 then
  begin
    Exit;
  end;

  var LD := D2D;
  if LD = nil then
  begin
    Exit;
  end;

  var LTop := GroupBoxHeight;   { 그룹박스 아래에 붙는다 }

  LD.FillRect(Rect(0, LTop, ClientWidth, LTop + LH), FColors.NavBarBg);
  LD.DrawHLine(0, ClientWidth, LTop + LH - 1, FColors.HeaderLine);

  var LPad := MulDiv(8, FCurrentPPI, 96);
  var LCloseW := MulDiv(16, FCurrentPPI, 96);

  { 닫기(×) — 우측 끝 }
  FFindCloseRect := Rect(ClientWidth - LPad - LCloseW, LTop + (LH - LCloseW) div 2,
    ClientWidth - LPad, LTop + (LH + LCloseW) div 2);

  if FFindCloseHover then
  begin
    LD.FillRect(FFindCloseRect, FColors.Selection, 0.35);
  end;

  LD.DrawClose((FFindCloseRect.Left + FFindCloseRect.Right) div 2,
    (FFindCloseRect.Top + FFindCloseRect.Bottom) div 2,
    LCloseW div 2, FColors.NavBarText);

  { 일치 개수 — 닫기 버튼 왼쪽 }
  if FFindMatchInfo <> '' then
  begin
    var LInfoW := LD.TextWidth(FFindMatchInfo) + LPad;
    var LInfoRect := Rect(FFindCloseRect.Left - LPad - LInfoW, LTop,
      FFindCloseRect.Left - LPad, LTop + LH);
    LD.DrawTextRect(LInfoRect, FFindMatchInfo, taRightJustify, FColors.NavBarText);
  end;
end;

procedure TCustomGrid.UpdateFindEditBounds;
begin
  if not FShowFindPanel then
  begin
    if Assigned(FFindEdit) then
    begin
      TEdit(FFindEdit).Visible := False;
    end;

    Exit;
  end;

  if not Assigned(FFindEdit) then
  begin
    { 주의: 입력란은 직접 그리지 않고 TEdit 을 얹는다 — IME(한글 조합)·선택·클립보드를
      직접 만들면 그리드가 편집기 하나를 더 갖는 셈이 된다. }
    var LEdit := TEdit.Create(Self);
    LEdit.Parent := Self;      { 주의: Parent 를 먼저 — 핸들이 있어야 SetBounds/SetFocus 가 산다 }
    LEdit.TextHint := SLangDef('grid.find.hint', 'Find...');
    LEdit.OnChange := FindEditChanged;
    { 주의: 한글은 조합이 끝나야 OnChange 가 온다 — 조합 중에도 찾아 주려면 이 이벤트가 필요하다.
      '김'을 치는 동안 아무 반응이 없으면 증분 검색이 아니다. }
    LEdit.OnCompositionChange := FindEditChanged;
    LEdit.OnKeyDown := FindEditKeyDown;
    FFindEdit := LEdit;
  end;

  var LH := FindPanelHeight;
  var LPad := MulDiv(8, FCurrentPPI, 96);
  var LEditH := MulDiv(22, FCurrentPPI, 96);
  var LEditW := MulDiv(220, FCurrentPPI, 96);
  var LTop := GroupBoxHeight + (LH - LEditH) div 2;

  TEdit(FFindEdit).SetBounds(LPad, LTop, LEditW, LEditH);
  TEdit(FFindEdit).Visible := True;
end;

procedure TCustomGrid.SetRowPreviewHeight(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FRowPreviewHeight = AValue then
  begin
    Exit;
  end;

  FRowPreviewHeight := AValue;

  { 행 높이가 달라졌다 — 스크롤 범위까지 다시 잡아야 마지막 행이 잘리지 않는다. }
  UpdateScrollBars;
  Invalidate;
end;

procedure TCustomGrid.SetShowFindPanel(AValue: Boolean);
begin
  if FShowFindPanel = AValue then
  begin
    Exit;
  end;

  FShowFindPanel := AValue;

  if not FShowFindPanel then
  begin
    { 닫을 때는 강조도 함께 걷는다 — 패널이 사라졌는데 노란 셀이 남으면 지울 방법이 없다. }
    FFindText := '';
    FFindMatchInfo := '';
  end;

  FPaintCacheValid := False;
  UpdateFindEditBounds;
  UpdateMetrics;
  Invalidate;
end;

procedure TCustomGrid.SetFindText(const AValue: string);
begin
  if FFindText = AValue then
  begin
    Exit;
  end;

  FFindText := AValue;

  { 증분 검색 — 입력 즉시 첫 일치로 옮긴다. 이미 보고 있는 셀이 일치하면 그대로 둔다
    (한 글자 칠 때마다 화면이 튀지 않게). }
  if (FFindText <> '') and not IsFindMatch(FCol, FRow) then
  begin
    FindStep(True);
  end;

  UpdateFindMatchInfo;
  Invalidate;
end;

procedure TCustomGrid.FindEditChanged(ASender: TObject);
begin
  if Assigned(FFindEdit) then
  begin
    { 주의: TextWithComposition — 조합 중인 글자까지 포함한다. Text 만 읽으면 한글을 다 치고
      확정하기 전까지 검색어가 비어 있다. }
    SetFindText(TEdit(FFindEdit).TextWithComposition);
  end;
end;

procedure TCustomGrid.FindEditKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  case AKey of
    VK_RETURN:
      begin
        if ssShift in AShift then
        begin
          FindPrevious;
        end
        else
        begin
          FindNext;
        end;

        AKey := 0;
      end;

    VK_F3:
      begin
        if ssShift in AShift then
        begin
          FindPrevious;
        end
        else
        begin
          FindNext;
        end;

        AKey := 0;
      end;

    VK_ESCAPE:
      begin
        HideFind;
        AKey := 0;
      end;
  end;
end;

procedure TCustomGrid.ShowFind;
begin
  ShowFindPanel := True;

  if Assigned(FFindEdit) and TEdit(FFindEdit).CanFocus then
  begin
    TEdit(FFindEdit).SetFocus;
    TEdit(FFindEdit).SelectAll;
  end;
end;

procedure TCustomGrid.HideFind;
begin
  ShowFindPanel := False;

  if CanFocus then
  begin
    SetFocus;
  end;
end;

function TCustomGrid.GetExtraBottomHeight: Integer;
begin
  Result := 0;
end;

function TCustomGrid.Sc96(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, FCurrentPPI, 96);
end;

function TCustomGrid.ColResizeEdgeAt(X, Y: Integer): Integer;
begin
  Result := -1;
  if not (goColResize in FOptions) then
  begin
    Exit;
  end;

  for var LSlot in CellSlots do
  begin
    var LEdge := SlotScreenX(LSlot) + LSlot.Width;
    if Abs(X - LEdge) > ResizeHitZone then
    begin
      Continue;
    end;

    var LHR := HeaderColRect(LSlot.Col);
    if LHR.IsEmpty or (Y < LHR.Top) or (Y >= LHR.Bottom) then
    begin
      Continue;
    end;

    Exit(LSlot.Col);
  end;
end;

procedure TCustomGrid.CMDesignHitTest(var AMsg: TCMDesignHitTest);
begin
  { 끄는 중(열 폭·열 순서)에는 계속 받는다 — 놓기(MouseUp)까지 그리드가 받아야 끝난다.
    열 경계는 단추를 누르지 않아도 받아 크기 조절 커서를 보인다. }
  if FResizing or (FDraggingCol >= 0) or (ColResizeEdgeAt(AMsg.XPos, AMsg.YPos) >= 0) then
  begin
    AMsg.Result := 1;
    Exit;
  end;

  { 열 머리글 — 고르기·끌기(DesignItemAt). }
  inherited;
end;

function TCustomGrid.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;

  if IsBandAreaPos(AX, AY) then
  begin
    Exit;
  end;

  var LCol := HeaderColAtPos(AX, AY);
  if (LCol >= 0) and (LCol < FColumns.Count) then
  begin
    Result := FColumns[LCol];
  end;
end;

function TCustomGrid.DesignOwnsMouse: Boolean;
begin
  Result := True;
end;

function TCustomGrid.ResizeHitZone: Integer;
begin
  Result := Sc96(RESIZE_HIT_ZONE_96);
end;

function TCustomGrid.SortBtnW: Integer;
begin
  Result := Sc96(SORT_BTN_W_96);
end;

function TCustomGrid.FilterBtnW: Integer;
begin
  Result := Sc96(FILTER_BTN_W_96);
end;

function TCustomGrid.HasFilterBtn(AColIndex: Integer): Boolean;
begin
  Result := (goFiltering in FOptions) and (AColIndex >= 0) and (AColIndex < FColumns.Count) and
    FColumns[AColIndex].Filterable;
end;

function TCustomGrid.SortBtnShift(AColIndex: Integer): Integer;
begin
  Result := 0;
  if HasFilterBtn(AColIndex) then
  begin
    Result := FilterBtnW;
  end;
end;

function TCustomGrid.ScaledAutoFitPadding: Integer;
begin
  Result := Sc96(FAutoFitPadding);
end;

function TCustomGrid.GroupBoxHeight: Integer;
begin
  { 주의: CanGroup 을 함께 본다 — 못 하는 일에 자리를 내주면 사용자가 끌어다 놓고 기다린다. }
  if FShowGroupByBox and CanGroup then
    Result := Sc96(GROUPBOX_H_96)
  else
    Result := 0;
end;

procedure TCustomGrid.SetShowGroupByBox(AValue: Boolean);
begin
  if FShowGroupByBox = AValue then
    Exit;

  FShowGroupByBox := AValue;
  FPaintCacheValid := False;
  FCachedIndicatorOffset := 0;
  UpdateMetrics;        { ContentTop 변경 → FVisibleRowCount 재계산(SetShowHeader/Footer 패턴) }
  UpdateScrollBars;
  Invalidate;
end;

procedure TCustomGrid.SetShowGroupSummaries(AValue: Boolean);
begin
  if FShowGroupSummaries = AValue then
    Exit;

  FShowGroupSummaries := AValue;
  { False→True 전환 시 FGroupAggCache 가 비어 있으므로 재빌드해야 요약이 표시된다 }
  if IsGrouped then
    RebuildRows;

  Invalidate;
end;

function TCustomGrid.GroupBoxChipHit(AX, AY: Integer; out AChipIndex: Integer;
  out AIsClose: Boolean): Boolean;
begin
  Result := False;
  AChipIndex := -1;
  AIsClose := False;

  { × 버튼 우선 판정 (칩 body보다 작은 영역) }
  for var I := 0 to High(FGroupChipCloseRects) do
  begin
    if PtInRect(FGroupChipCloseRects[I], Point(AX, AY)) then
    begin
      AChipIndex := I;
      AIsClose := True;
      Result := True;
      Exit;
    end;
  end;

  { 칩 body 판정 }
  for var I := 0 to High(FGroupChipRects) do
  begin
    if PtInRect(FGroupChipRects[I], Point(AX, AY)) then
    begin
      AChipIndex := I;
      AIsClose := False;
      Result := True;
      Exit;
    end;
  end;
end;

procedure TCustomGrid.PaintGroupByBox;
begin
  var LH := GroupBoxHeight;
  if LH <= 0 then
    Exit;

  var LD := D2D;
  if LD = nil then
    Exit;

  { 밴드 배경 }
  LD.FillRect(Rect(0, 0, ClientWidth, LH), FColors.NavBarBg);
  { 하단 경계선 }
  LD.DrawHLine(0, ClientWidth, LH - 1, FColors.HeaderLine);

  SetLength(FGroupChipRects, 0);
  SetLength(FGroupChipCloseRects, 0);
  FGroupByCloseRect := Rect(0, 0, 0, 0);

  if FGroupColumns.Count = 0 then
  begin
    var LPH := MulDiv(8, FCurrentPPI, 96);
    var LPlaceholderRect := Rect(LPH, 0, ClientWidth - LPH, LH);
    LD.DrawTextRect(LPlaceholderRect,
      SLangDef('grid.group.dropzone', '이 곳에 열 머리글을 끌어다 놓으면 그 열로 묶습니다'),
      taLeftJustify, FColors.NavBarText, 0.45);
    Exit;
  end;

  var LPadX := MulDiv(CHIP_PAD_X_96, FCurrentPPI, 96);
  var LCloseW := MulDiv(CHIP_CLOSE_W_96, FCurrentPPI, 96);
  var LArrowW := MulDiv(CHIP_ARROW_W_96, FCurrentPPI, 96);
  var LRadius := MulDiv(CHIP_RADIUS_96, FCurrentPPI, 96);
  var LChipMarginV := MulDiv(5, FCurrentPPI, 96);
  var LChipH := LH - LChipMarginV * 2;
  var LChipTop := LChipMarginV;
  var LGapBetween := MulDiv(16, FCurrentPPI, 96);   { 칩 사이 간격 — 연결자 '>' 가 들어갈 폭 확보 }

  SetLength(FGroupChipRects, FGroupColumns.Count);
  SetLength(FGroupChipCloseRects, FGroupColumns.Count);

  var LX := MulDiv(8, FCurrentPPI, 96);
  for var I := 0 to FGroupColumns.Count - 1 do
  begin
    var LColIdx := FGroupColumns[I];
    var LTitle := '';
    if (LColIdx >= 0) and (LColIdx < FColumns.Count) then
      LTitle := FColumns[LColIdx].Title;

    { 칩 폭 = 좌패딩 + 텍스트 + 화살표 + × + 우패딩 }
    var LTextW := LD.TextWidth(LTitle);
    var LChipW := LPadX + LTextW + LArrowW + LCloseW + LPadX;
    var LChipRect := Rect(LX, LChipTop, LX + LChipW, LChipTop + LChipH);
    FGroupChipRects[I] := LChipRect;

    { 칩 배경 (Selection 색 반투명) }
    LD.FillRoundRect(LChipRect, LRadius, FColors.Selection, 0.3);

    { 제목 텍스트 }
    var LTitleRect := Rect(LChipRect.Left + LPadX, LChipRect.Top,
      LChipRect.Right - LArrowW - LCloseW, LChipRect.Bottom);
    LD.DrawTextRect(LTitleRect, LTitle, taLeftJustify, FColors.NavBarText, 1.0, 0, False);

    { 정렬 화살표 }
    var LSortOrder := soNone;
    if (LColIdx >= 0) and (LColIdx < FColumns.Count) then
      LSortOrder := FColumns[LColIdx].FSortOrder;

    if LSortOrder <> soNone then
    begin
      var LArrowAreaLeft := LChipRect.Right - LArrowW - LCloseW;
      var LArrowX := LArrowAreaLeft + (LArrowW - 8) div 2;
      var LArrowY := (LChipRect.Top + LChipRect.Bottom) div 2;
      PaintSortIndicator(LArrowX, LArrowY, LSortOrder);
    end;

    { × 버튼 — 중심에 두 대각선으로 렌더 }
    var LCloseRect := Rect(LChipRect.Right - LCloseW, LChipRect.Top,
      LChipRect.Right, LChipRect.Bottom);
    FGroupChipCloseRects[I] := LCloseRect;
    var LChipXCX := (LCloseRect.Left + LCloseRect.Right) div 2;
    var LChipXCY := (LCloseRect.Top + LCloseRect.Bottom) div 2;
    LD.DrawClose(LChipXCX, LChipXCY, MulDiv(6, FCurrentPPI, 96), FColors.NavBarText, 0.85, STROKE_THIN);

    LX := LX + LChipW + LGapBetween;

    { 연결자 > }
    if I < FGroupColumns.Count - 1 then
    begin
      var LSepRect := Rect(LX - LGapBetween, 0, LX, LH);
      LD.DrawTextRect(LSepRect, '>', taCenter, FColors.NavBarText, 0.55, 0, False);
    end;
  end;

  { 밴드 우측 닫기 버튼(전체 그룹 해제) — 옵션, 호버 강조 }
  if FShowGroupByBoxClose then
  begin
    var LMargin := MulDiv(8, FCurrentPPI, 96);
    var LBtnSz := LH - MulDiv(10, FCurrentPPI, 96);
    if LBtnSz < MulDiv(14, FCurrentPPI, 96) then
      LBtnSz := MulDiv(14, FCurrentPPI, 96);

    var LBtnTop := (LH - LBtnSz) div 2;
    var LBtnRect := Rect(ClientWidth - LMargin - LBtnSz, LBtnTop,
      ClientWidth - LMargin, LBtnTop + LBtnSz);
    FGroupByCloseRect := LBtnRect;

    var LCCX := (LBtnRect.Left + LBtnRect.Right) div 2;
    var LCCY := (LBtnRect.Top + LBtnRect.Bottom) div 2;
    if FGroupByCloseHover then
      LD.FillCircle(LCCX, LCCY, LBtnSz div 2, FColors.Selection, 0.5);

    { × 마크 — 원 중심에 정확히 맞춰 캔버스 헬퍼로 렌더 }
    LD.DrawClose(LCCX, LCCY, MulDiv(6, FCurrentPPI, 96), FColors.NavBarText, 0.9, STROKE_THIN);
  end;
end;

procedure TCustomGrid.DoPaintExtraTop;
begin
  { 기본 구현 없음 }
end;

procedure TCustomGrid.DoPaintExtraBottom;
begin
  { 기본 구현 없음 }
end;

function TCustomGrid.SelectionCoversWholeRow: Boolean;
begin
  { 그리드의 기본은 행 전체 강조 — 기존 동작 유지(회귀 0). }
  Result := True;
end;

function TCustomGrid.SelectionCoversColumn(ACol: Integer): Boolean;
begin
  Result := True;
end;

function TCustomGrid.DoExtraMouseDown(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer): Boolean;
begin
  Result := False;
end;

function TCustomGrid.DoExtraMouseMove(AShift: TShiftState; AX, AY: Integer): Boolean;
begin
  Result := False;
end;

procedure TCustomGrid.DoExtraMouseUp(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  { 기본 구현 없음 }
end;

procedure TCustomGrid.DoHeaderContextMenu(ACol: Integer; const AScreenPt: TPoint);
begin
  ShowGridContextMenu(gmlHeader, ACol, -1, AScreenPt);
end;

procedure TCustomGrid.DoDataContextMenu(ARow: Integer; const AScreenPt: TPoint);
begin
  var LDataRow := -1;
  if (ARow >= 0) and (not (IsGrouped and IsGroupRow(ARow))) then
    LDataRow := MapRow(ARow);

  ShowGridContextMenu(gmlBody, FCol, LDataRow, AScreenPt);
end;

procedure TCustomGrid.DoFooterContextMenu(ACol: Integer; const AScreenPt: TPoint);
begin
  ShowGridContextMenu(gmlFooter, ACol, -1, AScreenPt);
end;

procedure TCustomGrid.SetCustomMenuItems(AValue: TGridMenuItems);
begin
  FCustomMenuItems.Assign(AValue);
end;

procedure TCustomGrid.ListCommands(AList: TControlCommands);
begin
  ListGridCommands(AList);
end;

function TCustomGrid.ShowsDefaultMenu: Boolean;
begin
  Result := False;
end;

function TCustomGrid.FillDefaultMenu(AMenu: TPopupMenu; const ASpot: TPoint): TObject;
begin
  Result := FillGridMenu(AMenu, FMenuLocation, FMenuCol, FMenuRow);
end;

{ LMenu 에 이 자리의 항목을 더한다. 돌려준 것은 항목보다 오래 살아야 한다 }
function TCustomGrid.FillGridMenu(LMenu: TPopupMenu; ALocation: TGridMenuLocation; ACol, ARow: Integer): TObject;

  { 푸터 집계함수 항목 — 클로저는 파라미터(ACaption/AFunc) + 외부 파라미터(ACol)만 캡처 }
  procedure AddFooterFunc(const ACaption: string; AFunc: TFooterFunction);
  begin
    var LItem := LMenu.AddItem(ACaption,
      procedure(Sender: TObject)
      begin
        if (ACol >= 0) and (ACol < FColumns.Count) then
        begin
          FColumns[ACol].FooterFunction := AFunc;
          Invalidate;
        end;
      end);

    if (ACol >= 0) and (ACol < FColumns.Count) then
      LItem.Checked := FColumns[ACol].FooterFunction = AFunc;
  end;

  { 사용자 지정 항목 — 클로저는 파라미터(AItem) + 외부 파라미터(ACol/ARow)만 캡처 }
  procedure AddCustomEntry(AItem: TGridMenuItem);
  begin
    var LMI := LMenu.AddItem(AItem.Caption,
      procedure(Sender: TObject)
      begin
        if Assigned(AItem.OnClick) then
          AItem.OnClick(Self, ACol, ARow);
      end);
    LMI.Enabled := AItem.Enabled;
  end;

begin
  var LFirst := LMenu.Items.Count;
  Result := nil;
  { ---- 기본 항목 ---- }
  if FDefaultPopupMenus then
  begin
    case ALocation of
      gmlHeader:
        begin
          if (ACol >= 0) and (ACol < FColumns.Count) and FColumns[ACol].Sortable then
          begin
            LMenu.AddItem(SLangDef('grid.menu.sort.asc', '오름차순 정렬'),
              procedure(Sender: TObject)
              begin
                SortByColumn(ACol, soAscending);
              end);
            LMenu.AddItem(SLangDef('grid.menu.sort.desc', '내림차순 정렬'),
              procedure(Sender: TObject)
              begin
                SortByColumn(ACol, soDescending);
              end);
            LMenu.AddItem(SLangDef('grid.menu.sort.clear', '정렬 해제'),
              procedure(Sender: TObject)
              begin
                SortByColumn(ACol, soNone);
              end);
            LMenu.AddSeparator;
          end;

          if (ACol >= 0) and (ACol < FColumns.Count) and FColumns[ACol].CanGroup and
             CanGroup and (not FGroupColumns.Contains(ACol)) then
            LMenu.AddItem(SLangDef('grid.menu.group.by', '이 열로 그룹화'),
              procedure(Sender: TObject)
              begin
                GroupByColumn(ACol);
              end);

          if (ACol >= 0) and FGroupColumns.Contains(ACol) then
            LMenu.AddItem(SLangDef('grid.menu.group.remove', '그룹에서 빼기'),
              procedure(Sender: TObject)
              begin
                UngroupColumn(ACol);
              end);

          if IsGrouped then
          begin
            LMenu.AddItem(SLangDef('grid.menu.expand.all', '모두 확장'),
              procedure(Sender: TObject)
              begin
                ExpandAllGroups;
              end);
            LMenu.AddItem(SLangDef('grid.menu.collapse.all', '모두 축소'),
              procedure(Sender: TObject)
              begin
                CollapseAllGroups;
              end);
            LMenu.AddItem(SLangDef('grid.menu.group.clear', '그룹 모두 해제'),
              procedure(Sender: TObject)
              begin
                ClearGrouping;
              end);
          end;

          if IsColumnFiltered(ACol) then
            LMenu.AddItem(SLangDef('grid.menu.filter.clear', '필터 지우기'),
              procedure(Sender: TObject)
              begin
                ClearFilter(ACol);
              end);

          LMenu.AddSeparator;
          LMenu.AddItem(SLangDef('grid.menu.column.hide', '이 열 숨기기'),
            procedure(Sender: TObject)
            begin
              if (ACol >= 0) and (ACol < FColumns.Count) then
                FColumns[ACol].Visible := False;
            end);

          { 열 선택 — 숨긴 열을 다시 꺼낼 유일한 수단이다. '열 숨기기' 만 있고
            되돌릴 길이 없으면 사용자는 열을 잃어버린 것으로 받아들인다. }
          AddColumnChooserMenu(LMenu);
        end;

      gmlBody:
        begin
          var LCommands := CommandsOf(Self);
          Result := LCommands;
          FillCommandMenu(LMenu, LCommands);
        end;

      gmlFooter:
        begin
          AddFooterFunc(SLangDef('grid.footer.sum', '합계'), ffSum);
          AddFooterFunc(SLangDef('grid.footer.avg', '평균'), ffAverage);
          AddFooterFunc(SLangDef('grid.footer.count', '개수'), ffCount);
          AddFooterFunc(SLangDef('grid.footer.min', '최소'), ffMin);
          AddFooterFunc(SLangDef('grid.footer.max', '최대'), ffMax);
          LMenu.AddSeparator;
          AddFooterFunc(SLangDef('grid.footer.none', '없음'), ffNone);
        end;
    end;
  end;

  { 앞에 아무 항목도 없던 구분선(열이 아닌 자리의 헤더 메뉴)은 뺀다 }
  while (LMenu.Items.Count > LFirst) and LMenu.Items[LFirst].IsSeparator do
    LMenu.Items[LFirst].Free;

  { ---- 사용자 지정 항목 ---- }
  var LFirstCustom := True;
  for var CI := 0 to FCustomMenuItems.Count - 1 do
  begin
    var LItem := FCustomMenuItems[CI];
    if not (ALocation in LItem.Locations) then
      Continue;

    { 기본 항목과 사용자 항목 사이 구분선 1회 }
    if LFirstCustom and (LMenu.Items.Count > 0) then
      LMenu.AddSeparator;
    LFirstCustom := False;

    if LItem.Caption = '-' then
    begin
      LMenu.AddSeparator;
      Continue;
    end;

    AddCustomEntry(LItem);
  end;
end;

procedure TCustomGrid.ShowGridContextMenu(ALocation: TGridMenuLocation;
  ACol, ARow: Integer; const AScreenPt: TPoint);
begin
  FMenuLocation := ALocation;
  FMenuCol := ACol;
  FMenuRow := ARow;

  { VCL PopupMenu 가 지정되면 그쪽 우선(VCL 기본 처리에 맡김) }
  if Assigned(PopupMenu) then
    Exit;

  if not FDefaultPopupMenus then
  begin
    { 기본 메뉴 비활성 — 사용자 항목만 있으면 표시 }
    var LHasCustom := False;
    for var CI := 0 to FCustomMenuItems.Count - 1 do
    begin
      if ALocation in FCustomMenuItems[CI].Locations then
      begin
        LHasCustom := True;
        Break;
      end;
    end;

    if not LHasCustom then
      Exit;
  end;

  var LMenu := TPopupMenu.Create(nil);
  var LKept: TObject := nil;
  try
    LKept := FillGridMenu(LMenu, ALocation, ACol, ARow);
    if LMenu.Items.Count > 0 then
      LMenu.Popup(AScreenPt.X, AScreenPt.Y);
  finally
    LMenu.Free;
    LKept.Free;
  end;
end;

procedure TCustomGrid.ClearSelectionAndNotify;
begin
  { 주의: 선택을 비웠으면 알린다. 화면 행 번호로 든 선택은 행이 지워지거나 옮겨지면 비울 수밖에 없는데,
    알리지 않으면 선택에 따라 단추를 켜고 끄는 앱에서 지운 뒤에도 단추가 켜진 채 남는다.
    묶음 중에는 알리지 않고 적어 두었다가 EndUpdate 에서 한 번 알린다. }
  var LHad := (FSelectedRows.Count > 0) or (FSelection.RangeCount > 0);
  FSelectedRows.Clear;
  FSelection.Clear;

  if not LHad then
  begin
    Exit;
  end;

  if FUpdateCount > 0 then
  begin
    FSelectionNotifyPending := True;
  end
  else
  begin
    DoSelectionChanged;
  end;
end;

procedure TCustomGrid.DoSelectionChanged;
begin
  { 주의: 선택이 바뀐 것을 보조기술에 알린다 — 올리지 않으면 이전 항목을 계속 읽는다. }
  NotifyUIAEvent(UIA_SelectionItem_ElementSelectedEventId);

  { 주의: 여기만 필드를 직접 부른다 — 나머지는 전부 이 디스패처를 거친다. }
  if Assigned(FOnSelectionChanged) then
  begin
    FOnSelectionChanged(Self);
  end;
end;

procedure TCustomGrid.ColumnNotify(AColumn: TGridColumn; AAction: TCollectionNotification);
begin
  { 기반은 슬롯만 버린다 — 나란한 배열을 들고 있는 것은 파생이다. }
  InvalidateCellSlots;

  { 주의: 지울 때는 통지가 둘(cnDeleting, cnExtracting) 온다 — 한 번만 처리한다. 컬렉션에서 빠지는 것은
    어느 길이든 cnExtracting 을 지나고, 그때 인덱스는 아직 유효하다. }
  if (AAction = cnExtracting) and not (csDestroying in ComponentState) then
  begin
    ColumnRemoving(AColumn.Index);
  end;
end;

procedure TCustomGrid.ColumnRemoving(AIndex: Integer);

  { 지워지는 열을 가리키면 -1, 그 뒤의 열이면 한 칸 당긴 번호. }
  function Shifted(ACol: Integer): Integer;
  begin
    if ACol = AIndex then
    begin
      Result := -1;
    end
    else
    if ACol > AIndex then
    begin
      Result := ACol - 1;
    end
    else
    begin
      Result := ACol;
    end;
  end;

begin
  { 주의: <b>열 번호로 묶인 것은 열이 지워질 때 함께 정리한다.</b> 남겨 두면 정렬 키·필터·그룹이 없는 열이나
    <b>옆 열</b>을 가리킨다 — 다시 조회해 컬럼을 새로 만든 뒤 머리글을 누르면 범위를 벗어나고, 옛 필터가 같은 번호의
    새 열에 조용히 걸린다. 내부 모드에서는 셀 값이 한 칸씩 옆 열로 밀린다. }
  if (AIndex < 0) or (FSortKeys = nil) then
  begin
    Exit;
  end;

  { 필터 빌더의 조건 트리와 조건부 서식 — 지워지는 열을 보던 것은 없애고, 그 뒤의 열을 보던 것은 한 칸 당긴다.
    그대로 두면 조건이 옆 열의 값으로 평가되고, 마지막 열을 보던 조건은 범위를 벗어나 모든 행을 떨군다. }
  if Assigned(FFilterTree) then
  begin
    FFilterTree.RemoveColumn(AIndex);
    FFilterTree.MoveColumn(AIndex, FColumns.Count - 1);
  end;

  if Assigned(FStyleRules) then
  begin
    for var LRuleIndex := FStyleRules.Count - 1 downto 0 do
    begin
      var LRule := FStyleRules[LRuleIndex];
      if LRule.TestColumn = AIndex then
      begin
        FStyleRules.Delete(LRuleIndex);
      end
      else
      if LRule.TestColumn > AIndex then
      begin
        LRule.TestColumn := LRule.TestColumn - 1;
      end;
    end;
  end;

  if FEditing then
  begin
    HideEditor(False);
  end;

  var LViewChanged := False;

  // 정렬
  for var K := FSortKeys.Count - 1 downto 0 do
  begin
    var LKey := FSortKeys[K];
    var LNew := Shifted(LKey.ColIndex);
    if LNew < 0 then
    begin
      FSortKeys.Delete(K);
      LViewChanged := True;
    end
    else
    begin
      LKey.ColIndex := LNew;
      FSortKeys[K] := LKey;
    end;
  end;

  // 필터(값 목록·조건식)
  if FFilters.Count > 0 then
  begin
    var LKeys := FFilters.Keys.ToArray;
    TArray.Sort<Integer>(LKeys);
    for var LCol in LKeys do
    begin
      var LNew := Shifted(LCol);
      if LNew = LCol then
      begin
        Continue;
      end;

      LViewChanged := True;
      var LPair := FFilters.ExtractPair(LCol);
      if LNew < 0 then
      begin
        LPair.Value.Free;
      end
      else
      begin
        FFilters.Add(LNew, LPair.Value);
      end;
    end;
  end;

  if FFilterExprs.Count > 0 then
  begin
    var LKeys := FFilterExprs.Keys.ToArray;
    TArray.Sort<Integer>(LKeys);
    for var LCol in LKeys do
    begin
      var LNew := Shifted(LCol);
      if LNew = LCol then
      begin
        Continue;
      end;

      LViewChanged := True;
      var LExpr := FFilterExprs[LCol];
      FFilterExprs.Remove(LCol);
      if LNew >= 0 then
      begin
        FFilterExprs.Add(LNew, LExpr);
      end;
    end;
  end;

  // 그룹
  for var K := FGroupColumns.Count - 1 downto 0 do
  begin
    var LNew := Shifted(FGroupColumns[K]);
    if LNew < 0 then
    begin
      FGroupColumns.Delete(K);
      LViewChanged := True;
    end
    else
    begin
      FGroupColumns[K] := LNew;
    end;
  end;

  // 셀 값·서식·바이너리 — 그 열의 칸을 빼서 뒤의 값이 제 열을 따라오게 한다.
  if FDataMode = gdmInternal then
  begin
    for var I := 0 to FRows.Count - 1 do
    begin
      var LRow := TRowData(FRows[I]);
      if Length(LRow.Cells) > AIndex then
      begin
        Delete(LRow.Cells, AIndex, 1);
      end;

      if Length(LRow.Styles) > AIndex then
      begin
        Delete(LRow.Styles, AIndex, 1);
      end;

      if Length(LRow.Blobs) > AIndex then
      begin
        Delete(LRow.Blobs, AIndex, 1);
      end;
    end;
  end;

  // 변경 추적도 열 번호를 든다 — 지워진 열의 것은 버리고 뒤 열의 것은 당긴다.
  if FChangeTracker <> nil then
  begin
    FChangeTracker.RemoveColumn(AIndex);
  end;

  // 실행 취소 기록은 열 번호를 들고 있다 — 지워진 열의 것을 되살릴 수 없으므로 비운다.
  FUndo.Clear;

  // 포커스 열
  if FCol > AIndex then
  begin
    Dec(FCol);
  end;

  if FCol >= FColumns.Count - 1 then
  begin
    FCol := System.Math.Max(0, FColumns.Count - 2);
  end;

  DataChanged;

  // 정렬·필터·그룹이 달라졌으면 보기를 다시 짠다. 묶음 중이면 EndUpdate 가 한다.
  if LViewChanged then
  begin
    if FUpdateCount = 0 then
    begin
      RebuildFilterMap;
      DoSort;
    end
    else
    begin
      FSortPending := True;
    end;
  end;
end;

procedure TCustomGrid.CustomSort(var AHandled: Boolean);
begin
  // 기반은 정렬 맵으로 정렬한다.
end;

procedure TCustomGrid.DoThemeChanged;
begin
  { 기본 구현 없음 — 서브클래스에서 추가 테마 처리 }
end;

procedure TCustomGrid.ThemeChanged;
begin
  { 전역 테마 변경 — gtDark/gtLight 를 전역 테마에 맞춰 갱신 후 색 재적용. }
  if IsDarkTheme then
    FTheme := gtDark
  else
    FTheme := gtLight;

  InitThemeColors(FTheme);
  DoThemeChanged;
  Invalidate;
end;

procedure TCustomGrid.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { 글쇠로 고치거나 옮기면 풍선은 걷는다(마우스가 다시 움직이면 다시 뜬다) }
  ShowCellHintAt(-1, -1, '');

  if FLoading and not FEditing then
  begin
    Key := 0;

    Exit;
  end;

  { 주의: 앱의 OnKeyDown 이 먼저, 키 하나에 한 번이다(델파이와 같다). 그리드가 먼저 하면 핸들러는 이미 옮겨 간 줄을 보고,
    그리드가 쓴 키는 0 으로 온다. }
  var LHadFocus := Focused;
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  { 핸들러가 다음 칸으로 보냈으면 이 그리드의 키가 아니다 — 편집기를 열면 포커스를 도로 가져온다 }
  if (Key = 0) or (LHadFocus and not Focused) then
  begin
    Exit;
  end;

  TakeGridKey(Key, Shift);
end;

procedure TCustomGrid.TakeGridKey(var Key: Word; Shift: TShiftState);
var
  LNewRow, LNewCol, LRowCount: Integer;
  LShift, LCtrl: Boolean;
begin
  if FEditing then
  begin
    Exit;
  end;

  LRowCount := GetRowCount;
  LNewRow := FRow;
  LNewCol := FCol;
  LShift := ssShift in Shift;
  LCtrl := ssCtrl in Shift;

  { Alt+↑↓: 현재 행을 한 칸 옮긴다. 드래그와 같은 규칙(AllowRowMove·정렬/필터/그룹 없음)을 따른다. }
  if (ssAlt in Shift) and (Key in [VK_UP, VK_DOWN]) and CanMoveRows then
  begin
    if Key = VK_UP then
    begin
      MoveCurrentRow(-1);
    end
    else
    begin
      MoveCurrentRow(1);
    end;

    Key := 0;

    Exit;
  end;

  { 찾기 — Ctrl+F 로 열고 F3/Shift+F3 로 순회한다. 패널이 닫혀 있어도 F3 는
    마지막 검색어로 계속 이동한다(편집기 관례). }
  if LCtrl and (Key = Ord('F')) then
  begin
    ShowFind;
    Key := 0;

    Exit;
  end;

  if LCtrl and (Key = Ord('V')) then
  begin
    EditPaste;
    Key := 0;

    Exit;
  end;

  if (Key = VK_F3) and (FFindText <> '') then
  begin
    if LShift then
    begin
      FindPrevious;
    end
    else
    begin
      FindNext;
    end;

    Key := 0;

    Exit;
  end;

  if (Key = VK_ESCAPE) and FShowFindPanel then
  begin
    HideFind;
    Key := 0;

    Exit;
  end;

  { Ctrl+화살표 — Excel 규칙으로 데이터 블록의 끝까지 건너뛴다. 아래 case 는 건너뛰되
    행/열 적용·Shift 범위 확장은 그대로 타야 하므로 case 의 키만 비운다. }
  var LCaseKey := Key;
  { 줄을 옮길 수 없는 그리드의 Alt+↓ 는 F4 처럼 칸의 목록을 펼친다(맨 아래) — 줄은 그대로다 }
  if (Key = VK_DOWN) and (ssAlt in Shift) and OpensByKey then
  begin
    LCaseKey := 0;
  end;

  if LCtrl and (Key in [VK_UP, VK_DOWN, VK_LEFT, VK_RIGHT]) then
  begin
    LCaseKey := 0;

    case Key of
      VK_UP:
        LNewRow := BlockEdgeRow(FCol, FRow, -1);

      VK_DOWN:
        LNewRow := BlockEdgeRow(FCol, FRow, 1);

      VK_LEFT:
      begin
        if FSelectionMode <> smRow then
        begin
          LNewCol := BlockEdgeCol(FCol, FRow, -1);
        end
        else
        begin
          FScrollLeft := 0;
          UpdateScrollBars;
          Invalidate;
        end;
      end;

      VK_RIGHT:
      begin
        if FSelectionMode <> smRow then
        begin
          LNewCol := BlockEdgeCol(FCol, FRow, 1);
        end
        else
        begin
          FScrollLeft := Max(0, TotalColumnsWidth - (DataRight - IndicatorOffset));
          UpdateScrollBars;
          Invalidate;
        end;
      end;
    end;
  end;

  case LCaseKey of
    VK_UP:
    begin
      { 주의: 다중 줄이면 같은 행의 위 줄로 먼저 간다 — 없을 때만 행을 옮긴다. }
      var LUpCol: Integer;
      if NextCellLine(FCol, -1, LUpCol) then
      begin
        LNewCol := LUpCol;
      end
      else
      begin
        LNewRow := Max(0, FRow - 1);

        { 행을 넘을 때는 반대쪽 끝 줄로 되감는다 — 그러지 않으면 화면상 두 칸을 건너뛴다. }
        if (LNewRow <> FRow) and (RowLineCount > 1) then
        begin
          var LWrapUp := NearestColInLine(FCol, RowLineCount - 1);
          if LWrapUp >= 0 then
          begin
            LNewCol := LWrapUp;
          end;
        end;
      end;
    end;

    VK_DOWN:
    begin
      var LDnCol: Integer;
      if NextCellLine(FCol, 1, LDnCol) then
      begin
        LNewCol := LDnCol;
      end
      else
      begin
        LNewRow := Min(LRowCount - 1, FRow + 1);

        if (LNewRow <> FRow) and (RowLineCount > 1) then
        begin
          var LWrapDn := NearestColInLine(FCol, 0);
          if LWrapDn >= 0 then
          begin
            LNewCol := LWrapDn;
          end;
        end;
      end;
    end;

    VK_LEFT:
    begin
      if IsGrouped and IsGroupRow(FRow) and (GroupRowAt(FRow).Kind = drGroupHeader) then
      begin
        { 그룹헤더 ← : 접기 }
        var LGRLeft := GroupRowAt(FRow);
        if not FCollapsedGroups.ContainsKey(LGRLeft.PathKey) then
        begin
          FCollapsedGroups.AddOrSetValue(LGRLeft.PathKey, True);
          RebuildRows;
          var LRCLeft := GetRowCount;
          if FRow >= LRCLeft then
            FRow := Max(0, LRCLeft - 1);
          if FTopRow >= LRCLeft then
            FTopRow := Max(0, LRCLeft - 1);
          UpdateScrollBars;
          Invalidate;
        end;
        Key := 0;
      end
      else
      begin
        if FSelectionMode <> smRow then
          LNewCol := NextCellCol(FCol, -1)
        else
        begin
          FScrollLeft := Max(0, FScrollLeft - 40);
          UpdateScrollBars;
          Invalidate;
        end;
      end;
    end;

    VK_RIGHT:
    begin
      if IsGrouped and IsGroupRow(FRow) and (GroupRowAt(FRow).Kind = drGroupHeader) then
      begin
        { 그룹헤더 → : 펼치기 }
        var LGRRight := GroupRowAt(FRow);
        if FCollapsedGroups.ContainsKey(LGRRight.PathKey) then
        begin
          FCollapsedGroups.Remove(LGRRight.PathKey);
          RebuildRows;
          UpdateScrollBars;
          Invalidate;
        end;
        Key := 0;
      end
      else
      begin
        if FSelectionMode <> smRow then
          LNewCol := NextCellCol(FCol, 1)
        else
        begin
          FScrollLeft := Min(FScrollLeft + 40,
            Max(0, TotalColumnsWidth - (DataRight - IndicatorOffset)));
          UpdateScrollBars;
          Invalidate;
        end;
      end;
    end;

    VK_PRIOR:
      LNewRow := Max(0, FRow - FVisibleRowCount);

    VK_NEXT:
      LNewRow := Min(LRowCount - 1, FRow + FVisibleRowCount);

    VK_HOME:
    begin
      if LCtrl then
        LNewRow := 0
      else
      if FSelectionMode <> smRow then
      begin
        var LFirstCol := DisplayedColFrom(-1, 1);
        if LFirstCol >= 0 then
        begin
          LNewCol := LFirstCol;
        end;
      end;
    end;

    VK_END:
    begin
      if LCtrl then
        LNewRow := LRowCount - 1
      else
      if FSelectionMode <> smRow then
      begin
        var LLastCol := DisplayedColFrom(FColumns.Count, -1);
        if LLastCol >= 0 then
        begin
          LNewCol := LLastCol;
        end;
      end;
    end;

    VK_RETURN:
    begin
      if IsGrouped and IsGroupRow(FRow) and (GroupRowAt(FRow).Kind = drGroupHeader) then
      begin
        { 그룹헤더 Enter: 접기/펼치기 토글 }
        ToggleGroupCollapse(GroupRowAt(FRow).PathKey);
        Key := 0;
      end
      else
      begin
        if CanEdit then
          PostMessage(Handle, WM_GRID_SHOWEDITOR, 0, 0);
        Key := 0;
      end;
    end;

    VK_F2:
    begin
      if CanEdit then
        PostMessage(Handle, WM_GRID_SHOWEDITOR, 0, 0);
      Key := 0;
    end;

    VK_DELETE:
    begin
      { ekProgress/ekButton 은 읽기전용 — Delete 로 값 삭제 금지.
        ekImage 는 이제 편집 가능하므로(경로 선택) Delete 로 비우는 것도 허용한다. }
      if CanEdit and (not (GetEffectiveEditorKind(FCol) in [ekProgress, ekButton])) then
      begin
        var LDelDataRow := MapRow(FRow);
        var LDelOld := GetCell(FCol, LDelDataRow);

        // 비우는 것도 편집이다 — 앱의 검증이 빈 값을 거부하면 비우지 않는다(EditCellValue 의 주의 참조).
        var LDelError: string;
        if (LDelOld <> '') and DoValidateEdit(FCol, LDelDataRow, '', LDelError) then
        begin
          if FChangeTracker <> nil then
            FChangeTracker.TrackCellChange(FCol, LDelDataRow, LDelOld, '');
          BeginUndoBatch;
          try
            SetCell(FCol, LDelDataRow, '');
            DoEditCommitted(FCol, LDelDataRow, LDelOld, '');
          finally
            EndUndoBatch;
          end;
          Invalidate;
        end;
      end;
    end;

    VK_APPS:
    begin
      if (FRow >= 0) and (FRow < LRowCount) and
         (FCol >= 0) and (FCol < FColumns.Count) then
      begin
        var LCellR := CellRect(FCol, FRow);
        var LScreenPt := ClientToScreen(Point(LCellR.Left, LCellR.Bottom));
        DoDataContextMenu(FRow, LScreenPt);
      end;
      Key := 0;
    end;

    VK_TAB:
    begin
      if FTabNavigatesOut then
      begin
        { Tab을 다이얼로그 시스템에 전달하여 다음 컨트롤로 이동 }
      end
      else
      if LCtrl or (FSelectionMode = smRow) then
      begin
        { 행을 고르는 그리드에는 옆 칸이 없다 }
        LeaveByTab(Shift);
        Key := 0;

        Exit;
      end
      else
      begin
        Key := 0;
        if not NextCellByKey(VK_TAB, Shift, LNewCol, LNewRow) then
        begin
          Exit;
        end;
      end;
    end;
  end;

  { PgDn·Ctrl+End 는 마지막 레코드로 간다. 그 아래 새 행에 서면 데이터셋은 앞의 레코드에 남아, 고른 줄과 저장·삭제할
    레코드가 달라진다. 새 행에는 마지막 줄에서 ↓ 로 간다. }
  if ((Key = VK_NEXT) or ((Key = VK_END) and LCtrl)) and (LNewRow > 0) and (LNewRow <> FRow) and
    IsAppendRow(MapRow(LNewRow)) then
  begin
    LNewRow := LNewRow - 1;
  end;

  { Shift+F10: 컨텍스트 메뉴 (Windows 표준 단축키) }
  if (Key = VK_F10) and LShift then
  begin
    if (FRow >= 0) and (FRow < LRowCount) and
       (FCol >= 0) and (FCol < FColumns.Count) then
    begin
      var LCellR := CellRect(FCol, FRow);
      var LScreenPt := ClientToScreen(Point(LCellR.Left, LCellR.Bottom));
      DoDataContextMenu(FRow, LScreenPt);
    end;
    Key := 0;
  end;

  { Ctrl+0: NULL 설정 }
  if (Key = Ord('0')) and LCtrl and CanEdit then
  begin
    { 주의: NULL 로 만드는 것도 편집이다 — Delete 와 같은 관문을 지난다. 값이 없는 줄(새 항목 행)과 값을 직접 쓰지
      않는 칸(진행 막대·단추·체크)에서는 하지 않고, 앱의 검증이 빈 값을 거부하면 하지 않는다. }
    var LNullDataRow := MapRow(FRow);
    var LNullError: string;
    if (LNullDataRow >= 0) and
       (not (GetEffectiveEditorKind(FCol) in [ekProgress, ekButton, ekCheckBox])) and
       (GetCell(FCol, LNullDataRow) <> NullMarker) and
       DoValidateEdit(FCol, LNullDataRow, '', LNullError) then
    begin
      var LNullOld := GetCell(FCol, LNullDataRow);
      if FChangeTracker <> nil then
      begin
        FChangeTracker.TrackCellChange(FCol, LNullDataRow, LNullOld, NullMarker);
      end;

      BeginUndoBatch;
      try
        SetCell(FCol, LNullDataRow, NullMarker);
        DoEditCommitted(FCol, LNullDataRow, LNullOld, NullMarker);
      finally
        EndUndoBatch;
      end;
      Invalidate;
    end;

    Key := 0;
  end;

  { Ctrl+Z: 실행취소 / Ctrl+Y·Ctrl+Shift+Z: 다시하기 }
  if (Key = Ord('Z')) and LCtrl then
  begin
    if LShift then
    begin
      Redo;
    end
    else
    begin
      Undo;
    end;

    Key := 0;
  end;

  if (Key = Ord('Y')) and LCtrl then
  begin
    Redo;
    Key := 0;
  end;

  { Ctrl+C: 복사 }
  if (Key = Ord('C')) and LCtrl then
  begin
    CopyToClipboard;
    Key := 0;
  end;

  { Ctrl+A: 전체 선택 }
  if (Key = Ord('A')) and LCtrl and IsMultiSelect then
  begin
    if FSelectionMode = smRow then
    begin
      FSelectedRows.Clear;
      for var I := 0 to LRowCount - 1 do
        FSelectedRows.Add(I);
    end
    else
    begin
      // 행이나 열이 없으면 고를 칸이 없다(뒤집힌 경계는 범위가 「정규화」해 없는 칸을 골라 버린다).
      if (LRowCount > 0) and (FColumns.Count > 0) then
      begin
        FSelection.SelectRange(TGridRange.Create(0, 0, FColumns.Count - 1, LRowCount - 1));
      end
      else
      begin
        FSelection.Clear;
      end;
    end;
    Invalidate;
    DoSelectionChanged;
    Key := 0;
  end;

  { 행/열 변경 적용 }
  if (LNewRow <> FRow) or (LNewCol <> FCol) then
  begin
    if IsMultiSelect and LShift then
    begin
      if FSelectionMode = smRow then
      begin
        { Shift+이동: 앵커 행부터 목표 행까지 범위 선택 }
        FSelectedRows.Clear;
        for var I := Min(FSelAnchorRow, LNewRow) to Max(FSelAnchorRow, LNewRow) do
          FSelectedRows.Add(I);
      end
      else
      begin
        { Shift+이동: 앵커 셀부터 목표 셀까지 사각 범위 선택 }
        FSelection.SelectRange(TGridRange.Create(FSelAnchorCol, FSelAnchorRow, LNewCol, LNewRow));
      end;
    end
    else
    begin
      { 일반 이동 — 앵커도 갱신 }
      FSelectedRows.Clear;
      if FSelectionMode = smRow then
      begin
        FSelection.Clear;
        FSelectedRows.Add(LNewRow);
      end
      else
        FSelection.SelectRange(TGridRange.Cell(LNewCol, LNewRow));

      FSelAnchorCol := LNewCol;
      FSelAnchorRow := LNewRow;
    end;

    FRow := LNewRow;
    FCol := LNewCol;

    if (FRow >= EffectiveFixedRows) and (FRow < FTopRow) then
      SetTopRow(FRow)
    else
    if FRow >= FTopRow + FVisibleRowCount then
      SetTopRow(FRow - FVisibleRowCount + 1);

    if (FSelectionMode <> smRow) and (FCol >= 0) and (FCol < FColumns.Count) then
    begin
      if ColLeft(FCol) < FScrollLeft then
        FScrollLeft := ColLeft(FCol)
      else
      if ColLeft(FCol) + Sc96(FColumns[FCol].Width) > FScrollLeft + (DataRight - IndicatorOffset) then
        FScrollLeft := ColLeft(FCol) + Sc96(FColumns[FCol].Width) - (DataRight - IndicatorOffset);
      UpdateScrollBars;
    end;

    Invalidate;

    DoSelectionChanged;
  end;

  { F4·Alt+↓: 칸의 목록을 펼친다 }
  if (((Key = VK_F4) and (Shift * [ssShift, ssCtrl, ssAlt] = [])) or
    ((Key = VK_DOWN) and (Shift * [ssShift, ssCtrl, ssAlt] = [ssAlt]))) and OpenCellByKey then
  begin
    Key := 0;
  end;
end;

function TCustomGrid.NextCellByKey(AKey: Word; AShift: TShiftState; out ACol, ARow: Integer): Boolean;
begin
  ACol := -1;
  ARow := -1;
  var LBackwards := (AKey = VK_TAB) and (ssShift in AShift);
  var LAction := if AKey = VK_TAB then eaRight else GridEditEnterAction;
  if LBackwards then
  begin
    { Shift+Tab 은 줄의 첫 칸에서 앞 줄로 넘어가지 않는다 }
    ACol := DisplayedColFrom(FCol, -1);
    ARow := FRow;
  end
  else
  case LAction of
    eaRight:
    begin
      ACol := DisplayedColFrom(FCol, 1);
      ARow := FRow;
      if (ACol < 0) and (FRow < GetRowCount - 1) then
      begin
        ACol := Max(0, DisplayedColFrom(-1, 1));
        ARow := FRow + 1;
      end;
    end;

    eaDown:
      if FRow < GetRowCount - 1 then
      begin
        ACol := FCol;
        ARow := FRow + 1;
      end;
  else
    ACol := FCol;
    ARow := FRow;
  end;

  var LHadNext := ACol >= 0;
  if not LHadNext then
  begin
    ARow := -1;
  end;

  if Assigned(FOnNextCell) then
  begin
    FOnNextCell(Self, FCol, FRow, LBackwards, ACol, ARow);
  end;

  Result := (ACol >= 0) and (ACol < FColumns.Count) and (ARow >= 0) and (ARow < GetRowCount);
  if Result then
  begin
    Exit;
  end;

  { 앱이 갈 칸을 없앴으면 다음 입력 칸으로 나간다. 원래 없었으면 Tab 만 나간다 }
  if LHadNext then
  begin
    LeaveByTab(AShift + [ssCtrl]);
  end
  else
  if AKey = VK_TAB then
  begin
    LeaveByTab(AShift);
  end;
end;

procedure TCustomGrid.StepByKey(AKey: Word; AShift: TShiftState);
begin
  var LCol, LRow: Integer;
  if NextCellByKey(AKey, AShift, LCol, LRow) then
  begin
    SetCol(LCol);
    SetRow(LRow);
  end;
end;

function TCustomGrid.LeaveByTab(AShift: TShiftState): Boolean;
begin
  var LWindow := WindowControl;
  Result := Assigned(LWindow) and ((ssCtrl in AShift) or UsesKeyEntry(Self));
  if Result then
  begin
    { 닫힌 편집기에 포커스가 남아 있으면 Shift+Tab 이 앞 칸이 아니라 이 그리드로 온다 }
    if not Focused and CanFocus then
    begin
      SetFocus;
    end;

    LWindow.FocusNext(ssShift in AShift);
  end;
end;

procedure TCustomGrid.KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc);
begin
  if not OpensByKey then
  begin
    Exit;
  end;

  if FColumns[FCol].EditorName <> '' then
  begin
    { 칸에서 누른 F4 는 편집기를 열어 그 편집기에 전해진다 }
    var LEditor := ResolveInplaceEditor(FCol) as TObject;
    if LEditor is Vcl.Base.Controls.TControl then
    begin
      Vcl.Base.Controls.TControl(LEditor).KeyHints(AAdd);
    end;

    Exit;
  end;

  case GetEffectiveEditorKind(FCol) of
    ekCombo, ekDropDown: AAdd(VK_F4, SLangDef('fieldkey.list', '목록'));
    ekDate: AAdd(VK_F4, SLangDef('fieldkey.calendar', '달력'));
  end;
end;

function TCustomGrid.OpensByKey: Boolean;
begin
  Result := not FEditing and (FCol >= 0) and (FCol < FColumns.Count) and
    ((FColumns[FCol].EditorName <> '') or (GetEffectiveEditorKind(FCol) in [ekCombo, ekDropDown, ekDate, ekMemo])) and
    CanEdit;
end;

function TCustomGrid.OpenCellByKey: Boolean;
begin
  Result := OpensByKey;
  if not Result then
  begin
    Exit;
  end;

  { 주의: 콤보는 여기서 스스로 목록을 펼치고, 닫힐 때까지 돌아오지 않는다 — 돌아왔을 때 이 그리드가 없을 수도 있다 }
  var LOpensItself := (FColumns[FCol].EditorName = '') and
    (GetEffectiveEditorKind(FCol) in [ekCombo, ekDropDown, ekMemo]);
  ShowEditor;
  if not LOpensItself and FEditing and ((FActiveEditor as TObject) is TWinControl) and not EditorHasPopup then
  begin
    TWinControl(FActiveEditor as TObject).Perform(WM_KEYDOWN, VK_F4, 1);
  end;
end;

function TCustomGrid.CopyFromAbove: Boolean;
begin
  Result := False;
  if (FRow < 1) or (FCol < 0) or (FCol >= FColumns.Count) or (IsGrouped and (IsGroupRow(FRow) or IsGroupRow(FRow - 1))) or
    IsDetailRow(FRow) or IsDetailRow(FRow - 1) then
  begin
    Exit;
  end;

  { 치던 것은 버린다 — 그 자리에 윗줄의 값이 들어간다 }
  if FEditing then
  begin
    if EditorHasPopup then
    begin
      Exit;
    end;

    HideEditor(False);
  end;

  var LAbove := GetCell(FCol, MapRow(FRow - 1));
  var LRow := MapRow(FRow);
  if GetCell(FCol, LRow) = LAbove then
  begin
    Exit(True);
  end;

  Result := EditCellValue(FCol, LRow, LAbove);
  Invalidate;
end;

procedure TCustomGrid.LoadFromFile(const AFileName: string);
begin
  var LStream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    LoadFromStream(LStream);
  finally
    LStream.Free;
  end;
end;

procedure TCustomGrid.LoadFromStream(AStream: TStream);
begin
  var LBytes: TBytes;
  SetLength(LBytes, AStream.Size - AStream.Position);
  if Length(LBytes) > 0 then
  begin
    AStream.ReadBuffer(LBytes[0], Length(LBytes));
  end;

  // BOM 이 있으면 건너뛴다.
  var LSkip := 0;
  if (Length(LBytes) >= 3) and (LBytes[0] = $EF) and (LBytes[1] = $BB) and (LBytes[2] = $BF) then
  begin
    LSkip := 3;
  end;

  { 주의: 따옴표를 푸는 TSV 로 읽는다 — 줄·탭으로 그냥 자르면 탭·줄바꿈이 든 값이 열과 행을 깨뜨린다. }
  var LLines := TCsv.ReadAll(TEncoding.UTF8.GetString(LBytes, LSkip, Length(LBytes) - LSkip), TCsvOptions.Tsv);
  if Length(LLines) < 1 then
  begin
    Exit;
  end;

  BeginUpdate;
  try
    Clear;
    FColumns.Clear;

    { 첫 줄: 헤더 }
    for var I := 0 to High(LLines[0]) do
    begin
      FColumns.AddColumn(LLines[0][I]);
    end;

    { 나머지: 데이터. 칸이 하나도 없는 줄(파일 끝의 빈 줄)만 건너뛴다 — 값이 모두 빈 행은 행이다. }
    for var I := 1 to High(LLines) do
    begin
      var LParts := LLines[I];
      if (Length(LParts) = 0) or ((Length(LParts) = 1) and (LParts[0] = '') and (FColumns.Count > 1)) then
      begin
        Continue;
      end;

      var LRow := AddRow;
      for var J := 0 to Min(High(LParts), FColumns.Count - 1) do
      begin
        SetCell(J, LRow, LParts[J]);
      end;
    end;
  finally
    EndUpdate;
  end;
end;

function TCustomGrid.MapRow(AVisualRow: Integer): Integer;
begin
  if UseDisplayRows then
  begin
    if (AVisualRow >= 0) and (AVisualRow < FDisplayRows.Count) then
    begin
      if FDisplayRows[AVisualRow].Kind = drData then
        Result := FDisplayRows[AVisualRow].DataRow
      else
        Result := -1;
    end
    else
      Result := -1;
  end
  else
  begin
    { 범위 밖(배치 중 stale 등)이면 raw 통과 대신 -1 을 반환한다(M2) — raw 통과는 필터를 우회한
      원본 행 데이터를 노출하거나 정렬 매핑을 건너뛴다. GetCell/SetCell·트래커·콜백은 -1 을
      "데이터 행 없음"으로 안전 처리(음수 가드/경계검사/dict 미스). }
    if (AVisualRow >= 0) and (AVisualRow < FSortMap.Count) then
      Result := FSortMap[AVisualRow]
    else
      Result := -1;
  end;
end;

function TCustomGrid.VisualToDataRow(AVisualRow: Integer): Integer;
begin
  Result := MapRow(AVisualRow);
end;

procedure TCustomGrid.MakeCellVisible(ACol, AVisualRow: Integer);
begin
  var LRowCount := GetRowCount;
  if (AVisualRow < 0) or (AVisualRow >= LRowCount) then
  begin
    Exit;
  end;

  // 수직 — 대상 행이 가시 범위 밖이면 최소 이동으로 끌어온다(키보드 이동과 동일한 규칙).
  // 고정 행은 언제나 보이므로 끌어올 것이 없다 — SetTopRow 로 넘기면 맨 위로 튄다.
  if (AVisualRow >= EffectiveFixedRows) and (AVisualRow < FTopRow) then
  begin
    SetTopRow(AVisualRow);
  end
  else
  if (FVisibleRowCount > 0) and (AVisualRow >= FTopRow + FVisibleRowCount) then
  begin
    SetTopRow(AVisualRow - FVisibleRowCount + 1);
  end;

  // 수평 — 고정 컬럼(좌·우)은 스크롤 영향을 받지 않으므로 대상에서 제외한다.
  if (ACol < FFixedCols) or (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  if ACol >= FixedRightStartIndex then
  begin
    Exit;
  end;

  { 주의: 가용 폭에서 우측 고정 폭을 뺀다 — 빼지 않으면 마지막 스크롤 컬럼을 "보이게" 맞춰도
    우측 고정 띠 뒤에 가려진다. }
  var LViewWidth := DataRight - IndicatorOffset - FixedColsRightWidth;
  if LViewWidth <= 0 then
  begin
    Exit;
  end;

  var LNewLeft := FScrollLeft;
  if ColLeft(ACol) < LNewLeft then
  begin
    LNewLeft := ColLeft(ACol);
  end
  else
  if ColLeft(ACol) + Sc96(FColumns[ACol].Width) > LNewLeft + LViewWidth then
  begin
    LNewLeft := ColLeft(ACol) + Sc96(FColumns[ACol].Width) - LViewWidth;
  end;

  if LNewLeft < 0 then
  begin
    LNewLeft := 0;
  end;

  if LNewLeft <> FScrollLeft then
  begin
    FScrollLeft := LNewLeft;
    UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TCustomGrid.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  LCol, LRow, LDataRow, I: Integer;
  LRowCount: Integer;
  LNavY: Integer;
  LPt: TPoint;
begin
  { 좌클릭 시에만 SetFocus — 우클릭 시 SetFocus가 팝업 표시를 방해함.
    주의: 디자인 중에는 하지 않는다 — 포커스를 받으면 디자이너가 그리드를 골라, 방금 고른 열이 풀린다. }
  if (Button = mbLeft) and CanFocus and not (csDesigning in ComponentState) then
    Winapi.Windows.SetFocus(Handle);

  { 주의: 끌기 앵커는 누를 때마다 비운다 — 데이터 칸을 눌렀을 때만 아래에서 다시 잡힌다. 남겨 두면 스크롤바나 열
    경계를 끌다가 현재 칸 위에서 뗄 때, 이전에 눌렀던 칸의 앵커가 일치해 체크가 뒤집힌다. }
  if Button = mbLeft then
  begin
    FCellDragAnchorCol := -1;
    FCellDragAnchorRow := -1;
  end;

  { 로딩 중에는 아무것도 받지 않는다 — 조회 결과가 덮어쓸 화면에서 고르거나 편집하게
    두면 결과가 오는 순간 사라진다. }
  if FLoading then
  begin
    inherited;
    Exit;
  end;

  if FEditing then
  begin
    HideEditor(True);

    { 검증이 거부해 편집기가 남아 있으면 클릭으로도 떠나지 못한다. }
    if FEditing then
    begin
      inherited;
      Exit;
    end;
  end;

  { 추가 영역 마우스 처리 (NavBar, ToolBar 등) }
  if DoExtraMouseDown(Button, Shift, X, Y) then
  begin
    inherited;
    Exit;
  end;

  LRowCount := GetRowCount;
  LNavY := DataBottom;

  { 디테일 펼침 토글 — 인디케이터 자리에 있으므로 셀·스크롤바 판정보다 먼저 본다. }
  if Button = mbLeft then
  begin
    var LDetailRow := DetailToggleAt(X, Y);

    if LDetailRow >= 0 then
    begin
      ToggleDetail(MapRow(LDetailRow));
      inherited;

      Exit;
    end;
  end;

  { 채우기 핸들 — 셀 판정보다 먼저 본다. 핸들은 셀 위에 겹쳐 있으므로 나중에 보면
    아래 셀이 먼저 선택을 가져가 버린다. }
  if Button = mbLeft then
  begin
    var LHandleR := FillHandleRect;

    if not LHandleR.IsEmpty and PtInRect(LHandleR, Point(X, Y)) then
    begin
      FFillDragging := True;
      FFillSource := FSelection.Ranges[0];
      FFillTarget := FFillSource;
      { 보조키는 시작 시점 것을 쓴다 — 놓을 때 키를 뗐다고 뜻이 바뀌면 예측이 안 된다. }
      FFillShift := Shift;
      inherited;
      Exit;
    end;
  end;

  { 수직 스크롤바 영역 클릭 — overlay 모드에서 스크롤바는 ClientWidth-VScrollW 부터 시작하므로
    VScrollBarLeft 로 판정(비-overlay 는 DataRight 와 동일). }
  if (X >= VScrollBarLeft) and (Y >= ContentTop) and (Y < LNavY) then
  begin
    if Button = mbLeft then
    begin
      { 주의: 판정을 렌더러에 맡긴다 — 그리는 쪽과 같은 기하를 써야 보이는 썸이 잡힌다. }
      var LVState := VScrollBarState;

      case TScrollBarRenderer.HitTest(LVState, X, Y) of
        sbpThumb:
          begin
            FVScrollDragging := True;
            FVScrollDragStartY := Y;
            FVScrollDragStartTopRow := FTopRow;
          end;

        sbpArrowLess:
          SetTopRow(Max(0, FTopRow - 1));

        sbpArrowMore:
          SetTopRow(FTopRow + 1);

        sbpTrackBefore, sbpTrackAfter:
          begin
            { 클릭 지점이 썸 가운데가 되도록 옮긴다. }
            var LThumb := TScrollBarRenderer.ThumbRect(LVState);
            SetTopRow(TScrollBarRenderer.OffsetFromThumbPos(LVState, Y - LThumb.Height div 2) +
              EffectiveFixedRows);
          end;
      end;
    end;

    inherited;
    Exit;
  end;

  { 수평 스크롤바 히트 — overlay 모드에서는 GetEffectiveHScrollHeight=0 이므로
    HScrollHitBounds 로 Y 범위와 활성 여부를 판정(paint 좌표와 일치). }
  var LHMouseDownTop, LHMouseDownBot: Integer;
  if HScrollHitBounds(LHMouseDownTop, LHMouseDownBot) and
     (Y >= LHMouseDownTop) and (Y < LHMouseDownBot) and
     (X >= 0) and (X < DataRight) then
  begin
    if Button = mbLeft then
    begin
      { 세로바와 같은 규칙 — 판정은 렌더러가 한다. }
      var LHState := HScrollBarState;

      case TScrollBarRenderer.HitTest(LHState, X, Y) of
        sbpThumb:
          begin
            FHScrollDragging := True;
            FHScrollDragStartX := X;
            FHScrollDragStartLeft := FScrollLeft;
          end;

        sbpArrowLess:
          ScrollHorzTo(FScrollLeft - HSCROLL_STEP_96);

        sbpArrowMore:
          ScrollHorzTo(FScrollLeft + HSCROLL_STEP_96);

        sbpTrackBefore, sbpTrackAfter:
          begin
            var LHThumb := TScrollBarRenderer.ThumbRect(LHState);
            ScrollHorzTo(TScrollBarRenderer.OffsetFromThumbPos(LHState,
              X - LHThumb.Width div 2));
          end;
      end;
    end;
    inherited;
    Exit;
  end;

  { 필터 조건 행 클릭 — 칸을 열어 조건을 입력받는다. }
  if FShowFilterRow and FShowHeader then
  begin
    var LFilterTop := GetExtraTopHeight + HeaderTotalHeight;
    if (Y >= LFilterTop) and (Y < LFilterTop + FilterRowHeight) then
    begin
      if Button = mbLeft then
      begin
        { 주의: 즉시 열지 않고 메시지로 미룬다 — 이 핸들러 맨 앞에서 그리드가 자기에게
          SetFocus 를 걸고, inherited 도 포커스를 만진다. 여기서 바로 에디트에 포커스를
          주면 곧바로 빼앗겨 OnExit 가 돌고 입력란이 닫힌다(입력이 아예 안 되는 것처럼 보인다). }
        PostMessage(Handle, CM_SCGRID_FILTEREDIT, ColAtX(X), 0);
      end;

      inherited;

      Exit;
    end;
  end;

  { 하단 필터 패널의 '지우기' }
  if FShowFilterPanel and (Button = mbLeft) and PtInRect(FFilterPanelClearRect, Point(X, Y)) then
  begin
    { 주의: 요약 패널에 뜬 것을 모두 지운다 — 빌더 트리 요약도 여기 표시되므로 필터 행만
      지우면 '지우기' 를 눌러도 조건이 남아 있는 것처럼 보인다. }
    EndFilterEdit(False);
    FFilterExprs.Clear;
    ResetFilterTreeNodes;
    ApplyFilters;
    Invalidate;
    inherited;

    Exit;
  end;

  { 찾기 패널 클릭 — 닫기(×) 외에는 삼키기만 한다(입력란은 자식 컨트롤이 직접 받는다). }
  if FShowFindPanel and (Y >= GroupBoxHeight) and (Y < GroupBoxHeight + FindPanelHeight) then
  begin
    if (Button = mbLeft) and PtInRect(FFindCloseRect, Point(X, Y)) then
    begin
      HideFind;
    end;

    inherited;

    Exit;
  end;

  { 그룹박스 밴드 클릭 처리 — Y < GroupBoxHeight 이면 헤더/셀 처리로 내려가지 않음 }
  if FShowGroupByBox and (Y < GroupBoxHeight) then
  begin
    if Button = mbLeft then
    begin
      { 우측 닫기 버튼 → 전체 그룹 해제 }
      if FShowGroupByBoxClose and PtInRect(FGroupByCloseRect, Point(X, Y)) then
      begin
        ClearGrouping;
        inherited;
        Exit;
      end;

      var LChipIdx: Integer;
      var LIsClose: Boolean;
      if GroupBoxChipHit(X, Y, LChipIdx, LIsClose) then
      begin
        if LIsClose then
          UngroupColumn(FGroupColumns[LChipIdx])
        else
        begin
          { 칩 body 클릭 → 그룹 컬럼의 정렬 방향 토글 (오름차↔내림차) }
          var LGroupCol := FGroupColumns[LChipIdx];
          var LIdx := FindSortKeyIndex(LGroupCol);
          if LIdx >= 0 then
          begin
            var LKey := FSortKeys[LIdx];
            if LKey.Order = soAscending then
              LKey.Order := soDescending
            else
              LKey.Order := soAscending;

            FSortKeys[LIdx] := LKey;
            FColumns[LGroupCol].FSortOrder := LKey.Order;
          end
          else
          begin
            var LNewKey: TSortKey;
            LNewKey.ColIndex := LGroupCol;
            LNewKey.Order := soAscending;   { 정렬키 미존재 시 첫 클릭은 오름차순(관례) }
            FSortKeys.Add(LNewKey);
            FColumns[LGroupCol].FSortOrder := soAscending;
          end;

          DoSort;
          RebuildRows;
          Invalidate;
        end;
      end;
    end;

    inherited;
    Exit;
  end;

  { 인디케이터 영역 클릭 }
  if (goIndicator in FOptions) and (X < Sc96(FIndicator.Width)) then
  begin
    { 인디케이터 헤더 클릭 → 전체 선택 토글 (옵션) }
    if (Y < FixedRowsTop) and FIndicator.SelectAllOnHeaderClick then
    begin
      LRowCount := GetRowCount;

      if FSelectionMode = smRow then
      begin
        if FSelectedRows.Count >= LRowCount then
        begin
          FSelectedRows.Clear;
          Invalidate;

          DoSelectionChanged;
        end
        else
          SelectAll;
      end
      else
      begin
        if FSelection.CellCount >= LRowCount * FColumns.Count then
        begin
          FSelection.Clear;
          Invalidate;

          DoSelectionChanged;
        end
        else
          SelectAll;
      end;

      inherited;
      Exit;
    end;

    { 행 리사이즈 히트 테스트 (행 하단 경계선 ±3px).
      gdmVirtual 모드는 FRows 가 비어 있어 SetActualRowHeight 가 무동작 — 커서만
      crVSplit 로 바뀌고 실제 리사이즈는 silent no-op 이 된다. 내부 모드에서만 처리. }
    if (Button = mbLeft) and (FDataMode = gdmInternal) and FRowResizable then
    begin
      var LRY := ContentTop;
      for var R := FirstScrollRow to GetRowCount - 1 do
      begin
        LRY := LRY + GetActualRowHeight(R);
        if LRY >= DataBottom then
          Break;

        if Abs(Y - LRY) <= ResizeHitZone then
        begin
          StartSizingRow(R, Y);
          inherited;
          Exit;
        end;
      end;
    end;

    { 인디케이터 데이터 영역 클릭 → 행 전체 컬럼 선택 }
    if Button = mbLeft then
    begin
      LRow := RowAtY(Y);
      if (LRow >= 0) and (LRow < LRowCount) then
      begin
        { 주의: 모드를 바꾸지 않는다 — 여기서 smCell 로 덮어쓰면 smRange 로 놓고
          인디케이터를 누를 때 모드가 풀린다. }
        var LLastCol := FColumns.Count - 1;

        if IsRangeSelect and (ssShift in Shift) then
        begin
          FSelection.SelectRange(TGridRange.Create(0, FSelAnchorRow, LLastCol, LRow));
        end
        else
        if IsRangeSelect and (ssCtrl in Shift) then
        begin
          { Ctrl+클릭: 해당 행 토글 }
          var LRowRange := TGridRange.Create(0, LRow, LLastCol, LRow);

          if FSelection.Contains(0, LRow) then
          begin
            FSelection.RemoveRange(LRowRange);
          end
          else
          begin
            FSelection.AddRange(LRowRange);
          end;
        end
        else
        begin
          FSelection.SelectRange(TGridRange.Create(0, LRow, LLastCol, LRow));
        end;

        FRow := LRow;
        FCol := 0;

        { 인디케이터 드래그 시작 — AllowRowMove 면 '행 이동', 아니면 기존 '범위 선택'. }
        if CanMoveRows and not IsNewItemRow(LRow) then
        begin
          StartMovingRow(LRow);
        end
        else
        begin
          FIndicatorDragging := True;
          FIndicatorDragAnchor := LRow;
          PointerActionStarted;
        end;

        Invalidate;

        DoSelectionChanged;
      end;
    end;

    inherited;
    Exit;
  end;

  { 헤더 영역 클릭 }
  if Y < FixedRowsTop then
  begin
    { 주의: 밴드 줄은 컬럼이 아니라 묶음을 가리킨다 — 정렬·필터·리사이즈가 걸리면 안 된다. }
    if IsBandAreaPos(X, Y) then
    begin
      inherited;

      Exit;
    end;

    { 우클릭 → 외부 OnHeaderRightClick 우선, 미처리 시 기본 컨텍스트 메뉴 }
    if Button = mbRight then
    begin
      LCol := ColAtX(X);
      if LCol >= 0 then
      begin
        LPt := ClientToScreen(Point(X, Y));
        var LHandled := False;
        if Assigned(FOnHeaderRightClick) then
          FOnHeaderRightClick(Self, LCol, LPt, LHandled);
        if not LHandled then
          DoHeaderContextMenu(LCol, LPt);
      end;

      inherited;
      Exit;
    end;

    { 컬럼 리사이즈 시작 감지 — 주의: 슬롯 기준. 컬럼 폭을 누적하는 옛 계산은 고정·다중 줄·
      밴드를 모르므로 둘째 줄에서는 경계가 엉뚱한 곳에 잡혔다. }
    if goColResize in FOptions then
    begin
      for var LSlot in CellSlots do
      begin
        var LEdge := SlotScreenX(LSlot) + LSlot.Width;

        if Abs(X - LEdge) > ResizeHitZone then
        begin
          Continue;
        end;

        var LHR := HeaderColRect(LSlot.Col);

        if LHR.IsEmpty or (Y < LHR.Top) or (Y >= LHR.Bottom) then
        begin
          Continue;
        end;

        StartSizingColumn(LSlot.Col, X);
        inherited;

        Exit;
      end;
    end;

    { 주의: 디자인 중 — 정렬·필터·체크는 하지 않고 열 끌기만 시작한다(놓으면 순서가 바뀐다).
      열을 Object Inspector 에 올리는 것은 기반(DesignItemAt)이 한다. }
    if csDesigning in ComponentState then
    begin
      LCol := HeaderColAtPos(X, Y);
      if (Button = mbLeft) and (LCol >= 0) then
      begin
        FHeaderClickCol := -1;
        StartMovingColumn(LCol, X, Y);
      end;

      inherited;
      Exit;
    end;

    { 주의: 대상 컬럼을 한 번만 찾고 버튼 칸은 그 헤더 사각형 안에서 잰다 — 그리는 쪽과
      같은 기하다. 체크박스·필터·정렬이 각자 컬럼 폭을 누적하면 세 벌의 계산이 생기고,
      고정·다중 줄·밴드를 따로 챙겨야 한다. }
    var LHdrCol := HeaderColAtPos(X, Y);
    var LHdrRect := TRect.Empty;

    if LHdrCol >= 0 then
    begin
      LHdrRect := HeaderColRect(LHdrCol);
    end;

    { 헤더 마스터 체크박스 — ShowHeaderCheckBox 컬럼 헤더 클릭 시 전체 토글 }
    if (Button = mbLeft) and (LHdrCol >= 0) and
       (FColumns[LHdrCol].EditorKind = ekCheckBox) and FColumns[LHdrCol].ShowHeaderCheckBox and
       not FColumns[LHdrCol].CheckExclusive then
    begin
      ToggleHeaderCheck(LHdrCol);
      HeaderPressed(LHdrCol);

      if Assigned(FOnHeaderClick) then
      begin
        FOnHeaderClick(Self, LHdrCol);
      end;

      inherited;

      Exit;
    end;

    { 필터 단추 영역 — 엑셀처럼 머리글 칸 오른쪽 끝. 열 경계(크기 바꾸기)는 비켜 둔다. }
    if (Button = mbLeft) and (LHdrCol >= 0) and HasFilterBtn(LHdrCol) and
       (X >= LHdrRect.Right - FilterBtnW) and (X < LHdrRect.Right - ResizeHitZone) then
    begin
      LPt := ClientToScreen(Point(LHdrRect.Left, FixedRowsTop));
      ShowFilterPopup(LHdrCol, LPt);
      inherited;

      Exit;
    end;

    { 소트 버튼 영역 (컬럼 헤더 우측 SortBtnW px) }
    if (goSorting in FOptions) and (Button = mbLeft) and (LHdrCol >= 0) then
    begin
      I := LHdrCol;

      begin
        if (X >= LHdrRect.Right - SortBtnShift(I) - SortBtnW) and
           (X < LHdrRect.Right - Max(ResizeHitZone, SortBtnShift(I))) and
           FColumns[I].Sortable then
        begin
          if ssCtrl in Shift then
          begin
            { Ctrl+클릭: 멀티 컬럼 정렬 — 순환: 내림차→오름차→없음 }
            var LIdx := FindSortKeyIndex(I);
            if LIdx >= 0 then
            begin
              var LExisting := FSortKeys[LIdx];
              case LExisting.Order of
                soDescending:
                begin
                  LExisting.Order := soAscending;
                  FSortKeys[LIdx] := LExisting;
                  FColumns[I].FSortOrder := soAscending;
                end;

                soAscending:
                begin
                  { 제거 }
                  FSortKeys.Delete(LIdx);
                  FColumns[I].FSortOrder := soNone;
                end;
              end;
            end
            else
            if FSortKeys.Count < 3 then
            begin
              var LKey: TSortKey;
              LKey.ColIndex := I;
              LKey.Order := soDescending;
              FSortKeys.Add(LKey);
              FColumns[I].FSortOrder := soDescending;
            end;
          end
          else
          begin
            { 일반 클릭: 단일 컬럼 정렬 — 순환: 내림차→오름차→없음 }
            var LIdx := FindSortKeyIndex(I);
            if LIdx >= 0 then
            begin
              var LExisting := FSortKeys[LIdx];
              case LExisting.Order of
                soDescending:
                begin
                  for var J := 0 to FSortKeys.Count - 1 do
                    FColumns[FSortKeys[J].ColIndex].FSortOrder := soNone;
                  FSortKeys.Clear;

                  var LKey: TSortKey;
                  LKey.ColIndex := I;
                  LKey.Order := soAscending;
                  FSortKeys.Add(LKey);
                  FColumns[I].FSortOrder := soAscending;
                end;

                soAscending:
                begin
                  { 정렬 해제 }
                  for var J := 0 to FSortKeys.Count - 1 do
                    FColumns[FSortKeys[J].ColIndex].FSortOrder := soNone;
                  FSortKeys.Clear;
                end;
              end;
            end
            else
            begin
              { 새 컬럼 — 기존 정렬 초기화, 내림차순으로 시작 }
              for var J := 0 to FSortKeys.Count - 1 do
                FColumns[FSortKeys[J].ColIndex].FSortOrder := soNone;
              FSortKeys.Clear;

              var LKey: TSortKey;
              LKey.ColIndex := I;
              LKey.Order := soDescending;
              FSortKeys.Add(LKey);
              FColumns[I].FSortOrder := soDescending;
            end;
          end;

          DoSort;
          HeaderPressed(I);

          if Assigned(FOnHeaderClick) then
            FOnHeaderClick(Self, I);

          inherited;
          Exit;
        end;
      end;
    end;

    { Alt+클릭 — 컬럼 전체 선택. 정렬·컬럼 드래그와 겹치지 않는 제스처라
      SelectColumnOnHeaderClick 옵션과 무관하게 언제나 동작한다. }
    if (Button = mbLeft) and (ssAlt in Shift) and IsRangeSelect then
    begin
      LCol := ColAtX(X);
      if LCol >= 0 then
      begin
        SelectColumnRange(LCol, Shift);
        Invalidate;

        DoSelectionChanged;
      end;

      inherited;
      Exit;
    end;

    { 컬럼 드래그 시작 (소트 버튼 외 헤더 영역) }
    if Button = mbLeft then
    begin
      LCol := ColAtX(X);
      if LCol >= 0 then
      begin
        FHeaderClickCol := LCol;
        if LHdrCol >= 0 then
        begin
          HeaderPressed(LHdrCol);
        end;

        if CanMoveColumn(LCol) then
        begin
          StartMovingColumn(LCol, X, Y);
        end;
      end;
    end;

    inherited;
    Exit;
  end;

  { 푸터 영역 우클릭 → 푸터 컨텍스트 메뉴 }
  if FShowFooter and (Y >= DataBottom) and (Y < DataBottom + Sc96(FFooterHeight)) then
  begin
    if Button = mbRight then
    begin
      LCol := ColAtX(X);
      if LCol >= 0 then
      begin
        LPt := ClientToScreen(Point(X, Y));
        DoFooterContextMenu(LCol, LPt);
      end;
    end;
    inherited;
    Exit;
  end;

  { 데이터 영역 우클릭 → 데이터 컨텍스트 메뉴 }
  if Button = mbRight then
  begin
    LRow := RowAtY(Y);
    if (LRow >= 0) and (LRow < LRowCount) then
    begin
      { 우클릭한 자리가 이미 선택에 들어 있으면 선택을 유지하고(여러 개를 고른 채 메뉴를 여는 경우),
        아니면 그 자리 하나로 옮긴다 — 칸 모드에서는 칸까지 옮겨야 메뉴의 명령이 누른 칸에 간다. }
      var LMenuCol := CellColAtPos(X, Y);
      var LKeep: Boolean;
      if FSelectionMode = smRow then
      begin
        LKeep := FSelectedRows.Contains(LRow);
      end
      else
      begin
        LKeep := (LMenuCol >= 0) and FSelection.Contains(LMenuCol, LRow);
      end;

      FRow := LRow;
      if (FSelectionMode <> smRow) and (LMenuCol >= 0) then
      begin
        FCol := LMenuCol;
      end;

      if not LKeep then
      begin
        SyncSelectionToCurrent;
        DoSelectionChanged;
      end;
      Invalidate;
    end;

    LPt := ClientToScreen(Point(X, Y));
    DoDataContextMenu(LRow, LPt);
    inherited;
    Exit;
  end;

  { 데이터 영역 클릭 — 주의: 줄까지 보는 판정을 쓴다. 다중 줄에서 X 만 보면 첫 줄만 잡힌다. }
  LRow := RowAtY(Y);
  LCol := CellColAtPos(X, Y);

  { 머지 셀 클릭 → 앵커로 리다이렉트 }
  if (MergeCount > 0) and (LCol >= 0) and (LRow >= 0) then
  begin
    var LMD: TMergeRange;
    if FindMerge(LCol, LRow, LMD) then
    begin
      LCol := LMD.Col;
      LRow := LMD.Row;
    end;
  end;

  if (LRow < 0) or (LRow >= LRowCount) then
  begin
    inherited;
    Exit;
  end;

  LDataRow := MapRow(LRow);

  { 그룹헤더/그룹푸터 행 클릭 → 데이터 선택 안 함. 헤더만 접기/펼치기 토글 }
  if IsGrouped and IsGroupRow(LRow) then
  begin
    if (Button = mbLeft) and (GroupRowAt(LRow).Kind = drGroupHeader) then
      ToggleGroupCollapse(GroupRowAt(LRow).PathKey);
    inherited;
    Exit;
  end;

  { 행/셀 선택 }
  if FSelectionMode = smRow then
  begin
    { 행 선택 모드 }
    if (goMultiSelect in FOptions) then
    begin
      if ssCtrl in Shift then
      begin
        if FSelectedRows.Contains(LRow) then
          FSelectedRows.Remove(LRow)
        else
          FSelectedRows.Add(LRow);
      end
      else
      if ssShift in Shift then
      begin
        // 기준은 앵커다(칸 모드·키보드와 같다) — 현재 행을 쓰면 Shift+클릭을 거듭할 때 범위의 기준이 옮겨 다닌다.
        FSelectedRows.Clear;
        var LAnchorRow := FSelAnchorRow;
        if (LAnchorRow < 0) or (LAnchorRow >= LRowCount) then
        begin
          LAnchorRow := FRow;
        end;

        for I := Min(LAnchorRow, LRow) to Max(LAnchorRow, LRow) do
          FSelectedRows.Add(I);
      end
      else
      begin
        FSelectedRows.Clear;
        FSelectedRows.Add(LRow);
      end;
    end
    else
    begin
      FSelectedRows.Clear;
      FSelectedRows.Add(LRow);
    end;
  end
  else
  begin
    { 셀 선택 모드 }
    FSelectedRows.Clear;

    if LCol >= 0 then
    begin
      if IsRangeSelect then
      begin
        if ssCtrl in Shift then
        begin
          FSelection.ToggleCell(LCol, LRow);
        end
        else
        if ssShift in Shift then
        begin
          { 주의: 앵커는 FSelAnchor 다 — FRow/FCol 을 쓰면 드래그 뒤에 Shift+클릭할 때
            키보드와 기준이 어긋난다. }
          FSelection.SelectRange(TGridRange.Create(FSelAnchorCol, FSelAnchorRow, LCol, LRow));
        end
        else
        begin
          FSelection.SelectRange(TGridRange.Cell(LCol, LRow));
        end;
      end
      else
      begin
        FSelection.SelectRange(TGridRange.Cell(LCol, LRow));
      end;
    end;
  end;

  FRow := LRow;
  if LCol >= 0 then
    FCol := LCol;

  { 앵커 갱신 (Shift 미사용 시) }
  if not (ssShift in Shift) then
  begin
    FSelAnchorRow := LRow;
    if LCol >= 0 then
      FSelAnchorCol := LCol;
  end;

  { 드래그 셀 선택 시작 }
  if (Button = mbLeft) and (LCol >= 0) then
  begin
    FCellDragging := True;
    FCellDragAnchorCol := LCol;
    FCellDragAnchorRow := LRow;
    { Ctrl 드래그면 기존 선택 위에 범위를 더한다 — 시작 시점에 정해 두어야
      드래그 도중 키를 떼도 성격이 바뀌지 않는다. }
    FCellDragAdditive := IsRangeSelect and (ssCtrl in Shift);
    FCellDragLastRange := TGridRange.Empty;
    FAutoEditPending := EffectiveAutoEdit(LCol);
    PointerActionStarted;
  end;

  Invalidate;

  CellPressed(FCol, LDataRow, LCol >= 0);

  { ekButton 셀 클릭: 눌림 표시 + OnCellButtonClick 발생 (편집 진입 없음) }
  if (Button = mbLeft) and (LCol >= 0) and
     (LCol < FColumns.Count) and
     (GetEffectiveEditorKind(LCol) = ekButton) then
  begin
    FPressBtnCol := LCol;
    FPressBtnRow := LRow;
    Invalidate;
    if Assigned(FOnCellButtonClick) then
      FOnCellButtonClick(Self, LCol, LDataRow);
  end;

  DoSelectionChanged;

  inherited;
end;

procedure TCustomGrid.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  I: Integer;
  LX: Integer;
begin
  { 그리드 진입 — sbsOverlay 스크롤바를 표시하기 위해 호버 상태 추적 }
  if not FMouseOver then
  begin
    FMouseOver := True;
    if (FVScrollBarStyle = sbsOverlay) or (FHScrollBarStyle = sbsOverlay) then
      Invalidate;
  end;

  { 채우기 핸들 드래그 중 — 셀 드래그와 같은 규칙으로 경계 밖이면 자동 스크롤 }
  if FFillDragging and (ssLeft in Shift) then
  begin
    FLastDragX := X;
    FLastDragY := Y;

    if (Y < FixedRowsTop) or (Y >= DataBottom) or
       (X < IndicatorOffset) or (X >= DataRight) then
    begin
      StartAutoScrollTimer;
    end
    else
    begin
      StopAutoScrollTimer;
    end;

    UpdateActiveDragTarget;

    inherited;
    Exit;
  end;

  { 수직 스크롤바 Thumb 드래그 중 }
  if FVScrollDragging then
  begin
    { 주의: 드래그 시작 시점의 썸 위치를 렌더러에게 되물어 거기서부터 옮긴다. 트랙 길이를
      여기서 다시 계산하면 그리는 쪽과 어긋나 썸이 마우스를 따라오지 않는다. }
    var LVState := VScrollBarState;
    var LStartState := LVState;
    var LFixed := EffectiveFixedRows;
    LStartState.Offset := FVScrollDragStartTopRow - LFixed;

    var LStartThumb := TScrollBarRenderer.ThumbRect(LStartState);

    if not LStartThumb.IsEmpty then
    begin
      SetTopRow(TScrollBarRenderer.OffsetFromThumbPos(LVState,
        LStartThumb.Top + (Y - FVScrollDragStartY)) + LFixed);
    end;

    inherited;
    Exit;
  end;

  { 수평 스크롤바 Thumb 드래그 중 }
  if FHScrollDragging then
  begin
    var LHState := HScrollBarState;
    var LHStartState := LHState;
    LHStartState.Offset := FHScrollDragStartLeft;

    var LHStartThumb := TScrollBarRenderer.ThumbRect(LHStartState);

    if not LHStartThumb.IsEmpty then
    begin
      ScrollHorzTo(TScrollBarRenderer.OffsetFromThumbPos(LHState,
        LHStartThumb.Left + (X - FHScrollDragStartX)));
    end;
    inherited;
    Exit;
  end;

  { 수평 스크롤바 호버 감지 — overlay 모드 포함, HScrollHitBounds 로 Y 범위 판정 }
  begin
    var LHMoveTop, LHMoveBot: Integer;
    var LHActive := HScrollHitBounds(LHMoveTop, LHMoveBot);
    var LNewHover := LHActive and
      (Y >= LHMoveTop) and (Y < LHMoveBot) and
      (X >= 0) and (X < DataRight);
    if LNewHover <> FHScrollHover then
    begin
      FHScrollHover := LNewHover;
      { PERF: 스크롤바 띠만 무효화 — 호버 색상만 바뀌므로 그리드 전체 repaint 불필요 }
      InvalidateHScrollBand;
    end;
  end;

  { 수직 스크롤바 호버 감지 — overlay 모드에서는 VScrollBarLeft 기준 }
  begin
    var LNewVHover := (X >= VScrollBarLeft) and (X < ClientWidth) and
      (Y >= FixedRowsTop) and (Y < DataBottom);
    if LNewVHover <> FVScrollHover then
    begin
      FVScrollHover := LNewVHover;
      { PERF: 스크롤바 띠만 무효화 — 호버 색상만 바뀌므로 그리드 전체 repaint 불필요 }
      InvalidateVScrollBand;
    end;
  end;

  { 힌트: 스크롤바 그룹 마커 / 헤더 / 셀 }
  if ShowHint then
  begin
    { 수직 스크롤바 그룹 마커 위 → 그룹 정보 툴팁(Vcl.HintWindow, 그룹헤더와 동일 정보) }
    if FShowGroupMarkers and IsGrouped and (X >= VScrollBarLeft) and
       (Y >= FixedRowsTop) and (Y < DataBottom) then
    begin
      var LMkHint := GroupMarkerHintAt(Y);
      if LMkHint <> FGroupMarkerHintText then
      begin
        FGroupMarkerHintText := LMkHint;

        { VCL 기본 힌트 억제 — 그리드 Hint 가 남아 있으면 표준(비테마) 툴팁이
          테마 힌트와 겹쳐 뜬다. 스크롤바 위에서는 테마 힌트(Vcl.HintWindow)만 표시. }
        Hint := '';
        FHintRow := -1;
        Application.CancelHint;

        if LMkHint <> '' then
        begin
          if FGroupMarkerHint = nil then
            FGroupMarkerHint := THintWindow.Create(Self);

          { 테마 색/폰트 명시 지정(TCustomHintWindow 기본값 clInfoBk 대체). 힌트 표시마다(핫패스
            아님) 1회 해석한다. }
          var LHintStyle := ResolvedPartStyle('hint', ssNormal);
          var LHintBg: TColor;
          ResolveStyleColor(LHintStyle.Bg, Vcl.Themes.Theme('bg'), LHintBg);
          FGroupMarkerHint.Color := LHintBg;
          FGroupMarkerHint.Font.Name := SLang('system.font');
          FGroupMarkerHint.Font.Size := 9;

          var LHRect := FGroupMarkerHint.CalcHintRect(400, LMkHint, nil);
          var LCurPt := Mouse.CursorPos;
          { 스크롤바가 우측이므로 커서 왼쪽에 표시(화면 밖 방지는 ActivateHint 가 보정) }
          OffsetRect(LHRect, LCurPt.X - LHRect.Width - 14, LCurPt.Y + 2);
          FGroupMarkerHint.ActivateHint(LHRect, LMkHint);
        end
        else
        if Assigned(FGroupMarkerHint) then
          FGroupMarkerHint.ReleaseHandle;
      end;
    end
    else
    begin
    { 스크롤바 밖으로 이동 → 마커 힌트 숨김 }
    if FGroupMarkerHintText <> '' then
    begin
      FGroupMarkerHintText := '';
      if Assigned(FGroupMarkerHint) then
        FGroupMarkerHint.ReleaseHandle;
    end;

    var LHintRow := RowAtY(Y);
    var LHintCol := ColAtX(X);
    var LNewHint := '';

    { 헤더 영역: 컬럼명이 잘렸으면 전체 컬럼명 툴팁 }
    if (LHintCol >= 0) and (LHintCol < Columns.Count) and
       (Y < FixedRowsTop) and not IsBandAreaPos(X, Y) then
    begin
      var LCol := Columns[LHintCol];
      if MeasureTextWidth(LCol.Title) + 8 > Sc96(LCol.Width) then
        LNewHint := LCol.Title;
    end
    { 셀 영역: 툴팁을 낼 컬럼인지 — CellHintMode 가 정한다.
      주의: ShowCellHint 는 chmAlways 의 옛 이름으로 계속 동작한다(기존 화면 보호). }
    else if (LHintCol >= 0) and (LHintCol < Columns.Count) and
       (LHintRow >= 0) and (LHintRow < GetRowCount) and
       (Columns[LHintCol].ShowCellHint or
        (Columns[LHintCol].CellHintMode <> chmNone)) then
    begin
      var LTruncOnly := not Columns[LHintCol].ShowCellHint and
        (Columns[LHintCol].CellHintMode = chmWhenTruncated);

      if LTruncOnly then
      begin
        { 주의: 잘리지 않았으면 <b>빈 문자열</b>이 돌아온다 — 그때는 툴팁을 내지 않는다.
          짧은 글자에도 뜨는 툴팁은 성가시고, 정작 필요한 자리와 구분되지 않는다. }
        LNewHint := TruncatedCellHint(LHintCol, LHintRow);

        { 앱이 문구를 다듬고 싶으면 여기서도 훅을 준다 — 단 <b>잘렸을 때만</b> 부른다. }
        if (LNewHint <> '') and Assigned(FOnGetCellHint) then
        begin
          FOnGetCellHint(Self, LHintCol, LHintRow, LNewHint);
        end;
      end
      else
      begin
        if Assigned(FOnGetCellHint) then
          FOnGetCellHint(Self, LHintCol, LHintRow, LNewHint)
        else
          // Cells 는 데이터 행으로 읽는다 — 정렬·필터 중에는 화면 행과 다르다.
          LNewHint := Cells[LHintCol, MapRow(LHintRow)];
      end;

      if Length(LNewHint) > 500 then
        LNewHint := Copy(LNewHint, 1, 500) + '...';
    end;

    { 주의: <b>셀 툴팁은 셀 자리에, 나머지는 커서 자리에.</b> 잘린 글자의 툴팁은
      그 글자의 <b>연장</b>이라 커서를 따라다니면 눈이 이어 읽지 못한다. 헤더 툴팁은
      머리 칸이 좁아 그 자리에 겹쳐 띄우면 되레 가려지므로 커서 자리에 둔다. }
    var LIsCellHint := (LNewHint <> '') and (LHintCol >= 0) and (LHintRow >= 0) and
      (Y >= FixedRowsTop);

    if LIsCellHint then
    begin
      { VCL 기본 힌트를 비운다 — 남겨 두면 표준 툴팁이 겹쳐 뜬다(그룹 마커와 같은 이유). }
      if Hint <> '' then
      begin
        Hint := '';
        Application.CancelHint;
      end;

      ShowCellHintAt(LHintCol, LHintRow, LNewHint);
    end
    else
    begin
      ShowCellHintAt(-1, -1, '');

      if (Hint <> LNewHint) or (FHintRow <> LHintRow) then
      begin
        Hint := LNewHint;
        FHintRow := LHintRow;
        Application.CancelHint;
        if LNewHint <> '' then
          Application.ActivateHint(Mouse.CursorPos);
      end;
    end;
    end;
  end;

  { 추가 영역 마우스 이동 처리 (NavBar, ToolBar 등) }
  if DoExtraMouseMove(Shift, X, Y) then
  begin
    inherited;
    Exit;
  end;

  { 행 리사이즈 드래그 중 }
  if FRowResizing then
  begin
    var LNewH := FResizeStartHeight + (Y - FResizeStartY);
    if LNewH < 16 then
      LNewH := 16;
    SetActualRowHeight(FResizeRowIndex, LNewH);
    inherited;
    Exit;
  end;

  { 컬럼 드래그 중 }
  if FDraggingCol >= 0 then
  begin
    if Abs(X - FDragStartX) > 4 then
    begin
      FDragX := X;
      FDragY := Y;
      FDragInsertPos := FindInsertCol(X);
      Cursor := crDrag;
      Invalidate;
    end
    else
    if FShowGroupByBox and (Y < GroupBoxHeight) then
    begin
      { X 이동이 작아도 위쪽 group-by-box 로 올리면 드롭 강조 갱신 }
      FDragY := Y;
      Invalidate;
    end;

    inherited;
    Exit;
  end;

  { 컬럼 리사이즈 중 }
  if FResizing then
  begin
    if (FResizeColIndex >= 0) and (FResizeColIndex < FColumns.Count) then
    begin
      FColumns[FResizeColIndex].Width :=
        Max(FColumns[FResizeColIndex].MinWidth,
          MulDiv(FResizeStartWidth + (X - FResizeStartX), 96, FCurrentPPI));
    end;

    inherited;
    Exit;
  end;

  { 행 이동 드래그 → 놓을 자리만 추적한다(실제 이동은 MouseUp). }
  if (FRowMoveFrom >= 0) and (ssLeft in Shift) then
  begin
    var LOverRow := RowAtY(Y);
    if (LOverRow >= 0) and (LOverRow < GetRowCount) and not IsNewItemRow(LOverRow) and
      (LOverRow <> FRowMoveTo) then
    begin
      FRowMoveTo := LOverRow;
      Invalidate;
    end;

    inherited;

    Exit;
  end;

  { 인디케이터 드래그 → 전체 컬럼 셀 선택 }
  if FIndicatorDragging and (ssLeft in Shift) then
  begin
    var LDragRow := RowAtY(Y);
    if (LDragRow >= 0) and (LDragRow < GetRowCount) then
    begin
      FSelection.SelectRange(TGridRange.Create(0, FIndicatorDragAnchor,
        FColumns.Count - 1, LDragRow));
      FRow := LDragRow;
      Invalidate;

      DoSelectionChanged;
    end;

    inherited;
    Exit;
  end;

  { 인디케이터 영역에서 행 리사이즈 커서.
    gdmVirtual 모드는 행 리사이즈가 무동작이므로 crVSplit 커서도 표시하지 않는다. }
  if (goIndicator in FOptions) and (X < Sc96(FIndicator.Width)) and (Y >= ContentTop) and
     (FDataMode = gdmInternal) and FRowResizable then
  begin
    var LRY := ContentTop;
    var LFoundResize := False;
    for var R := FirstScrollRow to GetRowCount - 1 do
    begin
      LRY := LRY + GetActualRowHeight(R);
      if LRY >= DataBottom then
        Break;

      if Abs(Y - LRY) <= ResizeHitZone then
      begin
        Cursor := crVSplit;
        LFoundResize := True;
        Break;
      end;
    end;

    if not LFoundResize then
    begin
      if Cursor <> crDefault then
        Cursor := crDefault;
    end;

    inherited;
    Exit;
  end;

  { 마우스 드래그 셀 선택 }
  if FCellDragging and (ssLeft in Shift) then
  begin
    FLastDragX := X;
    FLastDragY := Y;

    { 보이는 영역 밖이면 자동 스크롤 타이머 시작 }
    if (Y < FixedRowsTop) or (Y >= DataBottom) or
       (X < IndicatorOffset) or (X >= DataRight) then
    begin
      StartAutoScrollTimer;
    end
    else
    begin
      StopAutoScrollTimer;
    end;

    UpdateActiveDragTarget;

    inherited;
    Exit;
  end;

  { 헤더 영역에서 리사이즈 커서 및 호버 — 밴드 줄은 제외한다. }
  if (Y < FixedRowsTop) and (X < DataRight) and not IsBandAreaPos(X, Y) then
  begin
    if goColResize in FOptions then
    begin
      LX := IndicatorOffset - FScrollLeft;
      for I := 0 to FColumns.Count - 1 do
      begin
        if not FColumns[I].Visible then
          Continue;

        LX := LX + Sc96(FColumns[I].Width);
        if Abs(X - LX) <= ResizeHitZone then
        begin
          Cursor := crHSplit;
          inherited;
          Exit;
        end;
      end;
    end;

    { 헤더 호버 컬럼 감지 — 주의: 줄까지 본다. X 만 보면 다중 줄에서 첫 줄만 잡힌다. }
    var LNewHoverCol := HeaderColAtPos(X, Y);
    if FHoverHeaderCol <> LNewHoverCol then
    begin
      FHoverHeaderCol := LNewHoverCol;
      { PERF: 헤더 띠만 무효화 — 호버 컬럼은 PaintHeaderCol 에서만 읽힘 }
      InvalidateHeaderBand;
    end;

    { 헤더 툴팁: 컬럼 제목이 잘리면 표시 }
    if ShowHint and (LNewHoverCol >= 0) and (LNewHoverCol < Columns.Count) then
    begin
      var LTitle := Columns[LNewHoverCol].Title;
      var LTitleW := MeasureTextWidth(LTitle) + ScaledAutoFitPadding;
      var LNewHint := '';
      if LTitleW > Sc96(Columns[LNewHoverCol].Width) then
        LNewHint := LTitle;
      if Hint <> LNewHint then
      begin
        Hint := LNewHint;
        Application.CancelHint;
        if LNewHint <> '' then
          Application.ActivateHint(Mouse.CursorPos);
      end;
    end;

    if Cursor <> crDefault then
      Cursor := crDefault;
  end
  else
  begin
    if FHoverHeaderCol >= 0 then
    begin
      FHoverHeaderCol := -1;
      { PERF: 헤더 띠만 무효화 — 호버 컬럼은 PaintHeaderCol 에서만 읽힘 }
      InvalidateHeaderBand;
    end;

    if Cursor <> crDefault then
      Cursor := crDefault;
  end;

  { 채우기 핸들 위에서는 십자 커서 — 위 분기들이 crDefault 로 되돌린 뒤에 덮어쓴다. }
  if not FCellDragging then
  begin
    var LFillR := FillHandleRect;

    if not LFillR.IsEmpty and PtInRect(LFillR, Point(X, Y)) then
    begin
      if Cursor <> crCross then
      begin
        Cursor := crCross;
      end;
    end;
  end;

  { group-by-box 닫기 버튼 호버 추적 }
  var LNewCloseHover := FShowGroupByBox and FShowGroupByBoxClose and
    (Y < GroupBoxHeight) and PtInRect(FGroupByCloseRect, Point(X, Y));
  if LNewCloseHover <> FGroupByCloseHover then
  begin
    FGroupByCloseHover := LNewCloseHover;
    Invalidate;
  end;

  { ekButton 셀 호버 추적 — 데이터 영역의 버튼 셀 위일 때만 }
  var LNewBtnCol := -1;
  var LNewBtnRow := -1;
  if (not FCellDragging) and (Y >= FixedRowsTop) and (Y < DataBottom) and (X < DataRight) then
  begin
    var LHRow := RowAtY(Y);
    var LHCol := ColAtX(X);
    if (LHRow >= 0) and (LHCol >= 0) and (LHCol < FColumns.Count) and
       (not (IsGrouped and IsGroupRow(LHRow))) and
       (GetEffectiveEditorKind(LHCol) = ekButton) then
    begin
      LNewBtnCol := LHCol;
      LNewBtnRow := LHRow;
    end;
  end;

  if (LNewBtnCol <> FHoverBtnCol) or (LNewBtnRow <> FHoverBtnRow) then
  begin
    FHoverBtnCol := LNewBtnCol;
    FHoverBtnRow := LNewBtnRow;
    ChangeHotPart(CellBtnPartId(LNewBtnCol, LNewBtnRow));
    Invalidate;
  end;

  { 데이터 행 호버 — 그룹 머리·바닥은 제 배경을 따로 칠하므로 대상에서 뺀다.
    주의: 행을 여기서 다시 잰다 — 위 ekButton 블록의 LHRow 는 그 블록 안에서만 살아 있고,
      그 블록은 끌고 있는 중이면 통째로 건너뛴다. }
  var LNewHoverRow := -1;
  if (Y >= FixedRowsTop) and (Y < DataBottom) and (X < DataRight) then
  begin
    var LRowUnder := RowAtY(Y);
    if (LRowUnder >= 0) and not (IsGrouped and IsGroupRow(LRowUnder)) then
    begin
      LNewHoverRow := LRowUnder;
    end;
  end;

  if FHoverRow <> LNewHoverRow then
  begin
    FHoverRow := LNewHoverRow;
    Invalidate;
  end;

  inherited;
end;

procedure TCustomGrid.CancelPointerTracking;
begin
  inherited;

  if FVScrollDragging or FHScrollDragging or FRowResizing or FResizing or
     (FDraggingCol >= 0) or (FRowMoveFrom >= 0) then
  begin
    FVScrollDragging := False;
    FHScrollDragging := False;
    FRowResizing := False;
    FResizing := False;
    FDraggingCol := -1;
    FRowMoveFrom := -1;
    FRowMoveTo := -1;
    Invalidate;
  end;

  { 주의: 칸 끌기·채우기 핸들 끌기·인디케이터 끌기도 여기서 접는다. 남겨 두면 떼는 소식을 놓친 끌기가 다음 번
    마우스 떼기(어느 단추든, 어디서든)에서 끝난 것으로 처리돼, 옛 범위로 채우기 이벤트가 나가고 선택이 바뀐다. }
  if FFillDragging or FCellDragging or FIndicatorDragging or FAutoEditPending or (FPressBtnCol >= 0) then
  begin
    FFillDragging := False;
    FCellDragging := False;
    FIndicatorDragging := False;
    FAutoEditPending := False;
    FPressBtnCol := -1;
    FPressBtnRow := -1;
    FCellDragAnchorCol := -1;
    FCellDragAnchorRow := -1;
    Invalidate;
  end;

  StopAutoScrollTimer;
end;

procedure TCustomGrid.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  DoExtraMouseUp(Button, Shift, X, Y);

  { 채우기 핸들 드래그 종료 — 값을 채우는 것은 앱의 몫이라 이벤트만 발생시킨다. }
  if FFillDragging then
  begin
    FFillDragging := False;
    StopAutoScrollTimer;

    var LSource := FFillSource;
    var LTarget := FFillTarget;

    if (LTarget.Left <> LSource.Left) or (LTarget.Top <> LSource.Top) or
       (LTarget.Right <> LSource.Right) or (LTarget.Bottom <> LSource.Bottom) then
    begin
      { 채운 범위가 새 선택이 된다 — 엑셀과 같다. }
      FSelection.SelectRange(LTarget);
      DoFillRange(LSource, LTarget, FFillShift);

      DoSelectionChanged;
    end;

    Invalidate;
    inherited;
    Exit;
  end;

  { ekButton 눌림 해제 }
  if FPressBtnCol >= 0 then
  begin
    FPressBtnCol := -1;
    FPressBtnRow := -1;
    Invalidate;
  end;

  if FRowResizing then
  begin
    FRowResizing := False;
    Cursor := crDefault;
    Invalidate;
    inherited;
    Exit;
  end;

  if FCellDragging then
  begin
    StopAutoScrollTimer;
    FCellDragging := False;
  end;

  if FVScrollDragging then
    FVScrollDragging := False;
  if FHScrollDragging then
    FHScrollDragging := False;

  if FIndicatorDragging then
    FIndicatorDragging := False;

  { 행 이동 확정 }
  if FRowMoveFrom >= 0 then
  begin
    var LFromRow := FRowMoveFrom;
    var LToRow := FRowMoveTo;
    FRowMoveFrom := -1;
    FRowMoveTo := -1;

    { 주의: 끌기는 <b>화면 행</b>으로 잡지만 MoveRow 는 <b>데이터 행</b>을 받는다. 디테일이 펼쳐져 있으면 그 둘이
      어긋나므로 바꿔서 넘긴다. 데이터 행이 아닌 줄(디테일·소계)에 놓으면 옮기지 않는다. }
    if (LToRow >= 0) and (FDataMode = gdmInternal) then
    begin
      LFromRow := MapRow(LFromRow);
      LToRow := MapRow(LToRow);
    end;

    if (LToRow >= 0) and (LFromRow >= 0) then
    begin
      MoveRow(LFromRow, LToRow);
    end;

    Invalidate;
  end;

  if FDraggingCol >= 0 then
  begin
    var LFrom := FDraggingCol;
    var LTo := FindInsertCol(X);
    if LTo > LFrom then
      Dec(LTo);
    var LDragMoved := Abs(X - FDragStartX) > 4;
    FDraggingCol := -1;
    FDragInsertPos := -1;
    Cursor := crDefault;

    { 컬럼 드래그를 그룹박스로 드롭 → 그룹화 (reorder 대신).
      밴드 위에서 놓으면 X 이동 여부와 무관하게 그룹화(수직 드래그 허용). }
    if FShowGroupByBox and (Y < GroupBoxHeight) and not (csDesigning in ComponentState) then
    begin
      GroupByColumn(LFrom);
      FHeaderClickCol := -1;
      inherited;
      Exit;
    end;

    if LDragMoved and (LFrom <> LTo) and (LTo >= 0) and (LTo < FColumns.Count) then
    begin
      MoveColumn(LFrom, LTo);

      { 디자인 중 끈 것 — 열 순서가 DFM 에 남도록. }
      if csDesigning in ComponentState then
      begin
        DesignModified(Self);
      end;
    end
    else if not LDragMoved and (FHeaderClickCol >= 0) and (FSelectionMode <> smRow) and
      FIndicator.SelectColumnOnHeaderClick then
    begin
      SelectColumnRange(FHeaderClickCol, Shift);
      Invalidate;

      DoSelectionChanged;
    end
    else
      Invalidate;

    FHeaderClickCol := -1;
    inherited;
    Exit;
  end;

  { 끌어 옮길 수 없는 열의 머리글을 누른 것 — 끌기는 없었어도 누르면 열을 고르는 것은 같다. }
  if (FHeaderClickCol >= 0) and (Button = mbLeft) and (FSelectionMode <> smRow) and
     FIndicator.SelectColumnOnHeaderClick and (HeaderColAtPos(X, Y) = FHeaderClickCol) then
  begin
    SelectColumnRange(FHeaderClickCol, Shift);
    Invalidate;

    DoSelectionChanged;
  end;

  FHeaderClickCol := -1;

  if FResizing then
  begin
    FResizing := False;
    Cursor := crDefault;
    UpdateScrollBars;
    Invalidate;

    { 디자인타임에 끈 것 — 열 Width 가 DFM 에 남도록 디자이너에 알린다. }
    if csDesigning in ComponentState then
    begin
      var LForm := GetParentForm(Self);
      if Assigned(LForm) and Assigned(LForm.Designer) then
      begin
        LForm.Designer.Modified;
      end;
    end;
  end;

  { 주의: <b>체크는 편집을 거치지 않는다</b> — 누른 그 자리에서 바로 바꾼다. ShowEditor 안에서
    토글하면 <c>CanEdit</c> 를 통과해야 해서, 조회 전용 그리드에서는 체크만 열어 둘
    방법이 없고, AutoEdit 를 켜도 <c>FAutoEditPending</c> 가 맞물려야 해서 클릭 한 번에
    안 켜지는 일이 생긴다(머리글 마스터는 그 경로를 안 타므로 <b>전체 선택만 되고 개별
    행은 조용히 먹통</b>이 된다). }
  if (Button = mbLeft) and not FEditing and (FCol >= 0) and (FRow >= 0) and
     CanToggleCheck(FCol, FRow) then
  begin
    { 주의: 누른 자리와 놓은 자리가 <b>같은 칸</b>일 때만 바꿈. 범위를 끌어 고르다가
      체크 칸에서 손을 떼면 고르려던 것이 <b>값을 바꿔 버린다</b> — 되돌릴 길도 없다. }
    var LPt := Point(X, Y);
    if PtInRect(CellRect(FCol, FRow), LPt) and
       (FCellDragAnchorCol = FCol) and (FCellDragAnchorRow = FRow) then
    begin
      ToggleBoolean;
      FAutoEditPending := False;
      Invalidate;

      inherited;
      Exit;
    end;
  end;

  { AutoEdit: 데이터 셀 단순 클릭 시 즉시 편집 모드 }
  if FAutoEditPending and (Button = mbLeft) and not FEditing and
     (FCol >= 0) and (FRow >= 0) and CanEdit then
    PostMessage(Handle, WM_GRID_SHOWEDITOR, 0, 0);
  FAutoEditPending := False;

  inherited;
end;

function TCustomGrid.KeepsFontOffsets: Boolean;
begin
  { 열의 보조 글자는 Font.Size + SubTextFontDelta — 스타일의 크기가 와도 본문과 같아지지 않게 차이를 지킨다 }
  Result := True;
end;

function TCustomGrid.DrawsLiteralText: Boolean;
begin
  Result := True;
end;

procedure TCustomGrid.Paint;
var
  I, LY, LRow, LRowCount: Integer;
  LDR: Integer;
begin
  if csDestroying in ComponentState then
    Exit;

  { 런타임에 프리셋/스타일시트를 다시 불러오면(LoadFromText·ApplyPreset) 앱 시트 세대가
    올라간다. FColors 는 InitThemeColors 가 그 시점에 22개 부분 스타일을 한 번에 풀어
    담아두는 자리인데, 지금까지는 생성자·ThemeChanged·SetTheme 에서만 다시 불렸다 —
    즉 테마(다크/라이트) 전환에는 반응해도 시트 재로드에는 반응하지 않아, 프리셋을
    바꿔도 그리드만 옛 색으로 남는 구멍이 있었다. StyleCacheStampChanged 는 컨트롤측
    ResolvedStyle 캐시가 이미 매번 비교하는 판정(테마 세대·시트 세대·폼 스코프·StyleClass)
    을 그대로 재사용하므로, 여기서 새 비교 로직을 만들지 않는다. }
  if StyleCacheStampChanged then
  begin
    InitThemeColors(FTheme);
  end;

  { D2D 초기화 + BeginDraw — 페인트 핵심 영역 try/finally 로 EndDraw 보장.
    D2D 렌더타겟이 Drawing 상태에 갇히면 다음 BeginDraw 가 실패해 무한 흰 화면 발생. }
  InitD2D;
  if (D2D = nil) or not D2D.BeginDraw(Canvas, ClientRect) then
    Exit;
  try
  { 주의: 배율을 세운다 — BeginD2DPaint 를 거치지 않아 캔버스 PPI 가 만든 순간의 값에 굳는다
    (Vcl.TreeView.Paint 의 같은 줄). 글꼴은 아래에서 칸마다 다시 세운다. }
  PrepareCanvasFont;

  { 조건부 서식 통계 캐시 — EvalCellStyle/EvalDataBar 에서 고급 규칙(DataBar/ColorScale/
    TopBottom) 최초 접근 시 BuildRuleStats 로 lazy 계산(규칙마다 전 행을 훑는다).
    주의: 내부 모드는 데이터·행 수·규칙이 그대로면 버리지 않는다 — 그러지 않으면 호버로 다시
      그릴 때마다 전 행을 다시 훑는다. 가상 모드는 데이터가 앱 쪽이라 매번 비운다 — 값이 바뀔 때마다
      NotifyDataChanged 로 알리겠다고 한 앱(FooterCacheInVirtualMode)만 내부 모드처럼 다룬다. }
  var LStatsRows := GetRowCount;
  if ((FDataMode <> gdmInternal) and not FFooterCacheInVirtualMode) or (FRuleStatsStamp <> FDataStamp) or
    (FRuleStatsRows <> LStatsRows) or (FRuleStatsRulesVer <> FStyleRules.Version) then
  begin
    FRuleStatsCache.Clear;
    FRuleStatsStamp := FDataStamp;
    FRuleStatsRows := LStatsRows;
    FRuleStatsRulesVer := FStyleRules.Version;
  end;

  { PERF: 레이아웃 값 프레임 캐시 — 캐시 비활성 상태에서 실측 후 플래그 ON.
    ContentTop/DataBottom/IndicatorOffset/FixedColsWidth 는 paint 중 불변이므로
    PaintRow/PaintHeader/PaintFooter 의 반복 호출에서 재계산을 생략한다.
    DataRight 는 UpdateMetrics 가 FVisibleRowCount 를 갱신하면 값이 바뀔 수
    있으므로 의도적으로 캐시에서 제외 — 항상 실시간 계산. }
  FPaintCacheValid := False;
  FCachedIndicatorOffset := IndicatorOffset;
  FCachedFixedColsWidth := FixedColsWidth;
  { 주의: 시작 인덱스를 폭보다 먼저 채운다 — FixedColsRightWidth 가 그것을 읽는다. }
  FCachedFixedRightStart := FixedRightStartIndex;
  FCachedFixedRightWidth := FixedColsRightWidth;
  FCachedContentTop := ContentTop;
  FCachedDataBottom := DataBottom;
  FPaintCacheValid := True;

  D2D.SetFont(Font.Name, Font.Size);
  Canvas.Font.Assign(Font);

  LDR := DataRight;

  { 컨테이너 전체 배경 box — 스타일 background 지정 시 그 색, 미지정 시 기존
    FColors.Background = 회귀 0. ResolvedStyle 은 행/셀 루프 밖에서 1회만 호출(핫패스).
    셀/행 렌더(PaintRow/PaintHeader 등)는 기존 Theme/FColors 그대로 — 무변경. }
  var LStyle := ResolvedStyle(ssNormal);
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, STYLE_TRANSPARENT, LBgCol) then
  begin
    D2D.FillRect(ClientRect, LBgCol);
  end
  else
  begin
    D2D.Clear(FColors.Background);
  end;

  { 상단 추가 영역 (툴바 등) }
  DoPaintExtraTop;

  { 그룹박스 밴드 }
  if FShowGroupByBox then
    PaintGroupByBox;

  { 찾기 패널 — 그룹박스 아래, 헤더 위 }
  if FShowFindPanel then
  begin
    PaintFindPanel;
  end;

  { 헤더 — ::header 의 글꼴 }
  PushPartFont(FHeaderPartStyle);
  PaintHeader;
  PopPartFont;

  { 필터 조건 행 — 헤더 바로 아래 }
  if FShowFilterRow then
  begin
    PushPartFont(FHeaderPartStyle);
    PaintFilterRow;
    PopPartFont;
  end;

  { 행 그리기 }
  LRowCount := GetRowCount;
  UpdateMetrics;

  { 자동 병합은 보이는 행에 대해 프레임마다 다시 셈한다 — PaintRow 가 병합된 칸을 건너뛰고
    PaintMergedCells 가 그리므로 행 루프보다 먼저 있어야 한다. }
  RebuildAutoMerges;

  { 행은 ::item 의 글꼴 }
  PushPartFont(FItemPartStyle);

  { 고정 행 — 머리글 바로 아래 띠. 세로 스크롤과 무관하게 언제나 같은 자리다. }
  var LFixedRows := EffectiveFixedRows;
  if LFixedRows > 0 then
  begin
    var LFY := FixedRowsTop;
    for I := 0 to LFixedRows - 1 do
    begin
      PaintRow(I, LFY);
      LFY := LFY + GetActualRowHeight(I);
    end;

    { 고정 컬럼 경계와 같은 선 — 어디까지가 고정인지 보여 준다. }
    D2D.DrawHLine(0, LDR, ContentTop - 1, FColors.HeaderLine, 1.0, Sc96(LINE_W_96));
  end;

  LY := ContentTop;
  var LFirstScroll := FirstScrollRow;
  for I := 0 to LRowCount - 1 do
  begin
    LRow := LFirstScroll + I;
    if LRow >= LRowCount then
      Break;
    if LY >= DataBottom then
      Break;

    PaintRow(LRow, LY);
    LY := LY + GetActualRowHeight(LRow);
  end;

  PopPartFont;

  { 처리기가 예외를 내도 부분 글꼴이 남지 않게 되돌린 뒤에 부른다 }
  PaintHandledCells;

  var LDataEndY := LY; { 마지막 데이터 행 아래 Y — 세로선 확장 시작점 }

  { 빈 영역 줄무늬 연장 }
  if (goAlternateRows in FOptions) and FAlternateEmptyRows and (LY < DataBottom) then
  begin
    var LRH := Sc96(FDefaultRowHeight);
    var LEmptyRow := FTopRow + (LY - ContentTop) div LRH;
    while LY < DataBottom do
    begin
      var LRowH := LRH;
      if LY + LRowH > DataBottom then
        LRowH := DataBottom - LY;

      if (FAlternateRowInterval > 0) and ((LEmptyRow div FAlternateRowInterval) mod 2 = 1) then
        D2D.FillRect(Rect(0, LY, LDR, LY + LRowH), FColors.AltRow);

      Inc(LEmptyRow);
      LY := LY + LRH;
    end;
  end;

  { 빈 영역 세로선 확장 (인디케이터 + 컬럼) }
  if (goGridLinesFullHeight in FOptions) and (goGridLines in FOptions) and
     (LDataEndY < DataBottom) and (D2D <> nil) then
  begin
    { 인디케이터 배경 + 경계선 }
    if (goIndicator in FOptions) and (Sc96(FIndicator.Width) > 0) then
    begin
      D2D.FillRect(Rect(0, LDataEndY, Sc96(FIndicator.Width), DataBottom), FColors.HeaderBg);
      D2D.DrawVLine(Sc96(FIndicator.Width) - 1, LDataEndY, DataBottom, FColors.HeaderLine);
    end;

    { 컬럼 세로선 }
    var LLineX := IndicatorOffset - FScrollLeft;
    for I := 0 to FColumns.Count - 1 do
    begin
      if FColumns[I].Visible then
      begin
        LLineX := LLineX + Sc96(FColumns[I].Width);
        D2D.DrawVLine(LLineX - 1, LDataEndY, DataBottom, FColors.GridLine);
      end;
    end;
  end;

  { 데이터가 없을 때의 안내문 — 로딩 중에는 오버레이가 대신한다 }
  if FShowEmptyText and not FLoading then
  begin
    PaintEmptyText;
  end;

  { 머지 셀 (2nd pass) }
  if MergeCount > 0 then
    PaintMergedCells;

  { 고정 영역 경계 — 주의: 데이터 영역 전체에 <b>한 번</b> 긋는다. 행마다 그으면 그 자리에
    무엇이 겹치는지가 행마다 달라진다(머지 셀은 PaintRow 를 건너뛰고 PaintMergedCells 가
    나중에 자기 테두리를 덧그린다) — 굵기가 들쭉날쭉해 보이던 원인이다. }
  PaintFixedSeparators(FixedRowsTop, DataBottom);

  { 선택 범위 테두리 · 현재 셀 — 셀 위에 덮어 그린다 }
  PaintSelectionBorder;
  PaintFocusCell;
  PaintFillHandle;
  PaintEditError;

  { 그룹 헤더 고정(스크롤 시 상단 고정) — 데이터 행 위에 오버레이 }
  PushPartFont(FItemPartStyle);
  PaintStickyGroupHeaders;

  { 푸터 }
  if FShowFooter then
    PaintFooter;

  { 하단 필터 요약 패널 }
  if FShowFilterPanel then
  begin
    PaintFilterPanel;
  end;
  PopPartFont;

  { 행 이동 중 — 놓을 자리에 굵은 선을 그어 어디로 가는지 보여 준다. }
  if (FRowMoveFrom >= 0) and (FRowMoveTo >= 0) and (FRowMoveTo <> FRowMoveFrom) then
  begin
    var LDropY := RowTop(FRowMoveTo);
    { 아래쪽으로 끌면 그 행 <b>다음</b>에 놓이므로 선도 아래 경계에 긋는다. }
    if FRowMoveTo > FRowMoveFrom then
    begin
      Inc(LDropY, GetActualRowHeight(FRowMoveTo));
    end;

    if (LDropY >= ContentTop) and (LDropY <= DataBottom) then
    begin
      D2D.DrawHLine(0, DataRight, LDropY, FColors.Selection, 1.0);
      D2D.DrawHLine(0, DataRight, LDropY + 1, FColors.Selection, 0.6);
    end;
  end;

  { 포커스 표시(active cell/row 파란 테두리)는 그리지 않음 — 선택 배경만으로 표시.
    포커스 획득 전후 외관을 동일하게 유지. }

  { 드래그 중 마우스가 group-by-box 밴드 위에 있는가(=그룹화 드롭). 그룹 불가 컬럼은 제외 }
  var LOverGroupBand := (FDraggingCol >= 0) and (FDraggingCol < FColumns.Count) and
    FColumns[FDraggingCol].CanGroup and FShowGroupByBox and
    (FDragY >= 0) and (FDragY < GroupBoxHeight);

  { 컬럼 드래그 삽입 표시선 — 밴드 위(그룹화)일 땐 표시 안 함 }
  if (FDraggingCol >= 0) and (FDragInsertPos >= 0) and (not LOverGroupBand) then
  begin
    var LInsertX := IndicatorOffset - FScrollLeft;
    for I := 0 to FDragInsertPos - 1 do
    begin
      if (I < FColumns.Count) and FColumns[I].Visible then
        LInsertX := LInsertX + Sc96(FColumns[I].Width);
    end;

    if D2D <> nil then
      D2D.DrawVLine(LInsertX, 0, DataBottom, FColors.Selection, 0.8, Sc96(LINE_W_96));
  end;

  { group-by-box 드롭 강조 — 밴드를 accent 로 채우고 테두리 표시 }
  if LOverGroupBand and (D2D <> nil) then
  begin
    var LBandRect := Rect(0, 0, ClientWidth, GroupBoxHeight);
    D2D.FillRect(LBandRect, FColors.Selection, 0.18);
    D2D.DrawRect(LBandRect, FColors.Selection, 1.0, Sc96(LINE_W_96));
  end;

  { 컬럼 드래그 고스트 — 끌리는 컬럼을 반투명하게 커서를 따라 그린다(실제 이동 후) }
  if (FDraggingCol >= 0) and (FDraggingCol < FColumns.Count) and
     (D2D <> nil) and (Abs(FDragX - FDragStartX) > 4) then
  begin
    { 끌리는 컬럼의 원래 좌측 x 와 그랩 오프셋 → 커서가 잡은 지점을 유지하며 따라오게 }
    var LColLeft := IndicatorOffset - FScrollLeft;
    for I := 0 to FDraggingCol - 1 do
    begin
      if (I < FColumns.Count) and FColumns[I].Visible then
        LColLeft := LColLeft + Sc96(FColumns[I].Width);
    end;

    var LGW := Sc96(FColumns[FDraggingCol].Width);
    var LGhostX := FDragX - (FDragStartX - LColLeft);

    { 클라이언트 범위로 클램프 }
    if LGhostX < IndicatorOffset then
      LGhostX := IndicatorOffset;
    if LGhostX + LGW > ClientWidth then
      LGhostX := ClientWidth - LGW;

    { 본문 밴드(옅게) — 어느 컬럼을 끄는지 시야 강조 }
    D2D.FillRect(Rect(LGhostX, FixedRowsTop, LGhostX + LGW, DataBottom), FColors.Selection, 0.12);

    { 헤더 고스트 — 반투명 배경 + 강조 테두리 + 제목 }
    if FShowHeader then
    begin
      var LHdrTop := GetExtraTopHeight;
      var LHdrBot := LHdrTop + HeaderTotalHeight;
      D2D.FillRect(Rect(LGhostX, LHdrTop, LGhostX + LGW, LHdrBot), FColors.HeaderBg, 0.9);
      D2D.DrawRect(Rect(LGhostX, LHdrTop, LGhostX + LGW, LHdrBot), FColors.Selection, 1.0, 1.5);
      D2D.DrawTextRect(Rect(LGhostX + Sc96(PAD_SM_96), LHdrTop + 1, LGhostX + LGW - Sc96(PAD_SM_96), LHdrBot - 1),
        FColumns[FDraggingCol].Title, taLeftJustify, FColors.HeaderFont);
    end;
  end;

  { 로딩 오버레이 — 데이터 영역 위에, 스크롤바 아래 }
  if FLoading then
  begin
    PaintLoadingOverlay;
    StartLoadingTimer;   { 핸들이 다시 만들어져도 그리는 순간 다시 돈다 }
  end;

  { 수평 스크롤바 }
  PaintHScrollBar;

  { 수직 스크롤바 }
  PaintVScrollBar;

  { 하단 추가 영역 (내비게이션 바 등) }
  DoPaintExtraBottom;

  { 테두리 — goBorder 옵션이 있을 때만. 포커스 여부와 무관하게 색 고정(강조 안 함).

    주의: <b>이 컨트롤에는 <c>Border</c> 프로퍼티가 <u>없다</u></b>(쓰면 <c>E2003</c>).
      <c>TCustomGrid</c> 는 <c>TCustomControl</c> 자손인데 그쪽에는
      보더 설정이 없다 — 목록·메모가 쓰는 <c>Border.Visible</c> 은 여기 해당 사항이 없다.
    주의: 그래서 「<c>Border.Visible</c> 이 안 먹는 컨트롤」 목록에도 들어가지 않는다 —
      <b>없는 프로퍼티는 안 먹는 것이 아니다.</b>
    주의: <b>한 변씩</b> 고르려면 <see cref="BorderEdges"/> 다 — 이 네모와
      직교하므로 둘을 함께 켜면 겹쳐 그린다. }
  if (D2D <> nil) and (goBorder in FOptions) then
  begin
    D2D.DrawRect(Rect(0, 0, ClientWidth, ClientHeight), FColors.GridLine);
  end;

  { 주의: <b>가장자리 낱개</b>는 <c>goBorder</c> 와 따로 논다 — 한 변씩 고르고 싶을 때 쓴다.
    (<see cref="BorderEdges"/> 의 설명 참조. <c>TBorderedControl</c> 과 같은 규칙이다.) }
  if (D2D <> nil) and (FBorderEdges <> []) then
  begin
    var LEdgeW: Single := System.Math.Max(1, MulDiv(1, FCurrentPPI, 96));

    if beTop in FBorderEdges then
    begin
      D2D.DrawHLine(0, ClientWidth, 0, FColors.GridLine, 1.0, LEdgeW);
    end;

    if beBottom in FBorderEdges then
    begin
      D2D.DrawHLine(0, ClientWidth, ClientHeight - 1, FColors.GridLine, 1.0, LEdgeW);
    end;

    if beLeft in FBorderEdges then
    begin
      D2D.DrawVLine(0, 0, ClientHeight, FColors.GridLine, 1.0, LEdgeW);
    end;

    if beRight in FBorderEdges then
    begin
      D2D.DrawVLine(ClientWidth - 1, 0, ClientHeight, FColors.GridLine, 1.0, LEdgeW);
    end;
  end;

  finally
    { PERF: 프레임 캐시 해제 — paint 밖에서는 레이아웃 함수가 항상 실시간 계산.
      예외 발생 시에도 반드시 해제하여 stale 캐시가 다음 프레임으로 누수되지 않도록. }
    FPaintCacheValid := False;

    { D2D 프레임 종료 — 예외 발생해도 반드시 호출. }
    if D2D <> nil then
      D2D.EndDraw;
  end;
end;

procedure TCustomGrid.BuildRuleStats(ARuleIndex: Integer; out AStats: TRuleStats);
var
  LRule: TGridStyleRule;
  LRowCount: Integer;
  I: Integer;
  LNum: Double;
  LValues: TList<Double>;
  LArr: TArray<Double>;
  LN: Integer;
begin
  AStats := Default(TRuleStats);
  if (ARuleIndex < 0) or (ARuleIndex >= FStyleRules.Count) then
    Exit;

  LRule := FStyleRules[ARuleIndex];
  if (LRule.TestColumn < 0) or (LRule.TestColumn >= FColumns.Count) then
    Exit;

  LRowCount := GetRowCount;
  if LRowCount = 0 then
    Exit;

  AStats.MinV := System.Math.MaxDouble;
  AStats.MaxV := -System.Math.MaxDouble;

  LValues := TList<Double>.Create;
  try
    for I := 0 to LRowCount - 1 do
    begin
      if TryGetCellNumber(LRule.TestColumn, MapRow(I), LNum) then
      begin
        LValues.Add(LNum);

        if LNum < AStats.MinV then
          AStats.MinV := LNum;

        if LNum > AStats.MaxV then
          AStats.MaxV := LNum;
      end;
    end;

    if LValues.Count = 0 then
    begin
      AStats.HasNumeric := False;
      Exit;
    end;

    AStats.HasNumeric := True;

    { TopBottom: 정렬 후 N번째 경계값 계산 }
    if LRule.RuleType = grtTopBottom then
    begin
      LArr := LValues.ToArray;
      TArray.Sort<Double>(LArr);
      LN := System.Math.Min(System.Math.Max(LRule.TopBottomCount, 1), Length(LArr));

      if LRule.TopBottomLowest then
      begin
        { 하위 N개: N번째 작은 값 이하 }
        AStats.Threshold := LArr[LN - 1];
      end
      else
      begin
        { 상위 N개: Length-N 번째 값 이상 }
        AStats.Threshold := LArr[Length(LArr) - LN];
      end;
    end;
  finally
    LValues.Free;
  end;
end;

function TCustomGrid.GetRuleStats(ARuleIndex: Integer): TRuleStats;
begin
  if not FRuleStatsCache.TryGetValue(ARuleIndex, Result) then
  begin
    BuildRuleStats(ARuleIndex, Result);
    FRuleStatsCache.Add(ARuleIndex, Result);
  end;
end;

function TCustomGrid.InterpolateColor(AColor1, AColor2: TColor; AT: Double): TColor;
var
  LRgb1: COLORREF;
  LRgb2: COLORREF;
  LR: Byte;
  LG: Byte;
  LB: Byte;
begin
  LRgb1 := Vcl.Graphics.ColorToRGB(AColor1);
  LRgb2 := Vcl.Graphics.ColorToRGB(AColor2);
  LR := Round(GetRValue(LRgb1) + (Integer(GetRValue(LRgb2)) - Integer(GetRValue(LRgb1))) * AT);
  LG := Round(GetGValue(LRgb1) + (Integer(GetGValue(LRgb2)) - Integer(GetGValue(LRgb1))) * AT);
  LB := Round(GetBValue(LRgb1) + (Integer(GetBValue(LRgb2)) - Integer(GetBValue(LRgb1))) * AT);
  Result := Winapi.Windows.RGB(LR, LG, LB);
end;

function TCustomGrid.EvalDataBar(ACol, ADataRow: Integer;
  out AFraction: Single; out ABarColor: TColor): Boolean;
var
  I: Integer;
  LRule: TGridStyleRule;
  LStats: TRuleStats;
  LNum: Double;
  LFrac: Single;
  LColor: TColor;
begin
  Result := False;
  AFraction := 0;
  ABarColor := clDefault;

  for I := 0 to FStyleRules.Count - 1 do
  begin
    LRule := FStyleRules[I];
    if not LRule.Enabled then
      Continue;

    if LRule.RuleType <> grtDataBar then
      Continue;

    if (LRule.TestColumn < 0) or (LRule.TestColumn >= FColumns.Count) then
      Continue;

    { 적용 대상 컬럼 확인 }
    if not LRule.ApplyToRow and (ACol <> LRule.TestColumn) then
      Continue;

    LStats := GetRuleStats(I);
    if not LStats.HasNumeric then
      Continue;

    if not TryGetCellNumber(LRule.TestColumn, ADataRow, LNum) then
      Continue;

    { 비율 계산 — min=max 이면 1.0 }
    if System.Math.SameValue(LStats.MaxV, LStats.MinV) then
      LFrac := 1.0
    else
      LFrac := (LNum - LStats.MinV) / (LStats.MaxV - LStats.MinV);

    LFrac := System.Math.EnsureRange(LFrac, 0.0, 1.0);

    { 막대 색 — clDefault이면 기본 파란색 계열 적용 }
    if LRule.BarColor <> clDefault then
      LColor := LRule.BarColor
    else
      LColor := $00C88246; // RGB(70, 130, 200) — 기본 파란색

    AFraction := LFrac;
    ABarColor := LColor;
    Result := True;

    { 마지막 매칭 규칙 우선 — break 하지 않고 계속 (EvalCellStyle 과 동일 패턴) }
  end;
end;

function TCustomGrid.ResolveCellStyle(ACol, ADataRow: Integer): TGridCellStyle;
begin
  Result.Clear;

  if (FDataMode = gdmInternal) and (ADataRow >= 0) and (ADataRow < FRows.Count) and
     (ACol >= 0) then
  begin
    var LRow := TRowData(FRows[ADataRow]);
    if ACol < Length(LRow.Styles) then
    begin
      Result := LRow.Styles[ACol];
    end;
  end;

  { 이벤트는 저장분 <위에> 덧씌운다 — 앱이 코드로 규칙을 얹을 수 있게. }
  if Assigned(FOnGetCellStyle) then
  begin
    FOnGetCellStyle(Self, ACol, ADataRow, Result);
  end;
end;

function TCustomGrid.CellAlignment(ACol, ADataRow: Integer): TAlignment;
begin
  Result := FColumns[ACol].Alignment;

  { 서식이 걸린 셀이 하나도 없으면 조회 비용을 아예 치르지 않는다. }
  if not HasAnyCellStyle then
  begin
    Exit;
  end;

  var LStyle := ResolveCellStyle(ACol, ADataRow);
  if csfAlignment in LStyle.Flags then
  begin
    Result := LStyle.Alignment;
  end;
end;

function TCustomGrid.EvalCellStyle(ACol, ADataRow: Integer;
  out ABg, AFg: TColor; out AStyle: TFontStyles): Boolean;
begin
  { 조건부 서식이 아래, 셀 지정이 위. }
  Result := EvalRuleStyle(ACol, ADataRow, ABg, AFg, AStyle);

  if not HasAnyCellStyle then
  begin
    Exit;
  end;

  var LStyle := ResolveCellStyle(ACol, ADataRow);
  if LStyle.IsEmpty then
  begin
    Exit;
  end;

  if csfBackColor in LStyle.Flags then
  begin
    ABg := LStyle.BackColor;
  end;

  if csfFontColor in LStyle.Flags then
  begin
    AFg := LStyle.FontColor;
  end;

  if csfFontStyle in LStyle.Flags then
  begin
    AStyle := LStyle.FontStyle;
  end;

  Result := True;
end;

function TCustomGrid.EvalRuleStyle(ACol, ADataRow: Integer;
  out ABg, AFg: TColor; out AStyle: TFontStyles): Boolean;
var
  I: Integer;
  LRule: TGridStyleRule;
  LTestVal: string;
  LNum: Double;
  LNum1: Double;
  LNum2: Double;
  LIsNum: Boolean;
  LIsNum2: Boolean;
  LCmp1: Integer;
  LCmp2: Integer;
begin
  Result := False;
  ABg := clDefault;
  AFg := clDefault;
  AStyle := [];

  { 규칙 없으면 즉시 반환 (early-out) }
  if FStyleRules.Count = 0 then
    Exit;

  for I := 0 to FStyleRules.Count - 1 do
  begin
    LRule := FStyleRules[I];
    if not LRule.Enabled then
      Continue;

    { 이 셀에 적용 대상인지 확인 }
    if not LRule.ApplyToRow and (ACol <> LRule.TestColumn) then
      Continue;

    { 테스트 컬럼 범위 가드 — 가상모드 OnGetCellText 에 범위외 인덱스 전달 방지(AV) }
    if (LRule.TestColumn < 0) or (LRule.TestColumn >= FColumns.Count) then
      Continue;

    { grtDataBar는 EvalDataBar/PaintRow에서 처리 — EvalCellStyle에서는 건너뜀 }
    if LRule.RuleType = grtDataBar then
      Continue;

    { 테스트 컬럼 값 취득 — NullMarker는 빈 문자열로 처리 }
    LTestVal := GetCell(LRule.TestColumn, ADataRow);
    if LTestVal = NullMarker then
      LTestVal := '';

    { grtColorScale — 셀 배경을 min→max 그라데이션으로 }
    if LRule.RuleType = grtColorScale then
    begin
      var LStats := GetRuleStats(I);
      if not LStats.HasNumeric then
        Continue;

      if not TryGetCellNumber(LRule.TestColumn, ADataRow, LNum) then
        Continue;

      var LT: Double;
      if System.Math.SameValue(LStats.MaxV, LStats.MinV) then
        LT := 1.0
      else
        LT := System.Math.EnsureRange(
          (LNum - LStats.MinV) / (LStats.MaxV - LStats.MinV), 0.0, 1.0);

      var LMinC := LRule.ScaleMinColor;
      if LMinC = clDefault then
        LMinC := $006969F8; { RGB(248, 105, 105) 연한 빨강 }

      var LMaxC := LRule.ScaleMaxColor;
      if LMaxC = clDefault then
        LMaxC := $0069BE69; { RGB(105, 190, 105) 연한 초록 }

      ABg := InterpolateColor(LMinC, LMaxC, LT);
      Result := True;
      Continue;
    end;

    { grtTopBottom — 상위/하위 N개 강조 }
    if LRule.RuleType = grtTopBottom then
    begin
      var LStats := GetRuleStats(I);
      if not LStats.HasNumeric then
        Continue;

      if not TryGetCellNumber(LRule.TestColumn, ADataRow, LNum) then
        Continue;

      var LTopMatch: Boolean;
      if LRule.TopBottomLowest then
        LTopMatch := LNum <= LStats.Threshold
      else
        LTopMatch := LNum >= LStats.Threshold;

      if not LTopMatch then
        Continue;

      { 매칭 — BackColor/FontColor/FontBold 적용 }
      if LRule.BackColor <> clDefault then
        ABg := LRule.BackColor;

      if LRule.FontColor <> clDefault then
        AFg := LRule.FontColor;

      if LRule.FontBold then
        Include(AStyle, fsBold);

      if LRule.FontItalic then
        Include(AStyle, fsItalic);

      Result := True;
      Continue;
    end;

    { grtCondition — 기존 값기반 처리 (무회귀) }
    { 빈값/비빈값 연산자는 수치 변환 없이 즉시 처리 }
    if LRule.Operator = gcoIsEmpty then
    begin
      if LTestVal <> '' then
        Continue;
    end
    else
    if LRule.Operator = gcoNotEmpty then
    begin
      if LTestVal = '' then
        Continue;
    end
    else
    if LRule.Operator = gcoContains then
    begin
      if not System.StrUtils.ContainsText(LTestVal, LRule.Value1) then
        Continue;
    end
    else
    if LRule.Operator = gcoStartsWith then
    begin
      if not System.StrUtils.StartsText(LRule.Value1, LTestVal) then
        Continue;
    end
    else
    begin
      { 수치 비교 가능하면 수치로, 아니면 문자열 대소문자 무시 비교 }
      LIsNum := TryReadNumber(CellValueText(LRule.TestColumn, ADataRow), LNum) and TryReadNumber(LRule.Value1, LNum1);

      case LRule.Operator of
        gcoEqual:
          if LIsNum then
          begin
            if LNum <> LNum1 then
              Continue;
          end
          else
          begin
            if not System.SysUtils.SameText(LTestVal, LRule.Value1) then
              Continue;
          end;

        gcoNotEqual:
          if LIsNum then
          begin
            if LNum = LNum1 then
              Continue;
          end
          else
          begin
            if System.SysUtils.SameText(LTestVal, LRule.Value1) then
              Continue;
          end;

        gcoGreater:
          if LIsNum then
          begin
            if LNum <= LNum1 then
              Continue;
          end
          else
          begin
            if System.SysUtils.CompareText(LTestVal, LRule.Value1) <= 0 then
              Continue;
          end;

        gcoGreaterEqual:
          if LIsNum then
          begin
            if LNum < LNum1 then
              Continue;
          end
          else
          begin
            if System.SysUtils.CompareText(LTestVal, LRule.Value1) < 0 then
              Continue;
          end;

        gcoLess:
          if LIsNum then
          begin
            if LNum >= LNum1 then
              Continue;
          end
          else
          begin
            if System.SysUtils.CompareText(LTestVal, LRule.Value1) >= 0 then
              Continue;
          end;

        gcoLessEqual:
          if LIsNum then
          begin
            if LNum > LNum1 then
              Continue;
          end
          else
          begin
            if System.SysUtils.CompareText(LTestVal, LRule.Value1) > 0 then
              Continue;
          end;

        gcoBetween:
          begin
            LIsNum2 := LIsNum and TryReadNumber(LRule.Value2, LNum2);
            if LIsNum2 then
            begin
              { 역순 입력(Value1>Value2)도 허용 — 경계 정규화 }
              if LNum1 > LNum2 then
              begin
                var LSwap := LNum1;
                LNum1 := LNum2;
                LNum2 := LSwap;
              end;

              if (LNum < LNum1) or (LNum > LNum2) then
                Continue;
            end
            else
            begin
              LCmp1 := System.SysUtils.CompareText(LTestVal, LRule.Value1);
              LCmp2 := System.SysUtils.CompareText(LTestVal, LRule.Value2);
              if (LCmp1 < 0) or (LCmp2 > 0) then
                Continue;
            end;
          end;
      end;
    end;

    { 매칭 — 스타일 누적 (마지막 매칭 우선, clDefault 항목은 덮지 않음) }
    if LRule.BackColor <> clDefault then
      ABg := LRule.BackColor;

    if LRule.FontColor <> clDefault then
      AFg := LRule.FontColor;

    if LRule.FontBold then
      Include(AStyle, fsBold);

    if LRule.FontItalic then
      Include(AStyle, fsItalic);

    Result := True;
  end;
end;

procedure TCustomGrid.PaintCell(ACol, ARow, AX, AY,
  AW, AH: Integer);
var
  LText: string;
  LDataRow: Integer;
  LRect: TRect;
  LHandled: Boolean;
  LAlign: TAlignment;
begin
  LDataRow := MapRow(ARow);
  LRect := Rect(AX, AY, AX + AW, AY + AH);

  { 주의: 맞춤은 <여기 한 곳>에서 푼다 — 아래 8곳이 각자 맞춤을 풀면 셀 지정 맞춤을
    넣을 때 8곳을 다 손대야 하고, 하나라도 빠뜨리면 같은 셀이 경로에 따라 다르게 정렬된다. }
  LAlign := CellAlignment(ACol, LDataRow);

  { 새 항목 행 — 데이터가 없다. 첫 보이는 컬럼에만 안내를 흐리게 적고 나머지는 비워 둔다. }
  if IsNewItemRow(ARow) then
  begin
    if ACol = FirstVisibleColumn then
    begin
      D2D.DrawTextRect(LRect, SLangDef('grid.newitem.hint', '여기에 입력하면 행이 추가됩니다'),
        taLeftJustify, FColors.HintFont);
    end;

    Exit;
  end;

  { 커스텀 드로잉 }
  if Assigned(FOnDrawCell) then
  begin
    LHandled := False;
    FOnDrawCell(Self, D2D, ACol, LDataRow, LRect, LHandled);
    if LHandled then
      Exit;
  end;

  { 텍스트 }
  LText := GetCell(ACol, LDataRow);

  { BLOB 셀: 자동 감지 + 렌더링 }
  { 주의: 표식의 꼴(「(BLOB)」 또는 「(BLOB 크기)」)까지 맞춘다 — 앞머리만 보면 「(BLOB 정책 참고)」 같은 보통 글이
    「BLOB」 으로 바뀌어 보이고, 복사·내보내기는 원문을 내 화면과 어긋난다. }
  if LText.StartsWith('(BLOB') and LText.EndsWith(')') and
    ((Length(LText) = 6) or (LText.Chars[5] = ' ')) then
  begin
    D2D.SetFont(Font.Name, Font.Size);
    D2D.DrawTextRect(LRect, 'BLOB', taLeftJustify, FColors.NullFont, 0.6, Sc96(BLOB_PAD_96), True);
    Exit;
  end;

  { 체크박스 컬럼: 빈 값이어도 박스를 그려야 하므로 먼저 처리 }
  if GetEffectiveEditorKind(ACol) = ekCheckBox then
  begin
    var LChecked := GridIsChecked(LText);

    { 주의: 글리프는 Vcl.Glyphs 가 단일 출처다 — TCheckBox 와 같은 모양이 된다(리뷰 359).
      크기도 하드코딩 14 가 아니라 DPI 로 스케일한다. }
    var LBoxSize := MulDiv(14, CurrentPPI, 96);
    var LBoxX := AX + (AW - LBoxSize) div 2;
    var LBoxY := AY + (AH - LBoxSize) div 2;

    var LGlyphState := cgsUnchecked;
    if LChecked then
    begin
      LGlyphState := cgsChecked;
    end;

    { 행별로 못 고르는 칸은 흐리게 — 눌러도 안 바뀌는 이유가 보여야 한다. }
    var LCellEnabled := Enabled and CanCheckRow(ACol, LDataRow);
    var LBoxRect := Rect(LBoxX, LBoxY, LBoxX + LBoxSize, LBoxY + LBoxSize);

    if FColumns[ACol].CheckExclusive then
    begin
      TGlyphs.DrawRadio(D2D, LBoxRect, LChecked, False, LCellEnabled, CurrentPPI);
    end
    else
    begin
      TGlyphs.DrawCheckBox(D2D, LBoxRect, LGlyphState, False, LCellEnabled, CurrentPPI);
    end;

    Exit;
  end;

  { 진행바 컬럼: 읽기전용 — 에디터 없이 셀 안에 직접 렌더 }
  if GetEffectiveEditorKind(ACol) = ekProgress then
  begin
    var LProgressRect := Rect(AX + Sc96(PAD_XS_96), AY + Sc96(PAD_XS_96), AX + AW - Sc96(PAD_XS_96), AY + AH - Sc96(PAD_XS_96));
    var LMinV := FColumns[ACol].MinValue;
    var LMaxV := FColumns[ACol].MaxValue;
    var LCurV: Double;
    if not TryGetCellNumber(ACol, LDataRow, LCurV) then
      LCurV := LMinV;
    LCurV := Max(LMinV, Min(LMaxV, LCurV));
    var LRange := LMaxV - LMinV;
    var LFillW: Integer;
    if LRange > 0 then
      LFillW := Round((LCurV - LMinV) / LRange * LProgressRect.Width)
    else
      LFillW := 0;

    { 배경 }
    D2D.DrawRect(LProgressRect, FColors.GridLine, 1.0, 1.0);
    { 채움 }
    if LFillW > 0 then
    begin
      var LFillRect := Rect(LProgressRect.Left, LProgressRect.Top,
                             LProgressRect.Left + LFillW, LProgressRect.Bottom);
      D2D.FillRect(LFillRect, FColors.Selection);
    end;
    { 퍼센트 텍스트 }
    var LPct: Integer;
    if LRange > 0 then
      LPct := Round((LCurV - LMinV) / LRange * 100)
    else
      LPct := 0;
    var LPctText := IntToStr(LPct) + '%';
    D2D.DrawTextRect(LProgressRect, LPctText, taCenter, Canvas.Font.Color);
    Exit;
  end;

  { 이미지 컬럼: 셀 값=파일 경로. 종횡비 유지하며 셀에 맞춰 표시(읽기전용) }
  if GetEffectiveEditorKind(ACol) = ekImage then
  begin
    var LBmp := GetImageBitmap(LText);
    if LBmp <> nil then
    begin
      var LPad := 2;
      var LAvailW := AW - LPad * 2;
      var LAvailH := AH - LPad * 2;
      if (LAvailW > 0) and (LAvailH > 0) then
      begin
        var LSz := D2D.BitmapSize(LBmp);
        if (LSz.cx > 0) and (LSz.cy > 0) then
        begin
          { 종횡비 유지 축소(확대는 원본 크기까지만) }
          var LScale := Min(LAvailW / LSz.cx, LAvailH / LSz.cy);
          if LScale > 1 then
            LScale := 1;
          var LDrawW := Round(LSz.cx * LScale);
          var LDrawH := Round(LSz.cy * LScale);
          var LImgX := AX + (AW - LDrawW) div 2;
          var LImgY := AY + (AH - LDrawH) div 2;
          D2D.DrawBitmap(LBmp, Rect(LImgX, LImgY, LImgX + LDrawW, LImgY + LDrawH));
        end;
      end;
    end;
    Exit;
  end;

  { 버튼 컬럼: 에디터 없이 셀 안에 버튼 직접 렌더(호버/눌림 효과) }
  if GetEffectiveEditorKind(ACol) = ekButton then
  begin
    var LBtnPad := 3;
    var LBtnRect := Rect(AX + LBtnPad, AY + LBtnPad, AX + AW - LBtnPad, AY + AH - LBtnPad);

    var LBtnPress := (ACol = FPressBtnCol) and (ARow = FPressBtnRow);

    { 버튼 배경 — 기본 위에 호버/눌림 오버레이.
      주의: 호버는 "지금 그 셀인가"가 아니라 세기로 판정한다 — 마우스가 이미 옆 셀로 옮겨간
        버튼도 빠지는 동안 계속 그려져야 전환이 끊기지 않는다. 눌림은 즉시. }
    var LBtnHoverT := PartHoverAlpha(CellBtnPartId(ACol, ARow));

    D2D.FillRect(LBtnRect, FColors.HeaderBg);
    if LBtnPress then
    begin
      D2D.FillRect(LBtnRect, FColors.Selection, 0.55);
    end
    else
    if LBtnHoverT > 0.001 then
    begin
      D2D.FillRect(LBtnRect, FColors.Selection, 0.28 * LBtnHoverT);
    end;

    { 버튼 테두리 — 호버/눌림 시 강조. 호버는 색이 진행률만큼 옮겨간다. }
    if LBtnPress then
    begin
      D2D.DrawRect(LBtnRect, FColors.Selection, 1.0, 1.0);
    end
    else
    begin
      D2D.DrawRect(LBtnRect,
        BlendPartColor(FColors.GridLine, FColors.Selection, LBtnHoverT), 1.0, 1.0);
    end;

    { 버튼 캡션 — 눌림 시 1px 아래로 살짝 이동(촉각 피드백) }
    var LCaption := FColumns[ACol].ButtonCaption;
    if LCaption = '' then
      LCaption := '...';

    var LCapRect := LBtnRect;
    if LBtnPress then
      OffsetRect(LCapRect, 0, 1);

    D2D.DrawTextRect(LCapRect, LCaption, taCenter, Canvas.Font.Color);
    Exit;
  end;

  { ekMemo: 셀 표시 — 줄바꿈을 공백으로 치환해 한 줄 표시 }
  if GetEffectiveEditorKind(ACol) = ekMemo then
  begin
    if (LText <> '') and (LText <> NullMarker) then
    begin
      var LMemoDisp := LText.Replace(#13#10, ' ', [rfReplaceAll])
                            .Replace(#10, ' ', [rfReplaceAll])
                            .Replace(#13, ' ', [rfReplaceAll]);
      D2D.DrawTextRect(LRect, LMemoDisp, LAlign, Canvas.Font.Color);
    end;
    Exit;
  end;

  if LText = '' then
    Exit;

  { nsNone 은 「빈 칸으로」 다 — 표식 글자(#1'NULL')를 그대로 그리지 않는다. }
  if (FNullStyle = nsNone) and (LText = NullMarker) then
    Exit;

  { NULL 마커 감지 }
  if (FNullStyle <> nsNone) and (LText = NullMarker) then
  begin
    LRect := Rect(AX, AY, AX + AW, AY + AH);
    if (FNullStyle = nsHighlight) and (FColors.NullBg <> 0) then
    begin
      { 선택된 셀이면 NullBg 대신 Selection 배경 유지 }
      var LIsSel := (ARow = FRow) and (ACol = FCol);
      if not LIsSel then
        D2D.FillRect(LRect, FColors.NullBg);
    end;
    D2D.DrawTextRect(LRect, '<NULL>', LAlign, FColors.NullFont);
    Exit;
  end;

  { DisplayFormat 적용 }
  LText := FormatDisplayValue(LText, FColumns[ACol], LDataRow);

  LRect := Rect(AX, AY, AX + AW, AY + AH);

  { 찾기 강조 — 일치하는 <b>글자만</b> 색과 배경이 바뀐다(캔버스 공용 프리미티브).
    주의: 패널이 닫혀 있어도 검색어가 남아 있으면 강조한다 — F3 는 패널 없이도 돌기 때문에
    강조만 사라지면 지금 어디를 찾고 있는지 알 수 없다.
    현재 셀은 이미 선택색이라 강조를 겹치지 않는다. }
  var LHighlight := CellHighlightText(ACol);

  { ── 둘째 줄(SubTextColumn) ──
    주의: 위·아래 <b>모두 같은 강조 경로</b>를 탄다. 앱이 OnDrawCell 로 두 줄을 직접 그리면
    그리드가 해 주던 찾기 강조가 조용히 사라지는데(앱에서 실측), 그것을 없애려고 둔 기능이다. }
  var LSub := '';
  if FColumns[ACol].SubTextColumn >= 0 then
  begin
    var LSubCol := FColumns[ACol].SubTextColumn;
    if (LSubCol < FColumns.Count) and (LSubCol <> ACol) then
    begin
      LSub := GetCell(LSubCol, LDataRow);
      if LSub = NullMarker then
      begin
        LSub := '';
      end
      else
      begin
        LSub := FormatDisplayValue(LSub, FColumns[LSubCol], LDataRow);
      end;
    end;
  end;

  if LSub <> '' then
  begin
    { 두 줄을 칸 <b>가운데</b>에 모은다 — 위아래로 나누기만 하면 행이 높을 때 서로 멀어진다. }
    var LMainH := D2D.TextHeight('Ag');
    var LDelta := FColumns[ACol].SubTextFontDelta;
    var LSubSize := Canvas.Font.Size + LDelta;
    if LSubSize < 6 then
    begin
      LSubSize := 6;
    end;

    D2D.SetFont(Canvas.Font.Name, LSubSize);
    var LSubH := D2D.TextHeight('Ag');

    { 글꼴을 되돌린다 — 위 줄은 원래 크기로 그려야 한다. }
    D2D.SetFont(Canvas.Font.Name, Canvas.Font.Size);

    var LTotal := LMainH + LSubH;
    var LTop := LRect.Top + (LRect.Height - LTotal) div 2;
    if LTop < LRect.Top then
    begin
      LTop := LRect.Top;
    end;

    var LMainRect := Rect(LRect.Left, LTop, LRect.Right, LTop + LMainH);
    var LSubRect := Rect(LRect.Left, LTop + LMainH, LRect.Right, LTop + LTotal);

    if LHighlight <> '' then
    begin
      D2D.DrawTextRectHighlight(LMainRect, LText, LAlign, Canvas.Font.Color,
        LHighlight, FFindHighlightColor, clNone);
    end
    else
    begin
      D2D.DrawTextRect(LMainRect, LText, LAlign, Canvas.Font.Color);
    end;

    { 주의: 그리드에서 <c>Theme</c> 는 <b>프로퍼티</b>(TGridTheme)라 <c>Theme('...')</c> 로
      토큰을 물을 수 없다 — 색은 그리드가 이미 들고 있는 집합에서 고른다.
      HintFont 는 "값이 아닌 보조 글자" 자리라 둘째 줄의 성격과 맞는다. }
    var LSubColor := FColumns[ACol].SubTextColor;
    if (LSubColor = clNone) or (LSubColor = clDefault) then
    begin
      LSubColor := FColors.HintFont;
    end;

    D2D.SetFont(Canvas.Font.Name, LSubSize);
    try
      if LHighlight <> '' then
      begin
        D2D.DrawTextRectHighlight(LSubRect, LSub, LAlign, LSubColor,
          LHighlight, FFindHighlightColor, clNone);
      end
      else
      begin
        D2D.DrawTextRect(LSubRect, LSub, LAlign, LSubColor);
      end;
    finally
      { 주의: 반드시 되돌린다 — 캔버스는 <b>다음 셀에도 그대로</b> 쓰인다. 안 되돌리면
        그 뒤 모든 셀이 작은 글씨가 되는데, 오류는 나지 않는다(앱에서 실측한 함정). }
      D2D.SetFont(Canvas.Font.Name, Canvas.Font.Size);
    end;

    Exit;
  end;

  if LHighlight <> '' then
  begin
    { 배경은 칠하지 않는다(clNone) — 글자색만 바꾼다. }
    D2D.DrawTextRectHighlight(LRect, LText, LAlign, Canvas.Font.Color,
      LHighlight, FFindHighlightColor, clNone);

    Exit;
  end;

  D2D.DrawTextRect(LRect, LText, LAlign, Canvas.Font.Color);
end;

procedure TCustomGrid.PaintFooterCell(ACol, AX, AWidth, ATop, ABottom: Integer);
begin
  var LD := D2D;

  LD.FillRect(Rect(AX, ATop, AX + AWidth, ABottom), FColors.HeaderBg);

  var LText := CalcFooterValue(ACol);
  if LText <> '' then
  begin
    PaintFooterBox(AX, AWidth, ATop, ABottom);

    var LRect := Rect(AX + Sc96(PAD_SM_96), ATop, AX + AWidth - Sc96(PAD_SM_96), ABottom);
    var LOwnText := FColumns[ACol].FooterText <> '';
    if FColumns[ACol].FooterBold then
    begin
      LD.SetFont(Font.Name, Font.Size, True);
    end;

    { 어떤 집계인지 왼쪽에 흐리게 표시 — 값만 있으면 합계인지 평균인지 알 수 없다.
      주의: 칸이 좁아 값과 겹칠 것 같으면 생략한다(값이 잘리는 쪽이 더 나쁘다). }
    if FShowFooterFunction and not LOwnText then
    begin
      var LTag := FColumns[ACol].FooterFunction.ToString;
      if (LTag <> '') and
        (AWidth - Sc96(PAD_SM_96) * 2 > LD.TextWidth(LTag) + LD.TextWidth(LText) + Sc96(FOOTER_TAG_GAP_96)) then
      begin
        LD.DrawTextRect(LRect, LTag, taLeftJustify, FColors.NullFont, 0.85);
      end;
    end;

    { 푸터 집계값은 항상 우측정렬(숫자 합계/평균 등), 앱이 정한 글은 열의 정렬대로 }
    var LAlign := taRightJustify;
    if LOwnText then
    begin
      LAlign := FColumns[ACol].Alignment;
    end;

    LD.DrawTextRect(LRect, LText, LAlign, FColors.HeaderFont);
    if FColumns[ACol].FooterBold then
    begin
      LD.SetFont(Font.Name, Font.Size);
    end;
  end;
end;

{ 푸터는 띠 한 장이고, 값이 있는 칸만 얇은 테두리의 상자다(열 사이 세로줄은 없다). 글자 자리는 본문 셀과 같다 —
  상자는 그 바깥에 그려 글이 여백만큼 밀리지 않는다. }
procedure TCustomGrid.PaintFooterBox(AX, AWidth, ATop, ABottom: Integer);
begin
  var LBox := Rect(AX + Sc96(FOOTER_BOX_H_96), ATop + Sc96(FOOTER_BOX_V_96),
    AX + AWidth - Sc96(FOOTER_BOX_H_96) - 1, ABottom - Sc96(FOOTER_BOX_V_96));
  if (LBox.Right - LBox.Left < Sc96(4)) or (LBox.Bottom - LBox.Top < Sc96(4)) then
  begin
    Exit;
  end;

  D2D.FillRect(LBox, FColors.Background);
  D2D.DrawRect(LBox, FColors.HeaderLine);
end;

procedure TCustomGrid.PaintFooter;
var
  LX, LW: Integer;
  LDR, LTop, LBot: Integer;
  LD: TD2DCanvas;
begin
  if not FShowFooter then
    Exit;

  LD := D2D;
  LDR := DataRight;
  LTop := DataBottom;
  LBot := LTop + Sc96(FFooterHeight);

  { 띠 위에 선을 긋지 않는다: 칸이 제 자리를 다시 채워, 열이 끝난 오른쪽 빈 곳에만 선이 남았다 }
  LD.FillRect(Rect(0, LTop, LDR, LBot), FColors.HeaderBg);

  var LIndOfs := IndicatorOffset;
  var LFixedW := FixedColsWidth;
  var LScrollAreaLeft := LIndOfs + LFixedW;

  var LScrollAreaRight := LDR - FixedColsRightWidth;
  var LSlots := CellSlots;

  { ---- Pass 1: 비고정 컬럼 ---- }
  LD.PushClip(Rect(LScrollAreaLeft, LTop, LScrollAreaRight, LBot));

  for var S := 0 to High(LSlots) do
  begin
    if LSlots[S].Fixed <> gfkNone then
    begin
      Continue;
    end;

    LX := LIndOfs - FScrollLeft + LSlots[S].X;
    LW := LSlots[S].Width;

    if (LX + LW > LScrollAreaLeft) and (LX < LScrollAreaRight) then
    begin
      PaintFooterCell(LSlots[S].Col, LX, LW, LTop, LBot);
    end;
  end;

  LD.PopClip;

  { ---- Pass 2: 좌측 고정 컬럼 ---- }
  if HasFixedSlots(gfkLeft) then
  begin
    LD.PushClip(Rect(LIndOfs, LTop, LScrollAreaLeft, LBot));

    for var S := 0 to High(LSlots) do
    begin
      if LSlots[S].Fixed = gfkLeft then
      begin
        PaintFooterCell(LSlots[S].Col, LIndOfs + LSlots[S].X, LSlots[S].Width, LTop, LBot);
      end;
    end;

    LD.DrawVLine(LScrollAreaLeft - 1, LTop, LBot, FColors.HeaderLine, 1.0, Sc96(LINE_W_96));
    LD.PopClip;
  end;

  { ---- Pass 3: 우측 고정 컬럼 ---- }
  if HasFixedSlots(gfkRight) then
  begin
    LD.PushClip(Rect(LScrollAreaRight, LTop, LDR, LBot));

    for var S := 0 to High(LSlots) do
    begin
      if LSlots[S].Fixed = gfkRight then
      begin
        PaintFooterCell(LSlots[S].Col, LScrollAreaRight + LSlots[S].X, LSlots[S].Width, LTop, LBot);
      end;
    end;

    LD.DrawVLine(LScrollAreaRight, LTop, LBot, FColors.HeaderLine, 1.0, Sc96(LINE_W_96));
    LD.PopClip;
  end;

  { 인디케이터 영역 }
  if goIndicator in FOptions then
  begin
    LD.FillRect(Rect(0, LTop, Sc96(FIndicator.Width), LBot), FColors.HeaderBg);

    if goGridLines in FOptions then
      LD.DrawVLine(Sc96(FIndicator.Width) - 1, LTop, LBot, FColors.HeaderLine);
  end;
end;

function TCustomGrid.HeaderCheckState(ACol: Integer): Integer;
begin
  { 주의: OnCanCheck 가 걸려 있으면 캐시하지 않는다 — 앱 상태에 따라 답이 바뀌어도 데이터
    스탬프는 오르지 않으므로 낡은 상태를 그리게 된다. 가상 모드도 데이터가 앱 쪽이라 같다. }
  if (FDataMode <> gdmInternal) or Assigned(FOnCanCheck) then
  begin
    Exit(ComputeHeaderCheckState(ACol));
  end;

  var LRows := GetRowCount;
  if (FHeaderCheckStamp <> FDataStamp) or (FHeaderCheckRows <> LRows) then
  begin
    FHeaderCheckCache.Clear;
    FHeaderCheckStamp := FDataStamp;
    FHeaderCheckRows := LRows;
  end;

  if FHeaderCheckCache.TryGetValue(ACol, Result) then
  begin
    Exit;
  end;

  Result := ComputeHeaderCheckState(ACol);
  FHeaderCheckCache.Add(ACol, Result);
end;

function TCustomGrid.ComputeHeaderCheckState(ACol: Integer): Integer;
begin
  Result := 0;
  var LTotal := GetRowCount;
  if LTotal = 0 then
    Exit;

  { 주의: 화면 행을 데이터 행으로 옮겨 센다 — 화면 인덱스를 그대로 GetCell 에 넘기면
    정렬·필터가 걸릴 때 엉뚱한 행을 세고, 새 항목 줄까지 세어 「전체」가 되지 않는다.
    행별로 못 고르는 행은 분모에서 뺀다 — 고를 수 있는 것이 다 켜졌으면 「전체」다. }
  var LChecked := 0;
  var LCountable := 0;
  for var I := 0 to LTotal - 1 do
  begin
    var LDataRow := MapRow(I);
    if (LDataRow < 0) or not CanCheckRow(ACol, LDataRow) then
    begin
      Continue;
    end;

    Inc(LCountable);
    if GridIsChecked(GetCell(ACol, LDataRow)) then
      Inc(LChecked);
  end;

  if (LChecked = 0) or (LCountable = 0) then
    Result := 0
  else
  if LChecked = LCountable then
    Result := 2
  else
    Result := 1;
end;

procedure TCustomGrid.ToggleHeaderCheck(ACol: Integer);
begin
  { 라디오 열은 전체 선택이 뜻이 없다. }
  if FColumns[ACol].CheckExclusive then
  begin
    Exit;
  end;

  { 주의: 칸 하나를 못 바꾸는 열은 머리글로도 못 바꾼다 — 칸의 관문(CanToggleCheck)에서 행과 무관한 부분을 그대로 본다.
    보여 주기만 하는 열(cmNever)과 조회 전용 그리드·열(cmAlways 가 아닌 한)에서는 아무것도 하지 않는다. }
  if (FColumns[ACol].CheckMode = cmNever) or not Enabled then
  begin
    Exit;
  end;

  if (FColumns[ACol].CheckMode <> cmAlways) and ((goReadOnly in FOptions) or FColumns[ACol].ReadOnly) then
  begin
    Exit;
  end;

  // 칸을 눌러 바꿀 때와 같은 값을 쓴다(ToggleBoolean 참조) — 한 열에 두 가지 표기가 섞이지 않게.
  var LNewVal := '1';
  if HeaderCheckState(ACol) = 2 then
  begin
    LNewVal := '0';
  end;

  var LKeyCol: Integer;
  var LKeyed := KeyedCheckColumn(ACol, LKeyCol);
  var LTracked := (FChangeTracker <> nil) and not LKeyed;
  var LChanged := False;

  { 필드에 붙은 열이면 행마다 레코드가 바뀐다 — 한 셀씩 쓰면 첫 레코드만 바뀌고 나머지는 말없이 버려진다. }
  if SavesRecords and not LKeyed and (FColumns[ACol].DataField <> '') then
  begin
    var LList := autofree TList<TGridCellWrite>.Create;
    for var I := 0 to GetRowCount - 1 do
    begin
      var LWrite := Default(TGridCellWrite);
      LWrite.Col := ACol;
      LWrite.DataRow := MapRow(I);
      LWrite.ViewRow := I;
      LWrite.Text := LNewVal;
      LWrite.Value := LNewVal;
      if (LWrite.DataRow >= 0) and not IsAppendRow(LWrite.DataRow) and CanCheckRow(ACol, LWrite.DataRow) and
        (GridIsChecked(GetCell(ACol, LWrite.DataRow)) <> GridIsChecked(LNewVal)) then
      begin
        LList.Add(LWrite);
      end;
    end;

    var LWrites := LList.ToArray;
    var LRefused: TArray<TGridRefusedCell> := nil;
    var LCount: Integer;
    if WroteRows(LWrites, LRefused, 0, True, LCount) then
    begin
      Invalidate;
      if LCount > 0 then
      begin
        DoCheckChange(ACol);
      end;

      Exit;
    end;
  end;

  { 헤더 체크는 열 전체를 한 번에 바꾼다 — 실행취소도 한 번이어야 한다.
    행별로 못 고르는 행은 건드리지 않는다. }
  BeginUndoBatch;
  try
    for var I := 0 to GetRowCount - 1 do
    begin
      var LDataRow := MapRow(I);
      if (LDataRow < 0) or IsAppendRow(LDataRow) or not CanCheckRow(ACol, LDataRow) then
      begin
        Continue;
      end;

      var LOld := GetCell(ACol, LDataRow);
      if GridIsChecked(LOld) = GridIsChecked(LNewVal) then
      begin
        Continue;
      end;

      if LTracked then
        FChangeTracker.TrackCellChange(ACol, LDataRow, LOld, LNewVal);

      SetCell(ACol, LDataRow, LNewVal);
      DoEditCommitted(ACol, LDataRow, LOld, LNewVal);
      LChanged := True;
    end;
  finally
    EndUndoBatch;
  end;

  Invalidate;

  { 행마다가 아니라 한 번 — 전체 선택은 사용자에게 한 동작이다. }
  if LChanged then
  begin
    DoCheckChange(ACol);
  end;
end;

procedure TCustomGrid.PaintHeaderCol(AColIndex, AX, ATop, ABot, AW, ATextY: Integer);
var
  LTitle: string;
  LRect: TRect;
  LD: TD2DCanvas;
begin
  LD := D2D;

  { ekCheckBox + ShowHeaderCheckBox: 헤더 마스터 체크박스(전체/일부/없음).
    텍스트·정렬·필터 표시를 생략하고 체크박스만 그린다. }
  if (FColumns[AColIndex].EditorKind = ekCheckBox) and
     FColumns[AColIndex].ShowHeaderCheckBox and not FColumns[AColIndex].CheckExclusive then
  begin
    LD.FillRect(Rect(AX, ATop, AX + AW, ABot), FColors.HeaderBg);

    { 주의: 글리프는 Vcl.Glyphs 가 단일 출처다. 부분 선택(1)은 렌더러의 cgsIndeterminate 가
      가운데 가로 막대로 표현하므로 여기서 따로 그리지 않는다. }
    var LState := HeaderCheckState(AColIndex);
    var LBoxSize := MulDiv(14, CurrentPPI, 96);
    var LBoxX := AX + (AW - LBoxSize) div 2;
    var LBoxY := ATop + (ABot - ATop - LBoxSize) div 2;

    var LGlyphState := cgsUnchecked;
    if LState = 2 then
    begin
      LGlyphState := cgsChecked;
    end
    else
    if LState = 1 then
    begin
      LGlyphState := cgsIndeterminate;
    end;

    TGlyphs.DrawCheckBox(LD, Rect(LBoxX, LBoxY, LBoxX + LBoxSize, LBoxY + LBoxSize),
      LGlyphState, AColIndex = FHoverHeaderCol, Enabled, CurrentPPI);

    Exit;
  end;

  LTitle := FColumns[AColIndex].Title;

  { 주의: 엑셀식 열 글자는 <컬럼 번호>로 붙인다 — 보이는 순서가 아니다. 열을 숨기거나
    끌어 옮겨도 같은 열이 같은 글자를 지켜야 「C열」이라고 말할 수 있다. }
  case FHeaderStyle of
    ghsLetter:
      LTitle := ColumnLetter(AColIndex);

    ghsBoth:
      begin
        if LTitle = '' then
        begin
          LTitle := ColumnLetter(AColIndex);
        end
        else
        begin
          LTitle := ColumnLetter(AColIndex) + ' · ' + LTitle;
        end;
      end;
  end;

  LD.FillRect(Rect(AX, ATop, AX + AW, ABot), FColors.HeaderBg);
  LRect := Rect(AX + Sc96(PAD_SM_96), ATop + 1, AX + AW - Sc96(PAD_SM_96) - SortBtnShift(AColIndex), ABot - 1);
  { 주의: 머리글 맞춤은 값의 맞춤을 따라간다(gtaAuto) — 숫자 컬럼에서 값은 오른쪽인데
    머리글만 왼쪽이면 눈이 두 줄을 따로 읽는다. }
  var LTitleAlign := FColumns[AColIndex].Alignment;
  case FColumns[AColIndex].TitleAlignment of
    gtaLeft:   LTitleAlign := taLeftJustify;
    gtaCenter: LTitleAlign := taCenter;
    gtaRight:  LTitleAlign := taRightJustify;
  end;

  LD.DrawTextRect(LRect, LTitle, LTitleAlign, FColors.HeaderFont);

  { 정렬/필터 아이콘은 다음 조건에서만 표시:
      - 활성 상태(현재 정렬/필터가 적용됨) — 상태 피드백 필수
      - 해당 컬럼에 호버 중 — 조작 가능성 힌트
    유휴 상태 컬럼에서는 헤더 텍스트가 전체 너비를 사용하도록 숨긴다. }
  var LHover := (AColIndex = FHoverHeaderCol);
  var LSortIdx := -1;
  if FColumns[AColIndex].Sortable and (goSorting in FOptions) then
    LSortIdx := FindSortKeyIndex(AColIndex);
  var LFilterActive := (goFiltering in FOptions) and FColumns[AColIndex].Filterable
                      and IsColumnFiltered(AColIndex);

  { 정렬 표시 }
  if FColumns[AColIndex].Sortable and (goSorting in FOptions) and (LHover or (LSortIdx >= 0)) then
  begin
    var LSortRight := AX + AW - SortBtnShift(AColIndex);
    var LSortCX := LSortRight - Sc96(SORT_ICON_OFS_96) + Sc96(PAD_SM_96);
    var LSortCY := ATop + (ABot - ATop) div 2;

    LD.FillCircle(LSortCX, LSortCY, Sc96(BADGE_R_96), FColors.HeaderBg, 0.9);

    if LSortIdx >= 0 then
    begin
      PaintSortIndicator(LSortRight - Sc96(SORT_ICON_OFS_96), LSortCY, FSortKeys[LSortIdx].Order);

      if FSortKeys.Count > 1 then
      begin
        LD.SetFont(Font.Name, 7);
        LD.DrawText(IntToStr(LSortIdx + 1), LSortRight - Sc96(SORT_IDX_OFS_96), ATop + Sc96(PAD_XS_96), FColors.HeaderFont);
        LD.SetFont(Font.Name, Font.Size);
      end;
    end
    else
    begin
      { 호버 힌트 — 비활성 상태 상/하 삼각형. HeaderFont 색으로 밝게. }
      var LHintSz := MulDiv(3, FCurrentPPI, 96);
      var LHintGap := MulDiv(3, FCurrentPPI, 96);
      LD.DrawArrow(LSortCX, LSortCY - LHintGap, adUp, FColors.HeaderFont, LHintSz);
      LD.DrawArrow(LSortCX, LSortCY + LHintGap, adDown, FColors.HeaderFont, LHintSz);
    end;
  end;

  { 필터 단추 — 엑셀처럼 머리글 칸 오른쪽 끝의 네모 ▼, 늘 보인다(필터를 켠 컬럼만).
    주의: 마우스를 올려야 보이면 거를 수 있는 열인지 알 길이 없다 — 엑셀 자동 필터와 같이 늘 둔다.
    걸려 있으면 강조색으로 채워 어느 열이 걸렀는지 한눈에 보이게 한다. }
  if HasFilterBtn(AColIndex) then
  begin
    var LBox := Min(Sc96(FILTER_BOX_96), (ABot - ATop) - Sc96(PAD_XS_96) * 2);
    var LRight := AX + AW - (FilterBtnW - Sc96(FILTER_BOX_96)) div 2 - 1;
    var LTop := ATop + ((ABot - ATop) - LBox) div 2;
    var LBoxRect := Rect(LRight - LBox, LTop, LRight, LTop + LBox);
    var LArrowColor := FColors.HeaderFont;
    if LFilterActive then
    begin
      LD.FillRoundRect(LBoxRect, Sc96(2), FColors.FocusRect);
      LArrowColor := Vcl.Themes.Theme('text.inverse');
    end
    else
    begin
      var LFill := FColors.HeaderBg;
      if LHover then
      begin
        LFill := Vcl.Themes.Theme('button.hover');
      end;

      LD.FillRoundRect(LBoxRect, Sc96(2), LFill);
      LD.DrawRoundRectOutline(LBoxRect, Sc96(2), FColors.HeaderLine);
    end;

    LD.DrawArrow((LBoxRect.Left + LBoxRect.Right) div 2, (LBoxRect.Top + LBoxRect.Bottom) div 2 + 1, adDown,
      LArrowColor, MulDiv(4, FCurrentPPI, 96));
  end;

  if goGridLines in FOptions then
    LD.DrawVLine(AX + AW - 1, ATop, ABot, FColors.HeaderLine);

  { 헤더 대각선 — 좌상단→우하단 (옵션) }
  if FColumns[AColIndex].HeaderDiagonal then
    LD.DrawLine(AX, ATop, AX + AW - 1, ABot - 1, FColors.HeaderLine, 1.0, 1.0);
end;

procedure TCustomGrid.PaintHeader;
var
  LX, LW: Integer;
  LDR, LTop, LBot, LTextY: Integer;
  LColTop, LColBot: Integer;
begin
  if not FShowHeader then
    Exit;

  LDR := DataRight;
  LTop := GetExtraTopHeight;
  LBot := LTop + HeaderTotalHeight;

  var LD := D2D;

  { 헤더 배경 — 전체 너비로 채움 (컬럼 오른쪽 빈 영역 포함).
    하단 구분선은 컬럼 셀 fill 에 덮이지 않도록 PaintHeader 끝에서 그린다. }
  LD.FillRect(Rect(0, LTop, ClientWidth, LBot), FColors.HeaderBg);

  { 밴드 줄 높이는 훅이 답한다 — 평면은 HeaderGroup 유무로 0 또는 절반. }
  var LBandsH := HeaderBandsHeight;
  LColTop := LTop + LBandsH;
  LColBot := LBot;

  var LColH := LColBot - LColTop;
  LTextY := LColTop + (LColH - LD.TextHeight('Wg')) div 2;
  var LIndOfs := IndicatorOffset;
  var LFixedW := FixedColsWidth;
  var LScrollAreaLeft := LIndOfs + LFixedW;

  var LFixedRightStart := FixedRightStartIndex;
  var LScrollAreaRight := LDR - FixedColsRightWidth;
  var LSlots := CellSlots;

  { ---- Pass 1: 비고정 컬럼 (D2D 클리핑) ---- }
  LD.PushClip(Rect(LScrollAreaLeft, LTop, LScrollAreaRight, LBot));

  for var S := 0 to High(LSlots) do
  begin
    if LSlots[S].Fixed <> gfkNone then
    begin
      Continue;
    end;

    LX := LIndOfs - FScrollLeft + LSlots[S].X;
    LW := LSlots[S].Width;

    if (LW > 0) and (LX + LW > LScrollAreaLeft) and (LX < LScrollAreaRight) then
    begin
      { 밴드에 속하지 않은 컬럼은 밴드 영역까지 헤더를 늘린다(빈칸 방지). }
      var LCTop := ColumnHeaderTop(LSlots[S].Col, LTop, LColTop);
      var LCBot := ColumnHeaderBottom(LSlots[S].Col, LCTop, LColBot);
      var LCTextY := LCTop + ((LCBot - LCTop) - LD.TextHeight('Wg')) div 2;
      PaintHeaderCol(LSlots[S].Col, LX, LCTop, LCBot, LW, LCTextY);
    end;
  end;

  { 밴드 영역 — 평면은 HeaderGroup 한 줄, 파생은 계층 밴드. }
  PaintHeaderBandArea(LTop, LColTop, gfkNone, LIndOfs - FScrollLeft,
    LScrollAreaLeft, LScrollAreaRight);

  LD.PopClip;

  { ---- Pass 2: 좌측 고정 컬럼 ---- }
  if HasFixedSlots(gfkLeft) then
  begin
    LD.PushClip(Rect(LIndOfs, LTop, LScrollAreaLeft, LBot));

    for var S := 0 to High(LSlots) do
    begin
      if LSlots[S].Fixed = gfkLeft then
      begin
        var LCTop := ColumnHeaderTop(LSlots[S].Col, LTop, LColTop);
        var LCBot := ColumnHeaderBottom(LSlots[S].Col, LCTop, LColBot);
        var LCTextY := LCTop + ((LCBot - LCTop) - LD.TextHeight('Wg')) div 2;
        PaintHeaderCol(LSlots[S].Col, LIndOfs + LSlots[S].X,
          LCTop, LCBot, LSlots[S].Width, LCTextY);
      end;
    end;

    PaintHeaderBandArea(LTop, LColTop, gfkLeft, LIndOfs,
      LIndOfs, LScrollAreaLeft);

    LD.DrawVLine(LScrollAreaLeft - 1, LTop, LBot, FColors.HeaderLine, 1.0, Sc96(LINE_W_96));
    LD.PopClip;
  end;

  { ---- Pass 3: 우측 고정 컬럼 ---- }
  if HasFixedSlots(gfkRight) then
  begin
    LD.PushClip(Rect(LScrollAreaRight, LTop, LDR, LBot));

    for var S := 0 to High(LSlots) do
    begin
      if LSlots[S].Fixed = gfkRight then
      begin
        var LCTop := ColumnHeaderTop(LSlots[S].Col, LTop, LColTop);
        var LCBot := ColumnHeaderBottom(LSlots[S].Col, LCTop, LColBot);
        var LCTextY := LCTop + ((LCBot - LCTop) - LD.TextHeight('Wg')) div 2;
        PaintHeaderCol(LSlots[S].Col, LScrollAreaRight + LSlots[S].X,
          LCTop, LCBot, LSlots[S].Width, LCTextY);
      end;
    end;

    { 밴드도 같은 영역에 그린다 — 없으면 우측 고정 컬럼 위만 빈 띠가 된다. }
    PaintHeaderBandArea(LTop, LColTop, gfkRight, LScrollAreaRight,
      LScrollAreaRight, LDR);

    LD.DrawVLine(LScrollAreaRight, LTop, LBot, FColors.HeaderLine, 1.0, Sc96(LINE_W_96));
    LD.PopClip;
  end;

  { 인디케이터 헤더 }
  if goIndicator in FOptions then
  begin
    LD.FillRect(Rect(0, LTop, Sc96(FIndicator.Width), LBot), FColors.HeaderBg);

    { 체크마크 — 캔버스 헬퍼(폴리곤). 직선 두 개로 그리면 꺾이는 지점에서 두께가 튄다
      (DrawCheckmark 주석의 리뷰 108 참조). }
    var LCX := Sc96(FIndicator.Width) div 2;
    var LCY := LTop + Sc96(FHeaderHeight) div 2;
    LD.DrawCheckmark(LCX, LCY, MulDiv(10, FCurrentPPI, 96), FColors.HeaderFont);

    if goGridLines in FOptions then
      LD.DrawVLine(Sc96(FIndicator.Width) - 1, LTop, LBot, FColors.HeaderLine);
  end;

  { 헤더 하단 구분선 — 컬럼 셀 fill 위에 그려 전체 너비에서 항상 보이도록 }
  LD.DrawHLine(0, ClientWidth, LBot - 1, FColors.HeaderLine);
end;

function TCustomGrid.ColumnClass: TGridColumnClass;
begin
  Result := TGridColumn;
end;

procedure TCustomGrid.CellPressed(ACol, ADataRow: Integer; AOnColumn: Boolean);
begin
  if Assigned(FOnCellClick) then
  begin
    FOnCellClick(Self, ACol, ADataRow);
  end;
end;

procedure TCustomGrid.HeaderPressed(ACol: Integer);
begin
  // 기반은 할 일이 없다 — OnHeaderClick 은 정렬 단추와 전체 체크가 스스로 부른다.
end;

function TCustomGrid.CellPainter(ADataRow: Integer): TGridCellPainter;
begin
  Result := gcpGrid;
end;

procedure TCustomGrid.QueueHandledCell(const ACell: TGridHandledCell);
begin
end;

procedure TCustomGrid.PaintHandledCells;
begin
end;

function TCustomGrid.PlainCellText(ACol, ADataRow: Integer; out AText: string): Boolean;
begin
  AText := '';
  if (GetEffectiveEditorKind(ACol) in [ekCheckBox, ekProgress, ekImage, ekButton]) or
     (FColumns[ACol].SubTextColumn >= 0) or (CellHighlightText(ACol) <> '') then
  begin
    Exit(False);
  end;

  var LText := GetCell(ACol, ADataRow);
  if LText = NullMarker then
  begin
    Exit(FNullStyle = nsNone);
  end;

  if LText.StartsWith('(BLOB') and LText.EndsWith(')') then
  begin
    Exit(False);
  end;

  Result := True;
  AText := if GetEffectiveEditorKind(ACol) = ekMemo then
    LText.Replace(#13#10, ' ', [rfReplaceAll]).Replace(#10, ' ', [rfReplaceAll]).Replace(#13, ' ', [rfReplaceAll])
    else FormatDisplayValue(LText, FColumns[ACol], ADataRow);
end;

procedure TCustomGrid.PaintCellAgain(ACol, ARow: Integer; const ARect, AClip: TRect);
begin
  D2D.PopStyleFont;
  D2D.PushClip(AClip);
  try
    D2D.SetFont(Canvas.Font.Name, Canvas.Font.Size, fsBold in Canvas.Font.Style, fsItalic in Canvas.Font.Style);
    PaintCell(ACol, ARow, ARect.Left, ARect.Top, ARect.Width, ARect.Height);
  finally
    D2D.PopClip;
    PushPartFont(FItemPartStyle);
  end;
end;

procedure TCustomGrid.AssignItemFont(AFont: TFont);
begin
  AFont.Assign(Font);
  if FItemPartStyle.FontName <> '' then
  begin
    AFont.Name := FItemPartStyle.FontName;
  end;

  if FItemPartStyle.FontSize > 0 then
  begin
    AFont.Size := FItemPartStyle.FontSize;
  end;

  if FItemPartStyle.FontStyleSet then
  begin
    AFont.Style := FItemPartStyle.FontStyle;
  end;
end;

function TCustomGrid.RowGround(ARow: Integer): TColor;
begin
  Result := if (goAlternateRows in FOptions) and (FAlternateRowInterval > 0) and
    ((ARow div FAlternateRowInterval) mod 2 = 1) then FColors.AltRow else FColors.Background;
end;

procedure TCustomGrid.PaintDataCell(const ACtx: TRowPaintCtx;
  ACol, AX, AWidth: Integer; AFillBg: Boolean);
var
  LCondBg: TColor;
  LCondFg: TColor;
  LCondStyle: TFontStyles;
begin
  var LD := D2D;
  var LY := ACtx.Y;
  var LH := ACtx.Height;

  { 고정 영역은 스크롤된 셀이 이 자리를 지나가므로 배경부터 덮는다. }
  if AFillBg then
  begin
    LD.FillRect(Rect(AX, LY, AX + AWidth, LY + LH), ACtx.BgColor);
  end;

  var LCellSelected := IsCellSelected(ACol, ACtx.Row);

  { 병합된 칸은 뒤에 PaintMergedCells 가 통째로 그린다 }
  var LPainter := CellPainter(ACtx.DataRow);
  var LMerge: TMergeRange;
  if (LPainter <> gcpGrid) and ACtx.HasRowMerge and FindMerge(ACol, ACtx.Row, LMerge) then
  begin
    LPainter := gcpGrid;
  end;

  var LHandled := Default(TGridHandledCell);
  if LPainter <> gcpGrid then
  begin
    LHandled.Col := ACol;
    LHandled.Row := ACtx.Row;
    LHandled.DataRow := ACtx.DataRow;
    LHandled.Bounds := Rect(AX, LY, AX + AWidth, LY + LH);
    LHandled.Clip := TRect.Intersect(LHandled.Bounds, ACtx.Pane);
    LHandled.Selected := ((ACtx.RowSelected and SelectionCoversColumn(ACol)) or LCellSelected) and ACtx.SelVisible and
      not IsRangeActiveCell(ACol, ACtx.Row);
    LHandled.RowSelected := LHandled.Selected and ACtx.RowSelected;
    LHandled.Ground := RowGround(ACtx.Row);
    LHandled.FontColor := FColors.FontColor;
    if goGridLines in FOptions then
    begin
      { 아래 선은 미리보기 밴드가 있으면 밴드 밑에 있고, 여러 줄로 쌓은 행에서는 마지막 줄에만 있다 }
      var LLine := System.Math.Max(1, Round(FGridLineWidth));
      Dec(LHandled.Bounds.Right, LLine);
      if LHandled.Bounds.Bottom = RowTop(ACtx.Row) + GetActualRowHeight(ACtx.Row) then
      begin
        Dec(LHandled.Bounds.Bottom, LLine);
      end;
    end;

    if (ACol = ACtx.FirstVisCol) and (ACtx.GroupIndent > 0) and (AWidth > ACtx.GroupIndent + 8) then
    begin
      Inc(LHandled.Bounds.Left, ACtx.GroupIndent);
    end;
  end;

  if LPainter = gcpHandler then
  begin
    LD.FillRect(Rect(AX, LY, AX + AWidth, LY + LH), LHandled.Ground);
    if goGridLines in FOptions then
    begin
      LD.DrawVLine(AX + AWidth - 1, LY, LY + LH, FColors.GridLine, 1.0, FGridLineWidth);
    end;

    QueueHandledCell(LHandled);
    Exit;
  end;

  LHandled.Ground := if (FHoverRow = ACtx.Row) and not (ACtx.RowSelected and SelectionCoversWholeRow) then
    BlendColor(ACtx.BgColor, FColors.Selection, 0.18) else ACtx.BgColor;

  { 셀 스타일의 글꼴 모양은 선택·수정된 셀에서도 남는다. 배경과 글자색은 일반 셀에만. }
  var LCondMatch := EvalCellStyle(ACol, ACtx.DataRow, LCondBg, LCondFg, LCondStyle);

  if IsRangeActiveCell(ACol, ACtx.Row) then
  begin
    { 범위 안이라도 활성 셀은 비워 둔다 — 배경을 확실히 덮어야 앞 패스가 칠한 색이 남지 않는다. }
    LD.FillRect(Rect(AX, LY, AX + AWidth, LY + LH), ACtx.BgColor);
    LHandled.Ground := ACtx.BgColor;
    LHandled.Selected := False;
    Canvas.Font.Color := ACtx.FontColor;
  end
  else
  if ((ACtx.RowSelected and SelectionCoversColumn(ACol)) or LCellSelected) and ACtx.SelVisible then
  begin
    LD.FillRect(Rect(AX, LY, AX + AWidth, LY + LH), FColors.Selection);
    LHandled.Ground := FColors.Selection;
    Canvas.Font.Color := FColors.SelectionFont;
  end
  else if (ACtx.RowState = rsNormal) and (FChangeTracker <> nil) and
          FChangeTracker.IsCellModified(ACol, ACtx.DataRow) then
  begin
    LD.FillRect(Rect(AX, LY, AX + AWidth, LY + LH), FColors.ModifiedBg);
    LHandled.Ground := FColors.ModifiedBg;
    Canvas.Font.Color := ACtx.FontColor;
  end
  else
  begin
    { 조건부 서식 — 일반(else) 케이스에만 적용. 선택/수정 우선. }
    if LCondMatch then
    begin
      if LCondBg <> clDefault then
      begin
        LD.FillRect(Rect(AX, LY, AX + AWidth, LY + LH), LCondBg);
        LHandled.Ground := LCondBg;
      end;

      if LCondFg <> clDefault then
        Canvas.Font.Color := LCondFg
      else
        Canvas.Font.Color := ACtx.FontColor;
    end
    else
      Canvas.Font.Color := ACtx.FontColor;

    { 데이터바 — 배경 위, PaintCell(텍스트) 아래에 부분 막대 오버레이 }
    var LBarFrac: Single;
    var LBarCol: TColor;
    if EvalDataBar(ACol, ACtx.DataRow, LBarFrac, LBarCol) then
    begin
      var LBarW := Round(AWidth * LBarFrac);
      if LBarW > 0 then
      begin
        var LPad := System.Math.Max(1, LH div 10);
        LD.FillRect(Rect(AX, LY + LPad, AX + LBarW, LY + LH - LPad), LBarCol, 0.5);
      end;
    end;
  end;

  if LCondMatch and (LCondStyle <> []) then
    D2D.SetFont(Font.Name, Font.Size, fsBold in LCondStyle, fsItalic in LCondStyle);

  if LPainter <> gcpGrid then
  begin
    LHandled.FontColor := Canvas.Font.Color;
    if LCondMatch then
    begin
      LHandled.FontStyle := LCondStyle;
    end;

    QueueHandledCell(LHandled);
  end;

  if (ACol = ACtx.FirstVisCol) and (ACtx.GroupIndent > 0) and (AWidth > ACtx.GroupIndent + 8) then
    PaintCell(ACol, ACtx.Row, AX + ACtx.GroupIndent, LY, AWidth - ACtx.GroupIndent, LH)
  else
    PaintCell(ACol, ACtx.Row, AX, LY, AWidth, LH);

  { 조건부 서식 D2D 폰트 복원 }
  if LCondMatch and (LCondStyle <> []) then
    D2D.SetFont(Font.Name, Font.Size);

  if goGridLines in FOptions then
    LD.DrawVLine(AX + AWidth - 1, LY, LY + LH, FColors.GridLine, 1.0, FGridLineWidth);

  if ACtx.RowState = rsDeleted then
    LD.DrawHLine(AX + Sc96(PAD_XS_96), AX + AWidth - Sc96(PAD_XS_96), LY + LH div 2, FColors.DeletedFont);
end;

procedure TCustomGrid.PaintRow(ARow, AY: Integer);
var
  LX, LW, LH: Integer;
  LRowSelected: Boolean;
  LBgColor, LFontColor: TColor;
  LDR, LDataRow: Integer;
  LRowState: TGridRowState;
  LD: TD2DCanvas;
  LHasRowMerge: Boolean;
begin
  { 디테일 제목·데이터 행: 컬럼이 다르므로 별도 렌더 후 즉시 반환 }
  if IsDetailRow(ARow) then
  begin
    PaintDetailRow(ARow, AY);

    Exit;
  end;

  { 그룹헤더/그룹푸터 행: 별도 렌더 후 즉시 반환 }
  if IsGrouped and (ARow >= 0) and (ARow < FDisplayRows.Count) then
  begin
    if FDisplayRows[ARow].Kind = drGroupHeader then
    begin
      PaintGroupHeaderRow(ARow, AY);
      Exit;
    end;

    if FDisplayRows[ARow].Kind = drGroupFooter then
    begin
      PaintGroupFooterRow(ARow, AY);
      Exit;
    end;
  end;

  LD := D2D;

  { 주의: 셀을 그릴 높이에서 미리보기 밴드를 뺀다 — 셀 배경·격자선이 밴드까지 덮으면
    미리보기 글자가 그 위에 겹쳐 보인다. 밴드는 이 행 렌더 끝에서 따로 그린다. }
  var LPreviewH := PreviewBandHeight(ARow);
  LH := GetActualRowHeight(ARow) - LPreviewH;

  LRowSelected := (FSelectionMode = smRow) and FSelectedRows.Contains(ARow);
  { 선택 강조 가시성 — HideSelection 이 켜져 있으면 포커스가 있을 때만 표시 }
  var LSelVisible := (not FHideSelection) or Focused;
  LDR := DataRight;
  LDataRow := MapRow(ARow);

  { PERF-7: 이 행에 걸리는 머지가 하나라도 있는지 1회 검사. 없으면 아래
    컬럼 × 2 pass 루프에서 FindMerge 호출을 완전히 생략 (O(merges × cols × 2)
    → O(merges)). 대부분의 데이터 행은 머지가 없음. }
  LHasRowMerge := False;
  if MergeCount > 0 then
    for var K := 0 to MergeCount - 1 do
    begin
      var LRM := MergeItem(K);
      if (ARow >= LRM.Row) and (ARow < LRM.Row + LRM.RowSpan) then
      begin
        LHasRowMerge := True;
        Break;
      end;
    end;

  if FChangeTracker <> nil then
    LRowState := FChangeTracker.GetRowState(LDataRow)
  else
    LRowState := rsNormal;

  { 행 배경색 — SelectionCoversWholeRow 가 False 면(TreeList 의 이름 열 전용 모드)
    행 전체를 선택색으로 칠하지 않는다. 강조는 아래 컬럼 루프가 셀 단위로 담당한다. }
  if LRowSelected and SelectionCoversWholeRow then
    LBgColor := FColors.Selection
  else
  if (LRowState = rsInserted) and (FChangeTracker <> nil) then
    LBgColor := FColors.InsertedBg
  else if (goAlternateRows in FOptions) and (FAlternateRowInterval > 0) and
    ((ARow div FAlternateRowInterval) mod 2 = 1) then
    LBgColor := FColors.AltRow
  else
    LBgColor := FColors.Background;

  LD.FillRect(Rect(0, AY, LDR, AY + LH), LBgColor);

  { 호버 — 선택색 위에는 덧칠하지 않는다. 선택과 호버가 겹치면 어느 쪽이 선택인지
    알 수 없어지고, 마우스를 움직이는 것만으로 선택이 옮겨간 것처럼 보인다. }
  if (FHoverRow = ARow) and not (LRowSelected and SelectionCoversWholeRow) then
  begin
    LD.FillRect(Rect(0, AY, LDR, AY + LH), FColors.Selection, 0.18);
  end;

  { 폰트 색상 — 행 전체 강조가 아닐 때는 일반 글자색을 기본으로 두고,
    강조가 실제로 칠해지는 셀에서만 컬럼 루프가 SelectionFont 로 덮어쓴다.
    (여기서 무조건 SelectionFont 를 쓰면 강조 밖 셀이 배경과 같은 색 글자가 되어 안 보인다.) }
  if LRowSelected and SelectionCoversWholeRow then
    LFontColor := FColors.SelectionFont
  else
  if LRowState = rsDeleted then
    LFontColor := FColors.DeletedFont
  else
    LFontColor := FColors.FontColor;
  Canvas.Font.Color := LFontColor;

  var LIndOfs := IndicatorOffset;
  var LFixedW := FixedColsWidth;
  var LScrollAreaLeft := LIndOfs + LFixedW;

  { 그룹 모드 데이터행 들여쓰기 — 첫 보이는 컬럼의 내용을 그룹 깊이만큼 우측으로.
    배경/그리드선은 별도로 그려지므로 PaintCell 의 AX/AW 만 조정한다. }
  var LGroupIndent := 0;
  var LFirstVisCol := -1;
  if IsGrouped then
  begin
    LGroupIndent := FGroupColumns.Count * MulDiv(16, FCurrentPPI, 96);
    for var FV := 0 to FColumns.Count - 1 do
    begin
      if FColumns[FV].Visible then
      begin
        LFirstVisCol := FV;
        Break;
      end;
    end;
  end;

  { 행 단위로 한 번만 계산해 세 패스가 공유한다. }
  var LCtx := Default(TRowPaintCtx);
  LCtx.Row := ARow;
  LCtx.DataRow := LDataRow;
  LCtx.Y := AY;
  LCtx.Height := LH;
  LCtx.RowSelected := LRowSelected;
  LCtx.SelVisible := LSelVisible;
  LCtx.HasRowMerge := LHasRowMerge;
  LCtx.RowState := LRowState;
  LCtx.BgColor := LBgColor;
  LCtx.FontColor := LFontColor;
  LCtx.GroupIndent := LGroupIndent;
  LCtx.FirstVisCol := LFirstVisCol;

  var LFixedRightStart := FixedRightStartIndex;
  var LScrollAreaRight := LDR - FixedColsRightWidth;
  var LSlots := SlotsForRow(ARow);

  { 줄 배치는 LineBounds 하나가 답한다 — 평면 그리드는 RowLineCount = 1 이라 행 높이 그대로다. }
  var LMultiLine := RowLineCount > 1;

  { ---- Pass 1: 비고정 컬럼 (D2D 클리핑) ---- }
  LD.PushClip(Rect(LScrollAreaLeft, AY, LScrollAreaRight, AY + LH));
  LCtx.Pane := Rect(LScrollAreaLeft, AY, LScrollAreaRight, Min(AY + LH, DataBottom));

  for var S := 0 to High(LSlots) do
  begin
    if LSlots[S].Fixed <> gfkNone then
    begin
      Continue;
    end;

    LX := LIndOfs - FScrollLeft + LSlots[S].X;
    LW := LSlots[S].Width;

    if (LW <= 0) or (LX + LW <= LScrollAreaLeft) or (LX >= LScrollAreaRight) then
    begin
      Continue;
    end;

    var LMerge: TMergeRange;
    if LHasRowMerge and FindMerge(LSlots[S].Col, ARow, LMerge) and
       ((LMerge.Col <> LSlots[S].Col) or (LMerge.Row <> ARow)) then
    begin
      Continue;
    end;

    SetRowCtxLine(LCtx, AY, LH, LSlots[S], LMultiLine);
    PaintDataCell(LCtx, LSlots[S].Col, LX, LW, False);
  end;

  LD.PopClip;

  { ---- Pass 2: 좌측 고정 컬럼 ---- }
  if HasFixedSlots(gfkLeft) then
  begin
    LD.PushClip(Rect(LIndOfs, AY, LScrollAreaLeft, AY + LH));
    LCtx.Pane := Rect(LIndOfs, AY, LScrollAreaLeft, Min(AY + LH, DataBottom));

    for var S := 0 to High(LSlots) do
    begin
      if LSlots[S].Fixed <> gfkLeft then
      begin
        Continue;
      end;

      LX := LIndOfs + LSlots[S].X;
      LW := LSlots[S].Width;

      var LMerge2: TMergeRange;
      if LHasRowMerge and FindMerge(LSlots[S].Col, ARow, LMerge2) and
         ((LMerge2.Col <> LSlots[S].Col) or (LMerge2.Row <> ARow)) then
      begin
        Continue;
      end;

      SetRowCtxLine(LCtx, AY, LH, LSlots[S], LMultiLine);
      PaintDataCell(LCtx, LSlots[S].Col, LX, LW, True);
    end;

    LD.PopClip;
  end;

  { ---- Pass 3: 우측 고정 컬럼 ---- }
  if HasFixedSlots(gfkRight) then
  begin
    LD.PushClip(Rect(LScrollAreaRight, AY, LDR, AY + LH));
    LCtx.Pane := Rect(LScrollAreaRight, AY, LDR, Min(AY + LH, DataBottom));

    for var S := 0 to High(LSlots) do
    begin
      if LSlots[S].Fixed <> gfkRight then
      begin
        Continue;
      end;

      LX := LScrollAreaRight + LSlots[S].X;
      LW := LSlots[S].Width;

      var LMerge3: TMergeRange;
      if LHasRowMerge and FindMerge(LSlots[S].Col, ARow, LMerge3) and
         ((LMerge3.Col <> LSlots[S].Col) or (LMerge3.Row <> ARow)) then
      begin
        Continue;
      end;

      SetRowCtxLine(LCtx, AY, LH, LSlots[S], LMultiLine);
      PaintDataCell(LCtx, LSlots[S].Col, LX, LW, True);
    end;

    LD.PopClip;
  end;

  { 인디케이터 }
  if goIndicator in FOptions then
  begin
    LD.FillRect(Rect(0, AY, Sc96(FIndicator.Width), AY + LH), FColors.HeaderBg);

    var LIndHandled := False;
    if Assigned(FOnDrawIndicator) then
      FOnDrawIndicator(Self, LD, MapRow(ARow), Rect(0, AY, Sc96(FIndicator.Width), AY + LH), LIndHandled);

    if not LIndHandled then
    begin
      { 행 포인터 ▶ }
      if (goRowPointer in FOptions) and (ARow = FRow) then
      begin
        var LArrowSize := Min(LH, Sc96(ROW_ARROW_MAX_96)) div 2;
        var LCY := AY + LH div 2;
        LD.DrawArrow(Sc96(ROW_ARROW_LEFT_96) + LArrowSize div 2, LCY, adRight, FColors.SelectionFont, LArrowSize);
      end;

      { 행 번호 }
      if FIndicator.Mode = imRowNumber then
      begin
        var LShowNum := False;
        var LIsCurrent := (ARow = FRow);

        case FIndicator.NumberMode of
          inmAll:
            LShowNum := True;
          inmInterval:
            LShowNum := LIsCurrent or ((ARow + 1) mod FIndicator.NumberInterval = 0) or (ARow = 0);
          inmCurrentOnly:
            LShowNum := LIsCurrent;
        end;

        if LShowNum then
        begin
          var LHasSelectedCell := False;
          if (FSelectionMode <> smRow) and (FSelection.RangeCount > 0) then
            for var C := 0 to FColumns.Count - 1 do
              if FSelection.Contains(C, ARow) then
              begin
                LHasSelectedCell := True;
                Break;
              end;

          var LBold := LRowSelected or LHasSelectedCell or LIsCurrent;
          var LNumColor: TColor;
          if LBold then LNumColor := FColors.SelectionFont
          else
          begin
            LNumColor := FColors.NavBarText;
          end;

          LD.SetFont(FIndicator.Font.Name, FIndicator.Font.Size, LBold);
          var LNum := IntToStr(ARow + 1);
          LD.DrawText(LNum, Sc96(FIndicator.Width) - LD.TextWidth(LNum) - Sc96(PAD_SM_96),
            AY + (LH - LD.TextHeight('0')) div 2, LNumColor);
          LD.SetFont(Font.Name, Font.Size);
        end;
      end;
    end;

    { 변경 마커 }
    if FChangeTracker <> nil then
    begin
      var LBarColor: TColor := clNone;
      case LRowState of
        rsInserted: LBarColor := $00CC00;
        rsDeleted:  LBarColor := $0000CC;
      else
        if FChangeTracker.IsRowModified(LDataRow) then
          LBarColor := FColors.IndicatorModified;
      end;
      if LBarColor <> clNone then
        LD.FillRect(Rect(0, AY, Sc96(CHANGE_BAR_W_96), AY + LH), LBarColor);
    end;

    if goGridLines in FOptions then
      LD.DrawVLine(Sc96(FIndicator.Width) - 1, AY, AY + LH, FColors.HeaderLine);

    { 디테일 펼침 토글 — 공용 글리프를 쓴다(밴드 접기와 같은 수단). }
    var LDetailToggle := DetailToggleRect(ARow);

    if not LDetailToggle.IsEmpty then
    begin
      TGlyphs.DrawExpand(LD, LDetailToggle, IsDetailExpanded(LDataRow), False,
        CurrentPPI, egkDefault, FColors.HeaderFont);
    end;
  end;

  { 미리보기 밴드 — 셀을 다 그린 뒤 행 아래쪽에 행 전체 폭으로 한 줄 놓는다.
    주의: 컬럼 폭에 묶이지 않는 것이 요점이다(긴 설명·비고를 자르지 않고 보여 주는 자리). }
  if LPreviewH > 0 then
  begin
    var LText := RowPreviewText(ARow);
    if LText <> '' then
    begin
      var LPad := MulDiv(6, FCurrentPPI, 96);
      LD.DrawTextRect(Rect(IndicatorOffset + LPad, AY + LH, LDR - LPad, AY + LH + LPreviewH),
        LText, taLeftJustify, FColors.HintFont, 1.0, 0, True);
    end;
  end;

  { 행 하단 그리드라인 — 미리보기 밴드까지 <b>포함</b>한 아래에 긋는다(밴드는 그 행의 일부다). }
  if goGridLines in FOptions then
    LD.DrawHLine(0, LDR, AY + LH + LPreviewH - 1, FColors.GridLine, 1.0, FGridLineWidth);
end;

procedure TCustomGrid.PaintSortIndicator(AX, AY: Integer; AOrder: TSortOrder);
begin
  { 캔버스 헬퍼로 그린다(DPI 스케일된다). DrawArrow 는 중심 좌표를 받으므로 기존 좌상단 기준(폭 8·높이 5)의 중심으로 옮긴다. }
  var LSize := MulDiv(4, FCurrentPPI, 96);
  var LDir := adUp;
  if AOrder <> soAscending then
  begin
    LDir := adDown;
  end;

  D2D.DrawArrow(AX + LSize, AY + LSize div 2, LDir, FColors.HeaderFont, LSize);
end;

procedure TCustomGrid.PaintHScrollBar;
var
  LD: TD2DCanvas;
  LLeft, LTop, LRight, LBot: Integer;
  LContentW, LVisibleW, LTrackW: Integer;
begin
  { sbsOverlay 는 높이를 차지하지 않으므로 GetEffectiveHScrollHeight=0 이지만,
    오버레이로 그려야 하므로 즉시 Exit 하지 않는다. }
  if (GetEffectiveHScrollHeight <= 0) and (FHScrollBarStyle <> sbsOverlay) then
  begin
    Exit;
  end;

  LD := D2D;
  if LD = nil then
  begin
    Exit;
  end;

  LLeft := 0;
  LRight := DataRight;
  if FHScrollBarStyle = sbsOverlay then
  begin
    { 콘텐츠 하단 안쪽에 오버레이 }
    LBot := DataBottom;
    LTop := LBot - VScrollW;
  end
  else
  begin
    LTop := DataBottom + FooterAreaHeight;
    LBot := LTop + GetEffectiveHScrollHeight;
  end;

  LContentW := TotalColumnsWidth;
  LVisibleW := LRight - LLeft;
  LTrackW := LRight - LLeft;
  var LNeedScroll := (LTrackW >= 20) and (LContentW > LVisibleW);

  { sbsOverlay: 내용 넘침 + 마우스 호버 시에만 표시 }
  if FHScrollBarStyle = sbsOverlay then
  begin
    if (not LNeedScroll) or (not FMouseOver) then
      Exit;
  end;

  { blsNone: 스크롤바 숨김 }
  if FHScrollBarStyle = blsNone then
    Exit;

  { sbsAuto: 스크롤 불필요 시 빈 띠만 }
  if (FHScrollBarStyle = sbsAuto) and not LNeedScroll then
  begin
    LD.FillRect(Rect(LLeft, LTop, LRight, LBot), FColors.Background);
    Exit;
  end;

  { 주의: 영역을 예약하는 방식도 오버레이와 같은 모습으로 — 띠를 콘텐츠 배경색으로 깔고
    트랙 색은 렌더러가 확장 단계에서만 얹는다. 여기서 ScrollTrack 을 미리 칠하면
    마우스를 올리지 않아도 회색 띠가 늘 보여 오버레이와 달라 보였다. }
  if FHScrollBarStyle <> sbsOverlay then
  begin
    LD.FillRect(Rect(LLeft, LTop, LRight, LBot), FColors.Background);
  end;

  if not LNeedScroll then
    Exit;

  { 트랙+썸+화살표는 공용 렌더러에 위임. }
  var LState := Default(TScrollBarState);
  LState.Orientation := sboHorizontal;
  LState.Bounds      := Rect(LLeft, LTop, LRight, LBot);
  LState.ContentSize := LContentW;
  LState.ViewSize    := LVisibleW;
  LState.Offset      := FScrollLeft;
  LState.PPI         := CurrentPPI;
  LState.Expanded    := FHScrollHover or FHScrollDragging;
  LState.ThumbHot    := FHScrollHover;
  LState.Dragging    := FHScrollDragging;
  LState.HotArrow    := sbpNone;
  LState.ShowArrows  := True;

  TScrollBarRenderer.Paint(LD, LState);
end;

procedure TCustomGrid.PaintVScrollBar;
var
  LDR, LNavY, LVScrollY, LVScrollH: Integer;
  LRowCount: Integer;
  LD: TD2DCanvas;
begin
  LDR := DataRight;
  LNavY := DataBottom;
  LVScrollY := ContentTop;
  LVScrollH := LNavY - ContentTop;
  LD := D2D;

  if LD <> nil then
  begin
    { 고정 행은 스크롤 대상이 아니다 — VScrollBarState 와 같은 셈이어야 썸이 맞는다. }
    var LFixed := EffectiveFixedRows;
    LRowCount := GetRowCount - LFixed;
    var LNeedScroll := (LVScrollH >= 20) and (LRowCount > FVisibleRowCount);

    { sbsOverlay: 내용 넘침 + 마우스 호버 시에만 콘텐츠 위에 오버레이로 표시.
      그 외에는 트랙도 그리지 않아 콘텐츠가 전체 너비를 사용. }
    if FVScrollBarStyle = sbsOverlay then
    begin
      if (not LNeedScroll) or (not FMouseOver) then
        Exit;
      LDR := ClientWidth - VScrollW;
    end;

    { 수직 스크롤바는 헤더 아래(ContentTop)부터 시작 — 그룹박스/헤더 영역은 덮지 않음 }
    { blsNone: 스크롤바 영역 숨김 }
    if FVScrollBarStyle = blsNone then
    begin
      LD.FillRect(Rect(LDR, ContentTop, ClientWidth, LNavY), FColors.Background);
      Exit;
    end;

    { sbsAuto: 스크롤 불필요 시 빈 띠만 }
    if (FVScrollBarStyle = sbsAuto) and not LNeedScroll then
    begin
      LD.FillRect(Rect(LDR, ContentTop, ClientWidth, LNavY), FColors.Background);
      Exit;
    end;

    { 주의: 영역을 예약하는 방식도 오버레이와 같은 모습으로 — 띠를 콘텐츠 배경색으로 깔고
      트랙 색은 렌더러가 확장 단계에서만 얹는다. 오버레이는 콘텐츠 위에 떠야 하므로
      아예 깔지 않는다. }
    if FVScrollBarStyle <> sbsOverlay then
    begin
      LD.FillRect(Rect(LDR, ContentTop, ClientWidth, LNavY), FColors.Background);
    end;

    if not LNeedScroll then
      Exit;

    { 트랙+썸+화살표는 공용 렌더러에 위임. 행 단위 스크롤이므로
      행 수를 그대로 콘텐츠/뷰 길이로 넘긴다 — 픽셀 환산 없이 같은 비율이 나온다. }
    var LState := Default(TScrollBarState);
    LState.Orientation := sboVertical;
    LState.Bounds      := Rect(LDR, ContentTop, ClientWidth, LNavY);
    LState.ContentSize := LRowCount;
    LState.ViewSize    := FVisibleRowCount;
    LState.Offset      := FTopRow - LFixed;
    LState.PPI         := CurrentPPI;
    LState.Expanded    := FVScrollHover or FVScrollDragging;
    LState.ThumbHot    := FVScrollHover;
    LState.Dragging    := FVScrollDragging;
    LState.HotArrow    := sbpNone;
    LState.ShowArrows  := True;

    TScrollBarRenderer.Paint(LD, LState);

    { 아래 마커들이 쓰는 썸 위치 — 공용 기하에서 다시 얻는다 }
    var LThumbRect := TScrollBarRenderer.ThumbRect(LState);

    { 그룹 시작 위치 마커 — 그룹화 시 트랙에 레벨0 그룹 헤더 위치를 표시 }
    if FShowGroupMarkers and IsGrouped and (LRowCount > 0) then
    begin
      var LMkW := Max((ClientWidth - LDR) - Sc96(PAD_SM_96), Sc96(CHANGE_BAR_W_96));
      for var DRi := 0 to FDisplayRows.Count - 1 do
      begin
        if (FDisplayRows[DRi].Kind = drGroupHeader) and (FDisplayRows[DRi].Level = 0) then
        begin
          var LMkY := LVScrollY + MulDiv(LVScrollH, DRi, LRowCount);
          LD.FillRect(Rect(LDR + Sc96(PAD_XS_96), LMkY, LDR + Sc96(PAD_XS_96) + LMkW, LMkY + Sc96(SCROLL_MARK_H_96)), FColors.Selection, 0.9);
        end;
      end;
    end;

    { 변경 행 마커 }
    if FChangeTracker <> nil then
    begin
      var LTrackW := ClientWidth - LDR;
      var LTickX := LDR + LTrackW div 2 - 1;
      var LTickW := Max(LTrackW div 3, Sc96(CHANGE_BAR_W_96));

      { 주의: 추적기의 행 번호는 데이터 행이다. 스크롤 트랙은 화면 행 기준이라, 정렬·필터 중에는 화면 위치로
        바꿔야 그 행이 실제로 있는 자리에 찍힌다. 화면에 없는 행(걸러진 행)은 찍지 않는다. }
      var LChanges := FChangeTracker.GetAllChanges;
      if Length(LChanges) > 0 then
      begin
        var LViewOf := TDictionary<Integer, Integer>.Create;
        try
          for var LView := 0 to LRowCount - 1 do
          begin
            var LDataOfView := MapRow(LView);
            if LDataOfView >= 0 then
            begin
              LViewOf.AddOrSetValue(LDataOfView, LView);
            end;
          end;

          for var I := 0 to High(LChanges) do
          begin
            var LViewRow: Integer;
            if LViewOf.TryGetValue(LChanges[I].Row, LViewRow) then
            begin
              var LTickY := LVScrollY + MulDiv(LVScrollH, LViewRow, LRowCount);
              LD.FillRect(Rect(LTickX, LTickY, LTickX + LTickW, LTickY + Sc96(SCROLL_MARK_H_96)),
                FColors.IndicatorModified);
            end;
          end;
        finally
          LViewOf.Free;
        end;
      end;

      var LInserted := FChangeTracker.GetInsertedRows;
      for var I := 0 to High(LInserted) do
      begin
        var LTickY := LVScrollY + MulDiv(LVScrollH, LInserted[I], LRowCount);
        LD.FillRect(Rect(LTickX, LTickY, LTickX + LTickW, LTickY + Sc96(SCROLL_MARK_H_96)), $00CC00);
      end;

      var LDeleted := FChangeTracker.GetDeletedRows;
      for var I := 0 to High(LDeleted) do
      begin
        var LTickY := LVScrollY + MulDiv(LVScrollH, LDeleted[I], LRowCount);
        LD.FillRect(Rect(LTickX, LTickY, LTickX + LTickW, LTickY + Sc96(SCROLL_MARK_H_96)), $0000CC);
      end;
    end;
  end;
end;

procedure TCustomGrid.RefreshLookup(ACol: Integer);
begin
  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  FColumns[ACol].InvalidateLookup;
  Invalidate;
end;

procedure TCustomGrid.RefreshAllLookups;
begin
  { 주의: 컬럼마다 Changed 가 나가면 TGridColumns.Update 가 컬럼 수만큼 돌아 슬롯·메트릭·
    스크롤바를 전부 다시 만든다. 컬렉션 갱신을 묶어 한 번으로 접는다. }
  FColumns.BeginUpdate;
  try
    for var I := 0 to FColumns.Count - 1 do
    begin
      FColumns[I].InvalidateLookup;
    end;
  finally
    FColumns.EndUpdate;
  end;

  Invalidate;
end;

procedure TCustomGrid.Resize;
begin
  inherited;
  UpdateMetrics;
  UpdateScrollBars;

  if FEditing then
    HideEditor(True);
end;

function TCustomGrid.RowAtY(AY: Integer): Integer;
var
  LY, LH, LRowCount: Integer;
begin
  Result := -1;

  { 고정 행 띠 — 스크롤 영역보다 먼저 본다. }
  var LFixed := EffectiveFixedRows;
  if LFixed > 0 then
  begin
    LY := FixedRowsTop;
    if (AY >= LY) and (AY < ContentTop) then
    begin
      for var I := 0 to LFixed - 1 do
      begin
        LH := GetActualRowHeight(I);
        if (AY >= LY) and (AY < LY + LH) then
        begin
          Exit(I);
        end;

        LY := LY + LH;
      end;

      Exit;
    end;
  end;

  if (AY < ContentTop) or (AY >= DataBottom) then
    Exit;

  LRowCount := GetRowCount;
  LY := ContentTop;
  for var I := FirstScrollRow to LRowCount - 1 do
  begin
    LH := GetActualRowHeight(I);
    if (AY >= LY) and (AY < LY + LH) then
    begin
      Result := I;
      Exit;
    end;

    LY := LY + LH;
    if LY >= DataBottom then
      Break;
  end;
end;

function TCustomGrid.RowTop(ARow: Integer): Integer;
begin
  { 고정 행은 스크롤과 무관하게 띠 안의 제자리다. }
  if ARow < EffectiveFixedRows then
  begin
    Result := FixedRowsTop;
    for var I := 0 to ARow - 1 do
      Result := Result + GetActualRowHeight(I);

    Exit;
  end;

  Result := ContentTop;
  for var I := FirstScrollRow to ARow - 1 do
    Result := Result + GetActualRowHeight(I);
end;

procedure TCustomGrid.SaveToFile(const AFileName: string);
begin
  var LStream := TFileStream.Create(AFileName, fmCreate);
  try
    SaveToStream(LStream);
  finally
    LStream.Free;
  end;
end;

procedure TCustomGrid.SaveToStream(AStream: TStream);
begin
  { 주의: 화면 행이 아니라 <b>모든 데이터 행</b>을 저장한다 — 화면 행으로 훑으면 필터에 걸린 행이 파일에서 사라지고,
    디테일·「새 항목」 행이 빈 행으로 들어가 다시 열 때마다 하나씩 는다. 값의 탭·줄바꿈·따옴표는 TSV 규칙으로
    감싼다(LoadFromStream 이 같은 규칙으로 푼다). 열 순서는 컬럼 순서 그대로다(파일은 화면 배치가 아니라 데이터다). }
  var LRows: TArray<TArray<string>>;
  var LHeader: TArray<string>;
  SetLength(LHeader, FColumns.Count);
  for var I := 0 to FColumns.Count - 1 do
  begin
    LHeader[I] := FColumns[I].Title;
  end;

  LRows := [LHeader];

  var LDataCount := FVirtualRowCount;
  if FDataMode = gdmInternal then
  begin
    LDataCount := FRows.Count;
  end;

  for var R := 0 to LDataCount - 1 do
  begin
    var LCells: TArray<string>;
    SetLength(LCells, FColumns.Count);
    for var I := 0 to FColumns.Count - 1 do
    begin
      LCells[I] := GetCell(I, R);
    end;

    LRows := LRows + [LCells];
  end;

  var LBytes := TEncoding.UTF8.GetBytes(TCsv.WriteAll(LRows, TCsvOptions.Tsv));
  if Length(LBytes) > 0 then
  begin
    AStream.WriteBuffer(LBytes[0], Length(LBytes));
  end;
end;

function TCustomGrid.BuildExportSource: IExportSource;
begin
  { 그리드를 직접 순회하는 라이브 커서 소스 — 전 행을 materialize 하지 않아
    gdmVirtual 대용량에서도 O(1) 메모리. 보이는 컬럼·그룹 헤더 제외 계약은 소스가 유지한다. }
  Result := TGridExportSource.Create(Self);
end;

procedure TCustomGrid.ExportToCSV(const AFileName: string; ADelimiter: Char = ',');
begin
  { FBExport 위임 — 인용/이스케이프/BOM 은 CSV 라이터가 처리 }
  var LOpts := TExportOptions.Default;
  LOpts.CsvDelimiter := ADelimiter;
  TDataExport.ExportFile(BuildExportSource, 'csv', AFileName, LOpts);
end;

procedure TCustomGrid.ExportToHtml(const AFileName: string; AApplyStyles: Boolean = True);
var
  LSL: TStringList;
  I, R: Integer;
begin
  { 조건부 서식 통계 캐시는 Paint 에서만 비워지므로, 내보내기 전 1회 비워
    데이터/정렬 변경 후 stale min/max/Threshold 사용을 방지한다. }
  FRuleStatsCache.Clear;

  LSL := TStringList.Create;
  try
    var LSB := TStringBuilder.Create;
    try
      LSB.AppendLine('<!DOCTYPE html>');
      LSB.AppendLine('<html><head><meta charset="utf-8"></head><body>');
      LSB.AppendLine('<table border="1" cellspacing="0" cellpadding="4">');

      { 헤더 행 }
      LSB.AppendLine('<thead><tr>');
      for I := 0 to FColumns.Count - 1 do
      begin
        if not IsColumnDisplayed(I) then
          Continue;
        var LTitle := FColumns[I].Title;
        LTitle := System.StrUtils.ReplaceStr(LTitle, '&', '&amp;');
        LTitle := System.StrUtils.ReplaceStr(LTitle, '<', '&lt;');
        LTitle := System.StrUtils.ReplaceStr(LTitle, '>', '&gt;');
        LTitle := System.StrUtils.ReplaceStr(LTitle, '"', '&quot;');
        LSB.AppendFormat('<th>%s</th>', [LTitle]);
      end;
      LSB.AppendLine('</tr></thead>');

      { 데이터 행 }
      LSB.AppendLine('<tbody>');
      for R := 0 to GetRowCount - 1 do
      begin
        if IsGrouped and IsGroupRow(R) then
          Continue;
        var LDataRow := MapRow(R);
        { 디테일 행·「새 항목」 행은 데이터가 없다 — 빈 행으로 내보내지 않는다. }
        if LDataRow < 0 then
        begin
          Continue;
        end;

        LSB.Append('<tr>');
        for I := 0 to FColumns.Count - 1 do
        begin
          if not IsColumnDisplayed(I) then
            Continue;
          var LText := CellTransferText(I, LDataRow);

          { HTML 이스케이프 — & 를 먼저 치환해야 이중 이스케이프 방지 }
          LText := System.StrUtils.ReplaceStr(LText, '&', '&amp;');
          LText := System.StrUtils.ReplaceStr(LText, '<', '&lt;');
          LText := System.StrUtils.ReplaceStr(LText, '>', '&gt;');
          LText := System.StrUtils.ReplaceStr(LText, '"', '&quot;');

          { 조건부 서식 스타일 }
          var LStyleAttr := '';
          if AApplyStyles then
          begin
            var LBg: TColor;
            var LFg: TColor;
            var LCellStyle: TFontStyles;
            if EvalCellStyle(I, LDataRow, LBg, LFg, LCellStyle) then
            begin
              var LSS := TStringBuilder.Create;
              try
                if LBg <> clDefault then
                begin
                  var LBgRGB := Vcl.Graphics.ColorToRGB(LBg);
                  LSS.AppendFormat('background-color:#%.2x%.2x%.2x;',
                    [GetRValue(LBgRGB), GetGValue(LBgRGB), GetBValue(LBgRGB)]);
                end;
                if LFg <> clDefault then
                begin
                  var LFgRGB := Vcl.Graphics.ColorToRGB(LFg);
                  LSS.AppendFormat('color:#%.2x%.2x%.2x;',
                    [GetRValue(LFgRGB), GetGValue(LFgRGB), GetBValue(LFgRGB)]);
                end;
                if fsBold in LCellStyle then
                  LSS.Append('font-weight:bold;');
                if fsItalic in LCellStyle then
                  LSS.Append('font-style:italic;');
                if LSS.Length > 0 then
                  LStyleAttr := Format(' style="%s"', [LSS.ToString]);
              finally
                LSS.Free;
              end;
            end;
          end;

          if LStyleAttr <> '' then
            LSB.AppendFormat('<td%s>%s</td>', [LStyleAttr, LText])
          else
            LSB.AppendFormat('<td>%s</td>', [LText]);
        end;
        LSB.AppendLine('</tr>');
      end;

      LSB.AppendLine('</tbody></table>');
      LSB.AppendLine('</body></html>');

      LSL.Text := LSB.ToString;
    finally
      LSB.Free;
    end;

    LSL.SaveToFile(AFileName, TEncoding.UTF8);
  finally
    LSL.Free;
  end;
end;

procedure TCustomGrid.ExportToXlsx(const AFileName: string; const ASheetName: string = 'Sheet1');
begin
  { FBExport 위임 — 시트생성·타입셀(왕복 숫자감지)·핸들수명은 xlsx 라이터가 처리 }
  var LOpts := TExportOptions.Default;
  LOpts.Xlsx.SheetName := ASheetName;
  TDataExport.ExportFile(BuildExportSource, 'xlsx', AFileName, LOpts);
end;

function TCustomGrid.ImportFromXlsx(const AFileName: string; ASheetIndex: Integer = 0;
  AFirstRowIsHeader: Boolean = True): Integer;
begin
  Result := 0;

  if FDataMode <> gdmInternal then
  begin
    Exit;
  end;

  var LData := TXlsxImport.ReadSheet(AFileName, ASheetIndex);
  if (LData.RowCount <= 0) or (LData.ColCount <= 0) then
  begin
    Exit;
  end;

  var LFirstData := 0;
  if AFirstRowIsHeader then
  begin
    LFirstData := 1;
  end;

  BeginUpdate;
  try
    { 주의: 정렬·필터·그룹을 <먼저> 푼다. 화면 순서와 데이터 순서가 어긋난 채로 채우면
      병합이 엉뚱한 자리에 생기고, 옛 필터가 새 데이터를 걸러 유령 행이 남는다. }
    ClearGrouping;
    ClearAllFilters;
    ClearSorting;

    Clear;
    FColumns.Clear;

    for var C := 0 to LData.ColCount - 1 do
    begin
      var LTitle := '';
      if AFirstRowIsHeader then
      begin
        LTitle := LData.Cell(0, C);
      end;

      { 제목 칸이 비어 있어도 열은 있어야 한다 — 엑셀식 이름으로 채운다. }
      if LTitle = '' then
      begin
        LTitle := ColumnLetter(C);
      end;

      FColumns.AddColumn(LTitle);
    end;

    for var R := LFirstData to LData.RowCount - 1 do
    begin
      var LRow := AddRow;
      for var C := 0 to LData.ColCount - 1 do
      begin
        SetCell(C, LRow, LData.Cell(R, C));
      end;

      Inc(Result);
    end;

    { 병합 — 머리글 행을 뺐으면 그만큼 위로 당긴다. 데이터 영역 밖은 버린다. }
    for var I := 0 to High(LData.Merges) do
    begin
      var LM := LData.Merges[I];
      var LTop := LM.Row - LFirstData;

      if (LTop < 0) or (LTop >= Result) or (LM.Col < 0) or (LM.Col >= LData.ColCount) then
      begin
        Continue;
      end;

      if (LM.RowSpan <= 1) and (LM.ColSpan <= 1) then
      begin
        Continue;
      end;

      MergeCells(LM.Col, LTop, LM.ColSpan, System.Math.Min(LM.RowSpan, Result - LTop));
    end;
  finally
    EndUpdate;
  end;
end;

procedure TCustomGrid.PrintPreview(const ATitle: string = '');
begin
  if GetRowCount = 0 then
  begin
    Exit;
  end;

  TPrintPreviewForm.Execute(Self as IPrintable, ATitle);
end;

function TCustomGrid.PreparePrint(const APage: TPrintPageInfo): Integer;
begin
  Result := 0;
  FPrintLayoutF := Default(TGridPrintLayoutF);
  FPrintTitle := APage.Title;

  { 보이는 컬럼 수집 }
  for var I := 0 to FColumns.Count - 1 do
  begin
    { 주의: 화면·복사·내보내기와 같은 판정(IsColumnDisplayed)을 쓴다 — Visible 만 보면 밴드 그리드에서 숨기거나 접은
      밴드의 열이 종이에만 나온다. }
    if IsColumnDisplayed(I) then
    begin
      SetLength(FPrintLayoutF.VisCols, Length(FPrintLayoutF.VisCols) + 1);
      FPrintLayoutF.VisCols[High(FPrintLayoutF.VisCols)] := I;
    end;
  end;

  if (Length(FPrintLayoutF.VisCols) = 0) or (GetRowCount = 0) then
  begin
    Exit;
  end;

  FPrintLayoutF.Content := APage.ContentRect;

  { 주의: 폰트를 대상 PPI 로 환산하지 않는다 — 캔버스가 DPI 를 알고 스스로 확대한다.
    화면과 같은 논리 크기를 그대로 쓰는 것이 이 경로의 요점이다.
    pt → 96DPI 논리 px 는 * 96/72. 행 높이는 글자 높이의 1.6배. }
  var LFontPx := Font.Size * 96 / 72;
  FPrintLayoutF.RowH := System.Math.Max(1, LFontPx * 1.6);
  FPrintLayoutF.HeaderH := FPrintLayoutF.RowH;
  FPrintLayoutF.FooterH := FPrintLayoutF.RowH;

  FPrintLayoutF.TitleH := 0;
  if FPrintTitle <> '' then
  begin
    FPrintLayoutF.TitleH := FPrintLayoutF.RowH * 1.5;
  end;

  var LDataH := FPrintLayoutF.Content.Height - FPrintLayoutF.TitleH -
    FPrintLayoutF.HeaderH - FPrintLayoutF.FooterH;
  FPrintLayoutF.RowsPerPage := System.Math.Max(1, Trunc(LDataH / FPrintLayoutF.RowH));

  { 컬럼 폭 — 화면 폭 비율대로 인쇄 폭에 배분한다. }
  var LTotalW := 0;
  for var I := 0 to High(FPrintLayoutF.VisCols) do
  begin
    Inc(LTotalW, FColumns[FPrintLayoutF.VisCols[I]].Width);
  end;

  SetLength(FPrintLayoutF.ColWidths, Length(FPrintLayoutF.VisCols));
  for var I := 0 to High(FPrintLayoutF.VisCols) do
  begin
    if LTotalW > 0 then
    begin
      FPrintLayoutF.ColWidths[I] := FPrintLayoutF.Content.Width *
        FColumns[FPrintLayoutF.VisCols[I]].Width / LTotalW;
    end
    else
    begin
      FPrintLayoutF.ColWidths[I] := FPrintLayoutF.Content.Width / Length(FPrintLayoutF.VisCols);
    end;
  end;

  FPrintLayoutF.TotalPages := System.Math.Max(1,
    (GetRowCount + FPrintLayoutF.RowsPerPage - 1) div FPrintLayoutF.RowsPerPage);
  Result := FPrintLayoutF.TotalPages;
end;

procedure TCustomGrid.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);

  { 셀 하나 — 테두리를 긋고, 글자는 칸 안으로 잘라서 정렬해 찍는다.
    TCanvasBase.DrawText 에는 사각형·생략부호가 없으므로 클립으로 넘침을 막는다. }
  procedure DrawCell(const ARect: TRectF; const AText: string; AAlign: TAlignment;
    const AFill: TColorArgb; AFilled: Boolean);
  begin
    if AFilled then
    begin
      ACanvas.FillRect(ARect, AFill);
    end;

    ACanvas.StrokeRect(ARect, TColorArgb.FromARGB($FF, $80, $80, $80), 1);

    if AText = '' then
    begin
      Exit;
    end;

    var LPad := 3.0;
    var LTextR := RectF(ARect.Left + LPad, ARect.Top, ARect.Right - LPad, ARect.Bottom);
    if LTextR.Right <= LTextR.Left then
    begin
      Exit;
    end;

    var LSize := ACanvas.MeasureText(AText);
    var LY := ARect.Top + (ARect.Height - LSize.cy) / 2;

    var LX := LTextR.Left;
    var LAlign := taLeftJustify;
    case AAlign of
      taRightJustify:
        begin
          LX := LTextR.Right;
          LAlign := taRightJustify;
        end;

      taCenter:
        begin
          LX := (LTextR.Left + LTextR.Right) / 2;
          LAlign := taCenter;
        end;
    end;

    ACanvas.PushClip(LTextR);
    try
      ACanvas.DrawText(AText, LX, LY, TColorArgb.FromARGB($FF, 0, 0, 0), LAlign);
    finally
      ACanvas.PopClip;
    end;
  end;

begin
  if Length(FPrintLayoutF.VisCols) = 0 then
  begin
    Exit;
  end;

  var LFontSize := Font.Size;
  var LY := FPrintLayoutF.Content.Top;

  { 제목 — 매 페이지 반복 }
  if FPrintTitle <> '' then
  begin
    ACanvas.SetFont(Font.Name, LFontSize * 1.2, True);
    var LSize := ACanvas.MeasureText(FPrintTitle);
    ACanvas.DrawText(FPrintTitle, FPrintLayoutF.Content.Left,
      LY + (FPrintLayoutF.TitleH - LSize.cy) / 2, TColorArgb.FromARGB($FF, 0, 0, 0));
    LY := LY + FPrintLayoutF.TitleH;
  end;

  { 컬럼 헤더 — 연회색 배경·굵게·매 페이지 반복 }
  ACanvas.SetFont(Font.Name, LFontSize, True);
  var LX := FPrintLayoutF.Content.Left;
  for var I := 0 to High(FPrintLayoutF.VisCols) do
  begin
    DrawCell(RectF(LX, LY, LX + FPrintLayoutF.ColWidths[I], LY + FPrintLayoutF.HeaderH),
      FColumns[FPrintLayoutF.VisCols[I]].Title, taLeftJustify,
      TColorArgb.FromARGB($FF, $D8, $D8, $D8), True);
    LX := LX + FPrintLayoutF.ColWidths[I];
  end;

  LY := LY + FPrintLayoutF.HeaderH;

  { 데이터 행 }
  ACanvas.SetFont(Font.Name, LFontSize, False);
  var LRowCount := GetRowCount;
  var LStart := (APage.PageIndex - 1) * FPrintLayoutF.RowsPerPage;
  var LEnd := System.Math.Min(LStart + FPrintLayoutF.RowsPerPage - 1, LRowCount - 1);

  for var R := LStart to LEnd do
  begin
    if IsGrouped and IsGroupRow(R) then
    begin
      Continue;
    end;

    { 새 항목 행은 데이터가 없다 — 종이에 빈 칸만 찍히면 오해를 부른다. }
    if IsNewItemRow(R) then
    begin
      Continue;
    end;

    var LDataRow := MapRow(R);
    { 디테일 행도 데이터 행이 없다 — 빈 칸만 찍지 않는다. }
    if LDataRow < 0 then
    begin
      Continue;
    end;

    LX := FPrintLayoutF.Content.Left;
    for var I := 0 to High(FPrintLayoutF.VisCols) do
    begin
      var LColumn := FColumns[FPrintLayoutF.VisCols[I]];

      { 화면에 보이는 글자를 그대로 찍는다 — 룩업 코드가 아니라 명칭이 나와야 한다. }
      var LText := FormatDisplayValue(GetCell(FPrintLayoutF.VisCols[I], LDataRow), LColumn, LDataRow);
      if LText = NullMarker then
      begin
        LText := '';
      end;

      DrawCell(RectF(LX, LY, LX + FPrintLayoutF.ColWidths[I], LY + FPrintLayoutF.RowH),
        LText, LColumn.Alignment, TColorArgb.FromARGB(0, 0, 0, 0), False);
      LX := LX + FPrintLayoutF.ColWidths[I];
    end;

    LY := LY + FPrintLayoutF.RowH;
  end;

  { 페이지 번호 — 하단 고정, 오른쪽 정렬 }
  var LPageText := Format('%d / %d', [APage.PageIndex, System.Math.Max(1, APage.PageCount)]);
  var LFooterSize := ACanvas.MeasureText(LPageText);
  ACanvas.DrawText(LPageText, FPrintLayoutF.Content.Right,
    FPrintLayoutF.Content.Bottom - FPrintLayoutF.FooterH +
      (FPrintLayoutF.FooterH - LFooterSize.cy) / 2,
    TColorArgb.FromARGB($FF, 0, 0, 0), taRightJustify);
end;

procedure TCustomGrid.Print(const ATitle: string = '');
begin
  if GetRowCount = 0 then
  begin
    Exit;
  end;

  var LOptions := TPrintOptions.Default;
  LOptions.Title := ATitle;
  TPrintJob.Print(Self, LOptions);
end;

procedure TCustomGrid.SelectAll;
var
  LRowCount: Integer;
begin
  LRowCount := GetRowCount;

  if FSelectionMode = smRow then
  begin
    FSelectedRows.Clear;
    for var I := 0 to LRowCount - 1 do
      FSelectedRows.Add(I);
  end
  else
  begin
    // 행이나 열이 없으면 고를 칸이 없다(Ctrl+A 와 같다).
    if (LRowCount > 0) and (FColumns.Count > 0) then
    begin
      FSelection.SelectRange(TGridRange.Create(0, 0, FColumns.Count - 1, LRowCount - 1));
    end
    else
    begin
      FSelection.Clear;
    end;
  end;

  Invalidate;

  DoSelectionChanged;
end;

procedure TCustomGrid.SetActualRowHeight(ARow, AValue: Integer);
begin
  if (FDataMode = gdmInternal) and (ARow >= 0) and (ARow < FRows.Count) then
  begin
    if AValue < 16 then
      AValue := 16;

    var LChanged := TRowData(FRows[ARow]).RowHeight <> AValue;
    TRowData(FRows[ARow]).RowHeight := AValue;

    if FUpdateCount = 0 then
    begin
      if HandleAllocated then
      begin
        UpdateMetrics;   { 보이는 행 수가 달라진다 }
      end;
      Invalidate;
    end;

    if LChanged then
    begin
      RowHeightWasSet(ARow);
    end;
  end;
end;

procedure TCustomGrid.SetAlternateEmptyRows(AValue: Boolean);
begin
  if FAlternateEmptyRows <> AValue then
  begin
    FAlternateEmptyRows := AValue;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetFooterHeight(AValue: Integer);
begin
  if AValue < 16 then
    AValue := 16;

  if FFooterHeight <> AValue then
  begin
    FFooterHeight := AValue;
    UpdateMetrics;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetHeaderHeight(AValue: Integer);
begin
  if AValue < 16 then
    AValue := 16;

  if FHeaderHeight <> AValue then
  begin
    FHeaderHeight := AValue;
    UpdateMetrics;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetCell(ACol, ARow: Integer; const AValue: string);
var
  LRow: TRowData;
begin
  { 값이 바뀌면 옛 값의 풍선은 틀린 말이다 }
  ShowCellHintAt(-1, -1, '');
  DataChanged;

  { 키로 기억하는 체크 열: 셀에 쓰지 않고 그 행의 키를 넣거나 뺀다. 가상 모드에서도 그리드가 쥔다
    (OnSetCellText 를 부르지 않는다). 고른 표시라 실행 취소에 남기지 않는다. }
  if FHasKeyedChecks then
  begin
    var LKeyCol: Integer;
    if KeyedCheckColumn(ACol, LKeyCol) then
    begin
      if FColumns[ACol].StoreKeyCheck(GetCell(LKeyCol, ARow), GridIsChecked(AValue)) and (FUpdateCount = 0) then
      begin
        Invalidate;
      end;

      Exit;
    end;
  end;

  if FDataMode = gdmVirtual then
  begin
    { ARow < 0 (MapRow=-1)이면 콜백에 음수 행을 넘기지 않는다(사용자 코드 음수 인덱스 방지). }
    if (ARow >= 0) and Assigned(FOnSetCellText) then
      FOnSetCellText(Self, ACol, ARow, AValue);
    Exit;
  end;

  if (ARow < 0) or (ARow >= FRows.Count) then
    Exit;

  LRow := TRowData(FRows[ARow]);

  if ACol >= Length(LRow.Cells) then
    SetLength(LRow.Cells, ACol + 1);

  if (ACol >= 0) and (ACol < Length(LRow.Cells)) then
  begin
    { 주의: 기록은 값을 바꾸기 <b>전</b>에 옛 값을 집어야 한다. }
    RecordUndo(ACol, ARow, LRow.Cells[ACol], AValue);

    var LOldValue := LRow.Cells[ACol];
    LRow.Cells[ACol] := AValue;

    { 주의: ARow 는 <b>데이터 행</b>이고 InvalidateRow 는 <b>화면 행</b>을 받는다. 정렬·필터·그룹 중에는 둘이 달라,
      그대로 넘기면 다른 줄이 다시 그려지고 바뀐 값은 다음 전체 그리기까지 옛 값으로 보인다. }
    { 주의: 그룹 중에는 값이 바뀌면 <b>소속과 소계</b>도 달라진다. 그룹 열의 값이면 그 행이 다른 그룹으로 가야 하고,
      다른 열이면 그룹 소계가 달라진다. 다시 짜지 않으면 머리글의 개수·합계가 옛 값으로 남고 행이 맞지 않는 그룹에
      머문다. 포커스는 고친 행을 따라간다. 묶음 중이면 EndUpdate 가 한 번 한다. }
    if IsGrouped and (LOldValue <> AValue) then
    begin
      if FUpdateCount > 0 then
      begin
        FSortPending := True;
      end
      else
      if FGroupColumns.Contains(ACol) then
      begin
        var LFocusData := MapRow(FRow);
        DoSort;

        if LFocusData >= 0 then
        begin
          for var V := 0 to GetRowCount - 1 do
          begin
            if MapRow(V) = LFocusData then
            begin
              FRow := V;
              Break;
            end;
          end;
        end;
      end
      else
      if FShowGroupSummaries then
      begin
        RebuildRows;
      end;
    end;

    if FUpdateCount = 0 then
    begin
      if (FSortKeys.Count > 0) or HasActiveFilters or IsGrouped or UseDisplayRows then
      begin
        Invalidate;
      end
      else
      begin
        InvalidateRow(ARow);
      end;
    end;
  end;
end;

procedure TCustomGrid.SetCol(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;
  if AValue >= FColumns.Count then
    AValue := FColumns.Count - 1;

  if FCol <> AValue then
  begin
    if FEditing then
    begin
      HideEditor(True);
      if FEditing then
      begin
        Exit;   { 검증 거부 — 편집기가 남아 있는 동안은 옮기지 않는다 }
      end;
    end;

    FCol := AValue;
    SyncSelectionToCurrent;

    // 옮겨 간 칸이 보이게 가로로 굴린다(키보드 이동과 같다).
    if (FSelectionMode <> smRow) and (FCol >= 0) and (FCol < FColumns.Count) and IsColumnDisplayed(FCol) then
    begin
      var LViewWidth := DataRight - IndicatorOffset;
      if ColLeft(FCol) < FScrollLeft then
      begin
        FScrollLeft := ColLeft(FCol);
        UpdateScrollBars;
      end
      else
      if ColLeft(FCol) + Sc96(FColumns[FCol].Width) > FScrollLeft + LViewWidth then
      begin
        FScrollLeft := ColLeft(FCol) + Sc96(FColumns[FCol].Width) - LViewWidth;
        UpdateScrollBars;
      end;
    end;

    Invalidate;
  end;
end;

procedure TCustomGrid.SetColumns(AValue: TGridColumns);
begin
  FColumns.Assign(AValue);
end;

procedure TCustomGrid.SetDataMode(AValue: TGridDataMode);
begin
  DataChanged;

  if FDataMode <> AValue then
  begin
    HideEditor(False);
    FDataMode := AValue;

    if FDataMode = gdmInternal then
    begin
      FVirtualRowCount := 0;
      FSortMap.Clear;
      while FSortMap.Count < FRows.Count do
        FSortMap.Add(FSortMap.Count);
    end;

    UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetDefaultRowHeight(AValue: Integer);
begin
  if AValue < 16 then
    AValue := 16;

  if FDefaultRowHeight <> AValue then
  begin
    FDefaultRowHeight := AValue;
    UpdateMetrics;
    Invalidate;
  end;
end;

procedure TCustomGrid.IndicatorChanged(Sender: TObject);
begin
  Invalidate;
end;

procedure TCustomGrid.SetBorderEdges(const AValue: TBorderEdges);
begin
  if FBorderEdges = AValue then
  begin
    Exit;
  end;

  FBorderEdges := AValue;
  Invalidate;
end;

procedure TCustomGrid.SetOptions(AValue: TGridOptions);
begin
  if FOptions <> AValue then
  begin
    FOptions := AValue;
    UpdateMetrics;
    { Handle 가 아직 없는 경우 (Parent 설정 전 생성자 단계 등) ClientWidth
      접근 시 'has no parent window' 발생 — 핸들 가용 시에만 갱신 }
    if HandleAllocated then
      UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetSelectionMode(AValue: TSelectionMode);
begin
  if FSelectionMode <> AValue then
  begin
    FSelectionMode := AValue;
    FSelectedRows.Clear;
    FSelection.Clear;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetShowFooter(AValue: Boolean);
begin
  if FShowFooter <> AValue then
  begin
    FShowFooter := AValue;
    UpdateMetrics;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetShowHeader(AValue: Boolean);
begin
  if FShowHeader <> AValue then
  begin
    FShowHeader := AValue;
    UpdateMetrics;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetRow(AValue: Integer);
var
  LRowCount: Integer;
begin
  LRowCount := GetRowCount;
  if AValue < 0 then
    AValue := 0;
  if AValue >= LRowCount then
    AValue := LRowCount - 1;
  if AValue < 0 then
    AValue := 0;

  if FRow <> AValue then
  begin
    if FEditing then
    begin
      HideEditor(True);
      if FEditing then
      begin
        Exit;   { 검증 거부 — 편집기가 남아 있는 동안은 옮기지 않는다 }
      end;
    end;

    var LOldRow := FRow;
    FRow := AValue;
    SyncSelectionToCurrent;

    if (FRow >= EffectiveFixedRows) and (FRow < FTopRow) then
      SetTopRow(FRow)
    else
    if FRow >= FTopRow + FVisibleRowCount then
      SetTopRow(FRow - FVisibleRowCount + 1)
    else
    begin
      { 스크롤 불필요 — 이전 행 + 새 행만 갱신 }
      InvalidateRow(LOldRow);
      InvalidateRow(FRow);
    end;
  end;
end;

procedure TCustomGrid.SetRowCount(AValue: Integer);
var
  LRow: TRowData;
begin
  DataChanged;

  if AValue < 0 then
    AValue := 0;

  { 편집 중 행 수 변경(특히 축소)은 FEditDataRow 를 범위 밖으로 만들 수 있다 —
    커밋 전에 편집을 먼저 종료한다(DeleteRow 와 동일 패턴, H1 계열).
    주의: 가상 모드에서 <b>행 수가 그대로면 닫지 않는다.</b> 데이터셋에 묶인 그리드는 데이터셋이 바뀔 때마다
      같은 행 수로 이 세터를 부르는데, 그 통지는 평범한 편집 도중에도 온다 — 그때마다 닫으면 치던 글자가
      사라진다. 행 수가 같으면 편집 중인 행은 그대로 있다. }
  if (FDataMode <> gdmVirtual) or (AValue <> FVirtualRowCount) then
  begin
    HideEditor(False);
  end;

  if FDataMode = gdmVirtual then
  begin
    { 주의: 행 수가 그대로이고 정렬·필터가 없으면 맵은 이미 0..N-1 이다 — 다시 채우지 않는다. 데이터셋에 묶인
      그리드는 통지마다 같은 행 수로 이리 오는데, 매번 다시 채우면 통지 하나에 행 수만큼 든다. }
    var LMapIntact := (AValue = FVirtualRowCount) and (FSortMap.Count = AValue) and
      (FSortKeys.Count = 0) and not HasActiveFilters;
    FVirtualRowCount := AValue;

    if not LMapIntact then
    begin
      FSortMap.Clear;
      FSortMap.Capacity := AValue;
      while FSortMap.Count < AValue do
        FSortMap.Add(FSortMap.Count);
    end;

    { 활성 필터 시 FFilteredMap 재구성(가상 모드도 동일 불변식). 배치 중엔 EndUpdate 가 재구성.
      주의: 이 시점의 표시 순서는 데이터 순서다 — 정렬이 걸려 있으면 <b>다시 건다</b>. 그러지 않으면
        머리글의 정렬 화살표는 그대로인데 행은 정렬되지 않은 채로 보인다. 필터를 다시 짜는 길은 끝에서
        정렬까지 하므로, 필터가 없을 때만 따로 건다. }
    if FUpdateCount = 0 then
    begin
      if HasActiveFilters then
        RebuildFilterMap
      else
      if FSortKeys.Count > 0 then
        DoSort;
    end
    else
    if FSortKeys.Count > 0 then
      FSortPending := True;

    if FUpdateCount = 0 then
    begin
      UpdateIndicatorOffset;
      { 표시 행 가상 모드: FDisplayRows.DataRow 재계산 — 누락 시 축소 후 DataRow 가 FVirtualRowCount 를
        넘어 GetCell→OnGetCellText 가 범위 밖 행으로 호출돼 EListError/AV(내부 분기와 동일 불변식). }
      if UseDisplayRows then
        RebuildRows;
      UpdateScrollBars;
      Invalidate;
    end;
  end
  else
  begin
    while FRows.Count < AValue do
    begin
      LRow := TRowData.Create;
      SetLength(LRow.Cells, FColumns.Count);
      FRows.Add(LRow);
      FSortMap.Add(FRows.Count - 1);
    end;

    if FRows.Count > AValue then
    begin
      { 주의: 지울 행을 표시 순서 목록에서 <b>하나씩 찾아 빼면</b> 행마다 목록 전체를 훑는다(지울 행 수 × 전체 행 수).
        한 번 훑으면서 남을 행만 앞으로 당긴다 — 남는 행들의 표시 순서는 그대로다. }
      var LKept := 0;
      for var LSi := 0 to FSortMap.Count - 1 do
      begin
        if FSortMap[LSi] < AValue then
        begin
          FSortMap[LKept] := FSortMap[LSi];
          Inc(LKept);
        end;
      end;
      FSortMap.Count := LKept;

      { 주의: 기록 없이 행을 잘라 낸다 — 쌓여 있던 실행 취소가 없어진 행을 가리킬 수 있어 비운다. }
      if FRows.Count > AValue then
      begin
        FUndo.Clear;
      end;

      while FRows.Count > AValue do
      begin
        FRows.Delete(FRows.Count - 1);
      end;
    end;

    { 제거된 행의 변경추적 항목 정리 — 미정리 시 GetAllChanges/GetDeletedRows 가 더 이상 없는 행의
      변경을 반환해 앱이 유령 행을 저장한다. }
    if FChangeTracker <> nil then
      FChangeTracker.DropRowsFrom(AValue);

    { 제거된 행을 참조하는 머지 정리 — 앵커가 잘리면 삭제, 스팬만 넘치면 축소(잔존 dead-row 머지 오render 방지). }
    for var LMi := FMerges.Count - 1 downto 0 do
    begin
      var LM := FMerges[LMi];
      if LM.Row >= AValue then
        FMerges.Delete(LMi)
      else
      if LM.Row + LM.RowSpan > AValue then
      begin
        LM.RowSpan := AValue - LM.Row;
        if LM.RowSpan < 1 then
          FMerges.Delete(LMi)
        else
          FMerges[LMi] := LM;
      end;
    end;

    { 축소로 사라진 행의 유령 선택/커서를 정리한다(범위 밖 선택 잔존 방지). }
    for var LSel := FSelectedRows.Count - 1 downto 0 do
      if FSelectedRows[LSel] >= AValue then
        FSelectedRows.Delete(LSel);
    FSelection.Clear;   { 뷰키 셀선택은 축소 후 오행을 가리킬 수 있어 정리(M3 계열) }
    if FRow >= AValue then
      FRow := AValue - 1;
    if FRow < 0 then
      FRow := 0;

    { 활성 필터 시 FFilteredMap 재구성 — AddRow/InsertRow/DeleteRow 와 동일 불변식(안 하면
      GetRowCount 과다·MapRow 오행으로 유령/빈 행). 배치 중엔 EndUpdate 가 재구성. }
    if HasActiveFilters and (FUpdateCount = 0) then
      RebuildFilterMap;

    if FUpdateCount = 0 then
    begin
      UpdateIndicatorOffset;
      if UseDisplayRows then
        RebuildRows;
      UpdateScrollBars;
      Invalidate;
    end;
  end;
end;

function TCustomGrid.GetColors: TGridColors;
begin
  { 값 복사로 돌려준다 — 필드를 노출하면 Grid.Colors.X := v 가 컴파일되고, 그 대입은
    SetColors 를 거치지 않아 다음 테마 변경 때 사라진다. }
  Result := FColors;
end;

procedure TCustomGrid.SetColors(const AValue: TGridColors);
begin
  { 대입값 중 '현재 테마가 계산해 준 값과 다른' 멤버만 앱이 일부러 바꾼 것으로 본다.
    이렇게 해야 흔한 관용구
      LC := Grid.Colors; LC.Background := clWhite; Grid.Colors := LC;
    에서 Background 하나만 고정되고 나머지 21개는 테마를 계속 따라간다. 대입값 전체를
    오버라이드로 잡으면 이 관용구가 그리드를 테마에서 통째로 떼어 놓는다. }
  for var I := 0 to GRID_COLOR_COUNT - 1 do
  begin
    if PGridColorArray(@AValue)^[I] <> PGridColorArray(@FThemeColors)^[I] then
    begin
      FHasColorOverride[I] := True;
      PGridColorArray(@FColorOverrides)^[I] := PGridColorArray(@AValue)^[I];
    end;
  end;

  FColors := AValue;
  Invalidate;
end;

procedure TCustomGrid.SetTheme(AValue: TGridTheme);
begin
  if FTheme <> AValue then
  begin
    FTheme := AValue;
    InitThemeColors(AValue);
    DoThemeChanged;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetTopRow(AValue: Integer);
var
  LMax, LRowCount, LY, LAvailH: Integer;
begin
  { 스크롤하면 풍선이 가리키던 칸이 그 자리에 없다 }
  if AValue <> FTopRow then
  begin
    ShowCellHintAt(-1, -1, '');
  end;

  LRowCount := GetRowCount;

  { 고정 행 아래로는 내려가지 않는다 — 고정 행은 스크롤 영역에 두 번 그려질 수 없다. }
  var LFixed := EffectiveFixedRows;

  { 가변 높이 기반 최대값 계산 }
  LMax := LRowCount - 1;
  LAvailH := DataBottom - ContentTop;
  LY := 0;
  for var I := LRowCount - 1 downto LFixed do
  begin
    LY := LY + GetActualRowHeight(I);
    if LY > LAvailH then
    begin
      LMax := I + 1;
      Break;
    end;

    if I = LFixed then
      LMax := LFixed;
  end;

  if LMax < LFixed then
    LMax := LFixed;

  if AValue < LFixed then
    AValue := LFixed;
  if AValue > LMax then
    AValue := LMax;

  if FTopRow <> AValue then
  begin
    FTopRow := AValue;
    UpdateScrollBars;
    Invalidate;

    if not (csDestroying in ComponentState) then
    begin
      TopRowChanged;
    end;

    { 스크롤이 끝 근처에 도달하면 이벤트 발생 (재진입 방지) }
    if Assigned(FOnScrollEnd) and not FScrollEndFiring
       and not (csDestroying in ComponentState)
       and (FTopRow + FVisibleRowCount >= LRowCount - 5) then
    begin
      FScrollEndFiring := True;
      try
        FOnScrollEnd(Self);
      finally
        FScrollEndFiring := False;
      end;
    end;
  end;
end;

procedure TCustomGrid.TopRowChanged;
begin
  { 재정의하는 쪽의 자리 }
end;

procedure TCustomGrid.PickImageFile;
begin
  var LDataRow := MapRow(FRow);
  if LDataRow < 0 then
  begin
    Exit;
  end;

  var LCurrent := GetCell(FCol, LDataRow);

  var LDlg := TOpenDialog.Create(nil);
  try
    LDlg.Filter := SRes(@SGridImageFilter);
    LDlg.Options := LDlg.Options + [ofFileMustExist, ofPathMustExist];
    LDlg.FileName := LCurrent;

    if not LDlg.Execute(Handle) then
    begin
      Exit;
    end;

    if LDlg.FileName = LCurrent then
    begin
      Exit;
    end;

    if FChangeTracker <> nil then
    begin
      FChangeTracker.TrackCellChange(FCol, LDataRow, LCurrent, LDlg.FileName);
    end;

    BeginUndoBatch;
    try
      SetCell(FCol, LDataRow, LDlg.FileName);
      DoEditCommitted(FCol, LDataRow, LCurrent, LDlg.FileName);
    finally
      EndUndoBatch;
    end;
  finally
    LDlg.Free;
  end;

  Invalidate;
end;

procedure TCustomGrid.ShowEditor;
var
  LRect: TRect;
  LDataRow: Integer;
  LHandled: Boolean;
  LEditorKind: TEditorKind;
  LEditorText: string;
begin
  if FEditing then
    Exit;

  if not CanEdit then
    Exit;

  if (FCol < 0) or (FCol >= FColumns.Count) then
    Exit;

  if (FRow < 0) or (FRow >= GetRowCount) then
    Exit;

  { 주의: 처음 그려지기 전에 편집을 열면(만들자마자, OnShow 에서) 첫 그리기가 부르는 Resize 가 편집을 끝낸다 —
    치던 값이 그대로 들어가고 나머지 글자는 다음 편집으로 간다. 그 Resize 를 편집을 열기 전에 마친다. }
  if Assigned(Parent) then
    EnsureWindowCreated;

  { 주의: 새 항목 행에서 편집을 시작하면 그 자리에 실제 행을 만든다 — 빈 줄은 자동으로 한 칸
    아래로 내려간다(GetRowCount 가 +1 이므로 FRow 는 그대로 새 데이터 행을 가리킨다).
    AddRow 가 실패하면(가상 모드 등) 편집을 열지 않는다. }
  if IsNewItemRow(FRow) then
  begin
    { 주의: 필터가 걸려 있으면 새 항목 행에서 입력을 받지 않는다. 방금 만든 빈 행은 필터에 걸러져 화면에서 사라지고,
      친 값은 갈 곳이 없어 버려지며, 시도할 때마다 숨은 빈 행이 하나씩 쌓인다(필터를 풀면 나타난다). }
    if HasActiveFilters then
    begin
      Exit;
    end;

    { 주의: 편집기가 열리지 않을 칸에서는 행을 만들지 않는다. 값을 직접 받지 않는 칸(진행 막대·단추)에서 키를
      누르거나 두 번 누를 때마다 빈 행이 하나씩 쌓인다. }
    if GetEffectiveEditorKind(FCol) in [ekProgress, ekButton] then
    begin
      Exit;
    end;

    { 변경을 추적하는 중이면 「새로 넣은 행」으로 표시되게 만든다 — 그냥 더하면 저장할 때 INSERT 가 빠진다. }
    var LNewDataRow := AddEditableRow;
    if LNewDataRow < 0 then
    begin
      Exit;
    end;

    UpdateMetrics;

    { 새 행이 화면의 어디에 놓였는지 찾아 선택을 맞춘다 — 정렬 중에는 맨 아래가 아닐 수 있다. }
    if MapRow(FRow) <> LNewDataRow then
    begin
      for var I := 0 to GetRowCount - 1 do
      begin
        if MapRow(I) = LNewDataRow then
        begin
          FRow := I;

          Break;
        end;
      end;
    end;
  end;

  { OnEdit 이벤트: 사용자가 처리한 경우 기본 동작 생략 }
  if Assigned(FOnEdit) then
  begin
    LHandled := False;
    FOnEdit(Self, FCol, MapRow(FRow), LHandled);
    if LHandled then
      Exit;
  end;

  LEditorKind := GetEffectiveEditorKind(FCol);

  { 체크박스: 에디터 대신 즉시 토글 }
  if LEditorKind = ekCheckBox then
  begin
    if FAutoEditPending then
    begin
      var LMousePt := ScreenToClient(Mouse.CursorPos);
      var LCellR := CellRect(FCol, FRow);
      if PtInRect(LCellR, LMousePt) then
      begin
        ToggleBoolean;
      end;
    end
    else
    begin
      ToggleBoolean;
    end;

    Exit;
  end;

  { 이미지: 에디터 대신 파일 선택 — 셀 값이 파일 경로다(체크박스와 같은 "즉시 동작" 갈래).
    앱이 자체 선택 UI 를 쓰려면 위쪽 OnEdit 에서 Handled 로 가로채면 된다. }
  if LEditorKind = ekImage then
  begin
    PickImageFile;

    Exit;
  end;

  { 편집기 결정 — 컬럼에 EditorName 이 있으면 등록소의 사용자 편집기가, 없으면 기본 10종이 온다. }
  var LEditor := ResolveInplaceEditor(FCol);

  { 읽기전용 종류: 에디터 없음 }
  if LEditor = nil then
  begin
    Exit;
  end;

  LRect := CellRect(FCol, FRow);

  { 가시 영역 밖이면 진입 안 함 }
  if (LRect.Right <= 0) or (LRect.Left >= ClientWidth) then
  begin
    Exit;
  end;

  if LRect.Left < 0 then
  begin
    LRect.Left := 0;
  end;

  LDataRow := MapRow(FRow);

  FEditing := True;
  Inc(FEditSession);
  FEditCol := FCol;
  FEditRow := FRow;
  FEditDataRow := LDataRow;   { 편집 대상 데이터 행을 고정 — 커밋 시 라이브 매핑 재조회로 오행에 쓰지 않게 }

  LEditorText := GetCell(FCol, LDataRow);
  if LEditorText = NullMarker then
  begin
    LEditorText := '';
  end;

  { 빈 셀을 편집하러 들어오는 길에서는 표시 변환을 거치지 않으므로 여기서도 확인한다. }
  EnsureLookupLoaded(FColumns[FCol]);

  { 룩업 컬럼은 저장값(코드)이 아니라 표시값(명칭)으로 편집한다 — 목록에도 명칭이 뜨므로
    코드를 그대로 넣으면 아무 항목과도 맞지 않는다. }
  if FColumns[FCol].LookupList.Count > 0 then
  begin
    LEditorText := FormatDisplayValue(LEditorText, FColumns[FCol]);
  end;

  FActiveEditor := LEditor;
  FActiveEditor.Activate(LRect, EditContext(FCol), LEditorText);

  var LInitialAccepted := False;
  FEditInitialValue := FActiveEditor.GetValue(LInitialAccepted);
  FEditInitialKnown := True;

  { 편집기의 Tab 은 언제나 그리드가 다룬다(EditorKeyDown). 폼에 맡기면 Shift+Tab 이 앞 칸이 아니라 편집기를 담은 이
    그리드로 가서, 나가려면 두 번 눌러야 한다. }
  var LEditorObject := FActiveEditor as TObject;
  if LEditorObject is TCustomEdit then
  begin
    TCustomEdit(LEditorObject).SpecialKeys := TCustomEdit(LEditorObject).SpecialKeys + [eskTab];
  end;

  { 주의: 콤보는 여기서 목록을 펼치고, 그것은 <b>고르거나 닫을 때까지 돌아오지 않는</b> 모달 루프다. 처음 값은 그
    전에 읽어 두어야 한다 — 뒤에 읽으면 고른 값이 「처음 값」이 되어 손대지 않은 편집으로 버려진다.
    돌아왔을 때는 이 편집이 끝났거나 새 편집이 시작됐을 수 있으므로 아래에서 편집 상태를 더 만지지 않는다. }
  if not (FEditStartedByTyping and (LEditorObject is TGridComboInplaceEdit)) then
  begin
    LEditor.PostActivate;
  end;
end;

function TCustomGrid.TotalColumnsWidth: Integer;
var
  LAutoCol: Integer;
  LFixedW, LAvailW: Integer;
begin
  LAutoCol := -1;
  LFixedW := 0;
  for var I := 0 to FColumns.Count - 1 do
  begin
    { 주의: 배치와 같은 판정이다 — 파생 그리드가 접거나 숨긴 열(밴드)은 폭을 차지하지 않는다. 그것까지 세면
      가로 스크롤이 빈 자리까지 굴러간다. }
    if not IsColumnDisplayed(I) then
      Continue;
    if FColumns[I].AutoWidth then
      LAutoCol := I
    else
      Inc(LFixedW, Sc96(FColumns[I].Width));
  end;

  if LAutoCol >= 0 then
  begin
    { 주의: <see cref="DataRight"/> 를 쓴다 — <c>sbsOverlay</c>·<c>blsNone</c> 에서는
      스크롤바가 자리를 차지하지 않는다. AutoWidth 쪽만 고치고 여기를 두면 총폭이
      스크롤바 폭만큼 작게 나와, 그 값을 쓰는 <b>가로 스크롤 한계</b>가 어긋난다.
      「같은 것을 두 곳에서 셈하면 갈라진다」의 나머지 한 곳이 여기였다. }
    LAvailW := DataRight - IndicatorOffset;
    var LAutoW := LAvailW - LFixedW;
    if LAutoW < Sc96(FColumns[LAutoCol].Width) then
      LAutoW := Sc96(FColumns[LAutoCol].Width);
    Result := LFixedW + LAutoW;
  end
  else
  begin
    Result := 0;
    for var I := 0 to FColumns.Count - 1 do
    begin
      if IsColumnDisplayed(I) then
        Inc(Result, Sc96(FColumns[I].Width));
    end;
  end;
end;

procedure TCustomGrid.UpdateIndicatorOffset;
var
  LMaxRow, LNeeded: Integer;
begin
  if not (goIndicator in FOptions) or (FIndicator.Mode <> imRowNumber) then
    Exit;

  LMaxRow := GetRowCount;
  if LMaxRow = 0 then
    LMaxRow := 1;

  LNeeded := MulDiv(MeasureTextWidth(IntToStr(LMaxRow)) + Sc96(12), 96, FCurrentPPI);
  if LNeeded < 40 then
    LNeeded := 40;

  if FIndicator.Width <> LNeeded then
  begin
    FIndicator.Width := LNeeded;
    Invalidate;
  end;
end;

procedure TCustomGrid.UpdateMetrics;
var
  LY, LRowCount: Integer;
begin
  FVisibleRowCount := 0;
  LRowCount := GetRowCount;
  LY := ContentTop;
  for var I := FirstScrollRow to LRowCount - 1 do
  begin
    var LNextY := LY + GetActualRowHeight(I);
    if LNextY > DataBottom then
      Break;

    LY := LNextY;
    Inc(FVisibleRowCount);
  end;
end;

procedure TCustomGrid.UpdateScrollBars;
var
  LTotalW, LVisibleW: Integer;
begin
  { Parent 미설정 / 핸들 미생성 시 ClientWidth 접근하면 EInvalidOperation }
  if not HandleAllocated then
  begin
    if FUpdateCount = 0 then
    begin
      LayoutMayHaveChanged;
    end;
    Exit;
  end;

  { 주의: 행 수가 줄면 맨 위 행·선택 행이 없는 행을 가리킬 수 있다(다시 조회, 많은 행 삭제, 트리 모두 접기).
    그대로면 그리기가 한 줄도 그리지 않아 휠을 굴릴 때까지 빈 화면이다. 행 수가 바뀌는 길은 전부 여기를 지나므로
    여기서 한 번 맞춘다. }
  var LRowTotal := GetRowCount;
  if (LRowTotal > 0) and (FTopRow >= LRowTotal) then
  begin
    FTopRow := Max(EffectiveFixedRows, LRowTotal - Max(1, FVisibleRowCount));
  end;

  if FRow >= Max(1, LRowTotal) then
  begin
    FRow := Max(0, LRowTotal - 1);
  end;

  { 주의: 자동 폭은 DataRight 에서 나오고, 그것은 세로 막대가 필요한지(보이는 행 수)를 본다. 행을 더하는 길은 보이는
    행 수를 다시 세지 않고 여기로 오므로 먼저 센다 — 옛 수로 재면 막대가 있는 줄 알고 좁힌 폭이 그대로 남는다. }
  UpdateMetrics;

  { AutoWidth 컬럼 폭 갱신 }
  for var I := 0 to FColumns.Count - 1 do
  begin
    if FColumns[I].Visible and FColumns[I].AutoWidth then
    begin
      var LFixedW := 0;
      for var J := 0 to FColumns.Count - 1 do
      begin
        if FColumns[J].Visible and not FColumns[J].AutoWidth then
          Inc(LFixedW, Sc96(FColumns[J].Width));
      end;

      { 주의: <b>DataRight 를 쓴다.</b> <c>ClientWidth - VScrollW</c> 를 직접 셈하면 안 된다 —
        <see cref="DataRight"/> 는 <c>blsNone</c>·<c>sbsOverlay</c>·자리를 안 쓰는 <c>sbsAuto</c> 를
        제대로 가려낸다. 두 계산이 어긋나면 <b>오버레이 스크롤바에서도 오른쪽에 빈 띠</b>가 남는다.
        주의: 같은 것을 두 곳에서 셈하면 언젠가 반드시 갈라진다 — 근거를 하나로 모은다. }
      var LAvailW := DataRight - IndicatorOffset;
      var LAutoW := LAvailW - LFixedW;
      if LAutoW < Sc96(FColumns[I].MinWidth) then
        LAutoW := Sc96(FColumns[I].MinWidth);
      { 주의: 세터를 거치지 않고 필드에 쓴다(세터는 Changed 로 이 함수를 다시 부른다). 그래서 슬롯 캐시는
        여기서 직접 버린다 — 안 버리면 그리기와 히트 테스트가 옛 폭으로 돈다. }
      var LNewWidth := MulDiv(LAutoW, 96, FCurrentPPI);
      if FColumns[I].FWidth <> LNewWidth then
      begin
        FColumns[I].FWidth := LNewWidth;
        InvalidateCellSlots;
      end;
      Break;
    end;
  end;

  { 수평 스크롤 위치 보정 }
  LTotalW := TotalColumnsWidth;
  LVisibleW := DataRight - IndicatorOffset;
  if FScrollLeft > LTotalW - LVisibleW then
    FScrollLeft := Max(0, LTotalW - LVisibleW);

  if FUpdateCount = 0 then
  begin
    LayoutMayHaveChanged;
  end;
end;

procedure TCustomGrid.IncrementalSearchChar(AChar: Char);
const
  { 이 시간(ms) 이 지나면 모아 둔 글자를 버린다 — 윈도우 목록·탐색기의 관용값. }
  INCSEARCH_RESET_MS = 1000;
begin
  var LRowCount := GetRowCount;
  if (LRowCount = 0) or (FCol < 0) or (FCol >= FColumns.Count) then
  begin
    Exit;
  end;

  var LNow := Winapi.Windows.GetTickCount;
  if (FIncSearch <> '') and (LNow - FIncSearchTick > INCSEARCH_RESET_MS) then
  begin
    FIncSearch := '';
  end;

  FIncSearchTick := LNow;

  var LPrefix := FIncSearch + AChar;
  var LStart := FRow;

  { 주의: 같은 글자를 거듭 누르면 다음 후보로 넘어간다 — 그러지 않으면 첫 후보에 갇혀
    나머지에 닿을 방법이 없다. 글자가 늘어나는 경우에는 현재 행부터 다시 본다. }
  if (Length(FIncSearch) = 1) and SameText(FIncSearch, string(AChar)) then
  begin
    LPrefix := string(AChar);
    LStart := FRow + 1;
  end;

  var LFound := -1;
  for var I := 0 to LRowCount - 1 do
  begin
    var LRow := (LStart + I) mod LRowCount;
    var LDataRow := MapRow(LRow);
    if LDataRow < 0 then
    begin
      Continue;   { 그룹 머리글 등 데이터 행이 아닌 줄은 건너뛴다. }
    end;

    var LText := FormatDisplayValue(GetCell(FCol, LDataRow), FColumns[FCol], LDataRow);
    if SameText(Copy(LText, 1, Length(LPrefix)), LPrefix) then
    begin
      LFound := LRow;

      Break;
    end;
  end;

  { 맞는 행이 없으면 버퍼를 늘리지 않는다 — 오타 한 글자로 이후 타이핑이 전부 빗나가지 않게. }
  if LFound < 0 then
  begin
    Exit;
  end;

  FIncSearch := LPrefix;
  Row := LFound;
end;

procedure TCustomGrid.WMChar(var Message: TWMChar);
var
  LCh: Char;
begin
  LCh := Char(Message.CharCode);

  if FLoading then
  begin
    Exit;
  end;

  { 주의: 체크 칸은 스페이스로 바꾼다 — 마우스와 같은 관문(CanToggleCheck)을 지난다. 편집 경로(CanEdit)로 보내면
    조회 전용 그리드에 열어 둔 체크(cmAlways)가 키보드로는 바뀌지 않는다. 다른 글자는 체크를 뒤집지 않는다. }
  if (not FEditing) and (FCol >= 0) and (FCol < FColumns.Count) and
     (GetEffectiveEditorKind(FCol) = ekCheckBox) then
  begin
    if LCh = ' ' then
    begin
      if CanToggleCheck(FCol, FRow) then
      begin
        ToggleBoolean;
        Invalidate;
      end;

      Exit;
    end;

    if not (goIncrementalSearch in FOptions) then
    begin
      Exit;
    end;
  end;

  { 다른 열에 있어도 Space 로 그 행을 고르는 체크 열(TGridColumn.CheckOnSpace) — 앞의 것이 받는다. }
  if (LCh = ' ') and not FEditing then
  begin
    for var I := 0 to FColumns.Count - 1 do
    begin
      if FColumns[I].CheckOnSpace and (GetEffectiveEditorKind(I) = ekCheckBox) then
      begin
        if ToggleCheckAt(I, FRow) then
        begin
          Invalidate;
        end;

        Exit;
      end;
    end;
  end;

  { 증분 검색이 켜져 있으면 타이핑은 <b>행 이동</b>이다 — 편집 시작보다 먼저 본다. }
  if (goIncrementalSearch in FOptions) and not FEditing and (LCh >= #32) then
  begin
    IncrementalSearchChar(LCh);

    Exit;
  end;

  if not FEditing and CanEdit and (LCh >= #32) then
  begin
    { 앱의 OnKeyPress 가 먼저 본다(델파이와 같다): 막으면 편집을 열지 않고, 바꾸면 바꾼 글자로 시작한다 }
    KeyPress(LCh);
    if (LCh = #0) or FreedInEvent or FEditing or not Focused then
    begin
      Exit;
    end;

    Message.CharCode := Ord(LCh);
    FEditStartedByTyping := True;
    try
      ShowEditor;
    finally
      FEditStartedByTyping := False;
    end;

    { 첫 입력 문자로 기존 값을 대체하도록 지우고 그대로 전달. 고르기 전용 콤보는 그 글자로 시작하는 항목을 고르므로
      지금 값을 지우지 않는다. }
    if FEditing and (FActiveEditor <> nil) and
       (GetEffectiveEditorKind(FEditCol) in [ekText, ekSpin, ekCombo, ekDropDown]) and
       ((FActiveEditor as TObject) is TCustomEdit) then
    begin
      var LActiveCtrl := FActiveEditor as TCustomEdit;
      if GetEffectiveEditorKind(FEditCol) <> ekDropDown then
      begin
        LActiveCtrl.Text := '';
        LActiveCtrl.SelStart := 0;
      end;

      FToldChar := LCh;
      PostMessage(LActiveCtrl.Handle, WM_CHAR, Message.CharCode, Message.KeyData);
    end;
  end
  else
    inherited;
end;

procedure TCustomGrid.WMGetDlgCode(var Message: TWMGetDlgCode);
begin
  inherited;
  Message.Result := Message.Result or DLGC_WANTARROWS or DLGC_WANTCHARS or DLGC_WANTALLKEYS;
  if not FTabNavigatesOut then
    Message.Result := Message.Result or DLGC_WANTTAB;
end;

function TCustomGrid.EditorHolds(AControl: Vcl.Base.Controls.TControl): Boolean;
begin
  var LEditor := FActiveEditor as TObject;
  Result := FEditing and (LEditor is Vcl.Base.Controls.TControl) and
    Vcl.Base.Controls.TControl(LEditor).HoldsControl(AControl);
end;

function TCustomGrid.FinishEditor: Boolean;
begin
  var LEditor := FActiveEditor as TObject;
  Result := not (LEditor is Vcl.Base.Controls.TControl) or Vcl.Base.Controls.TControl(LEditor).FinishEdit;
end;

function TCustomGrid.TakesChildKey(AFrom: Vcl.Base.Controls.TControl; AKey: Word; AShift: TShiftState): Boolean;
begin
  Result := False;
  if EditorHasPopup or not EditorHolds(AFrom) then
  begin
    Exit;
  end;

  var LKey := AKey;
  EditorKeyDown(AFrom, LKey, AShift);
  Result := LKey = 0;
end;

function TCustomGrid.InputUnread(out AReason: string): Boolean;
begin
  { 치던 셀을 먼저 확정해 본다. 거부된 셀도 다시 본다 — 그 사이에 고쳤을 수 있다 }
  if FEditing and not EditorHasPopup then
  begin
    try
      FinishEdit;
    except
      { 셀에 들어가지 않으면(필드의 OnValidate) 편집기가 까닭과 함께 남는다 }
      if not FEditing or (FEditErrorText = '') then
      begin
        raise;
      end;
    end;
  end;

  Result := FEditing and not EditorHasPopup;
  AReason := '';
  if Result then
  begin
    AReason := if FEditErrorText <> '' then FEditErrorText else SLangDef('grid.edit.invalid', '값이 올바르지 않습니다');
  end;
end;

function TCustomGrid.TellWayBack(const AHint: string): Boolean;
begin
  Result := FEditing and (FEditErrorText <> '');
  if Result then
  begin
    FEditErrorHint := AHint;
    Invalidate;
  end;
end;

function TCustomGrid.HoldsTyped: Boolean;
begin
  Result := FEditing and not (csDestroying in ComponentState);
end;

function TCustomGrid.EditorChanged: Boolean;
begin
  Result := FEditing and Assigned(FActiveEditor);
  if Result then
  begin
    var LAccepted := True;
    var LText := FActiveEditor.GetValue(LAccepted);
    Result := not LAccepted or not FEditInitialKnown or (LText <> FEditInitialValue);
  end;
end;

procedure TCustomGrid.RecordCancelled;
begin
  if HoldsTyped and not EditorHasPopup then
  begin
    HideEditor(False);
  end;
end;

procedure TCustomGrid.KeepBackTyped(AOn: Boolean);
begin
  FTypedKeptBack := AOn;
end;

procedure TCustomGrid.DropTyped;
begin
  if HoldsTyped then
  begin
    HideEditor(False);
  end;
end;

function TCustomGrid.FinishEdit: Boolean;
begin
  if FEditing and not EditorHasPopup then
  begin
    if not FinishEditor then
    begin
      Exit(False);
    end;

    var LStays := Vcl.Base.Controls.FinishingInPlace;
    FEditorStays := LStays;
    HideEditor(True);
    { 검증이 거부하면 편집기가 남는다 }
    if FEditing and (not LStays or (FEditErrorText <> '')) then
    begin
      Exit(False);
    end;
  end;

  Result := inherited FinishEdit;
end;

function TCustomGrid.WantKeys: TWantKeys;
begin
  Result := inherited WantKeys;
  if not FShowFindPanel then
  begin
    Exclude(Result, wkEscape);
  end;
end;

procedure TCustomGrid.WMGridShowEditor(var Message: TMessage);
begin
  if not FEditing and CanEdit then
    ShowEditor;
end;

procedure TCustomGrid.WMTimer(var Message: TWMTimer);
begin
  if Message.TimerID = AutoScrollTimerId then
  begin
    if not (FCellDragging or FFillDragging) then
    begin
      StopAutoScrollTimer;
      Exit;
    end;

    var LRowCount := GetRowCount;
    var LScrolled := False;

    { 수직 스크롤 }
    if FLastDragY < ContentTop then
    begin
      { 위로 스크롤 }
      if FTopRow > 0 then
      begin
        SetTopRow(FTopRow - 1);
        LScrolled := True;
      end;
    end
    else
    if FLastDragY >= DataBottom then
    begin
      { 아래로 스크롤 }
      if FTopRow + FVisibleRowCount < LRowCount then
      begin
        SetTopRow(FTopRow + 1);
        LScrolled := True;
      end;
    end;

    { 수평 스크롤 }
    var LDataLeft := IndicatorOffset;
    var LDataW := DataRight - LDataLeft;
    var LTotalW := TotalColumnsWidth;
    var LMaxScroll := Max(0, LTotalW - LDataW);

    if FLastDragX < LDataLeft then
    begin
      if FScrollLeft > 0 then
      begin
        FScrollLeft := Max(0, FScrollLeft - 40);
        LScrolled := True;
      end;
    end
    else
    if FLastDragX >= DataRight then
    begin
      if FScrollLeft < LMaxScroll then
      begin
        FScrollLeft := Min(LMaxScroll, FScrollLeft + 40);
        LScrolled := True;
      end;
    end;

    if LScrolled then
    begin
      UpdateActiveDragTarget;
    end;
  end
  else
  if Message.TimerID = LoadingTimerId then
  begin
    if not FLoading then
    begin
      StopLoadingTimer;

      Exit;
    end;

    FLoadingAngle := (FLoadingAngle + 30) mod 360;

    { 회전 표시 자리만 다시 그린다 — 전체를 다시 그리면 큰 그리드에서 70ms 마다 전부 칠한다. }
    if not FLoadingSpinnerRect.IsEmpty then
    begin
      Invalidate;  { the control's own: Handle is a message-only window (windowless SC), InvalidateRect on it paints nothing }
    end;
  end
  else
    inherited;
end;

procedure TCustomGrid.WMDestroy(var Message: TWMDestroy);
begin
  { 창이 없어지면 타이머도 함께 죽는다 — 표식을 비워야 다음 Paint 가 다시 건다. }
  FLoadingTimer := 0;

  inherited;
end;

procedure TCustomGrid.StartLoadingTimer;
begin
  if (FLoadingTimer = 0) and HandleAllocated then
  begin
    FLoadingTimer := SetTimer(Handle, LoadingTimerId, LoadingInterval, nil);
  end;
end;

procedure TCustomGrid.StopLoadingTimer;
begin
  if (FLoadingTimer <> 0) and HandleAllocated then
  begin
    KillTimer(Handle, LoadingTimerId);
  end;

  FLoadingTimer := 0;
end;

procedure TCustomGrid.SetLoading(AValue: Boolean);
begin
  if FLoading = AValue then
  begin
    Exit;
  end;

  FLoading := AValue;
  FLoadingAngle := 0;

  if FLoading then
  begin
    { 편집 중이던 값은 버린다 — 조회 결과와 어느 쪽이 남을지 정할 수 없다. }
    if FEditing then
    begin
      HideEditor(False);
    end;
  end
  else
  begin
    StopLoadingTimer;
    FLoadingSpinnerRect := TRect.Empty;
  end;

  Invalidate;
end;

procedure TCustomGrid.SetLoadingText(const AValue: string);
begin
  if FLoadingText <> AValue then
  begin
    FLoadingText := AValue;
    if FLoading then
    begin
      Invalidate;
    end;
  end;
end;

procedure TCustomGrid.SetEmptyText(const AValue: string);
begin
  if FEmptyText <> AValue then
  begin
    FEmptyText := AValue;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetShowEmptyText(AValue: Boolean);
begin
  if FShowEmptyText <> AValue then
  begin
    FShowEmptyText := AValue;
    Invalidate;
  end;
end;

procedure TCustomGrid.PaintEmptyText;
begin
  var LDataRows := GetRowCount;
  if NewItemRowEnabled then
  begin
    Dec(LDataRows);
  end;

  if (LDataRows > 0) or (D2D = nil) then
  begin
    Exit;
  end;

  var LText := FEmptyText;
  if LText = '' then
  begin
    LText := SLangDef('grid.empty', '표시할 데이터가 없습니다');
  end;

  { 새 항목 행이 있으면 그 아래부터가 빈 자리다. }
  var LTop := ContentTop;
  if NewItemRowEnabled then
  begin
    Inc(LTop, GetActualRowHeight(0));
  end;

  var LArea := Rect(IndicatorOffset, LTop, DataRight, DataBottom);
  if (LArea.Width <= 0) or (LArea.Height <= 0) then
  begin
    Exit;
  end;

  var LH := D2D.TextHeight(LText);
  var LCY := (LArea.Top + LArea.Bottom) div 2;
  D2D.DrawTextRect(Rect(LArea.Left, LCY - LH div 2, LArea.Right, LCY + LH - LH div 2), LText,
    taCenter, FColors.HintFont);
end;

procedure TCustomGrid.PaintLoadingOverlay;
begin
  if D2D = nil then
  begin
    Exit;
  end;

  var LArea := Rect(0, FixedRowsTop, ClientWidth, DataBottom);
  if (LArea.Width <= 0) or (LArea.Height <= 0) then
  begin
    FLoadingSpinnerRect := TRect.Empty;

    Exit;
  end;

  D2D.FillRect(LArea, FColors.Background, 0.65);

  var LText := FLoadingText;
  if LText = '' then
  begin
    LText := SLangDef('grid.loading', '불러오는 중...');
  end;

  var LR := Sc96(LOADING_SPINNER_R_96);
  var LGap := Sc96(PAD_SM_96);
  var LTextH := D2D.TextHeight(LText);
  var LTotalH := 2 * LR + LGap + LTextH;
  var LCX := (LArea.Left + LArea.Right) div 2;
  var LTop := (LArea.Top + LArea.Bottom - LTotalH) div 2;
  var LCY := LTop + LR;

  { 회전 표시 — 270° 호가 30° 씩 돈다. 타이머는 이 사각형만 다시 그린다. }
  var LPad := Sc96(2);
  FLoadingSpinnerRect := Rect(LCX - LR - LPad, LCY - LR - LPad, LCX + LR + LPad, LCY + LR + LPad);
  D2D.DrawArc(LCX, LCY, LR, 0, 360, FColors.GridLine, 1.0, Sc96(2));
  D2D.DrawArc(LCX, LCY, LR, FLoadingAngle, 270, FColors.Selection, 1.0, Sc96(2));

  var LTextTop := LCY + LR + LGap;
  D2D.DrawTextRect(Rect(LArea.Left, LTextTop, LArea.Right, LTextTop + LTextH), LText,
    taCenter, FColors.FontColor);
end;

function TCustomGrid.EffectiveAutoEdit(ACol: Integer): Boolean;
begin
  Result := FAutoEdit;

  if (ACol >= 0) and (ACol < FColumns.Count) then
  begin
    case FColumns[ACol].EditTrigger of
      etClick:
        Result := True;

      etDblClick:
        Result := False;
    end;
  end;
end;

function TCustomGrid.IsCellFilled(ACol, AVisualRow: Integer): Boolean;
begin
  var LDataRow := MapRow(AVisualRow);
  Result := (LDataRow >= 0) and (GetCell(ACol, LDataRow) <> '');
end;

function TCustomGrid.BlockEdgeRow(ACol, ARow, ADir: Integer): Integer;
begin
  Result := ARow;

  var LLast := GetRowCount - 1;
  if (LLast < 0) or (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  var LNext := ARow + ADir;
  if (LNext < 0) or (LNext > LLast) then
  begin
    Exit;
  end;

  { Excel 규칙: 지금 칸과 다음 칸이 모두 차 있으면 블록의 끝까지, 아니면 빈 칸을 건너
    다음 채워진 칸까지. 끝까지 아무것도 없으면 끝 행. }
  if IsCellFilled(ACol, ARow) and IsCellFilled(ACol, LNext) then
  begin
    Result := LNext;
    while (Result + ADir >= 0) and (Result + ADir <= LLast) and IsCellFilled(ACol, Result + ADir) do
    begin
      Result := Result + ADir;
    end;
  end
  else
  begin
    Result := LNext;
    while (Result >= 0) and (Result <= LLast) and not IsCellFilled(ACol, Result) do
    begin
      Result := Result + ADir;
    end;

    if (Result < 0) or (Result > LLast) then
    begin
      if ADir > 0 then
      begin
        Result := LLast;
      end
      else
      begin
        Result := 0;
      end;
    end;
  end;
end;

function TCustomGrid.BlockEdgeCol(ACol, ARow, ADir: Integer): Integer;
begin
  Result := ACol;

  var LCols := TList<Integer>.Create;
  try
    for var I := 0 to FColumns.Count - 1 do
    begin
      if IsColumnDisplayed(I) then
      begin
        LCols.Add(I);
      end;
    end;

    var LPos := LCols.IndexOf(ACol);
    var LLast := LCols.Count - 1;
    if (LPos < 0) or (LLast < 0) then
    begin
      Exit;
    end;

    var LNext := LPos + ADir;
    if (LNext < 0) or (LNext > LLast) then
    begin
      Exit;
    end;

    { BlockEdgeRow 와 같은 규칙을 보이는 컬럼 순번 위에서 적용한다. }
    var LEnd: Integer;
    if IsCellFilled(LCols[LPos], ARow) and IsCellFilled(LCols[LNext], ARow) then
    begin
      LEnd := LNext;
      while (LEnd + ADir >= 0) and (LEnd + ADir <= LLast) and IsCellFilled(LCols[LEnd + ADir], ARow) do
      begin
        LEnd := LEnd + ADir;
      end;
    end
    else
    begin
      LEnd := LNext;
      while (LEnd >= 0) and (LEnd <= LLast) and not IsCellFilled(LCols[LEnd], ARow) do
      begin
        LEnd := LEnd + ADir;
      end;

      if (LEnd < 0) or (LEnd > LLast) then
      begin
        if ADir > 0 then
        begin
          LEnd := LLast;
        end
        else
        begin
          LEnd := 0;
        end;
      end;
    end;

    Result := LCols[LEnd];
  finally
    LCols.Free;
  end;
end;

function TCustomGrid.CanMoveCurrentRow(ADelta: Integer): Boolean;
begin
  var LTarget := FRow + ADelta;
  Result := (ADelta <> 0) and CanMoveRows and (FRow >= 0) and (LTarget >= 0) and
    (LTarget < GetRowCount) and not IsNewItemRow(FRow) and not IsNewItemRow(LTarget);
end;

function TCustomGrid.MoveCurrentRow(ADelta: Integer): Boolean;
begin
  Result := False;

  var LTarget := FRow + ADelta;
  if (FRow < 0) or (LTarget < 0) or (LTarget >= GetRowCount) or
     IsNewItemRow(FRow) or IsNewItemRow(LTarget) then
  begin
    Exit;
  end;

  if FEditing then
  begin
    HideEditor(True);
    if FEditing then
    begin
      Exit;
    end;
  end;

  if not MoveRow(FRow, LTarget) then
  begin
    Exit;
  end;

  { MoveRow 는 선택을 비운다 — 옮긴 행을 다시 현재 행으로 세워 커서가 따라가게 한다. }
  FRow := LTarget;
  FSelectedRows.Clear;
  if FSelectionMode = smRow then
  begin
    FSelection.Clear;
    FSelectedRows.Add(LTarget);
  end
  else
  begin
    FSelection.SelectRange(TGridRange.Cell(Max(0, FCol), LTarget));
  end;

  FSelAnchorCol := FCol;
  FSelAnchorRow := LTarget;
  MakeCellVisible(Max(0, FCol), LTarget);
  Invalidate;

  DoSelectionChanged;
  Result := True;
end;

procedure TCustomGrid.StartAutoScrollTimer;
begin
  if FAutoScrollTimer = 0 then
    FAutoScrollTimer := SetTimer(Handle, AutoScrollTimerId, AutoScrollInterval, nil);
end;

procedure TCustomGrid.StopAutoScrollTimer;
begin
  { HandleAllocated 가드 — Destroy 경로에서 Handle 을 읽으면 죽어가는 컨트롤의
    윈도우 핸들이 HandleNeeded→CreateWnd 로 부활(resurrect)할 수 있다. }
  if (FAutoScrollTimer <> 0) and HandleAllocated then
  begin
    KillTimer(Handle, AutoScrollTimerId);
    FAutoScrollTimer := 0;
  end
  else
    FAutoScrollTimer := 0;
end;

procedure TCustomGrid.UpdateDragSelection;
var
  LDragRow, LDragCol: Integer;
  LRowCount: Integer;
begin
  { 다중 선택이 아니면 드래그 선택 무시 }
  if not IsMultiSelect then
  begin
    Exit;
  end;

  LRowCount := GetRowCount;

  { 마우스 위치에서 행/컬럼 결정 (범위 밖이면 클램프) }
  if FLastDragY < ContentTop then
    LDragRow := FTopRow
  else
  if FLastDragY >= DataBottom then
    LDragRow := Min(FTopRow + FVisibleRowCount, LRowCount - 1)
  else
    LDragRow := RowAtY(FLastDragY);

  LDragCol := ColAtX(FLastDragX);

  { X가 왼쪽 밖이면 첫 번째 보이는 컬럼 }
  if (LDragCol < 0) and (FLastDragX < IndicatorOffset) then
  begin
    for var I := 0 to FColumns.Count - 1 do
    begin
      if FColumns[I].Visible then
      begin
        LDragCol := I;
        Break;
      end;
    end;
  end;

  { X가 오른쪽 밖이면 마지막 보이는 컬럼 }
  if (LDragCol < 0) and (FLastDragX >= DataRight) then
  begin
    for var I := FColumns.Count - 1 downto 0 do
    begin
      if FColumns[I].Visible then
      begin
        LDragCol := I;
        Break;
      end;
    end;
  end;

  if (LDragRow < 0) or (LDragRow >= LRowCount) or (LDragCol < 0) then
    Exit;

  if (LDragRow = FRow) and (LDragCol = FCol) then
    Exit;

  FRow := LDragRow;
  FCol := LDragCol;

  if FSelectionMode = smRow then
  begin
    FSelectedRows.Clear;
    for var R := Min(FCellDragAnchorRow, LDragRow) to Max(FCellDragAnchorRow, LDragRow) do
      FSelectedRows.Add(R);
  end
  else
  begin
    { 주의: Ctrl 드래그는 기존 선택에 더한다(불연속 범위). FCellDragAdditive 는 드래그 시작 때 정해진다. }
    var LDragRange := TGridRange.Create(FCellDragAnchorCol, FCellDragAnchorRow,
      LDragCol, LDragRow);

    if FCellDragAdditive then
    begin
      FSelection.RemoveRange(FCellDragLastRange);
      FSelection.AddRange(LDragRange);
      FCellDragLastRange := LDragRange;
    end
    else
      FSelection.SelectRange(LDragRange);
  end;

  Invalidate;

  DoSelectionChanged;
end;

function TCustomGrid.CompositionEditor: TWinControl;
begin
  Result := nil;

  if (not FEditing) or (FActiveEditor = nil) then
  begin
    Exit;
  end;

  var LObject := FActiveEditor as TObject;
  if not (LObject is TCustomEdit) then
  begin
    Exit;
  end;

  var LEdit := TCustomEdit(LObject);
  if not LEdit.HandleAllocated then
  begin
    Exit;
  end;

  // 입력기를 뗀 편집기(숫자 전용 칸)는 조합 글자를 읽지 못한다 — 받을 수 없는 것으로 친다.
  var LContext := ImmGetContext(LEdit.Handle);
  if LContext = 0 then
  begin
    Exit;
  end;

  ImmReleaseContext(LEdit.Handle, LContext);
  Result := LEdit;
end;

function TCustomGrid.ForwardImeToEditor(var AMessage: TMessage): Boolean;
begin
  { 주의: 한글 키 한 번이 만든 조합 메시지들(시작·조합 글자)은 <b>키를 받은 창</b>, 곧 그리드 앞으로 줄을 선다.
    시작 메시지에서 편집기를 열어 포커스를 옮겨도 뒤따르는 조합 글자 메시지는 여전히 그리드로 온다.
    편집기에 건네지 않으면 편집기는 첫 글자가 조합 중임을 모른다 — 화면에 안 보이고, 그 한 글자만 치고
    칸을 떠나면 확정되지 못한 채 사라진다. }
  var LEdit := CompositionEditor;
  Result := LEdit <> nil;
  if Result then
  begin
    AMessage.Result := SendMessage(LEdit.Handle, AMessage.Msg, AMessage.WParam, AMessage.LParam);
  end;
end;

procedure TCustomGrid.WMIMEStartComposition(var Message: TMessage);
begin
  if FEditing then
  begin
    if not ForwardImeToEditor(Message) then
    begin
      inherited;
    end;

    Exit;
  end;

  { 편집을 시작하지 않는 경우는 기본 처리에 맡긴다 — 조합이 끝난 글자가 WM_CHAR 로 와서 증분 검색과
    OnKeyPress 가 영문과 같은 길로 받는다. }
  if FLoading or (goIncrementalSearch in FOptions) or not CanEdit then
  begin
    inherited;

    Exit;
  end;

  { 고르기 전용 콤보는 조합 글자를 받지 않는다 — 전처럼 목록을 펼친다 }
  FEditStartedByTyping := (FCol >= 0) and (FCol < FColumns.Count) and (GetEffectiveEditorKind(FCol) = ekCombo);
  try
    ShowEditor;
  finally
    FEditStartedByTyping := False;
  end;

  var LEdit := CompositionEditor;
  if LEdit = nil then
  begin
    { 주의: 편집기가 열리지 않았거나(체크 토글·그림 고르기·화면 밖의 칸) 글자를 받지 않는 편집기다.
      시작된 조합을 받을 곳이 없으니 버린다 — 두면 조합 창이 그리드 구석에 뜬 채 남는다. }
    ImeCancel(Handle);
    Message.Result := 0;

    Exit;
  end;

  { IME 조합 시작 시 기존 값을 지워 대체 입력 준비 }
  if GetEffectiveEditorKind(FEditCol) in [ekText, ekSpin, ekCombo] then
  begin
    TCustomEdit(LEdit).Text := '';
    TCustomEdit(LEdit).SelStart := 0;
  end;

  Message.Result := SendMessage(LEdit.Handle, Message.Msg, Message.WParam, Message.LParam);
end;

procedure TCustomGrid.WMIMEComposition(var Message: TMessage);
begin
  if not ForwardImeToEditor(Message) then
  begin
    inherited;
  end;
end;

procedure TCustomGrid.WMIMEEndComposition(var Message: TMessage);
begin
  if not ForwardImeToEditor(Message) then
  begin
    inherited;
  end;
end;

procedure TCustomGrid.WMIMEChar(var Message: TMessage);
begin
  if not ForwardImeToEditor(Message) then
  begin
    inherited;
  end;
end;

procedure TCustomGrid.SettleEditorComposition(const AEditor: IGridInplaceEditor; AAccept: Boolean);
begin
  if AEditor = nil then
  begin
    Exit;
  end;

  var LObject := AEditor as TObject;
  if not (LObject is TCustomEdit) then
  begin
    Exit;
  end;

  var LEdit := TCustomEdit(LObject);
  if (not LEdit.HandleAllocated) or (not LEdit.ImeComposing) then
  begin
    Exit;
  end;

  { 주의: 조합 중인 글자는 아직 편집기의 Text 에 없다. 받아들이는 길에서는 먼저 확정시켜 본문에 넣는다 —
    그러지 않으면 마지막 글자를 조합하던 채로 다른 칸을 누를 때 그 글자가 빠진 값이 저장된다.
    확정 문자열은 동기로 돌아온다. 버리는 길에서는 조합만 거둔다.
    어느 쪽이든 조합 문자열을 비운다 — 편집기는 재사용되므로 남기면 다음 편집에 잔상으로 그려진다. }
  if AAccept then
  begin
    ImeComplete(LEdit.Handle);
  end;

  LEdit.CancelComposition;
end;

{ Protected scroll state accessors }

function TCustomGrid.GetScrollLeft: Integer;
begin
  Result := FScrollLeft;
end;

procedure TCustomGrid.SetScrollLeftValue(AValue: Integer);
begin
  FScrollLeft := AValue;
end;

function TCustomGrid.GetScrollDragging: Boolean;
begin
  Result := FScrollDragging;
end;

procedure TCustomGrid.SetScrollDragging(AValue: Boolean);
begin
  FScrollDragging := AValue;
end;

function TCustomGrid.GetScrollDragStartX: Integer;
begin
  Result := FScrollDragStartX;
end;

procedure TCustomGrid.SetScrollDragStartX(AValue: Integer);
begin
  FScrollDragStartX := AValue;
end;

function TCustomGrid.GetScrollDragStartLeft: Integer;
begin
  Result := FScrollDragStartLeft;
end;

procedure TCustomGrid.SetScrollDragStartLeft(AValue: Integer);
begin
  FScrollDragStartLeft := AValue;
end;

function TCustomGrid.GetTotalColumnsWidth: Integer;
begin
  Result := TotalColumnsWidth;
end;

function TCustomGrid.GetIndicatorOffset: Integer;
begin
  Result := IndicatorOffset;
end;

function TCustomGrid.GetDataRight: Integer;
begin
  Result := DataRight;
end;

{$REGION 'TCustomGrid — Grouping'}

function TCustomGrid.IsGrouped: Boolean;
begin
  Result := (FDataMode = gdmInternal) and (FGroupColumns.Count > 0);
end;

function TCustomGrid.IsGroupRow(AVisualRow: Integer): Boolean;
begin
  { 그룹헤더·그룹푸터 모두 비데이터 행 — 선택/편집/내보내기 스킵 대상 }
  Result := IsGrouped
    and (AVisualRow >= 0)
    and (AVisualRow < FDisplayRows.Count)
    and (FDisplayRows[AVisualRow].Kind in [drGroupHeader, drGroupFooter]);
end;

function TCustomGrid.GroupRowAt(AVisualRow: Integer): TDisplayRow;
begin
  Result := Default(TDisplayRow);
  if (AVisualRow >= 0) and (AVisualRow < FDisplayRows.Count) then
    Result := FDisplayRows[AVisualRow];
end;

function TCustomGrid.GetGroupedColumnCount: Integer;
begin
  Result := FGroupColumns.Count;
end;

{ 그룹 요약 누적기 — BuildDisplayRows 내부 전용 }
type
  TGroupAggAcc = class
    Path: string;
    Parent: TGroupAggAcc;
    Rows: Integer;        // 그룹 내 데이터행 수
    Totals: TArray<TGridTotal>;   // 요약 컬럼마다
  end;

function TCustomGrid.GroupBuildSignature: string;
begin
  { 정렬·집계 결과를 좌우하는 것 중 데이터 스탬프가 모르는 것 — 그룹 열·정렬 키·요약 표시. }
  var LSB := TStringBuilder.Create;
  try
    for var I := 0 to FGroupColumns.Count - 1 do
    begin
      LSB.Append(FGroupColumns[I]).Append(',');
    end;

    LSB.Append('|');
    for var I := 0 to FSortKeys.Count - 1 do
    begin
      LSB.Append(FSortKeys[I].ColIndex).Append(':').Append(Ord(FSortKeys[I].Order)).Append(',');
    end;

    LSB.Append('|').Append(Ord(FShowGroupSummaries)).Append('|').Append(FSortMap.Count);
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

procedure TCustomGrid.BuildDisplayRows;
var
  LGroupCols: TList<TSortKey>;
  LComparer: IComparer<Integer>;
  LAggCols: TList<Integer>;
  LAggs: TDictionary<string, TGroupAggAcc>;
  LGroups: TObjectList<TGroupAggAcc>;
  LKeys: TArray<TSortKeyColumn>;
begin
  DataChanged;

  FDisplayRows.Clear;
  FGroupAggCache.Clear;
  FGroupAggPlain.Clear;
  FGroupChildCounts.Clear;
  FGroupBuildSig := '';
  if FGroupColumns.Count = 0 then
    Exit;

  LGroupCols := TList<TSortKey>.Create;
  try
    { 그룹 컬럼(오름차순) + 기존 FSortKeys(그룹 컬럼과 중복 제외) 결합 }
    for var GC := 0 to FGroupColumns.Count - 1 do
    begin
      var LKey: TSortKey;
      LKey.ColIndex := FGroupColumns[GC];
      LKey.Order := soAscending;
      LGroupCols.Add(LKey);
    end;

    for var SK := 0 to FSortKeys.Count - 1 do
    begin
      var LAlreadyGrouped := False;
      for var GC := 0 to FGroupColumns.Count - 1 do
      begin
        if FSortKeys[SK].ColIndex = FGroupColumns[GC] then
        begin
          LAlreadyGrouped := True;
          Break;
        end;
      end;

      if not LAlreadyGrouped then
        LGroupCols.Add(FSortKeys[SK]);
    end;

    { FSortMap을 결합 키 순서로 재정렬 — 같은 그룹 데이터행이 인접하도록 }
    LKeys := BuildSortKeyColumns(Self, LGroupCols.ToArray, FSortMap);

    LComparer := TDelegatedComparer<Integer>.Create(
      function(const ALeft, ARight: Integer): Integer
      begin
        Result := 0;
        for var K := 0 to High(LKeys) do
        begin
          Result := CompareRowSortKey(LKeys[K], ALeft, ARight);

          { 주의: <b>그룹은 글자가 똑같아야 한 그룹</b>인데 정렬은 대소문자를 가리지 않고 숫자는 값으로 견준다.
            그래서 정렬이 「같다」고 한 행들 사이에 글자가 다른 행이 끼면(a, A, a / 1, 1.0, 1) 같은 그룹이
            조각나 머리글이 여러 번 나온다. 그룹 기준 열에서는 동률을 글자 그대로 한 번 더 갈라,
            글자가 같은 행끼리 붙여 놓는다. }
          if (Result = 0) and (K < FGroupColumns.Count) then
            Result := CompareStr(LKeys[K].Texts[ALeft], LKeys[K].Texts[ARight]);

          if not LKeys[K].Ascending then
            Result := -Result;

          if Result <> 0 then
            Break;
        end;

        { 안정 정렬 보장 — 동률(같은 그룹·정렬값)은 원본 데이터행 순서 유지.
          TList.Sort 는 불안정(QuickSort)이라 tie-breaker 없으면 접기/펼치기로
          BuildDisplayRows 재호출 시마다 동률 행 순서가 뒤바뀐다. }
        if Result = 0 then
          Result := ALeft - ARight;
      end
    );
    FSortMap.Sort(LComparer);

    { 각 그룹 경로별 데이터행 수(ChildCount) + 그룹 요약 집계 사전 계산 }
    LAggCols := TList<Integer>.Create;
    LAggs := TDictionary<string, TGroupAggAcc>.Create;
    LGroups := TObjectList<TGroupAggAcc>.Create;
    try
      { 요약 대상 컬럼 = FooterFunction<>ffNone 이고 그룹 기준 컬럼이 아닌 것 }
      if FShowGroupSummaries then
      begin
        for var CI := 0 to FColumns.Count - 1 do
        begin
          if (FColumns[CI].FooterFunction <> ffNone) and (not FGroupColumns.Contains(CI)) then
            LAggCols.Add(CI);
        end;
      end;

      { 정렬되어 있어 같은 그룹의 행은 이어진다 — 그룹이 바뀔 때만 경로를 만들어 찾는다. 셀은 가장 안쪽 그룹에 한 번만
        더하고, 바깥 그룹은 안쪽 것을 합쳐 얻는다. }
      var LLevels := FGroupColumns.Count;
      var LOpen: TArray<TGroupAggAcc>;
      SetLength(LOpen, LLevels);
      var LLast: TArray<string>;
      SetLength(LLast, LLevels);
      for var RI := 0 to FSortMap.Count - 1 do
      begin
        var LDataRow := FSortMap[RI];
        var LChanged := 0;
        while (LChanged < LLevels) and (LOpen[LChanged] <> nil) and (LKeys[LChanged].Texts[LDataRow] = LLast[LChanged]) do
        begin
          Inc(LChanged);
        end;

        for var L := LChanged to LLevels - 1 do
        begin
          LLast[L] := LKeys[L].Texts[LDataRow];
          var LPath := IntToStr(FGroupColumns[L]) + '=' + LLast[L];
          if L > 0 then
          begin
            LPath := LOpen[L - 1].Path + #1 + LPath;
          end;

          var LGroup: TGroupAggAcc;
          if not LAggs.TryGetValue(LPath, LGroup) then
          begin
            LGroup := TGroupAggAcc.Create;
            LGroups.Add(LGroup);
            LAggs.Add(LPath, LGroup);
            LGroup.Path := LPath;
            LGroup.Parent := if L > 0 then LOpen[L - 1] else nil;
            SetLength(LGroup.Totals, LAggCols.Count);
            for var AC := 0 to LAggCols.Count - 1 do
            begin
              LGroup.Totals[AC].IsReal := IsRealColumn(LAggCols[AC]);
            end;
          end;

          LOpen[L] := LGroup;
        end;

        var LInner := LOpen[LLevels - 1];
        Inc(LInner.Rows);
        for var AC := 0 to LAggCols.Count - 1 do
        begin
          if FColumns[LAggCols[AC]].FooterFunction <> ffCount then
          begin
            AddCellTo(LInner.Totals[AC], LAggCols[AC], LDataRow);
          end;
        end;
      end;

      { 안쪽 그룹은 바깥 그룹보다 늘 뒤에 만들어진다 — 뒤에서부터 합친다. }
      for var I := LGroups.Count - 1 downto 0 do
      begin
        var LGroup := LGroups[I];
        FGroupChildCounts.Add(LGroup.Path, LGroup.Rows);
        if LGroup.Parent <> nil then
        begin
          Inc(LGroup.Parent.Rows, LGroup.Rows);
        end;

        { 경로 × 요약 컬럼마다 보일 글과 내보낼 글 }
        for var AC := 0 to LAggCols.Count - 1 do
        begin
          if LGroup.Parent <> nil then
          begin
            LGroup.Parent.Totals[AC].Merge(LGroup.Totals[AC]);
          end;

          var LFunction := FColumns[LAggCols[AC]].FooterFunction;
          var LText := if LFunction = ffCount then IntToStr(LGroup.Rows)
            else LGroup.Totals[AC].Text(LFunction, TotalFormat(LAggCols[AC]));
          if LText <> '' then
          begin
            var LAggKey := LGroup.Path + #2 + IntToStr(LAggCols[AC]);
            FGroupAggCache.Add(LAggKey, LText);
            FGroupAggPlain.Add(LAggKey, if LFunction = ffCount then LText else LGroup.Totals[AC].Value(LFunction).PlainText);
          end;
        end;
      end;

      { 그룹 푸터(소계) 행은 표시할 요약 컬럼이 있을 때만 생성 }
      FGroupEmitFooters := FShowGroupSummaries and (LAggCols.Count > 0);
    finally
      LAggs.Free;
      LGroups.Free;
      LAggCols.Free;
    end;
  finally
    LGroupCols.Free;
  end;

  FGroupBuildSig := GroupBuildSignature;
  FGroupBuildStamp := FDataStamp;
  EmitGroupDisplayRows;
end;

procedure TCustomGrid.EmitGroupDisplayRows;
var
  LLastVals: TArray<string>;
begin
  { 주의: Clear 는 용량까지 버려 접을 때마다 10만 칸을 다시 늘려 가며 옮기게 된다. 개수만 비운다. }
  FDisplayRows.Count := 0;
  if FDisplayRows.Capacity < FSortMap.Count then
  begin
    FDisplayRows.Capacity := FSortMap.Count;
  end;

  { 데이터 행 레코드는 DataRow 만 다르다 — 루프 밖에서 한 번 초기화해 둔다. }
  var LDataDR := Default(TDisplayRow);
  LDataDR.Kind := drData;
  LDataDR.GroupCol := -1;
  LDataDR.DetailRow := -1;

  { FSortMap 순회하며 디스플레이행 생성(접힘 반영) }
  SetLength(LLastVals, FGroupColumns.Count);
  for var I := 0 to FGroupColumns.Count - 1 do
    LLastVals[I] := #0; // 실제 셀값과 구별되는 초기 더미값

  var LEmitFooters := FGroupEmitFooters;

  { 펼친(접히지 않은) 그룹의 푸터 대기 스택 — 레벨 0..LOpenCount-1 이 열림 prefix }
  var LOpenKeys: TArray<string>;
  var LOpenCols: TArray<Integer>;
  SetLength(LOpenKeys, FGroupColumns.Count);
  SetLength(LOpenCols, FGroupColumns.Count);
  var LOpenCount := 0;

  var LCollapsedAtLevel := -1; // 현재 접힌 그룹 레벨(-1=없음)

  for var RI := 0 to FSortMap.Count - 1 do
  begin
    var LDataRow := FSortMap[RI];

    { 값이 변경된 첫 레벨 탐색 }
    var LChangeFrom := FGroupColumns.Count;
    for var L := 0 to FGroupColumns.Count - 1 do
    begin
      var LVal := GetCell(FGroupColumns[L], LDataRow);
      if LVal <> LLastVals[L] then
      begin
        LChangeFrom := L;
        Break;
      end;
    end;

    { 접힘 레벨보다 상위(낮은 인덱스) 레벨에서 값이 바뀌면 접힘 해제 }
    if (LCollapsedAtLevel >= 0) and (LChangeFrom <= LCollapsedAtLevel) then
      LCollapsedAtLevel := -1;

    { 변경 레벨부터 그룹헤더 행 emit }
    if LChangeFrom < FGroupColumns.Count then
    begin
      { 닫히는 그룹(레벨 >= LChangeFrom)의 푸터를 깊은 레벨부터 emit }
      if LEmitFooters then
      begin
        while LOpenCount > LChangeFrom do
        begin
          Dec(LOpenCount);
          var LFtr: TDisplayRow;
          LFtr.Kind := drGroupFooter;
          LFtr.DataRow := -1;
          LFtr.Level := LOpenCount;
          LFtr.GroupCol := LOpenCols[LOpenCount];
          LFtr.GroupValue := '';
          LFtr.ChildCount := 0;
          LFtr.PathKey := LOpenKeys[LOpenCount];
          FDisplayRows.Add(LFtr);
        end;
      end;

      for var L := LChangeFrom to FGroupColumns.Count - 1 do
      begin
        var LVal := GetCell(FGroupColumns[L], LDataRow);
        LLastVals[L] := LVal;

        if LCollapsedAtLevel >= 0 then
          Continue; // 상위 그룹이 접혀 있으므로 헤더 추가 생략

        { 이 레벨까지의 경로키 빌드 }
        var LPathKey := '';
        for var PL := 0 to L do
        begin
          var LPart := IntToStr(FGroupColumns[PL]) + '=' + LLastVals[PL];
          if PL = 0 then
            LPathKey := LPart
          else
            LPathKey := LPathKey + #1 + LPart;
        end;

        var LHdrRow: TDisplayRow;
        LHdrRow.Kind := drGroupHeader;
        LHdrRow.DataRow := -1;
        LHdrRow.Level := L;
        LHdrRow.GroupCol := FGroupColumns[L];
        LHdrRow.GroupValue := LVal;
        LHdrRow.ChildCount := 0;
        FGroupChildCounts.TryGetValue(LPathKey, LHdrRow.ChildCount);
        LHdrRow.PathKey := LPathKey;
        FDisplayRows.Add(LHdrRow);

        if FCollapsedGroups.ContainsKey(LPathKey) then
        begin
          { 접힌 그룹: 데이터행만 숨기고 헤더+푸터(소계)는 모두 표시.
            자식이 없으므로 푸터를 헤더 직후 즉시 emit. }
          if LEmitFooters then
          begin
            var LCFtr: TDisplayRow;
            LCFtr.Kind := drGroupFooter;
            LCFtr.DataRow := -1;
            LCFtr.Level := L;
            LCFtr.GroupCol := FGroupColumns[L];
            LCFtr.GroupValue := '';
            LCFtr.ChildCount := 0;
            LCFtr.PathKey := LPathKey;
            FDisplayRows.Add(LCFtr);
          end;

          LCollapsedAtLevel := L; // 이 그룹 접힘 — 하위 데이터 skip
          Break;
        end;

        { 펼친 그룹 → 푸터 대기 스택에 push }
        LOpenKeys[L] := LPathKey;
        LOpenCols[L] := FGroupColumns[L];
        LOpenCount := L + 1;
      end;
    end;

    { 데이터행 emit — 접힌 그룹 하위가 아닐 때만 }
    if LCollapsedAtLevel < 0 then
    begin
      LDataDR.DataRow := LDataRow;
      FDisplayRows.Add(LDataDR);

      AppendDetailRows(LDataRow);
    end;
  end;

  { 마지막에 남은 열린 그룹들의 푸터 emit(깊은 레벨부터) }
  if LEmitFooters then
  begin
    while LOpenCount > 0 do
    begin
      Dec(LOpenCount);
      var LFtr: TDisplayRow;
      LFtr.Kind := drGroupFooter;
      LFtr.DataRow := -1;
      LFtr.Level := LOpenCount;
      LFtr.GroupCol := LOpenCols[LOpenCount];
      LFtr.GroupValue := '';
      LFtr.ChildCount := 0;
      LFtr.PathKey := LOpenKeys[LOpenCount];
      FDisplayRows.Add(LFtr);
    end;
  end;
end;

procedure TCustomGrid.ToggleGroupCollapse(const APathKey: string);
begin
  if FCollapsedGroups.ContainsKey(APathKey) then
    FCollapsedGroups.Remove(APathKey)
  else
    FCollapsedGroups.AddOrSetValue(APathKey, True);

  { 주의: 접기/펼치기는 표시 행만 바꾼다 — 매번 RebuildRows 로 전 행을 다시 정렬·집계하면
    10만 행에서 한 번 누를 때 0.6초가 걸린다. 마지막 구성 뒤로 데이터·보기가
    그대로면(스탬프·서명이 같으면) 정렬된 FSortMap 과 집계를 그대로 쓰고 표시 행만 다시 낸다. }
  if IsGrouped and (FGroupBuildSig <> '') and (FGroupBuildStamp = FDataStamp) and
     (FGroupBuildSig = GroupBuildSignature) then
  begin
    DataChanged;
    EmitGroupDisplayRows;
    FGroupBuildStamp := FDataStamp;
  end
  else
  begin
    RebuildRows;
  end;

  var LCount := FDisplayRows.Count;
  if FRow >= LCount then
    FRow := LCount - 1;

  if FRow < 0 then
    FRow := 0;

  if FTopRow >= LCount then
    FTopRow := LCount - 1;

  if FTopRow < 0 then
    FTopRow := 0;

  UpdateScrollBars;
  Invalidate;
end;

procedure TCustomGrid.PaintGroupHeaderRow(ARow, AY: Integer);
begin
  if (ARow < 0) or (ARow >= FDisplayRows.Count) then
    Exit;

  var LGR := FDisplayRows[ARow];
  if LGR.Kind <> drGroupHeader then
    Exit;

  var LD := D2D;
  var LH := Sc96(FDefaultRowHeight);
  var LDR := DataRight;

  LD.FillRect(Rect(0, AY, LDR, AY + LH), FColors.HeaderBg);
  LD.DrawHLine(0, LDR, AY + LH - 1, FColors.HeaderLine);

  var LIndentPx := MulDiv(16, FCurrentPPI, 96);
  var LArrowSize := MulDiv(5, FCurrentPPI, 96);
  var LPad := MulDiv(4, FCurrentPPI, 96);
  var LIndOfs := IndicatorOffset;

  var LArrowCX := LIndOfs + LGR.Level * LIndentPx + LPad + LArrowSize;
  var LCY := AY + LH div 2;

  { 접힘/펼침 표시 — 네모 박스 안에 +/−. 접힘=[+], 펼침=[−] }
  var LBoxHalf := MulDiv(5, FCurrentPPI, 96);
  var LBoxInset := MulDiv(2, FCurrentPPI, 96);
  var LBox := Rect(LArrowCX - LBoxHalf, LCY - LBoxHalf, LArrowCX + LBoxHalf, LCY + LBoxHalf);
  LD.DrawRect(LBox, FColors.HeaderFont, 1.0, 1.0);
  { 가로선(−) 은 항상 }
  LD.DrawLine(LBox.Left + LBoxInset, LCY, LBox.Right - LBoxInset, LCY, FColors.HeaderFont, 1.0, 1.0);
  { 세로선 추가 시 [+] — 접힌 그룹일 때만 }
  if FCollapsedGroups.ContainsKey(LGR.PathKey) then
    LD.DrawLine(LArrowCX, LBox.Top + LBoxInset, LArrowCX, LBox.Bottom - LBoxInset, FColors.HeaderFont, 1.0, 1.0);

  var LTextX := LArrowCX + LBoxHalf + MulDiv(6, FCurrentPPI, 96);
  var LTitle := '';
  if (LGR.GroupCol >= 0) and (LGR.GroupCol < FColumns.Count) then
    LTitle := FColumns[LGR.GroupCol].Title;

  var LText: string;
  if LTitle <> '' then
    LText := LTitle + ': ' + LGR.GroupValue + '  (' + IntToStr(LGR.ChildCount) + ')'
  else
    LText := LGR.GroupValue + '  (' + IntToStr(LGR.ChildCount) + ')';

  { 그룹 헤더는 제목+개수만 표시. 집계 요약은 항상 그룹 푸터(소계) 행에서 렌더한다
    (접힌 그룹도 헤더+푸터를 모두 표시). }
  LD.DrawTextRect(Rect(LTextX, AY, LDR - LPad, AY + LH), LText, taLeftJustify, FColors.HeaderFont);
end;

procedure TCustomGrid.PaintGroupFooterRow(ARow, AY: Integer);
begin
  if (ARow < 0) or (ARow >= FDisplayRows.Count) then
    Exit;

  var LGR := FDisplayRows[ARow];
  if LGR.Kind <> drGroupFooter then
    Exit;

  var LD := D2D;
  var LH := Sc96(FDefaultRowHeight);
  var LDR := DataRight;
  var LIndentPx := MulDiv(16, FCurrentPPI, 96);
  var LIndOfs := IndicatorOffset;
  var LPad := MulDiv(4, FCurrentPPI, 96);

  { 그룹 푸터 밴드 — 전체 푸터와 동일 톤(HeaderBg) }
  LD.FillRect(Rect(0, AY, LDR, AY + LH), FColors.HeaderBg);
  LD.DrawHLine(0, LDR, AY + LH - 1, FColors.HeaderLine);

  { 좌측에 소계 라벨(그룹 깊이만큼 들여쓰기) }
  var LLabelX := LIndOfs + (LGR.Level + 1) * LIndentPx + LPad;
  LD.DrawTextRect(Rect(LLabelX, AY, LDR - LPad, AY + LH), SLangDef('grid.group.subtotal', '소계'), taLeftJustify, FColors.NavBarText, 0.75);

  { 각 요약 컬럼 위치에 우측정렬로 집계값 렌더 }
  PaintGroupSummaryCells(LGR.PathKey, AY);
end;

procedure TCustomGrid.PaintGroupSummaryCells(const APathKey: string; AY: Integer);

  procedure PaintOne(ACol, AX, AWidth, AY, AHeight, APad: Integer);
  begin
    var LSummary: string;
    if FGroupAggCache.TryGetValue(APathKey + #2 + IntToStr(ACol), LSummary) then
    begin
      PaintFooterBox(AX, AWidth, AY, AY + AHeight - 1);
      D2D.DrawTextRect(Rect(AX + APad, AY, AX + AWidth - APad, AY + AHeight),
        LSummary, taRightJustify, FColors.HeaderFont);
    end;
  end;

begin
  var LD := D2D;
  var LH := Sc96(FDefaultRowHeight);
  var LDR := DataRight;
  var LIndOfs := IndicatorOffset;
  var LPad := MulDiv(4, FCurrentPPI, 96);
  var LScrollAreaLeft := LIndOfs + FixedColsWidth;
  var LScrollAreaRight := LDR - FixedColsRightWidth;
  var LSlots := CellSlots;

  { 비고정 컬럼 — 가로 스크롤 오프셋 반영, 스크롤 영역 클리핑 }
  LD.PushClip(Rect(LScrollAreaLeft, AY, LScrollAreaRight, AY + LH));
  for var S := 0 to High(LSlots) do
  begin
    if LSlots[S].Fixed <> gfkNone then
      Continue;

    var LCX := LIndOfs - FScrollLeft + LSlots[S].X;
    if (LCX + LSlots[S].Width > LScrollAreaLeft) and (LCX < LScrollAreaRight) then
    begin
      PaintOne(LSlots[S].Col, LCX, LSlots[S].Width, AY, LH, LPad);
    end;
  end;
  LD.PopClip;

  { 좌측 고정 컬럼 }
  if HasFixedSlots(gfkLeft) then
  begin
    LD.PushClip(Rect(LIndOfs, AY, LScrollAreaLeft, AY + LH));
    for var S := 0 to High(LSlots) do
    begin
      if LSlots[S].Fixed = gfkLeft then
      begin
        PaintOne(LSlots[S].Col, LIndOfs + LSlots[S].X, LSlots[S].Width, AY, LH, LPad);
      end;
    end;
    LD.PopClip;
  end;

  { 우측 고정 컬럼 }
  if HasFixedSlots(gfkRight) then
  begin
    LD.PushClip(Rect(LScrollAreaRight, AY, LDR, AY + LH));
    for var S := 0 to High(LSlots) do
    begin
      if LSlots[S].Fixed = gfkRight then
      begin
        PaintOne(LSlots[S].Col, LScrollAreaRight + LSlots[S].X, LSlots[S].Width, AY, LH, LPad);
      end;
    end;
    LD.PopClip;
  end;
end;

procedure TCustomGrid.PaintStickyGroupHeaders;
begin
  if not (FStickyGroupHeaders and IsGrouped) then
    Exit;

  if (FGroupColumns.Count = 0) or (FDisplayRows.Count = 0) then
    Exit;

  var LTop := FTopRow;
  if (LTop <= 0) or (LTop >= FDisplayRows.Count) then
    Exit;

  { 최상단 가시 행의 레벨별 그룹 값 추출 }
  var LValues: TArray<string>;
  SetLength(LValues, FGroupColumns.Count);

  var LFirst := FDisplayRows[LTop];
  if LFirst.Kind = drData then
  begin
    for var L := 0 to FGroupColumns.Count - 1 do
      LValues[L] := GetCell(FGroupColumns[L], LFirst.DataRow);
  end
  else
  begin
    { 그룹헤더/푸터: PathKey(col=val#1col=val...) 파싱 — 상위 레벨만 알 수 있음 }
    var LParts := LFirst.PathKey.Split([#1]);
    for var L := 0 to FGroupColumns.Count - 1 do
    begin
      if L < Length(LParts) then
      begin
        var LEq := Pos('=', LParts[L]);
        if LEq > 0 then
          LValues[L] := Copy(LParts[L], LEq + 1, MaxInt)
        else
          LValues[L] := #1;   // 매칭 불가 표시
      end
      else
        LValues[L] := #1;     // 이 레벨 정보 없음(헤더가 더 상위)
    end;
  end;

  { 레벨별 governing 헤더를 <b>먼저 모은다</b> — 그려 가면서 정하면 shove(밀어올리기)
    계산에 필요한 스택 전체 높이를 알 수 없다. }
  var LH := Sc96(FDefaultRowHeight);
  var LPinned: TArray<Integer>;

  for var L := 0 to FGroupColumns.Count - 1 do
  begin
    if LValues[L] = #1 then
      Break;   // 더 깊은 레벨 정보 없음

    { 이 레벨까지의 경로키(빌드와 동일 포맷) }
    var LKey := '';
    for var PL := 0 to L do
    begin
      var LPart := IntToStr(FGroupColumns[PL]) + '=' + LValues[PL];
      if PL = 0 then
        LKey := LPart
      else
        LKey := LKey + #1 + LPart;
    end;

    { LKey 헤더를 FTopRow 이하에서 역방향 검색 }
    var LHdrIdx := -1;
    for var I := LTop downto 0 do
    begin
      if (FDisplayRows[I].Kind = drGroupHeader) and (FDisplayRows[I].PathKey = LKey) then
      begin
        LHdrIdx := I;
        Break;
      end;
    end;

    { 헤더가 없거나(접힘 등) 이미 최상단이면 고정 불필요 }
    if (LHdrIdx < 0) or (LHdrIdx = LTop) then
      Continue;

    LPinned := LPinned + [LHdrIdx];
  end;

  if Length(LPinned) = 0 then
    Exit;

  { 주의: shove — 다음 그룹 헤더가 올라오면 고정 스택을 <b>위로 밀어낸다</b>.
    없으면 새 그룹이 시작됐는데도 이전 그룹 헤더가 화면 상단에 남아, 스크롤 중
    "지금 보고 있는 것이 어느 그룹인지"가 한 행 분량만큼 어긋난다. }
  var LStackBottom := ContentTop + Length(LPinned) * LH;
  var LShove := 0;
  var LY := ContentTop;

  for var I := LTop to FDisplayRows.Count - 1 do
  begin
    { 자기 자신(최상단 행)은 밀어내는 주체가 아니다 — 이미 고정 목록이 대표한다. }
    if (I > LTop) and (FDisplayRows[I].Kind = drGroupHeader) then
    begin
      if LY < LStackBottom then
      begin
        LShove := LY - LStackBottom;   // 음수 = 위로
      end;

      Break;
    end;

    LY := LY + GetActualRowHeight(I);

    { 스택 바닥을 지났으면 더 볼 필요가 없다 — 밀어낼 헤더는 이미 지나갔다. }
    if LY >= LStackBottom then
      Break;
  end;

  { 밀린 스택은 헤더 영역을 침범하므로 데이터 영역으로 잘라 낸다. }
  var LClipped := LShove < 0;
  if LClipped then
    D2D.PushClip(Rect(0, ContentTop, DataRight, DataBottom));

  try
    var LPinY := ContentTop + LShove;
    for var I := 0 to High(LPinned) do
    begin
      PaintGroupHeaderRow(LPinned[I], LPinY);
      LPinY := LPinY + LH;
    end;
  finally
    if LClipped then
      D2D.PopClip;
  end;
end;

function TCustomGrid.GroupMarkerHintAt(AY: Integer): string;
begin
  Result := '';
  if not (FShowGroupMarkers and IsGrouped) then
    Exit;

  var LRowCount := GetRowCount;
  if LRowCount <= 0 then
    Exit;

  var LVScrollY := ContentTop;
  var LVScrollH := DataBottom - ContentTop;
  if LVScrollH <= 0 then
    Exit;

  { 마우스 Y 에서 가장 가까운 레벨0 그룹 헤더 마커(허용 오차 내) 탐색 }
  var LTol := MulDiv(5, FCurrentPPI, 96);
  var LBestIdx := -1;
  var LBestDist := LTol + 1;
  for var DRi := 0 to FDisplayRows.Count - 1 do
  begin
    if (FDisplayRows[DRi].Kind = drGroupHeader) and (FDisplayRows[DRi].Level = 0) then
    begin
      var LMkY := LVScrollY + MulDiv(LVScrollH, DRi, LRowCount);
      var LDist := Abs(AY - LMkY);
      if (LDist <= LTol) and (LDist < LBestDist) then
      begin
        LBestDist := LDist;
        LBestIdx := DRi;
      end;
    end;
  end;

  if LBestIdx < 0 then
    Exit;

  var LGR := FDisplayRows[LBestIdx];
  var LTitle := '';
  if (LGR.GroupCol >= 0) and (LGR.GroupCol < FColumns.Count) then
    LTitle := FColumns[LGR.GroupCol].Title;

  if LTitle <> '' then
    Result := LTitle + ': ' + LGR.GroupValue + '  (' + IntToStr(LGR.ChildCount) + ')'
  else
    Result := LGR.GroupValue + '  (' + IntToStr(LGR.ChildCount) + ')';
end;

function TCustomGrid.TakesGridCommands: Boolean;
begin
  Result := True;
end;

function TCustomGrid.CanGroup: Boolean;
begin
  { 가상 모드는 행을 그리드가 소유하지 않는다 — 묶을 대상이 없다. }
  Result := FDataMode = gdmInternal;
end;

procedure TCustomGrid.GroupByColumn(AColIndex: Integer);
begin
  if not CanGroup then
    Exit;

  if (AColIndex < 0) or (AColIndex >= FColumns.Count) then
    Exit;

  { 그룹화 불가 컬럼은 무시 }
  if not FColumns[AColIndex].CanGroup then
    Exit;

  if FGroupColumns.Contains(AColIndex) then
    Exit;

  FGroupColumns.Add(AColIndex);
  RebuildRows;
  UpdateScrollBars;
  Invalidate;
end;

procedure TCustomGrid.UngroupColumn(AColIndex: Integer);
begin
  if FGroupColumns.Remove(AColIndex) < 0 then
    Exit;

  FCollapsedGroups.Clear;
  { 주의: 그룹은 행 순서(정렬 맵)를 그룹 기준으로 다시 짜 놓는다. 풀 때 되돌리지 않으면 정렬 키가 없는데도
    화면 순서가 저장 순서와 달라, 「화면 순서 = 저장 순서」를 믿는 코드가 다른 행을 다룬다. DoSort 가 정렬 키대로
    맵을 다시 만들고 표시 행까지 다시 짠다. }
  DoSort;
  UpdateScrollBars;
  Invalidate;
end;

procedure TCustomGrid.ClearGrouping;
begin
  if FGroupColumns.Count = 0 then
    Exit;

  FGroupColumns.Clear;
  FCollapsedGroups.Clear;
  FDisplayRows.Clear;
  // 정렬 맵을 정렬 키대로 되돌리고, 표시 행(디테일을 쓰는 그리드)도 다시 짠다 — UngroupColumn 의 주의 참조.
  DoSort;

  var LNewRC := GetRowCount;
  if FRow >= LNewRC then
    FRow := Max(0, LNewRC - 1);
  if FTopRow >= LNewRC then
    FTopRow := Max(0, LNewRC - 1);

  UpdateScrollBars;
  Invalidate;
end;

procedure TCustomGrid.ExpandAllGroups;
begin
  if not IsGrouped then
    Exit;

  FCollapsedGroups.Clear;
  RebuildRows;
  UpdateScrollBars;
  Invalidate;
end;

procedure TCustomGrid.CollapseAllGroups;
begin
  if not IsGrouped then
    Exit;

  { 현재 최상위(Level=0) 그룹헤더 경로키만 수집하여 접힘 등록 }
  FCollapsedGroups.Clear;
  for var I := 0 to FDisplayRows.Count - 1 do
  begin
    var LDR := FDisplayRows[I];
    if (LDR.Kind = drGroupHeader) and (LDR.Level = 0) then
      FCollapsedGroups.AddOrSetValue(LDR.PathKey, True);
  end;

  RebuildRows;

  var LCnt := GetRowCount;
  if FRow >= LCnt then
    FRow := Max(0, LCnt - 1);
  if FTopRow >= LCnt then
    FTopRow := Max(0, LCnt - 1);

  UpdateScrollBars;
  Invalidate;
end;

{$ENDREGION}

{$REGION 'TGrid'}
function TGrid.UIARole: TUIARole;
begin
  Result := urDataGrid;
end;

function TGrid.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TGrid.UIAValue: string;
begin
  // 그리드 자체는 단일 Value 를 갖지 않는다.
  Result := '';
end;

function TGrid.UIAPatterns: TUIAPatterns;
begin
  // upScroll: IAccessibleScroll 구현과 짝 — 프로바이더가 둘 다 있을 때만 Scroll 패턴을 부착한다.
  // upSelection: 셀이 SelectionItem 을 광고하므로 컨테이너(루트)도 Selection 을 광고해야 정합이 맞다
  // (미광고 시 클라이언트가 "선택된 셀 열거"를 아예 못 했다).
  Result := [upGrid, upScroll, upSelection];
end;

function TGrid.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TGrid.UIAInvoke;
begin
  // 그리드 루트는 Invoke 대상 아님(no-op).
end;

function TGrid.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TGrid.UIAToggle;
begin
  // no-op.
end;

function TGrid.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TGrid.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TGrid.UIASelectedElements: TUIAElements;
begin
  { 주의: UIAElements 는 가시 행 범위만 담는다(전체 데이터셋 순회 금지). 선택이 스크롤 밖이면
    GetSelection 이 "선택 없음"으로 읽히므로, 여기서는 선택 목록에서 직접 만든다.
    담는 것이 선택된 셀뿐이라 전체 순회보다 훨씬 싸다. }
  Result := nil;

  var LColCount := FColumns.Count;
  if LColCount <= 0 then
  begin
    Exit;
  end;

  var LRowCount := GetRowCount;
  var LList := TList<TUIAElement>.Create;
  try
    if FSelectionMode <> smRow then
    begin
      { 셀 모드 — 선택 셀 좌표 스냅샷 그대로. }
      for var LCoord in GetSelectedCellsSnapshot do
      begin
        if (LCoord.Row < 0) or (LCoord.Row >= LRowCount) then
        begin
          Continue;
        end;

        if (LCoord.Col < 0) or (LCoord.Col >= LColCount) or (not FColumns[LCoord.Col].Visible) then
        begin
          Continue;
        end;

        LList.Add(BuildCellElement(LCoord.Col, LCoord.Row, True));
      end;
    end
    else
    begin
      { 행 모드 — 선택 행의 보이는 컬럼 전부가 선택 셀이다(화면 규칙과 동일). }
      for var I := 0 to SelectedRowCount - 1 do
      begin
        var LRow := SelectedRow[I];
        if (LRow < 0) or (LRow >= LRowCount) then
        begin
          Continue;
        end;

        for var LCol := 0 to LColCount - 1 do
        begin
          if not FColumns[LCol].Visible then
          begin
            Continue;
          end;

          LList.Add(BuildCellElement(LCol, LRow, True));
        end;
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function TGrid.BuildCellElement(ACol, AVisualRow: Integer;
  ASelected: Boolean): TUIAElement;
begin
  { 주의: 셀 요소 구성은 여기 한 곳 — UIAElements(가시 범위)와 UIASelectedElements(스크롤 밖
    선택 포함)가 같은 모양을 내야 한다. 두 벌이면 한쪽만 고쳐져 자동화가 보는 셀과
    화면이 갈라진다. Selected 만 호출자가 정한다(가시 루프는 미리 만든 집합을,
    선택 목록은 항상 True 를 넘긴다). }
  var LDataRow := VisualToDataRow(AVisualRow);
  var LColCount := FColumns.Count;
  var LCol := ACol;
  var LVisualRow := AVisualRow;

  var LText := Cells[LCol, LDataRow];
  if LText = NullMarker then
  begin
    LText := '';
  end;

  // 셀 사각형(client) → 스크린 좌표로 변환.
  var LClientRect := CellRect(LCol, LVisualRow);
  var LTopLeft := ClientToScreen(LClientRect.TopLeft);
  var LBotRight := ClientToScreen(LClientRect.BottomRight);

  Result := Default(TUIAElement);
  Result.Id := LVisualRow * LColCount + LCol;
  Result.Role := urCell;

  var LTitle := FColumns[LCol].Title;
  if LTitle <> '' then
  begin
    Result.Name := LTitle + ': ' + LText;
  end
  else
  begin
    Result.Name := LText;
  end;

  Result.Value := LText;
  Result.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
  // upValue 포함: 프래그먼트 ValuePattern 광고가 Patterns 조건부로 일반화되어도 셀 값 노출을 유지한다(무회귀).
  Result.Patterns := [upGridItem, upSelectionItem, upValue];
  Result.Row := LVisualRow;
  Result.Col := LCol;
  { 셀 AutomationId — <그리드 이름>.r<보이는 행>.<열 키>. UI 자동화가 「행 n 의 처방번호」로 바로 찾는다.
    행은 GetItem(row, col) 과 같은 보이는(visual) 행이다(정렬·묶음 뒤의 화면 순서). }
  Result.AutomationId := Format('%s.r%d.%s', [UIAGridKey, LVisualRow, UIAColumnKey(LCol)]);
  // 셀 편집 가능 여부(ValuePattern.SetValue / IsReadOnly 의 근거). 주의: TUIAElement.Editable 은
  // 제로필 False(=읽기전용)가 안전값이므로, 편집 가능한 셀에만 명시적으로 True 를 설정한다.
  Result.Editable := UIACellEditable(LVisualRow, LCol);

  // 체크박스 컬럼은 Toggle 패턴 + 실제 체크 상태를 노출한다(UIA 로 체크 토글 가능).
  if GetEffectiveEditorKind(LCol) = ekCheckBox then
  begin
    Result.Patterns := Result.Patterns + [upToggle];
    { 주의: <b>여기가 좁았다</b> — <c>'YES'</c> 를 빠뜨려 <b>UIA 가 체크된 셀을 꺼짐으로
      보고</b>했다(스크린리더가 "선택 안 됨" 이라고 읽는다). 판정은
      <see cref="GridIsChecked"/> 하나로 한다. }
    Result.Checked := GridIsChecked(LText);
  end;
  // 그리드 셀은 계층 트리의 최상위(플랫) 요소 — 프래그먼트 계층 Navigate 가 형제 인접·잎으로
  // 동작하도록 ParentId=-1 로 명시(Default 는 0 이므로 반드시 설정). 트리 파생(TTreeList)은
  // override 에서 트리 메타를 보강한다.
  Result.ParentId := -1;
  // 그리드 셀은 트리 계층 미해당 → Level=-1(Default 는 0 이므로 반드시 설정, UIA Level 오노출 방지).
  // 트리 파생(TTreeList)은 override 에서 실제 노드 Level 로 덮어쓴다.
  Result.Level := -1;
  // 그리드 셀은 항상 활성으로 노출.
  Result.Enabled := True;
  // 키보드 포커스 = 그리드가 포커스를 가졌고 이 셀이 현재 셀일 때(HasKeyboardFocus).
  Result.Focused := Focused and (FCol = LCol) and (FRow = LVisualRow);

  Result.Selected := ASelected;
end;

function TGrid.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
  LSelCellKeys: TDictionary<Int64, Byte>;
  LSelRowSet: TDictionary<Integer, Byte>;
  LColCount: Integer;
  LRowCount: Integer;
  LFirst: Integer;
  LLast: Integer;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 값복사 스냅샷을 반환한다.
  Result := nil;
  LColCount := FColumns.Count;
  if LColCount <= 0 then
  begin
    Exit;
  end;

  // 행이 0개여도 헤더 요소는 방출한다(컬럼명 확인·정렬은 빈 그리드에서도 가능해야 한다).
  LRowCount := GetRowCount;
  if LRowCount < 0 then
  begin
    LRowCount := 0;
  end;

  { 주의: 요소가 적으면 <b>전부</b> 낸다 — 스크롤 밖 행을 빼면 "세 번째 행을 고르라"가
    스크롤 위치에 따라 갈리고, 선택 통지도 반쪽이 된다.
    주의: 그리드는 <b>셀 단위</b>라 요소 수가 행×열이다 — 행 수로 재면 열이 많을 때
    한계를 훌쩍 넘는다. 곱으로 잰다. 대용량 그리드는 종전대로 가시 행만 순회한다
    (전체 데이터셋 순회 금지 — 성능). }
  if UIAEmitAll(LRowCount * LColCount) then
  begin
    LFirst := 0;
    LLast := LRowCount;
  end
  else
  begin
    LFirst := FTopRow;
    if LFirst < 0 then
    begin
      LFirst := 0;
    end;

    LLast := FTopRow + FVisibleRowCount;
    if LLast > LRowCount then
    begin
      LLast := LRowCount;
    end;
  end;

  LList := TList<TUIAElement>.Create;
  LSelCellKeys := TDictionary<Int64, Byte>.Create;
  LSelRowSet := TDictionary<Integer, Byte>.Create;
  try
    // ---- 헤더(컨테이너 1개 + 컬럼별 헤더 아이템) ----
    // 주의: 계층 규약: 헤더 컨테이너는 셀과 마찬가지로 ParentId=-1(루트 직속)이고, 헤더 아이템만
    // ParentId=헤더컨테이너Id 를 갖는다. 셀의 ParentId=-1 플랫 규약은 그대로라 IGridProvider.GetItem·
    // 셀 프래그먼트 조회·형제 탐색이 전혀 바뀌지 않는다. 헤더 요소는 Row=-1/Col=-1(컨테이너) 로 두어
    // GetItem(row>=0, col>=0) 의 선형 탐색에 절대 걸리지 않는다.
    if FShowHeader then
    begin
      var LHeadTop := GetExtraTopHeight;
      var LHeadBot := LHeadTop + HeaderTotalHeight;

      var LHdrTL := ClientToScreen(Point(IndicatorOffset, LHeadTop));
      var LHdrBR := ClientToScreen(Point(DataRight, LHeadBot));

      var LHeader := Default(TUIAElement);
      LHeader.Id := UIA_HEADER_BASE_ID;
      LHeader.Role := urHeader;
      LHeader.Bounds := TRect.Create(LHdrTL.X, LHdrTL.Y, LHdrBR.X, LHdrBR.Y);
      LHeader.Patterns := [];
      LHeader.Row := -1;
      LHeader.Col := -1;
      LHeader.Level := -1;
      LHeader.ParentId := -1;
      LHeader.Enabled := True;
      LList.Add(LHeader);

      for var LCol := 0 to LColCount - 1 do
      begin
        if not FColumns[LCol].Visible then
        begin
          Continue;
        end;

        var LColX := IndicatorOffset + ColLeft(LCol);
        if not IsFixedCol(LCol) then
        begin
          LColX := LColX - FScrollLeft;
        end;

        var LItemTL := ClientToScreen(Point(LColX, LHeadTop));
        var LItemBR := ClientToScreen(Point(LColX + Sc96(FColumns[LCol].Width), LHeadBot));

        var LItem := Default(TUIAElement);
        LItem.Id := UIA_HEADER_ITEM_BASE_ID + LCol;
        LItem.Role := urHeaderItem;

        var LCaption := FColumns[LCol].Title;
        if LCaption = '' then
        begin
          LCaption := FColumns[LCol].DataField;
        end;

        LItem.Name := LCaption;
        LItem.Value := LCaption;
        LItem.Bounds := TRect.Create(LItemTL.X, LItemTL.Y, LItemBR.X, LItemBR.Y);
        // Invoke = 정렬 토글(헤더 클릭과 동일). 정렬 불가 컬럼도 요소로는 노출하되 Invoke 는 no-op 이 된다.
        LItem.Patterns := [upInvoke];
        LItem.Row := -1;
        LItem.Col := LCol;
        LItem.AutomationId := Format('%s.header.%s', [UIAGridKey, UIAColumnKey(LCol)]);
        LItem.Level := -1;
        LItem.ParentId := UIA_HEADER_BASE_ID;
        LItem.Enabled := True;
        LList.Add(LItem);
      end;
    end;

    // 선택 상태를 사전 구축(셀 모드=셀 좌표 집합, 행 모드=행 집합). 모두 visual 좌표 기준.
    if FSelectionMode <> smRow then
    begin
      for var LCoord in GetSelectedCellsSnapshot do
      begin
        LSelCellKeys.AddOrSetValue(LCoord.ToKey, 0);
      end;
    end
    else
    begin
      for var I := 0 to SelectedRowCount - 1 do
      begin
        LSelRowSet.AddOrSetValue(SelectedRow[I], 0);
      end;
    end;

    for var LVisualRow := LFirst to LLast - 1 do
    begin
      { 데이터 행으로 바꾸지 않는다 — 선택 판정도 BuildCellElement 도 visual 좌표를
        쓴다(위 주석 참조). }
      for var LCol := 0 to LColCount - 1 do
      begin
        if not FColumns[LCol].Visible then
        begin
          Continue;
        end;

        var LCellSelected: Boolean;
        if FSelectionMode <> smRow then
        begin
          LCellSelected := ((FCol = LCol) and (FRow = LVisualRow)) or
            LSelCellKeys.ContainsKey(TCellCoord.Create(LCol, LVisualRow).ToKey);
        end
        else
        begin
          LCellSelected := (FRow = LVisualRow) or LSelRowSet.ContainsKey(LVisualRow);
        end;

        LList.Add(BuildCellElement(LCol, LVisualRow, LCellSelected));
      end;
    end;

    Result := LList.ToArray;
  finally
    LSelRowSet.Free;
    LSelCellKeys.Free;
    LList.Free;
  end;
end;

procedure TGrid.UIAElementInvoke(const AId: Integer);
var
  LHeaderCol: Integer;
begin
  // 컬럼 헤더 아이템 Invoke = 헤더 클릭(정렬 토글).
  if UIADecodeHeaderId(AId, LHeaderCol) then
  begin
    UIAHeaderSort(LHeaderCol);
    Exit;
  end;

  // 셀 활성화(옵션) — 선택으로 위임.
  UIAElementSelect(AId);
end;

function TGrid.UIAGridKey: string;
begin
  Result := Name;
  if Result = '' then
    Result := 'grid';
end;

function TGrid.UIAColumnKey(ACol: Integer): string;
begin
  { 데이터 필드 이름이 열 이름표다(캡션은 언어·표시가 바뀐다). 없으면 열 순번. }
  Result := FColumns[ACol].DataField;
  if Result = '' then
    Result := 'c' + IntToStr(ACol);
end;

function TGrid.UIADecodeHeaderId(const AId: Integer; out ACol: Integer): Boolean;
begin
  ACol := -1;
  Result := False;

  if AId < UIA_HEADER_ITEM_BASE_ID then
  begin
    Exit;
  end;

  var LCol := AId - UIA_HEADER_ITEM_BASE_ID;
  if (LCol < 0) or (LCol >= FColumns.Count) then
  begin
    Exit;
  end;

  ACol := LCol;
  Result := True;
end;

procedure TGrid.UIAHeaderSort(const ACol: Integer);
begin
  if not (goSorting in FOptions) then
  begin
    Exit;
  end;

  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  if not FColumns[ACol].Sortable then
  begin
    Exit;
  end;

  // 정렬 순환(없음→오름차순→내림차순→없음). SortByColumn 이 다른 컬럼의 정렬 키·뷰 선택을 정리한다.
  case FColumns[ACol].SortOrder of
    soNone:
      SortByColumn(ACol, soAscending);
    soAscending:
      SortByColumn(ACol, soDescending);
  else
    SortByColumn(ACol, soNone);
  end;

  if Assigned(FOnHeaderClick) then
  begin
    FOnHeaderClick(Self, ACol);
  end;
end;

function TGrid.UIACanSelectMultiple: Boolean;
begin
  Result := goMultiSelect in FOptions;
end;

function TGrid.UIAElementAddToSelection(const AId: Integer): Boolean;
var
  LRow: Integer;
  LCol: Integer;
begin
  Result := False;

  if not UIADecodeId(AId, LRow, LCol) then
  begin
    Exit;
  end;

  // 다중 선택이 꺼져 있으면 "추가"는 불가 — 조용히 단일 선택으로 격하하지 않고 실패를 보고한다
  // (프로바이더가 UIA_E_INVALIDOPERATION 으로 매핑).
  if not (goMultiSelect in FOptions) then
  begin
    Exit;
  end;

  if FSelectionMode = smRow then
  begin
    if not FSelectedRows.Contains(LRow) then
    begin
      FSelectedRows.Add(LRow);
    end;
  end
  else
  begin
    FSelection.AddRange(TGridRange.Cell(LCol, LRow));
  end;

  Invalidate;
  Result := True;
end;

function TGrid.UIAElementRemoveFromSelection(const AId: Integer): Boolean;
var
  LRow: Integer;
  LCol: Integer;
begin
  Result := False;

  if not UIADecodeId(AId, LRow, LCol) then
  begin
    Exit;
  end;

  if FSelectionMode = smRow then
  begin
    FSelectedRows.Remove(LRow);
    // 현재 행/셀은 선택 집합과 무관하게 항상 Selected 로 보고된다(UIAElements 규약) — 해제할 수 없으므로
    // 정직하게 실패를 보고한다(거짓 성공 금지).
    Result := FRow <> LRow;
  end
  else
  begin
    FSelection.RemoveRange(TGridRange.Cell(LCol, LRow));
    Result := (FRow <> LRow) or (FCol <> LCol);
  end;

  Invalidate;
end;

procedure TGrid.UIAElementSetFocus(const AId: Integer);
var
  LHeaderCol: Integer;
begin
  if CanFocus then
  begin
    SetFocus;
  end;

  // 헤더 아이템은 현재 셀 개념이 없다 — 컨트롤 포커스만 준다.
  if UIADecodeHeaderId(AId, LHeaderCol) then
  begin
    Exit;
  end;

  // 셀 포커스 = 현재 셀 이동(키보드 포커스는 그리드 컨트롤이 보유).
  // 주의: 선택 집합은 건드리지 않는다 — UIA 클라이언트는 SelectionItem 패턴 조작(Select/AddToSelection)
  //  직전에 항상 대상 요소에 SetFocus 를 먼저 건다. 여기서 선택을 갈아엎으면 AddToSelection 이
  //  누적되지 못하고 매번 단일 선택으로 무너진다.
  UIAMoveCurrentCell(AId);
end;

procedure TGrid.UIAMoveCurrentCell(const AId: Integer);
var
  LColCount: Integer;
  LRow: Integer;
  LCol: Integer;
begin
  LColCount := FColumns.Count;
  if LColCount <= 0 then
  begin
    Exit;
  end;

  // Id → (visual)Row/Col 역산.
  LRow := AId div LColCount;
  LCol := AId mod LColCount;

  if (LCol < 0) or (LCol >= FColumns.Count) then
  begin
    Exit;
  end;

  if (LRow < 0) or (LRow >= GetRowCount) then
  begin
    Exit;
  end;

  // 현재 셀 이동. SetCol/SetRow 가 스크롤·재그리기·이벤트를 처리한다.
  Col := LCol;
  Row := LRow;
end;

procedure TGrid.UIAElementSelect(const AId: Integer);
var
  LColCount: Integer;
  LRow: Integer;
  LCol: Integer;
begin
  LColCount := FColumns.Count;
  if LColCount <= 0 then
  begin
    Exit;
  end;

  LRow := AId div LColCount;
  LCol := AId mod LColCount;

  if (LCol < 0) or (LCol >= FColumns.Count) then
  begin
    Exit;
  end;

  if (LRow < 0) or (LRow >= GetRowCount) then
  begin
    Exit;
  end;

  // 현재 셀 이동 + UIA Select 계약(= 나머지 선택을 모두 해제하고 이 요소만 선택)을 선택 집합에도
  // 반영한다. 현재 셀만 옮기고 집합을 비워두면, 이후 SetFocus 로 현재 셀이 다른 곳으로 옮겨질 때
  // 앞서 Select 한 셀이 선택 목록에서 조용히 사라진다(GetSelection 이 항상 1개만 보고).
  UIAMoveCurrentCell(AId);

  if FSelectionMode = smRow then
  begin
    // SetRow 가 이미 FSelectedRows 를 [현재 행] 하나로 재설정한다.
    Exit;
  end;

  FSelection.SelectRange(TGridRange.Cell(LCol, LRow));
  Invalidate;
end;

procedure TGrid.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 그리드 셀은 확장/축소 개념 없음(no-op). 트리 계열 하위에서 override.
end;

function TGrid.UIASelected: Boolean;
begin
  // 그리드 루트는 선택 항목형 컨트롤 아님.
  Result := False;
end;

procedure TGrid.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TGrid.UIAElementToggle(const AId: Integer);
var
  LRow: Integer;
  LCol: Integer;
begin
  if not UIADecodeId(AId, LRow, LCol) then
  begin
    Exit;
  end;

  // 체크박스 컬럼만 토글 대상(그 외 셀은 upToggle 미광고).
  if GetEffectiveEditorKind(LCol) <> ekCheckBox then
  begin
    Exit;
  end;

  // ToggleBoolean 은 현재 셀(FCol/FRow)을 대상으로 하므로 먼저 셀을 이동한다(CanEdit 도 현재 셀 기준).
  Col := LCol;
  Row := LRow;

  if (FCol <> LCol) or (FRow <> LRow) then
  begin
    Exit;
  end;

  // ToggleBoolean 의 300ms 디바운스는 더블클릭 2회 토글 방지용이다 — UIA 는 사용자 더블클릭이
  // 아니므로, 연속 토글이 조용히 무시되지 않도록 디바운스를 해제하고 정식 경로를 호출한다.
  FLastToggleTick := 0;
  ToggleBoolean;
end;

function TGrid.UIADecodeId(const AId: Integer; out ARow, ACol: Integer): Boolean;
begin
  ARow := -1;
  ACol := -1;
  Result := False;

  var LColCount := FColumns.Count;
  if (LColCount <= 0) or (AId < 0) then
  begin
    Exit;
  end;

  // 헤더 요소 Id 대역은 셀이 아니다(UIADecodeHeaderId 담당).
  if AId >= UIA_HEADER_BASE_ID then
  begin
    Exit;
  end;

  // Id 인코딩: 가시행 * 컬럼수 + 컬럼(UIAElements 와 동일).
  ARow := AId div LColCount;
  ACol := AId mod LColCount;

  if (ARow < 0) or (ARow >= GetRowCount) then
  begin
    Exit;
  end;

  Result := True;
end;

function TGrid.UIACellEditable(const ARow, ACol: Integer): Boolean;
begin
  Result := False;

  if goReadOnly in FOptions then
  begin
    Exit;
  end;

  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  if FColumns[ACol].ReadOnly then
  begin
    Exit;
  end;

  if FColumns[ACol].ColumnType = ctBlob then
  begin
    Exit;
  end;

  if (ARow < 0) or (ARow >= GetRowCount) then
  begin
    Exit;
  end;

  // 그룹 헤더 행은 편집 불가.
  if IsGrouped and IsGroupRow(ARow) then
  begin
    Exit;
  end;

  // 삭제 마킹된 행은 편집 불가.
  if (FChangeTracker <> nil) and (FChangeTracker.GetRowState(MapRow(ARow)) = rsDeleted) then
  begin
    Exit;
  end;

  // 주의: OnCanEdit 은 여기서 호출하지 않는다 — 스냅샷은 가시 셀 전체를 훑으므로 사용자 핸들러를
  // 대량 호출하게 된다. 실제 쓰기 시점의 CanEdit 이 OnCanEdit 을 포함해 최종 판정한다.
  Result := True;
end;

procedure TGrid.UIAElementSetValue(const AId: Integer; const AValue: string);
var
  LRow: Integer;
  LCol: Integer;
  LDataRow: Integer;
  LOldValue: string;
begin
  if not UIADecodeId(AId, LRow, LCol) then
  begin
    Exit;
  end;

  if not UIACellEditable(LRow, LCol) then
  begin
    Exit;
  end;

  // 현재 셀을 대상 셀로 이동(스크롤·이벤트 포함) 후 CanEdit(OnCanEdit 포함)으로 최종 확인한다.
  Col := LCol;
  Row := LRow;

  if (FCol <> LCol) or (FRow <> LRow) then
  begin
    Exit;
  end;

  if not CanEdit then
  begin
    Exit;
  end;

  // 인플레이스 에디터를 흉내내지 않고, 에디터 커밋(HideEditor)과 동일한 정식 경로를 사용한다:
  // 변경 추적(ChangeTracker) → SetCell(내부 모드는 셀 배열, 가상 모드는 OnSetCellText).
  LDataRow := MapRow(FRow);
  if LDataRow < 0 then
  begin
    Exit;
  end;

  LOldValue := GetCell(LCol, LDataRow);
  if FChangeTracker <> nil then
  begin
    FChangeTracker.TrackCellChange(LCol, LDataRow, LOldValue, AValue);
  end;

  SetCell(LCol, LDataRow, AValue);
  DoEditCommitted(LCol, LDataRow, LOldValue, AValue);
  Invalidate;
end;

function TGrid.UIAGridRowCount: Integer;
begin
  // 스냅샷(가시 행)이 아니라 컨트롤의 실제 총 행수(정렬/필터/그룹 반영 후 표시 행수).
  Result := GetRowCount;
end;

function TGrid.UIAGridColumnCount: Integer;
begin
  // 숨겨진 컬럼을 포함한 전체 컬럼 수 — 요소 Id/Col 인덱스 공간과 일치시킨다.
  // (숨겨진 컬럼의 셀은 방출되지 않으므로 GetItem 이 nil 을 반환한다.)
  Result := FColumns.Count;
end;

procedure TGrid.UIAGridScrollCellIntoView(const ARow, ACol: Integer);
begin
  MakeCellVisible(ACol, ARow);
end;

procedure TGrid.UIAElementScrollIntoView(const AId: Integer);
var
  LRow: Integer;
  LCol: Integer;
begin
  if not UIADecodeId(AId, LRow, LCol) then
  begin
    Exit;
  end;

  MakeCellVisible(LCol, LRow);
end;

function TGrid.UIAScrollInfo: TUIAScrollInfo;
begin
  Result := Default(TUIAScrollInfo);
  // -1 = UIA_ScrollPatternNoScroll(해당 축 스크롤 불가). 뷰 크기는 100%(전체가 보임).
  Result.HorizontalScrollPercent := -1;
  Result.VerticalScrollPercent := -1;
  Result.HorizontalViewSize := 100;
  Result.VerticalViewSize := 100;

  // 수직 — 행 단위. 최대 TopRow 는 SetTopRow 가 가변 행높이로 다시 클램프하므로 근사치로 충분하다.
  var LRowCount := GetRowCount;
  if (LRowCount > 0) and (FVisibleRowCount > 0) and (LRowCount > FVisibleRowCount) then
  begin
    Result.VerticallyScrollable := True;
    var LMaxTop := LRowCount - FVisibleRowCount;
    Result.VerticalScrollPercent := Min(100.0, Max(0.0, FTopRow * 100 / LMaxTop));
    Result.VerticalViewSize := Min(100.0, FVisibleRowCount * 100 / LRowCount);
  end;

  // 수평 — 픽셀 단위(전체 컬럼 너비 vs 데이터 표시 영역 너비).
  var LViewWidth := DataRight - IndicatorOffset;
  var LTotalWidth := GetTotalColumnsWidth;
  if (LViewWidth > 0) and (LTotalWidth > LViewWidth) then
  begin
    Result.HorizontallyScrollable := True;
    var LMaxLeft := LTotalWidth - LViewWidth;
    Result.HorizontalScrollPercent := Min(100.0, Max(0.0, FScrollLeft * 100 / LMaxLeft));
    Result.HorizontalViewSize := Min(100.0, LViewWidth * 100 / LTotalWidth);
  end;
end;

procedure TGrid.UIAScroll(const AHorz, AVert: TUIAScrollAmount);
begin
  // 수직 — 소증분=1행, 대증분=1페이지.
  case AVert of
    saSmallDecrement:
      TopRow := FTopRow - 1;
    saSmallIncrement:
      TopRow := FTopRow + 1;
    saLargeDecrement:
      TopRow := FTopRow - Max(1, FVisibleRowCount);
    saLargeIncrement:
      TopRow := FTopRow + Max(1, FVisibleRowCount);
  end;

  // 수평 — 소증분=40px(휠/키보드와 동일), 대증분=표시 영역 1페이지.
  var LViewWidth := DataRight - IndicatorOffset;
  var LMaxLeft := Max(0, GetTotalColumnsWidth - LViewWidth);
  var LNewLeft := FScrollLeft;
  case AHorz of
    saSmallDecrement:
      LNewLeft := FScrollLeft - 40;
    saSmallIncrement:
      LNewLeft := FScrollLeft + 40;
    saLargeDecrement:
      LNewLeft := FScrollLeft - Max(40, LViewWidth);
    saLargeIncrement:
      LNewLeft := FScrollLeft + Max(40, LViewWidth);
  end;

  LNewLeft := Max(0, Min(LNewLeft, LMaxLeft));
  if LNewLeft <> FScrollLeft then
  begin
    FScrollLeft := LNewLeft;
    UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TGrid.UIAScrollToPercent(const AHorzPercent, AVertPercent: Double);
begin
  // 음수(UIA_ScrollPatternNoScroll)는 해당 축 변경 없음.
  if AVertPercent >= 0 then
  begin
    var LRowCount := GetRowCount;
    var LMaxTop := Max(0, LRowCount - FVisibleRowCount);
    TopRow := Round(Min(100.0, AVertPercent) / 100 * LMaxTop);
  end;

  if AHorzPercent >= 0 then
  begin
    var LViewWidth := DataRight - IndicatorOffset;
    var LMaxLeft := Max(0, GetTotalColumnsWidth - LViewWidth);
    var LNewLeft := Round(Min(100.0, AHorzPercent) / 100 * LMaxLeft);
    if LNewLeft <> FScrollLeft then
    begin
      FScrollLeft := LNewLeft;
      UpdateScrollBars;
      Invalidate;
    end;
  end;
end;

function TGrid.UIARange: TUIARange;
begin
  // 그리드는 RangeValue 패턴 미지원(Grid/Selection 패턴 사용) — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TGrid.UIARangeSetValue(const AValue: Double);
begin
  // 그리드는 RangeValue 패턴 미지원 — 무동작.
end;

function TGrid.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TGrid.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;
{$ENDREGION}

{$REGION 'TCustomGrid (IEditTarget)'}
function TCustomGrid.CanCut: Boolean;
begin
  { 잘라내기는 지우기까지다 — 편집이 막힌 그리드에서는 복사만 된다. }
  Result := CanCopy and CanEdit;
end;

function TCustomGrid.CanCopy: Boolean;
begin
  Result := (FColumns.Count > 0) and (GetRowCount > 0);
end;

function TCustomGrid.CanPaste: Boolean;
begin
  Result := CanEdit and Clipboard.HasFormat(CF_UNICODETEXT);
end;

function TCustomGrid.CanDelete: Boolean;
begin
  Result := CanEdit and (SelectedRowCount > 0);
end;

function TCustomGrid.CanSelectAll: Boolean;
begin
  Result := GetRowCount > 0;
end;

procedure TCustomGrid.EditCut;

  function BlankCell(ACol, AViewRow, ADataRow: Integer): TGridCellWrite;
  begin
    Result := Default(TGridCellWrite);
    Result.Col := ACol;
    Result.DataRow := ADataRow;
    Result.ViewRow := AViewRow;
  end;

begin
  { 그리드에는 '잘라내기' 가 따로 없다 — 복사한 뒤 지운다(셀 편집기가 열려 있지 않을 때). }
  CopyToClipboard;

  { 주의: 칸 선택이면 행을 지우지 않고 고른 칸만 비운다 — EditDelete 는 고른 <b>행</b>만 보므로 칸 범위에서는
    아무것도 지우지 않아 잘라내기가 복사와 같아진다. }
  if (FSelectionMode <> smRow) and (FSelectedRows.Count = 0) then
  begin
    var LList := autofree TList<TGridCellWrite>.Create;
    if FSelection.RangeCount > 0 then
    begin
      var LBounds := FSelection.Bounds;
      for var R := LBounds.Top to LBounds.Bottom do
      begin
        var LDataRow := MapRow(R);
        if (LDataRow < 0) or IsAppendRow(LDataRow) then
        begin
          Continue;
        end;

        for var C := LBounds.Left to LBounds.Right do
        begin
          if FSelection.Contains(C, R) and IsColumnDisplayed(C) then
          begin
            LList.Add(BlankCell(C, R, LDataRow));
          end;
        end;
      end;
    end
    else
    if (FCol >= 0) and (FRow >= 0) and (MapRow(FRow) >= 0) then
    begin
      LList.Add(BlankCell(FCol, FRow, MapRow(FRow)));
    end;

    var LWrites := LList.ToArray;
    var LRefused: TArray<TGridRefusedCell> := nil;
    var LChanged: Integer;
    if WroteRows(LWrites, LRefused, 0, True, LChanged) then
    begin
      Invalidate;

      Exit;
    end;

    BeginUndoBatch;
    try
      BeginUpdate;
      try
        for var LWrite in LWrites do
        begin
          EditCellValue(LWrite.Col, LWrite.DataRow, '');
        end;
      finally
        EndUpdate;
      end;
    finally
      EndUndoBatch;
    end;

    Invalidate;

    Exit;
  end;

  EditDelete;
end;

procedure TCustomGrid.EditCopy;
begin
  CopyToClipboard;
end;

procedure TCustomGrid.EditPaste;
begin
  if not (goReadOnly in FOptions) then
  begin
    PasteText(Clipboard.AsText, True);
  end;
end;

procedure TCustomGrid.EditDelete;
begin
  { 선택된 행을 뒤에서부터 지운다 — 앞에서 지우면 남은 인덱스가 밀린다.
    각 삭제가 되돌리기에 남으므로 실수해도 복구된다. }
  if SelectedRowCount = 0 then
  begin
    Exit;
  end;

  { 주의: 선택은 <b>화면 행</b> 번호이고 삭제는 <b>데이터 행</b> 번호를 받는다. 정렬·필터·그룹 상태에서 화면 번호를
    그대로 넘기면 고른 행이 아닌 다른 레코드가 지워진다. SelectedDataRows 가 바꿔 주고, DeleteRows 가
    한 묶음의 실행 취소로 지운다. }
  DeleteRows(SelectedDataRows);
end;

procedure TCustomGrid.EditSelectAll;
begin
  SelectAll;
end;
{$ENDREGION}

{$REGION 'TCustomGrid (IExportTarget)'}
function TCustomGrid.CanExport(AFormat: TExportFormat): Boolean;
begin
  Result := (AFormat in [exCsv, exHtml, exXlsx]) and (GetRowCount > 0);
end;

procedure TCustomGrid.ExportFile(AFormat: TExportFormat; const AFileName: string);
begin
  case AFormat of
    exCsv:
      ExportToCSV(AFileName);
    exHtml:
      ExportToHtml(AFileName);
    exXlsx:
      ExportToXlsx(AFileName);
  end;
end;
{$ENDREGION}

var
  GridResStrings: array[0..12] of TResStringItem;

initialization
  GridResStrings[0].Res := @SGridImageFilter; GridResStrings[0].Name := 'SGridImageFilter';
  GridResStrings[1].Res := @SGridFilterRebuildFormat; GridResStrings[1].Name := 'SGridFilterRebuildFormat';
  GridResStrings[2].Res := @SGridFilterTreeRootNotGroup; GridResStrings[2].Name := 'SGridFilterTreeRootNotGroup';
  GridResStrings[3].Res := @SGridLookupKeyFieldNotFoundFormat; GridResStrings[3].Name := 'SGridLookupKeyFieldNotFoundFormat';
  GridResStrings[4].Res := @SGridLookupDisplayFieldFallbackFormat; GridResStrings[4].Name := 'SGridLookupDisplayFieldFallbackFormat';
  GridResStrings[5].Res := @SGridLookupListTruncatedFormat; GridResStrings[5].Name := 'SGridLookupListTruncatedFormat';
  GridResStrings[6].Res := @SGridLookupListEmptyFormat; GridResStrings[6].Name := 'SGridLookupListEmptyFormat';
  GridResStrings[7].Res := @SGridLookupListStoppedFormat; GridResStrings[7].Name := 'SGridLookupListStoppedFormat';
  GridResStrings[8].Res := @SGridPasteCellsChangedFormat; GridResStrings[8].Name := 'SGridPasteCellsChangedFormat';
  GridResStrings[9].Res := @SGridFilterCommitFormat; GridResStrings[9].Name := 'SGridFilterCommitFormat';
  GridResStrings[10].Res := @SGridFilterInputFormat; GridResStrings[10].Name := 'SGridFilterInputFormat';
  GridResStrings[11].Res := @SGridColorCountMismatch; GridResStrings[11].Name := 'SGridColorCountMismatch';
  GridResStrings[12].Res := @SGridPasteOverflowDroppedFormat; GridResStrings[12].Name := 'SGridPasteOverflowDroppedFormat';
  RegisterLangStrings('Vcl.Grid', GridResStrings);
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TGrid]);
  { TGridColors 를 TColor 배열로 훑는 코드(SetColors/InitThemeColors)가 성립하는지
    확인한다. 멤버를 추가하고 GRID_COLOR_COUNT 를 안 늘리면 여기서 걸린다 —
    안 걸리면 새 멤버가 조용히 오버라이드 대상에서 빠진다. }
  Assert(SizeOf(TGridColors) = GRID_COLOR_COUNT * SizeOf(TColor),
    SRes(@SGridColorCountMismatch));

finalization
  UnregisterLangStrings(GridResStrings);

end.
