/// <summary>
///   그리드를 <c>TDataSource</c> 에 붙이는 배선. 그리드 클래스에서 떼어 낸 것이다.
/// </summary>
/// <remarks>
///   주의: <c>TDBGrid</c>(평면)와 <c>TDBBandGrid</c>(밴드)는 상속 계보가 갈라져 있어
///   — 각각 <c>TGrid</c>·<c>TBandGrid</c> 를 상속한다 — 단일 상속으로는 DB 배선을
///   나눠 가질 수 없다. 그래서 배선을 <b>가지고 있는 것</b>으로 둔다. 그리드는 얇은
///   껍데기가 되어 재정의 몇 개만 이쪽으로 넘긴다.
///
///   이 클래스는 그리드의 <b>공개 API 만</b> 쓴다(<c>Columns</c>·<c>Row</c>·
///   <c>RowCount</c>·<c>Options</c>·<c>Invalidate</c>). 편집기 제어처럼 보호 영역이
///   필요한 일은 그리드 쪽 재정의에 남는다.
/// </remarks>
unit Vcl.GridDataBinder;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Rtti,
  System.Generics.Collections,
  Winapi.Windows,
  Data.DB,
  System.Async,
  System.DataBinding,
  System.Decimals,
  Vcl.Grid;
{$ENDREGION}

type
  TGridDataBinder = class;

/// <summary>필드의 값이 수나 날짜면 그 종류, 아니면 <c>gvkText</c>.</summary>
/// <param name="ACursor">필드를 읽는 커서. nil 이면 <c>gvkText</c>.</param>
/// <param name="AField">커서의 필드 인덱스.</param>
function CursorValueKind(const ACursor: IDataCursor; AField: Integer): TGridValueKind;
/// <summary>수나 날짜 필드의 값을 읽는다. 서식을 거치지 않는다.</summary>
/// <param name="ACursor">필드를 읽는 커서.</param>
/// <param name="AField">커서의 필드 인덱스.</param>
/// <param name="ARecNo">0-based 레코드 번호. -1 이면 현재 레코드를 옮기지 않고 읽는다(편집 중인 값도).</param>
/// <returns>비어 있으면 <c>gvkEmpty</c>, 수도 날짜도 아닌 필드면 <c>gvkText</c>.</returns>
function CursorCellValue(const ACursor: IDataCursor; AField: Integer; ARecNo: Integer = -1): TGridCellValue;
/// <summary>필드의 표시 글에 입혀지는 서식(<c>DisplayFormat</c>). 없으면 빈 글.</summary>
function FieldDisplayFormat(AField: TField): string;

type

  /// <summary>데이터셋 이벤트를 바인더로 위임하는 내부 TDataLink.</summary>
  TGridBinderDataLink = class(TDataLink)
  strict private
    FBinder: TGridDataBinder;
  protected
    procedure ActiveChanged; override;
    procedure DataSetChanged; override;
    procedure DataSetScrolled(ADistance: Integer); override;
    procedure EditingChanged; override;
    procedure LayoutChanged; override;
    procedure RecordChanged(AField: TField); override;
    procedure UpdateData; override;
  public
    constructor Create(ABinder: TGridDataBinder);
  end;

  /// <summary>data-aware 그리드 동작 옵션.</summary>
  TDBGridOption = (
    dgEditing,        // 인셀 편집 허용
    dgConfirmDelete,  // 삭제 확인 대화상자
    dgCancelOnExit    // 빈 삽입행에서 이탈 시 자동 Cancel
  );
  /// <summary>셀 편집 허용, 레코드 삭제 확인, 빈 삽입행 이탈 시 자동 취소를 정하는 옵션 집합.</summary>
  TDBGridOptions = set of TDBGridOption;

  /// <summary>그리드와 데이터셋을 잇는 배선 일체.</summary>
  TGridDataBinder = class
  strict private
    FGrid: TCustomGrid;
    FDataLink: TGridBinderDataLink;
    FOptions: TDBGridOptions;
    FAutoColumns: Boolean;
    /// 선택 행 → 데이터셋 이동 중인지(스크롤 알림이 되돌아와 무한 반복하는 것을 막는다)
    FSyncingRow: Boolean;
    { 데이터셋이 편집·삽입 상태로 들어간 순간의 그리드 행. 그 행을 떠날 때 확정한다. -1 = 편집 중이 아님. }
    FEditGridRow: Integer;
    /// 셀 텍스트를 읽으려고 커서를 옮기는 중인지(그 사이의 동기화를 막는다)
    FReadingCells: Boolean;
    FUpdatingField: Boolean;
    { 읽어 둔 칸 글자(행·필드 → 글자)와, 그리는 동안의 스캔 상태. HandleGetCellText 참조. }
    FCellCache: TDictionary<Int64, string>;
    { 읽어 둔 칸의 값 — FCellCache 와 함께 비운다 }
    FValueCache: TDictionary<Int64, TGridCellValue>;
    FPaintDepth: Integer;
    FPaintScanOpen: Boolean;
    FPaintPrevReading: Boolean;
    { 나눠 가져오는 데이터셋(FetchMoreRows 참조) — 클래스마다 한 번 찾아 둔 멤버와, 미뤄 둔 가져오기. }
    FRtti: TRttiContext;
    FFetchClass: TClass;
    FFetchEofProp: TRttiProperty;
    FFetchNextMethod: TRttiMethod;
    FFetchQueued: Boolean;
    FAlive: IAliveToken;
    /// <summary>
    ///   값 접근 경로. <b>그리드는 필드가 아니라 이것만 본다.</b>
    /// </summary>
    /// <remarks>
    ///   주의: 스캔 규칙(<c>DisableControls</c>·<c>RecNo</c> 복원·편집 중 이동 금지)이 전부 이
    ///   어댑터 안에 있다. 그리드가 직접 <c>TField</c> 를 훑던 시절에는 같은 규칙이 여기
    ///   흩어져 있었고, 셋 다 실제 버그를 겪고 나서야 하나씩 붙은 것들이다.
    ///   레코드 <b>생성·삭제</b>는 여전히 데이터셋을 직접 다룬다 — 계약에 넣을 만큼
    ///   일반적이지 않고, 그리드는 어차피 <c>TDataSource</c> 를 아는 컴포넌트다.
    /// </remarks>
    FCursor: IDataCursor;
    { StandOnRow: 처리기가 그리는 동안 필드가 읽는 데이터 행(-1 = 없음)과 거기 선 방법 }
    FStandRow: Integer;
    FStandHow: (shLive, shLooked, shMoved);
    { 같은 커서의 값 읽기 — 칸마다 인터페이스를 묻지 않는다 }
    FNumbers: IDecimalCursor;
    { 열마다 지난번에 찾은 필드. 이름이 그대로인지 보고 쓴다 }
    FFieldHints: TArray<Integer>;
    /// 커서가 만들어질 때의 데이터셋(바뀌면 커서를 다시 만든다)
    FCursorDataSet: TDataSet;
    procedure AutoCreateColumns;
    procedure ForgetCells;
    procedure OpenPaintScan(const ACursor: IDataCursor);
    { 데이터셋의 현재 레코드가 그 행이고 편집 중이다 — 치고 있는 값은 거기서만 읽힌다 }
    function  IsEditedRow(const ACursor: IDataCursor; ARow: Integer): Boolean;
    { 칸의 글을 이 바인더가 주는지. 앱이 OnGetCellText 를 바꿔 끼웠으면 False: 그때는 보이는 그 글이 값이다 }
    function  GivesCellText: Boolean;
    function  GetDataSource: TDataSource;
    procedure SetDataSource(AValue: TDataSource);
  public
    constructor Create(AGrid: TCustomGrid);
    destructor Destroy; override;

    /// <summary>현재 데이터셋에 대한 커서. 없으면 nil.</summary>
    function  Cursor: IDataCursor;
    /// <summary>컬럼의 <c>DataField</c> 에 대응하는 커서 필드 인덱스. 없으면 -1.</summary>
    /// <param name="ACol">컬럼 인덱스.</param>
    function  FieldIndexOfColumn(ACol: Integer): Integer;
    /// <summary>레코드 수에 맞춰 그리드 행 수를 맞춘다(편집 가능하면 append 행 하나 더).</summary>
    /// <summary>데이터셋이 바뀌었다 — 그리드가 캐시한 집계를 버리게 하고 다시 그린다.</summary>
    procedure RefreshGrid;
    procedure RefreshRowCount;
    /// <summary>화면이 가져온 행의 끝에 닿았으면 다음 묶음을 가져오게 예약한다.</summary>
    procedure QueueFetchIfNearEnd;
    /// <summary>원본에 행이 더 남았으면 다음 묶음을 가져온다. 가져왔으면 True.</summary>
    function  FetchMoreRows: Boolean;

    { --- 그리드 이벤트에 연결되는 핸들러 --- }
    /// <summary>셀에 연결된 필드의 표시 문자열을 읽는다. 편집·삽입 중인 현재 행은 미확정 값을 읽는다.</summary>
    /// <param name="AText">읽은 문자열. 필드가 없거나 행을 읽을 수 없으면 빈 문자열.</param>
    /// <remarks>주의: 편집·삽입 중에는 다른 행으로 이동할 수 없어 그 행의 셀이 빈 문자열로 표시될 수 있다.</remarks>
    procedure HandleGetCellText(ASender: TObject; ACol, ARow: Integer; var AText: string);
    /// <summary>열이 정하지 않은 범위를 필드의 것으로 채운다.</summary>
    procedure AddLimits(ACol: Integer; var AContext: TInplaceEditContext);
    /// <summary>다른 레코드를 편집하고 있어 이 행에 쓸 수 없으면 그 까닭. 데이터셋은 한 번에 레코드 하나만 편집한다.</summary>
    function  RowWriteError(ARow: Integer): string;
    /// <summary>레코드가 아직 없는 맨 아래 새 행인가.</summary>
    function  IsAppendRow(ARow: Integer): Boolean;
    /// <summary>이 열이 실수 필드를 보이는지. 그러면 합계와 서식도 실수로 한다.</summary>
    function  IsRealColumn(ACol: Integer): Boolean;
    /// <summary>이 열이 보이는 필드의 값이 무엇인지. 앱이 글을 정하면(<c>OnGetCellText</c>, 필드의 <c>OnGetText</c>) <c>gvkText</c>.</summary>
    function  ColumnValueKind(ACol: Integer): TGridValueKind;
    /// <summary>수나 날짜 필드의 값을 읽는다. 보이는 글은 서식에 맞춰 반올림되어 있어 셈에 쓸 수 없다.</summary>
    /// <returns>이 열이 그런 필드를 보이면 True. False 면 그리드가 글을 읽는다.</returns>
    function  ReadValue(ACol, ARow: Integer; out AValue: TGridCellValue): Boolean;
    /// <summary>칸의 글에 입혀진 필드의 서식. 앱이 <c>OnGetCellText</c> 를 바꿔 끼웠으면 빈 글.</summary>
    function  ShownFormat(ACol: Integer): string;
    /// <summary>편집 가능한 셀의 입력을 필드에 반영하고, 하단 추가 행에 처음 값을 입력하면 새 레코드를 삽입한다.</summary>
    /// <remarks>셀 값을 반영한 뒤에도 데이터셋의 <c>Post</c> 는 행을 벗어날 때까지 미룬다.</remarks>
    procedure HandleSetCellText(ASender: TObject; ACol, ARow: Integer; const AText: string);

    { --- 그리드 재정의에서 불러 주는 지점 --- }
    /// <summary>
    ///   선택 행이 바뀌면 데이터셋의 현재 레코드도 그 행으로 옮긴다.
    /// </summary>
    /// <remarks>
    ///   주의: 이것이 없으면 <b>같은 DataSource 에 붙은 편집 컨트롤이 그리드 선택을 따라오지 않는다</b>
    ///   — data-aware 그리드의 존재 이유가 사라진다. 셀을 읽을 때도 RecNo 를 옮기므로
    ///   (<c>HandleGetCellText</c>) 그리기가 끝난 커서 위치가 곧 "현재 레코드" 가 되어
    ///   버렸다: 화면은 1행을 고른 채인데 편집기에는 마지막 레코드가 떠 있었다.
    /// </remarks>
    procedure SyncDataSetToRow;
    /// <summary>그리드의 선택 행을 데이터셋의 현재 레코드에 맞춘다(반대 방향은 <see cref="SyncDataSetToRow"/>).</summary>
    procedure SyncRowToDataSet;
    /// <summary>
    ///   한 번의 그리기를 <b>하나의 스캔 구간</b>으로 여는다. 짝이 되는 <c>EndPaintScan</c> 필수.
    /// </summary>
    /// <remarks>
    ///   주의: 스캔은 <b>페인트 진입/이탈</b>에 건다 — 셀마다 걸면 열고 닫기만 반복해 의미가 없다.
    ///   보이는 행을 훑는 동안 커서가 옮겨 다니지만, 이탈 시점에 원래 위치로 되돌아온다.
    /// </remarks>
    /// <param name="AWasReading">이전 상태. <c>EndPaintScan</c> 에 그대로 넘긴다.</param>
    /// <returns>스캔을 실제로 열었으면 True(커서가 없으면 False).</returns>
    function  BeginPaintScan(out AWasReading: Boolean): Boolean;
    /// <summary>페인트 스캔을 닫는다.</summary>
    /// <param name="AWasReading"><c>BeginPaintScan</c> 이 준 이전 상태.</param>
    procedure EndPaintScan(AWasReading: Boolean);
    /// <summary>이 데이터 행의 레코드를 필드로 읽을 수 있는지. 레코드가 없는 줄(맨 아래 추가 행)이면 False.</summary>
    function  CanStandOnRow(ARow: Integer): Boolean;
    /// <summary>
    ///   <c>StepBack</c> 까지 필드의 값·<c>RecNo</c> 가 이 데이터 행의 것이 되게 한다. 현재 레코드는 옮기지
    ///   않고, 편집도 이어지며, 스크롤 이벤트도 없다.
    /// </summary>
    /// <remarks>
    ///   우리 데이터셋은 <c>TCalcRowsDataSet.LookAt</c> 으로 읽는다. 그 밖의 데이터셋은 그리는 스캔으로 커서를
    ///   옮겼다 되돌린다 — 편집 중에는 옮길 수 없으므로 편집하는 행에만 설 수 있다.
    /// </remarks>
    /// <returns>섰으면 True.</returns>
    function  StandOnRow(ARow: Integer): Boolean;
    procedure StepBack;
    /// <summary>data-aware 전용 키를 처리한다(Esc 취소·Insert 삽입·Ctrl+Delete 삭제).</summary>
    /// <param name="AKey">키 코드. 처리했으면 0 으로 만든다.</param>
    /// <param name="AShift">보조키.</param>
    /// <returns>처리했으면 True — 그리드는 기본 처리를 건너뛴다.</returns>
    function  HandleKeyDown(var AKey: Word; AShift: TShiftState): Boolean;
    /// <summary>행 이동 직전 처리 — <c>dgCancelOnExit</c> 로 빈 삽입행을 취소한다.</summary>
    procedure BeforeRowChange;
    /// <summary>UIA 로 이 셀에 실제로 쓸 수 있는지(그리드 공통 판정 위에 얹는다).</summary>
    /// <param name="ARow">대상 가시 행.</param>
    /// <param name="ACol">대상 컬럼.</param>
    /// <returns>데이터셋에 반영될 수 있으면 True.</returns>
    function  IsCellEditable(ARow, ACol: Integer): Boolean;
    /// <summary>연결된 <c>DataSource</c> 가 사라졌는지 확인하고 끊는다.</summary>
    /// <param name="AComponent">사라지는 컴포넌트.</param>
    /// <param name="AOperation">알림 종류.</param>
    procedure Notification(AComponent: TComponent; AOperation: TOperation);

    { --- DataLink 가 되부르는 지점 --- }
    /// <summary>편집기 입력을 버리고, 데이터셋을 열면 컬럼을 자동 구성하고 닫으면 자동 컬럼과 커서를 정리한 뒤 행 수와 화면을 갱신한다.</summary>
    procedure DataLinkActiveChanged;
    /// <summary>셀을 읽거나 필드에 쓰는 중이 아니면 레코드 수에 맞춰 그리드 행 수를 갱신하고 다시 그리도록 요청한다.</summary>
    procedure DataLinkChanged;
    /// <summary>활성 데이터셋의 자동 컬럼을 다시 만들고 행 수와 화면을 갱신한다. 페인트 스캔 중에는 알림을 건너뛴다.</summary>
    procedure DataLinkLayoutChanged;
    /// <summary>셀을 읽거나 필드에 쓰는 중이 아니면 그리드를 다시 그리도록 요청한다.</summary>
    /// <param name="AField">변경 알림에 포함된 필드. 필드에 관계없이 그리드 전체를 다시 그린다.</param>
    procedure DataLinkRecordChanged(AField: TField);
    procedure DataLinkUpdateData;
    /// <summary>셀을 읽거나 필드에 쓰는 중이 아니면 편집기 입력을 버리고 그리드를 다시 그리도록 요청한다.</summary>
    procedure DataLinkScrolled;
    /// <summary>데이터셋이 편집·삽입 상태에 들어가거나 나왔다 — 그때의 그리드 행을 적어 둔다.</summary>
    procedure DataLinkEditingChanged;
    { 취소 단추가 눌렸다: 치던 칸의 레코드를 편집 상태로 둔다 — 단추의 DataSet.Cancel 이 이 칸도 취소하게 }
    procedure EditBeforeGiveUp;

    /// <summary>바인딩할 TDataSource.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>data-aware 동작 옵션.</summary>
    property Options: TDBGridOptions read FOptions write FOptions;
  end;

/// <summary>자동 생성 열의 폭(픽셀). 필드의 DisplayWidth 글자만큼이되, 정하지 않은 문자열 폭(필드 크기 그대로,
///   SQL 의 text 는 255)은 24글자로 줄인다 — 그대로 쓰면 열 하나가 화면을 넘긴다.</summary>
function AutoColumnWidth(AField: TField): Integer;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Data.CalcRows,
  Vcl.DataSetBinding,
  Vcl.DbMapping,
  Vcl.Base.Forms,
  Vcl.WinForms,
  System.Log;
{$ENDREGION}

function ValueKindOf(const ANumbers: IDecimalCursor; AField: Integer): TGridValueKind;
begin
  if (AField < 0) or (ANumbers = nil) then
  begin
    Exit(gvkText);
  end;

  Result := if ANumbers.IsDecimalField(AField) then gvkDecimal else if ANumbers.IsRealField(AField) then gvkReal
    else if ANumbers.IsDateField(AField) then gvkDate else gvkText;
end;

{ AKind: ValueKindOf 가 준 것 }
function ReadValueOf(const ANumbers: IDecimalCursor; AKind: TGridValueKind; AField, ARecNo: Integer): TGridCellValue;
begin
  Result := Default(TGridCellValue);
  Result.Kind := AKind;
  if AKind = gvkText then
  begin
    Exit;
  end;

  var LFound := if AKind = gvkDecimal then
    (if ARecNo < 0 then ANumbers.TryGetDecimal(AField, Result.Exact) else ANumbers.TryGetDecimalAt(ARecNo, AField, Result.Exact))
    else (if ARecNo < 0 then ANumbers.TryGetReal(AField, Result.Real) else ANumbers.TryGetRealAt(ARecNo, AField, Result.Real));
  if not LFound then
  begin
    Result.Kind := gvkEmpty;
  end;
end;

function CursorValueKind(const ACursor: IDataCursor; AField: Integer): TGridValueKind;
begin
  var LNumbers: IDecimalCursor;
  Supports(ACursor, IDecimalCursor, LNumbers);
  Result := ValueKindOf(LNumbers, AField);
end;

function CursorCellValue(const ACursor: IDataCursor; AField: Integer; ARecNo: Integer): TGridCellValue;
begin
  var LNumbers: IDecimalCursor;
  Supports(ACursor, IDecimalCursor, LNumbers);
  Result := ReadValueOf(LNumbers, ValueKindOf(LNumbers, AField), AField, ARecNo);
end;

function FieldDisplayFormat(AField: TField): string;
begin
  Result := if AField is TNumericField then TNumericField(AField).DisplayFormat
    else if AField is TDateTimeField then TDateTimeField(AField).DisplayFormat else '';
end;

{$REGION 'TGridBinderDataLink'}

constructor TGridBinderDataLink.Create(ABinder: TGridDataBinder);
begin
  inherited Create;

  FBinder := ABinder;
end;

procedure TGridBinderDataLink.ActiveChanged;
begin
  FBinder.DataLinkActiveChanged;
end;

procedure TGridBinderDataLink.DataSetChanged;
begin
  // 다른 그리드의 그리기가 낸 메아리다 — 내용은 그대로다(IsScanEcho 참조).
  if IsScanEcho(DataSet) then
  begin
    Exit;
  end;

  FBinder.DataLinkChanged;
end;

procedure TGridBinderDataLink.DataSetScrolled(ADistance: Integer);
begin
  FBinder.DataLinkScrolled;
end;

procedure TGridBinderDataLink.EditingChanged;
begin
  FBinder.DataLinkEditingChanged;
end;

procedure TGridBinderDataLink.LayoutChanged;
begin
  FBinder.DataLinkLayoutChanged;
end;

procedure TGridBinderDataLink.UpdateData;
begin
  FBinder.DataLinkUpdateData;
end;

procedure TGridBinderDataLink.RecordChanged(AField: TField);
begin
  FBinder.DataLinkRecordChanged(AField);
end;

{$ENDREGION}

{$REGION 'field mapping'}

// 필드 타입 → 컬럼 타입/에디터 종류. 규칙 자체는 Vcl.DbMapping 이 갖고 있다
// (세로 그리드와 공유 — 한쪽만 고쳐 두 화면이 갈리는 것을 막는다).
procedure MapFieldToColumn(const AField: TField; const AColumn: TGridColumn);
begin
  var LColumnType: TColumnType;
  var LEditorKind: TEditorKind;

  MapFieldToEditor(AField, LColumnType, LEditorKind);

  AColumn.ColumnType := LColumnType;
  AColumn.EditorKind := LEditorKind;
end;

{$ENDREGION}

{$REGION 'TGridDataBinder'}

constructor TGridDataBinder.Create(AGrid: TCustomGrid);
begin
  inherited Create;

  FGrid := AGrid;
  FOptions := [dgEditing, dgConfirmDelete];
  FDataLink := TGridBinderDataLink.Create(Self);
  FCellCache := TDictionary<Int64, string>.Create;
  FValueCache := TDictionary<Int64, TGridCellValue>.Create;
  FAlive := TAsync.NewAliveToken;
  FEditGridRow := -1;
  FStandRow := -1;

  FGrid.DataMode := gdmVirtual;
  FGrid.OnGetCellText := HandleGetCellText;
  FGrid.OnSetCellText := HandleSetCellText;

  { 데이터셋은 바뀔 때마다 통지를 주므로 바닥글 집계를 캐시할 수 있다 — 그릴 때마다 전 레코드를 훑지 않는다.
    값이 바뀔 수 있는 통지는 전부 RefreshGrid 를 거친다. }
  FGrid.FooterCacheInVirtualMode := True;
end;

procedure TGridDataBinder.RefreshGrid;
begin
  ForgetCells;
  FGrid.NotifyDataChanged;
  FGrid.Invalidate;
end;

destructor TGridDataBinder.Destroy;
begin
  { 커서를 먼저 놓는다 — 링크가 사라진 뒤에 커서가 데이터셋을 만지는 일이 없게. }
  FCursor := nil;
  FNumbers := nil;
  FCursorDataSet := nil;

  if Assigned(FAlive) then
  begin
    FAlive.Alive := False;
  end;

  FreeAndNil(FDataLink);
  FreeAndNil(FCellCache);
  FreeAndNil(FValueCache);

  inherited Destroy;
end;

function AutoColumnWidth(AField: TField): Integer;
const
  MAX_AUTO_CHARS = 24;
begin
  var LChars := AField.DisplayWidth;
  if (AField is TStringField) and (LChars = AField.Size) and (LChars > MAX_AUTO_CHARS) then
  begin
    LChars := MAX_AUTO_CHARS;
  end;

  Result := LChars * 8 + 16;
end;

procedure TGridDataBinder.AutoCreateColumns;
begin
  var LDs := FDataLink.DataSet;

  if LDs = nil then
  begin
    Exit;
  end;

  // 사용자가 직접 정의한 컬럼(자동생성 아님)이 있으면 건드리지 않는다.
  if (FGrid.Columns.Count > 0) and (not FAutoColumns) then
  begin
    Exit;
  end;

  // 이전 자동생성분은 비우고 현재 필드로 재생성한다.
  FGrid.Columns.Clear;
  FAutoColumns := True;

  for var I := 0 to LDs.FieldCount - 1 do
  begin
    var LField := LDs.Fields[I];

    if not LField.Visible then
    begin
      Continue;
    end;

    var LCol := FGrid.Columns.AddColumn(LField.DisplayLabel, AutoColumnWidth(LField));
    LCol.DataField := LField.FieldName;
    LCol.ReadOnly := LField.ReadOnly;
    MapFieldToColumn(LField, LCol);

    // 필드 마스크/서식을 컬럼에 반영(에디터·표시에 사용됨).
    if LField.EditMask <> '' then
    begin
      LCol.EditMask := LField.EditMask;
    end;

    if (LField is TNumericField) and (TNumericField(LField).DisplayFormat <> '') then
    begin
      LCol.DisplayFormat := TNumericField(LField).DisplayFormat;
    end
    else
    if (LField is TDateTimeField) and (TDateTimeField(LField).DisplayFormat <> '') then
    begin
      LCol.DisplayFormat := TDateTimeField(LField).DisplayFormat;
    end;
  end;
end;

function TGridDataBinder.BeginPaintScan(out AWasReading: Boolean): Boolean;
begin
  AWasReading := FReadingCells;

  var LCursor := Cursor;

  if LCursor = nil then
  begin
    Exit(False);
  end;

  { 주의: 스캔은 <b>읽을 것이 생길 때</b> 연다(HandleGetCellText). 그릴 칸이 전부 읽어 둔 것이면 데이터셋을
    건드리지 않는다 — 스캔을 열면 DisableControls/EnableControls 가 같은 데이터 소스의 모든 컨트롤에
    「전부 바뀌었다」를 보내고, 커서가 보이는 행마다 옮겨 다녀 앱의 AfterScroll 이 그만큼 돈다. }
  Inc(FPaintDepth);

  Result := True;
end;

procedure TGridDataBinder.BeforeRowChange;
begin
  // dgCancelOnExit: 빈(미수정) 삽입행에서 다른 행으로 이동하면 자동 취소한다.
  if (dgCancelOnExit in FOptions) and FDataLink.Active and (FDataLink.DataSet <> nil) and
     (FDataLink.DataSet.State = dsInsert) and (not FDataLink.DataSet.Modified) then
  begin
    FDataLink.DataSet.Cancel;
    RefreshRowCount;
  end;
end;

function TGridDataBinder.Cursor: IDataCursor;
begin
  var LDs := FDataLink.DataSet;

  if (LDs = nil) or not FDataLink.Active then
  begin
    Exit(nil);
  end;

  { 같은 DataSource 라도 DataSet 이 갈릴 수 있다 — 어댑터는 생성 시점의 데이터셋을 붙들고
    있으므로 바뀌었으면 새로 만든다. }
  if (FCursor = nil) or (FCursorDataSet <> LDs) then
  begin
    FCursor := TDataSetCursor.Create(LDs);
    Supports(FCursor, IDecimalCursor, FNumbers);
    FCursorDataSet := LDs;
  end;

  Result := FCursor;
end;

procedure TGridDataBinder.DataLinkActiveChanged;
begin
  { 주의: 열리거나 닫히기 전에 편집기를 <b>버리고</b> 닫는다. 닫히는 데이터셋에 값을 쓸 수는
    없고, 다시 열린 데이터셋은 같은 행이라는 보장이 없다. }
  FGrid.CloseEdit(False);

  if FDataLink.Active then
  begin
    AutoCreateColumns;
  end
  else
  begin
    { 닫힌 데이터셋을 붙든 커서를 남겨 두지 않는다. }
    FCursor := nil;
    FNumbers := nil;
    FCursorDataSet := nil;

    if FAutoColumns then
    begin
      FGrid.Columns.Clear;
      FAutoColumns := False;
    end;
  end;

  RefreshRowCount;
  RefreshGrid;
end;

procedure TGridDataBinder.DataLinkChanged;
begin
  if not FReadingCells then
  begin
    ForgetCells;
  end;

  if FUpdatingField or FReadingCells then
  begin
    Exit;
  end;

  RefreshRowCount;
  // First·Last·Locate 는 「스크롤」이 아니라 「전부 바뀌었다」로 온다 — 여기서도 선택을 맞춘다.
  SyncRowToDataSet;
  RefreshGrid;
end;

procedure TGridDataBinder.DataLinkEditingChanged;
begin
  { 편집이 끝나면(Post·Cancel) 값이 달라졌을 수 있고, 삽입이 시작되면 행 번호가 밀린다 — 읽어 둔 것을 버린다.
    편집(수정)이 시작될 때는 버리지 않는다: 편집 중에는 다른 행을 읽을 수 없어, 버리면 그 행 말고는 빈칸이 된다. }
  if not FDataLink.Editing or
     ((FDataLink.DataSet <> nil) and (FDataLink.DataSet.State = dsInsert)) then
  begin
    ForgetCells;
  end;

  if FDataLink.Editing then
  begin
    FEditGridRow := FGrid.Row;
  end
  else
  begin
    FEditGridRow := -1;
    { 취소했다(Post 는 그 앞에서 칸을 확정해 편집기가 없다). 남겨 두면 칸을 떠날 때 취소한 값이 들어간다 }
    if not FUpdatingField and not FReadingCells then
    begin
      FGrid.RecordCancelled;
    end;
  end;
end;

procedure TGridDataBinder.EditBeforeGiveUp;
begin
  var LDs := FDataLink.DataSet;
  if (LDs = nil) or (LDs.State <> dsBrowse) or not FGrid.EditorChanged then
  begin
    Exit;
  end;

  var LRow := FGrid.MapRow(FGrid.Row);
  var LAppends := LRow = LDs.RecordCount;
  if not LAppends and (LRow <> DataSetCurrentRow(LDs)) then
  begin
    Exit;
  end;

  FUpdatingField := True;
  try
    if LAppends then
    begin
      LDs.Append;
    end
    else
    begin
      LDs.Edit;
    end;
  finally
    FUpdatingField := False;
  end;
end;

procedure TGridDataBinder.DataLinkLayoutChanged;
begin
  { 주의: 스캔이 열려 있는 동안 들어오는 통지는 <b>그리드 자신이 만든 것</b>이다 —
    <c>EndScan</c> 의 <c>EnableControls</c> 가 데이터셋 변경 이벤트를 보낸다. 그대로
    <c>Invalidate</c> 하면 페인트가 다음 페인트를 예약해 재도색이 멈추지 않는다. }
  if FReadingCells then
  begin
    Exit;
  end;

  if FDataLink.Active then
  begin
    AutoCreateColumns;
  end;

  RefreshRowCount;
  RefreshGrid;
end;

procedure TGridDataBinder.DataLinkUpdateData;
begin
  { Post 직전이다: 툴바의 저장은 셀을 떠나지 않은 채 온다. 치던 셀을 넣고, 넣을 수 없으면 옛 값을 저장하지 않게 멈춘다. }
  if FUpdatingField or FReadingCells then
  begin
    Exit;
  end;

  var LReason: string;
  if FGrid.InputUnread(LReason) then
  begin
    DatabaseError(LReason);
  end;
end;

procedure TGridDataBinder.DataLinkRecordChanged(AField: TField);
begin
  if not FReadingCells then
  begin
    ForgetCells;
  end;

  if FUpdatingField or FReadingCells then
  begin
    Exit;
  end;

  RefreshGrid;
end;

procedure TGridDataBinder.SyncRowToDataSet;
begin
  { 주의: 선택 행이 데이터셋의 현재 레코드를 따라간다. 따라가지 않으면 네비게이터나 Locate 로 옮긴 뒤에도 강조는
    옛 행에 남고, 그 상태의 Ctrl+Delete 는 강조된 행이 아니라 데이터셋의 현재 레코드를 지운다.
    그리드가 스스로 정렬·필터 중이면 화면 행과 레코드 번호가 달라 맞출 수 없으므로 그대로 둔다. }
  var LDs := FDataLink.DataSet;
  if (LDs <> nil) and LDs.Active and not FSyncingRow and not (LDs.State in [dsEdit, dsInsert]) then
  begin
    var LRecRow := DataSetCurrentRow(LDs);
    if (LRecRow >= 0) and (LRecRow < FGrid.RowCount) and (FGrid.MapRow(LRecRow) = LRecRow) and
       (FGrid.Row <> LRecRow) then
    begin
      FSyncingRow := True;
      try
        FGrid.Row := LRecRow;
      finally
        FSyncingRow := False;
      end;
    end;
  end;
end;

procedure TGridDataBinder.DataLinkScrolled;
begin
  if FUpdatingField or FReadingCells then
  begin
    Exit;
  end;

  { 주의: 커서가 움직였다. 쓰기 자체는 안전하다 — 커밋은 편집 시작 때 고정한 <b>절대 레코드
    번호</b>로 되찾아가므로(DataSetSeekRow) 엉뚱한 레코드에 쓰지 않는다.
    문제는 <b>화면</b>이다. 표시되는 레코드가 밀려도 편집기는 화면 행에 붙어 있어, 사용자
    눈에는 다른 행 위에서 남의 값을 고치는 것처럼 보인다. 그래서 닫는다.
    주의: DataSetChanged/RecordChanged 에서는 닫지 않는다 — 그 둘은 평범한 편집 도중에도
      오므로, 닫아 버리면 글자를 칠 수가 없다. }
  FGrid.CloseEdit(False);

  SyncRowToDataSet;

  // 커서만 움직였고 값은 그대로다 — 집계를 버리지 않는다(행을 옮길 때마다 전 레코드를 다시 훑지 않게).
  FGrid.Invalidate;
end;

procedure TGridDataBinder.EndPaintScan(AWasReading: Boolean);
begin
  if FPaintDepth > 0 then
  begin
    Dec(FPaintDepth);
  end;

  if (FPaintDepth = 0) and FPaintScanOpen then
  begin
    FPaintScanOpen := False;

    var LCursor := Cursor;
    if LCursor <> nil then
    begin
      LCursor.EndScan;
    end;

    FReadingCells := FPaintPrevReading;
  end;

  if FPaintDepth = 0 then
  begin
    QueueFetchIfNearEnd;
  end;
end;

function TGridDataBinder.FetchMoreRows: Boolean;
begin
  { 주의: 나눠 가져오는 데이터셋(FireDAC 의 기본 설정)은 RecordCount 가 「지금까지 가져온 행 수」다. 그것만 믿으면
    그리드는 첫 묶음(50행)에서 끝나고 나머지는 영영 보이지 않는다. 데이터셋 종류에 묶이지 않으려고 이름으로 찾는다 —
    SourceEOF(원본을 다 읽었는가)와 FetchNext(다음 묶음)를 가진 데이터셋이면 그것을 쓴다. }
  Result := False;

  var LDs := FDataLink.DataSet;
  if (LDs = nil) or not LDs.Active or (LDs.State in [dsEdit, dsInsert]) then
  begin
    Exit;
  end;

  if FFetchClass <> LDs.ClassType then
  begin
    FFetchClass := LDs.ClassType;
    FFetchEofProp := nil;
    FFetchNextMethod := nil;

    var LType := FRtti.GetType(LDs.ClassType);
    if LType <> nil then
    begin
      var LProp := LType.GetProperty('SourceEOF');
      var LMethod := LType.GetMethod('FetchNext');
      if (LProp <> nil) and (LMethod <> nil) and (LProp.PropertyType <> nil) and
         (LProp.PropertyType.Handle = TypeInfo(Boolean)) and (Length(LMethod.GetParameters) = 0) then
      begin
        FFetchEofProp := LProp;
        FFetchNextMethod := LMethod;
      end;
    end;
  end;

  if (FFetchEofProp = nil) or FFetchEofProp.GetValue(LDs).AsBoolean then
  begin
    Exit;
  end;

  var LBefore := LDs.RecordCount;
  FFetchNextMethod.Invoke(LDs, []);
  Result := LDs.RecordCount > LBefore;

  if Result then
  begin
    RefreshRowCount;
    RefreshGrid;
  end;
end;

procedure TGridDataBinder.QueueFetchIfNearEnd;
begin
  if FFetchQueued or not FDataLink.Active or (FDataLink.DataSet = nil) then
  begin
    Exit;
  end;

  // 찾아 본 적이 있고 나눠 가져오는 데이터셋이 아니면 할 일이 없다 — 그릴 때마다 드는 값은 이 비교 하나다.
  if (FFetchClass = FDataLink.DataSet.ClassType) and (FFetchEofProp = nil) then
  begin
    Exit;
  end;

  // 화면의 마지막 줄이 가져온 행의 끝(한 화면 앞)까지 왔는가.
  var LLastShown := FGrid.TopRow + 2 * FGrid.VisibleRowCount;
  if LLastShown < FDataLink.DataSet.RecordCount then
  begin
    Exit;
  end;

  { 주의: 지금은 그리는 중이다 — 여기서 행 수를 바꾸면 그리던 프레임 안에서 배치가 달라진다. 메시지 루프로 미룬다. }
  FFetchQueued := True;
  TAsync.PostAlive(FAlive,
    procedure
    begin
      FFetchQueued := False;
      FetchMoreRows;
    end);
end;

function TGridDataBinder.FieldIndexOfColumn(ACol: Integer): Integer;
begin
  Result := -1;

  if (ACol < 0) or (ACol >= FGrid.Columns.Count) then
  begin
    Exit;
  end;

  var LDataField := FGrid.Columns.Items[ACol].DataField;

  if LDataField = '' then
  begin
    Exit;
  end;

  var LCursor := Cursor;

  if LCursor = nil then
  begin
    Exit;
  end;

  var LFields := FDataLink.DataSet.Fields;
  if (ACol < Length(FFieldHints)) and (FFieldHints[ACol] < LFields.Count) and
    SameText(LFields[FFieldHints[ACol]].FieldName, LDataField) then
  begin
    Exit(FFieldHints[ACol]);
  end;

  Result := LCursor.IndexOfField(LDataField);
  if Result >= 0 then
  begin
    if ACol >= Length(FFieldHints) then
    begin
      SetLength(FFieldHints, FGrid.Columns.Count);
    end;

    FFieldHints[ACol] := Result;
  end;
end;

function TGridDataBinder.GetDataSource: TDataSource;
begin
  Result := FDataLink.DataSource;
end;

procedure TGridDataBinder.HandleGetCellText(ASender: TObject; ACol, ARow: Integer;
  var AText: string);
begin
  AText := '';

  var LCursor := Cursor;

  if LCursor = nil then
  begin
    Exit;
  end;

  var LFieldIndex := FieldIndexOfColumn(ACol);

  if LFieldIndex < 0 then
  begin
    Exit;
  end;

  if FStandRow >= 0 then
  begin
    if ARow = FStandRow then
    begin
      AText := LCursor.GetAsString(LFieldIndex);
      Exit;
    end;

    { 서 있는 채로 읽으면 스캔이 그 행을 현재 레코드로 알고 거기로 되돌아온다 }
    var LStandRow := FStandRow;
    StepBack;
    try
      HandleGetCellText(ASender, ACol, ARow, AText);
    finally
      StandOnRow(LStandRow);
    end;
    Exit;
  end;

  { 주의: 편집·삽입 중인 <b>현재</b> 레코드는 이동 없이 라이브 값에서 읽는다. 사용자가 친 값은
    아직 확정되지 않아 임의 행 접근으로는 보이지 않는다. 삽입 중인 레코드는 레코드 수 밖(맨 아래 새 행)일 수
    있어 범위 검사보다 먼저 본다. }
  var LEditing := LCursor.State in [dstEdit, dstInsert];
  if LEditing and (ARow >= 0) and (LCursor.RecNo = ARow) then
  begin
    AText := LCursor.GetAsString(LFieldIndex);

    Exit;
  end;

  { ARow = RecordCount 는 하단 append 행이다 — 아직 값이 없으므로 범위 밖으로 본다. }
  if (ARow < 0) or (ARow >= LCursor.RecordCount) then
  begin
    Exit;
  end;

  { 읽어 둔 칸이면 데이터셋을 건드리지 않는다. 값이 바뀔 수 있는 통지는 전부 RefreshGrid 를 거쳐 이것을 비운다. }
  var LKey := (Int64(ARow) shl 16) or Int64(LFieldIndex and $FFFF);
  if FCellCache.TryGetValue(LKey, AText) then
  begin
    Exit;
  end;

  // 그리는 중의 첫 읽기 — 여기서 스캔을 연다(BeginPaintScan 의 주의 참조).
  OpenPaintScan(LCursor);

  { 페인트 중이면 바깥 스캔이 이미 열려 있어 여기 호출은 카운트만 올린다. 페인트 밖
    (에디터 시작·UIA 조회 등)에서 들어온 경우에만 실제로 열고 닫힌다.
    주의: 위험한 이동(편집 중 다른 행)은 어댑터가 거부하므로 여기서 상태를 다시 보지 않는다. }
  LCursor.BeginScan;
  try
    AText := LCursor.GetAsStringAt(ARow, LFieldIndex);
  finally
    LCursor.EndScan;
  end;

  { 주의: 편집·삽입 중에는 다른 행으로 옮기지 못해 빈 글자가 온다 — 그것은 기억하지 않는다. }
  if not LEditing then
  begin
    if FCellCache.Count >= 50000 then
    begin
      FCellCache.Clear;
    end;

    FCellCache.AddOrSetValue(LKey, AText);
  end;
end;

procedure TGridDataBinder.OpenPaintScan(const ACursor: IDataCursor);
begin
  if (FPaintDepth > 0) and not FPaintScanOpen then
  begin
    FPaintPrevReading := FReadingCells;
    FReadingCells := True;
    FPaintScanOpen := True;
    ACursor.BeginScan;
  end;
end;

function TGridDataBinder.IsEditedRow(const ACursor: IDataCursor; ARow: Integer): Boolean;
begin
  Result := (ARow >= 0) and (ACursor.State in [dstEdit, dstInsert]) and (ACursor.RecNo = ARow);
end;

function TGridDataBinder.CanStandOnRow(ARow: Integer): Boolean;
begin
  var LCursor := Cursor;
  Result := (LCursor <> nil) and (ARow >= 0) and (IsEditedRow(LCursor, ARow) or (ARow < LCursor.RecordCount) and
    ((FDataLink.DataSet is TCalcRowsDataSet) or not (LCursor.State in [dstEdit, dstInsert])));
end;

function TGridDataBinder.StandOnRow(ARow: Integer): Boolean;
begin
  StepBack;
  Result := CanStandOnRow(ARow);
  if not Result then
  begin
    Exit;
  end;

  var LCursor := Cursor;
  if IsEditedRow(LCursor, ARow) then
  begin
    FStandHow := shLive;
  end
  else
  if FDataLink.DataSet is TCalcRowsDataSet then
  begin
    FStandHow := shLooked;
    if not TCalcRowsDataSet(FDataLink.DataSet).LookAt(ARow + 1) then
    begin
      Exit(False);
    end;
  end
  else
  begin
    FStandHow := shMoved;
    OpenPaintScan(LCursor);
    LCursor.BeginScan;
    LCursor.MoveTo(ARow);
    if LCursor.RecNo <> ARow then
    begin
      LCursor.EndScan;
      Exit(False);
    end;
  end;

  FStandRow := ARow;
end;

procedure TGridDataBinder.StepBack;
begin
  if FStandRow < 0 then
  begin
    Exit;
  end;

  FStandRow := -1;
  case FStandHow of
    shLooked:
      if FDataLink.DataSet is TCalcRowsDataSet then
      begin
        TCalcRowsDataSet(FDataLink.DataSet).LookBack;
      end;
    shMoved:
      if FCursor <> nil then
      begin
        FCursor.EndScan;
      end;
  end;
end;

procedure TGridDataBinder.AddLimits(ACol: Integer; var AContext: TInplaceEditContext);
begin
  var LField := FieldIndexOfColumn(ACol);
  if LField >= 0 then
  begin
    AddFieldLimits(FDataLink.DataSet.Fields[LField], AContext);
  end;
end;

function TGridDataBinder.RowWriteError(ARow: Integer): string;
begin
  { 맨 아래 새 행은 데이터셋이 앞의 레코드를 저장하고 연다 }
  var LCursor := Cursor;
  Result := if (LCursor <> nil) and (LCursor.State in [dstEdit, dstInsert]) and (LCursor.RecNo <> ARow) and
    (ARow < LCursor.RecordCount) then
    SLangDef('grid.edit.otherrow', '한 번에 한 행만 편집할 수 있습니다. 앞의 행을 저장한 뒤 넣으십시오.') else '';
end;

function TGridDataBinder.IsAppendRow(ARow: Integer): Boolean;
begin
  var LCursor := Cursor;
  Result := (LCursor <> nil) and (ARow >= LCursor.RecordCount);
end;

function TGridDataBinder.IsRealColumn(ACol: Integer): Boolean;
begin
  var LNumbers: IDecimalCursor;
  Result := Supports(Cursor, IDecimalCursor, LNumbers) and LNumbers.IsRealField(FieldIndexOfColumn(ACol));
end;

function TGridDataBinder.GivesCellText: Boolean;
begin
  var LGetText: TGetCellTextEvent := HandleGetCellText;
  Result := (TMethod(FGrid.OnGetCellText).Code = TMethod(LGetText).Code) and
    (TMethod(FGrid.OnGetCellText).Data = Pointer(Self));
end;

function TGridDataBinder.ColumnValueKind(ACol: Integer): TGridValueKind;
begin
  Result := gvkText;
  if not GivesCellText then
  begin
    Exit;
  end;

  var LField := FieldIndexOfColumn(ACol);
  { 상태 번호를 이름으로 보이는 필드처럼 앱이 글을 정하면 정렬, 필터, 복사도 그 글로 한다 }
  if (LField >= 0) and (Cursor <> nil) and not Assigned(FDataLink.DataSet.Fields[LField].OnGetText) then
  begin
    Result := ValueKindOf(FNumbers, LField);
  end;
end;

function TGridDataBinder.ShownFormat(ACol: Integer): string;
begin
  Result := '';
  if not GivesCellText or (Cursor = nil) then
  begin
    Exit;
  end;

  var LField := FieldIndexOfColumn(ACol);
  if LField >= 0 then
  begin
    Result := FieldDisplayFormat(FDataLink.DataSet.Fields[LField]);
  end;
end;

function TGridDataBinder.ReadValue(ACol, ARow: Integer; out AValue: TGridCellValue): Boolean;
begin
  AValue := Default(TGridCellValue);
  var LCursor := Cursor;
  var LField := FieldIndexOfColumn(ACol);
  var LKind := if (LCursor <> nil) and GivesCellText then ValueKindOf(FNumbers, LField) else gvkText;
  Result := LKind <> gvkText;
  if not Result then
  begin
    Exit;
  end;

  if FStandRow >= 0 then
  begin
    if ARow = FStandRow then
    begin
      AValue := ReadValueOf(FNumbers, LKind, LField, -1);
      Exit;
    end;

    var LStandRow := FStandRow;
    StepBack;
    try
      Result := ReadValue(ACol, ARow, AValue);
    finally
      StandOnRow(LStandRow);
    end;
    Exit;
  end;

  { 편집 중인 행은 이동 없이 읽고, 그동안 다른 행은 읽을 수 없다 — HandleGetCellText 와 같다 }
  var LEditing := LCursor.State in [dstEdit, dstInsert];
  if LEditing and (ARow >= 0) and (LCursor.RecNo = ARow) then
  begin
    AValue := ReadValueOf(FNumbers, LKind, LField, -1);
    Exit;
  end;

  AValue.Kind := gvkEmpty;
  if (ARow < 0) or (ARow >= LCursor.RecordCount) then
  begin
    Exit;
  end;

  var LKey := (Int64(ARow) shl 16) or Int64(LField and $FFFF);
  if FValueCache.TryGetValue(LKey, AValue) then
  begin
    Exit;
  end;

  OpenPaintScan(LCursor);
  LCursor.BeginScan;
  try
    AValue := ReadValueOf(FNumbers, LKind, LField, ARow);
  finally
    LCursor.EndScan;
  end;

  if not LEditing then
  begin
    if FValueCache.Count >= 50000 then
    begin
      FValueCache.Clear;
    end;

    FValueCache.AddOrSetValue(LKey, AValue);
  end;
end;

procedure TGridDataBinder.ForgetCells;
begin
  FCellCache.Clear;
  FValueCache.Clear;
end;

function TGridDataBinder.HandleKeyDown(var AKey: Word; AShift: TShiftState): Boolean;
begin
  Result := False;

  if not FDataLink.Active then
  begin
    Exit;
  end;

  if (AKey = VK_ESCAPE) and (FDataLink.DataSet <> nil) and
     (FDataLink.DataSet.State in [dsEdit, dsInsert]) then
  begin
    AKey := 0;
    FDataLink.DataSet.Cancel;
    RefreshRowCount;
    RefreshGrid;

    Exit(True);
  end;

  if (AKey = VK_INSERT) and (AShift = []) then
  begin
    AKey := 0;

    var LDs := FDataLink.DataSet;

    // 읽기 전용 데이터셋에서는 Insert 가 예외를 낸다 — 키를 조용히 넘긴다.
    if (LDs <> nil) and LDs.CanModify and (not (goReadOnly in FGrid.Options)) and (dgEditing in FOptions) then
    begin
      LDs.Insert;
      RefreshRowCount;
      RefreshGrid;
    end;

    Exit(True);
  end;

  if (AKey = VK_DELETE) and (ssCtrl in AShift) then
  begin
    AKey := 0;

    var LDs := FDataLink.DataSet;

    if (LDs = nil) or (LDs.RecordCount = 0) then
    begin
      Exit(True);
    end;

    if (goReadOnly in FGrid.Options) or (not (dgEditing in FOptions)) then
    begin
      Exit(True);
    end;

    if dgConfirmDelete in FOptions then
    begin
      if Vcl.Base.Forms.Application.MessageBox(PChar(SLang('grid.delete.confirm')),
           PChar(SLang('grid.delete.title')),
           MB_YESNO or MB_ICONQUESTION) <> IDYES then
      begin
        Exit(True);
      end;
    end;

    LDs.Delete;
    RefreshRowCount;
    RefreshGrid;

    Exit(True);
  end;
end;

procedure TGridDataBinder.HandleSetCellText(ASender: TObject; ACol, ARow: Integer;
  const AText: string);
begin
  var LCursor := Cursor;

  if LCursor = nil then
  begin
    Exit;
  end;

  if (goReadOnly in FGrid.Options) or (not (dgEditing in FOptions)) then
  begin
    Exit;
  end;

  if (ACol < 0) or (ACol >= FGrid.Columns.Count) then
  begin
    Exit;
  end;

  var LCol := FGrid.Columns.Items[ACol];

  if LCol.ReadOnly or (LCol.DataField = '') then
  begin
    Exit;
  end;

  var LFieldIndex := LCursor.IndexOfField(LCol.DataField);

  if LFieldIndex < 0 then
  begin
    Exit;
  end;

  var LRecordCount := LCursor.RecordCount;

  if (ARow < 0) or (ARow > LRecordCount) then  // RecordCount == append 행 허용
  begin
    Exit;
  end;

  { 주의: 삽입 여부는 그리드가 판단한다 — 레코드 <b>생성</b>은 계약에 없고(소스마다 의미가
    다르다), 커서는 능력만 알려 준다. }
  var LNeedsAppend := (ARow = LRecordCount) and (LCursor.State <> dstInsert);

  // append 행에서 아직 insert 시작 전인데 빈 텍스트가 커밋된 경우 → 빈 레코드 생성 방지
  if LNeedsAppend and (AText = '') then
  begin
    Exit;
  end;

  if LNeedsAppend and not (dcInsert in LCursor.Capabilities) then
  begin
    Exit;
  end;

  // 커밋 중 DataLink 재진입(DataSetChanged/RecordChanged 등)으로 인한 재도색을
  // 억제하기 위한 가드. 에디터 창이 아직 보이는 상태에서 그리드가 다시 그려지면
  // 화면이 뭉개지므로, 값 반영이 끝날 때까지 하나로 묶어 처리한다.
  ForgetCells;
  FUpdatingField := True;
  try
    try
      if LNeedsAppend then
      begin
        FDataLink.DataSet.Append;  // 하단 append 행 최초 입력 → 신규 레코드 시작
      end;

      { 주의: 셀마다 새 바인딩을 만든다. 하나를 캐시해 대상만 갈아 끼우면 들고 있던 참조가
        조용히 다른 셀을 가리킨다. 쓰기는 사용자가 셀을 확정할 때 한 번이라 부담이 없다. }
      var LBinding := LCursor.BindFieldAt(ARow, LFieldIndex);

      if not LBinding.BeginEdit then
      begin
        { 계산·조회 필드나 읽기전용 소스 — 조용히 삼키면 "입력이 사라지는" 것으로 보인다. }
        TLog.Instance.Warn(Format('셀을 편집할 수 없어 입력을 버렸다: %s (행 %d)',
          [LCol.DataField, ARow]), 'DBGRID');

        Exit;
      end;

      AssignBindingFromText(LBinding, LCol.ColumnType, AText, FormatSettings);

      { 값은 이미 레코드에 들어갔다. 여기서 Post 하지 않는 것이 요점 — 컬럼을 옮길 때마다
        확정되면 여러 컬럼을 채우는 삽입 행이 첫 입력만으로 나간다(확정은 행 이탈 시점). }
      LBinding.CommitRecord;
    except
      on E: Exception do
      begin
        TLog.Instance.Error(Format('셀 편집 반영 실패: %s = "%s" (%s: %s)',
          [LCol.DataField, AText, E.ClassName, E.Message]), 'DBGRID');

        raise;
      end;
    end;
  finally
    FUpdatingField := False;
  end;

  // 신규 레코드(append)가 아니면 RowCount 변동이 없으므로 RefreshRowCount(전체
  // 재배치+재도색)를 생략한다. 스핀 버튼 연타 시 매 클릭마다 발생하던 화면 흐트러짐 방지.
  if LNeedsAppend then
  begin
    RefreshRowCount;
  end;
end;

function TGridDataBinder.IsCellEditable(ARow, ACol: Integer): Boolean;
begin
  Result := False;

  if not (dgEditing in FOptions) then
  begin
    Exit;
  end;

  var LDs := FDataLink.DataSet;

  if (LDs = nil) or (not FDataLink.Active) then
  begin
    Exit;
  end;

  if (ACol < 0) or (ACol >= FGrid.Columns.Count) then
  begin
    Exit;
  end;

  var LColumn := FGrid.Columns.Items[ACol];

  if LColumn.DataField = '' then
  begin
    Exit;
  end;

  // 계산/조회 필드나 읽기전용 필드는 UIA 로도 쓸 수 없다(HandleSetCellText 의 BeginEdit 이 거부한다).
  var LField := LDs.FindField(LColumn.DataField);

  if (LField = nil) or LField.ReadOnly or (LField.FieldKind <> fkData) then
  begin
    Exit;
  end;

  Result := True;
end;

procedure TGridDataBinder.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  if (AOperation = opRemove) and (FDataLink <> nil) and (AComponent = DataSource) then
  begin
    DataSource := nil;
  end;
end;

procedure TGridDataBinder.RefreshRowCount;
begin
  if FDataLink.Active and (FDataLink.DataSet <> nil) then
  begin
    if (dgEditing in FOptions) and (not (goReadOnly in FGrid.Options)) then
    begin
      FGrid.RowCount := FDataLink.DataSet.RecordCount + 1;
    end
    else
    begin
      FGrid.RowCount := FDataLink.DataSet.RecordCount;
    end;
  end
  else
  begin
    FGrid.RowCount := 0;
  end;
end;

procedure TGridDataBinder.SetDataSource(AValue: TDataSource);
begin
  { 소스가 갈리면 커서를 먼저 놓는다 — 어댑터가 옛 데이터셋을 붙들고 있게 두지 않는다.
    다음 접근에서 새 데이터셋으로 다시 만들어진다. }
  FCursor := nil;
  FNumbers := nil;
  FCursorDataSet := nil;

  FDataLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(FGrid);
  end;

  RefreshRowCount;
end;

procedure TGridDataBinder.SyncDataSetToRow;
begin
  if FSyncingRow or FReadingCells then
  begin
    Exit;
  end;

  var LDs := FDataLink.DataSet;

  if (LDs = nil) or not LDs.Active or LDs.IsEmpty then
  begin
    Exit;
  end;

  if LDs.State in [dsEdit, dsInsert] then
  begin
    { 같은 행 안에서는 옮기지 않는다 — 커서 이동이 CheckBrowseMode 로 조기 Post 를 부른다
      (셀 읽기 경로가 같은 이유로 이동을 피하는 것과 같은 사정). }
    if (FEditGridRow < 0) or (FGrid.Row = FEditGridRow) then
    begin
      Exit;
    end;

    { 주의: 편집하던 행을 <b>떠났다</b> — 여기서 확정한다. 확정하지 않으면 데이터셋이 그 레코드에서 편집 상태로 남아,
      다른 행의 입력은 전부 버려지고(편집 중에는 커서를 옮기지 못한다) 그 행 말고는 빈칸으로 그려진다.
      고친 것이 있으면 Post, 없으면 Cancel(빈 삽입 행을 남기지 않는다).
      Post 가 거부되면(검증 실패 등) 선택을 편집하던 행으로 되돌리고 예외를 올린다 — 사용자가 고치고 다시 떠나게. }
    var LBackTo := FEditGridRow;
    try
      { 확정하는 동안 데이터셋이 내는 통지가 선택을 현재 레코드로 되돌려 놓지 않게 한다(SyncRowToDataSet) —
        선택은 사용자가 방금 고른 행이어야 한다. }
      FSyncingRow := True;
      try
        if LDs.Modified then
        begin
          LDs.Post;
        end
        else
        begin
          LDs.Cancel;
        end;
      finally
        FSyncingRow := False;
      end;
    except
      FSyncingRow := True;
      try
        FGrid.Row := LBackTo;
      finally
        FSyncingRow := False;
      end;

      raise;
    end;

    RefreshRowCount;
    if LDs.IsEmpty then
    begin
      Exit;
    end;
  end;

  { 주의: 선택은 <b>화면 행</b>이고 레코드는 <b>데이터 행</b>이다. 그리드가 정렬·필터 중이면 둘이 다르다. }
  var LDataRow := FGrid.MapRow(FGrid.Row);
  if LDataRow < 0 then
  begin
    Exit;
  end;

  var LTarget := LDataRow + 1;

  if (LTarget < 1) or (LTarget > LDs.RecordCount) then
  begin
    Exit;
  end;

  if LDs.RecNo = LTarget then
  begin
    Exit;
  end;

  try
    FSyncingRow := True;
    try
      LDs.RecNo := LTarget;
    finally
      FSyncingRow := False;
    end;
  except
    // 데이터셋이 옮기기를 막았다 — 선택도 있던 줄로 되돌린다(그리드가 정렬 중이면 줄과 레코드의 차례가 다르다)
    var LRecordRow := DataSetCurrentRow(LDs);
    FSyncingRow := True;
    try
      for var I := 0 to FGrid.RowCount - 1 do
      begin
        if FGrid.MapRow(I) = LRecordRow then
        begin
          FGrid.Row := I;
          Break;
        end;
      end;
    finally
      FSyncingRow := False;
    end;

    raise;
  end;
end;

{$ENDREGION}

end.
