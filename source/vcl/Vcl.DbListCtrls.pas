/// <summary>
///   DB-bound list controls showing one record as one item — list view, card view, thumbnails, timeline, simple chart.
/// </summary>
/// <remarks>
///   The five controls use the same contract: linked to <c>DataSource</c> they read all records of the dataset into
///   items, and reread whenever the dataset opens, closes or its content changes. The selected item and the dataset's
///   current record follow each other. There is no way to edit records — they are read-only views.
///   <para>Warning: reading all records requires moving the cursor. <c>TDataSetCursor</c>'s scan section keeps other
///   controls of the same data source from following while moving, and returns to the original place at the end.
///   The dataset's <c>AfterScroll</c> still fires for every record meanwhile.</para>
///   <para>Warning: they do not reread during edit or insert — moving the cursor would commit an unfinished edit
///   early. They read on the notification after editing ends.</para>
///   <para>Warning: the item count is the dataset's <c>RecordCount</c>. In a dataset that fetches in pieces, only the
///   records fetched so far become items.</para>
/// </remarks>
unit Vcl.DbListCtrls;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Generics.Collections,
  Vcl.WinControls,
  Data.DB,
  Vcl.ListView,
  Vcl.CardView,
  Vcl.ThumbView,
  Vcl.TimeLine,
  Vcl.MiniChart,
  System.DataBinding;
{$ENDREGION}

type
  /// <summary>Request to read records and rebuild the items.</summary>
  /// <param name="ACursor">Cursor with an open scan section. nil if the dataset is closed.</param>
  /// <param name="ACount">Number of records to read. 0 if closed.</param>
  TDBListLoadEvent = procedure(const ACursor: IDataCursor; ACount: Integer) of object;

  /// <summary>Request to move the control's selection to that record.</summary>
  /// <param name="ARow">Record ordinal (from 0). -1 if there is no record to point at.</param>
  TDBListRowEvent = procedure(ARow: Integer) of object;

  /// <summary>
  ///   Data link shared by the five record list controls — decides in one place when to reread and when to match the
  ///   selection.
  /// </summary>
  /// <remarks>
  ///   Warning: the "dataset changed" notification sent when a scan ends is an echo. Rereading on it would make reads
  ///   call reads forever — it is filtered by <c>IsScanEcho</c> and a reading flag.
  /// </remarks>
  TDBListLink = class(TDataLink)
  strict private
    FControl: TWinControl;
    FCursor: IDataCursor;
    FCursorDataSet: TDataSet;
    { Whether a postponed reread is in the queue — tells whether to remove it on destruction. }
    FDeferred: Boolean;
    FOnLoad: TDBListLoadEvent;
    FOnSelectRow: TDBListRowEvent;
    { Whether records are being read now — notifications arriving meanwhile are ones we raised. }
    FReading: Boolean;
    { Fingerprints of the rows read (row number → fingerprint), record count at the last read, a mark that editing just
      ended — DataSetChanged uses them to decide whether the content changed. }
    FRowHashes: TDictionary<Integer, Cardinal>;
    FLoadedCount: Integer;
    FEditEnded: Boolean;
    FRebuildCount: Integer;
    { Whether there is a change skipped without reading (was editing). }
    FStale: Boolean;
    { Whether selection and current record are being matched — keeps the notification raised while matching from moving
      the other side again. }
    FSyncing: Boolean;
    function  Cursor: IDataCursor;
    procedure DeferredRebuild;
    procedure RowEntered(ARow: Integer);
    function  Usable: Boolean;
  protected
    procedure ActiveChanged; override;
    procedure DataSetChanged; override;
    procedure DataSetScrolled(ADistance: Integer); override;
    procedure EditingChanged; override;
    procedure LayoutChanged; override;
    procedure RecordChanged(AField: TField); override;
  public
    /// <summary>Creates the link.</summary>
    /// <param name="AControl">Control that has this link.</param>
    /// <param name="AOnLoad">Method that rebuilds the items.</param>
    /// <param name="AOnSelectRow">Method that moves the selection. nil for controls without the concept of selection.</param>
    constructor Create(AControl: TWinControl; AOnLoad: TDBListLoadEvent; AOnSelectRow: TDBListRowEvent);
    /// <summary>Removes rereads left in the queue and cuts the link. Does not touch the dataset.</summary>
    destructor Destroy; override;

    /// <summary>Reads a field value of the current record as date/time.</summary>
    /// <param name="AFieldIndex">Field ordinal. Returns 0 if out of range.</param>
    /// <returns>Value. 0 if Null or not convertible to a date.</returns>
    function  CurrentDateTime(AFieldIndex: Integer): TDateTime;
    /// <summary>Reads a field value of the current record as a float.</summary>
    /// <param name="AFieldIndex">Field ordinal. Returns 0 if out of range.</param>
    /// <returns>Value. 0 if Null or not convertible to a number.</returns>
    function  CurrentFloat(AFieldIndex: Integer): Double;
    /// <summary>Converts field names to field ordinals.</summary>
    /// <param name="ANames">Field names.</param>
    /// <returns>Array of ordinals of the same length. -1 for a missing field.</returns>
    function  FieldIndices(const ANames: TArray<string>): TArray<Integer>;
    /// <summary>Display name of a field. Returns the given name as is for a missing field.</summary>
    /// <param name="AFieldIndex">Field ordinal.</param>
    /// <param name="AName">Name to use if there is no field.</param>
    /// <returns>Display name.</returns>
    function  FieldLabel(AFieldIndex: Integer; const AName: string): string;
    /// <summary>Reads a BLOB field of one record as bytes. Restores the cursor afterwards.</summary>
    /// <param name="ARow">Record ordinal (from 0).</param>
    /// <param name="AFieldName">Field name.</param>
    /// <returns>Bytes. nil if there is no field or it cannot go to that record (editing).</returns>
    function  ReadBytes(ARow: Integer; const AFieldName: string): TBytes;
    /// <summary>Reads all records, rebuilds the items and matches the selection to the current record.</summary>
    /// <remarks>Warning: does not read during edit or insert, only marks it — the notification after editing ends reads.</remarks>
    procedure Rebuild;
    /// <summary>Moves the cursor to that record inside a scan section.</summary>
    /// <param name="ARow">Record ordinal (from 0).</param>
    /// <returns>True if it is on that record.</returns>
    function  SeekRow(ARow: Integer): Boolean;
    /// <summary>Moves the control's selection to the dataset's current record.</summary>
    procedure SyncSelection;
    /// <summary>The user picked an item — moves the dataset to that record.</summary>
    /// <param name="ARow">Picked record ordinal (from 0). Nothing happens if negative.</param>
    /// <remarks>Warning: during edit or insert it does not move and returns the selection to the current record — moving would commit the edit.</remarks>
    procedure UserSelected(ARow: Integer);
    /// <summary>Names of the fields set to be visible (default for controls with empty field mapping).</summary>
    /// <returns>Array of field names. Empty if the dataset is closed.</returns>
    function  VisibleFieldNames: TArray<string>;

    /// <summary>Number of times the items were rebuilt — used to check that repainting does not trigger rereading.</summary>
    property RebuildCount: Integer read FRebuildCount;
  end;

  /// <summary>List view where one record is one item row.</summary>
  /// <remarks>
  ///   The first column is <see cref="CaptionField"/>; from the second column on, the order written in
  ///   <see cref="SubItemFields"/>.
  ///   If both are empty, all visible fields are used in field order.
  ///   If no column was created, columns are made with the fields' display names.
  ///   <para>Warning: header sorting only changes item order. <see cref="RecordOfItem"/> knows the pairing of item and
  ///   record — using the item number as a record number points at another record after sorting.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBListView = class(TListView)
  strict private
    { Field configuration when we made the columns. If empty, the columns belong to the app and are not touched. }
    FAutoColumnKey: string;
    FCaptionField: string;
    FLink: TDBListLink;
    FSubItemFields: string;
    FUserOnSelect: TNotifyEvent;
    function  GetDataSource: TDataSource;
    function  GetRebuildCount: Integer;
    procedure HandleSelect(ASender: TObject);
    function  ItemOfRecord(ARow: Integer): Integer;
    procedure LoadRecords(const ACursor: IDataCursor; ACount: Integer);
    procedure SelectRow(ARow: Integer);
    procedure SetCaptionField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetSubItemFields(const AValue: string);
    procedure SyncColumns(const ANames: TArray<string>; const AIndices: TArray<Integer>);
  protected
    procedure CreateWnd; override;
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>Cuts the data connection and destroys the control.</summary>
    destructor Destroy; override;

    /// <summary>Ordinal (from 0) of the record the item shows.</summary>
    /// <param name="AItemIndex">Item index.</param>
    /// <returns>Record ordinal. -1 if out of range.</returns>
    function  RecordOfItem(AItemIndex: Integer): Integer;
    /// <summary>Rereads the records now — call it to reflect changes made without notification.</summary>
    procedure ReloadRecords;

    /// <summary>Number of times the items were rebuilt.</summary>
    property RebuildCount: Integer read GetRebuildCount;
  published
    /// <summary>Field to show in the first column (item caption).</summary>
    property CaptionField: string read FCaptionField write SetCaptionField;
    /// <summary>Data source to get records from.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Field names to show from the second column on. Separated by <c>;</c> in column order.</summary>
    property SubItemFields: string read FSubItemFields write SetSubItemFields;

    /// <summary>Fired after the selection changes. Before that the dataset has been moved to the picked record.</summary>
    property OnSelect: TNotifyEvent read FUserOnSelect write FUserOnSelect;
  end;

  /// <summary>Card view where one record is one card.</summary>
  /// <remarks>
  ///   The card title is <see cref="CaptionField"/>; the lines below follow the order written in
  ///   <see cref="DataFields"/>.
  ///   If both are empty, all visible fields are stacked without a title.
  ///   <para>Warning: this control fills the ancestor's <c>Fields</c> (line names) and <c>TitleField</c> with the
  ///   fields' display names — values written by hand are overwritten when the field configuration changes.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBCardView = class(TCardView)
  strict private
    FCaptionField: string;
    FDataFields: string;
    { Field configuration when the line names were filled — if the same, the line names are not rewritten. }
    FLineKey: string;
    FLink: TDBListLink;
    FUserOnGetValue: TCardGetValueEvent;
    FValues: TArray<TArray<string>>;
    function  GetDataSource: TDataSource;
    function  GetRebuildCount: Integer;
    function  GetSelectedIndex: Integer;
    procedure HandleGetValue(ASender: TObject; ACardIndex, AFieldIndex: Integer; var AValue: string);
    procedure LoadRecords(const ACursor: IDataCursor; ACount: Integer);
    procedure SelectRow(ARow: Integer);
    procedure SetCaptionField(const AValue: string);
    procedure SetDataFields(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetSelectedIndex(AValue: Integer);
  protected
    procedure CreateWnd; override;
    procedure UIAElementInvoke(const AId: Integer); override;
    procedure UIAElementSelect(const AId: Integer); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure Loaded; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>Cuts the data connection and destroys the control.</summary>
    destructor Destroy; override;

    /// <summary>Rereads the records now — call it to reflect changes made without notification.</summary>
    procedure ReloadRecords;

    /// <summary>Number of times the cards were rebuilt.</summary>
    property RebuildCount: Integer read GetRebuildCount;
  published
    /// <summary>Field to show as the card title. If empty, all lines are shown with names and no title.</summary>
    property CaptionField: string read FCaptionField write SetCaptionField;
    /// <summary>Field names to stack below the title. Separated by <c>;</c> in line order.</summary>
    property DataFields: string read FDataFields write SetDataFields;
    /// <summary>Data source to get records from.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Number of the selected card (-1 = none). Changing it moves the dataset to that record.</summary>
    /// <remarks>Warning: the current record decides this value, so it is not saved to the form file.</remarks>
    property SelectedIndex: Integer read GetSelectedIndex write SetSelectedIndex stored False;

    /// <summary>Chance to adjust the value shown in one line of a card. <c>AValue</c> holds the field's display text.</summary>
    property OnGetValue: TCardGetValueEvent read FUserOnGetValue write FUserOnGetValue;
  end;

  /// <summary>Thumbnail view where one record is one thumbnail.</summary>
  /// <remarks>
  ///   The picture comes from <see cref="PathField"/> (file path) or <see cref="ImageField"/> (BLOB). If both are
  ///   written, the path wins.
  ///   <para>Warning: a BLOB is read by going to that record when the cell comes on screen — pictures of all records
  ///   are not loaded into memory in advance. While editing it cannot go to another record, so that cell stays empty
  ///   until editing ends.</para>
  ///   <para>Warning: with BLOBs the thumbnail cache is cleared on each reread — the cache key is the record ordinal,
  ///   so there is no other way to know the content changed.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBThumbView = class(TThumbView)
  strict private
    FCaptionField: string;
    FImageField: string;
    FItems: TArray<TThumbItem>;
    FLink: TDBListLink;
    FPathField: string;
    FSubCaptionField: string;
    FUserOnGetItem: TThumbGetItemEvent;
    FUserOnGetThumbnailData: TThumbDataEvent;
    FUserOnSelectionChange: TNotifyEvent;
    function  GetDataSource: TDataSource;
    function  GetRebuildCount: Integer;
    procedure HandleGetItem(ASender: TObject; AIndex: Integer; var AItem: TThumbItem);
    procedure HandleGetThumbnailData(ASender: TObject; const AKey: string; var AData: TBytes);
    procedure HandleSelectionChange(ASender: TObject);
    procedure LoadRecords(const ACursor: IDataCursor; ACount: Integer);
    procedure SelectRow(ARow: Integer);
    procedure SetCaptionField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetImageField(const AValue: string);
    procedure SetPathField(const AValue: string);
    procedure SetSubCaptionField(const AValue: string);
  protected
    procedure CreateWnd; override;
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>Cuts the data connection and destroys the control.</summary>
    destructor Destroy; override;

    /// <summary>Rereads the records now — call it to reflect changes made without notification.</summary>
    procedure ReloadRecords;

    /// <summary>Number of times the items were rebuilt.</summary>
    property RebuildCount: Integer read GetRebuildCount;
  published
    /// <summary>Field to show as the caption under a cell. If empty and <see cref="PathField"/> is used, the file name is the caption.</summary>
    property CaptionField: string read FCaptionField write SetCaptionField;
    /// <summary>Data source to get records from.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>BLOB field holding the picture bytes.</summary>
    property ImageField: string read FImageField write SetImageField;
    /// <summary>Field holding the path of the picture file.</summary>
    property PathField: string read FPathField write SetPathField;
    /// <summary>Field to show as the subtitle under the caption. It appears only when <c>SubCaptionHeight</c> is greater than 0.</summary>
    property SubCaptionField: string read FSubCaptionField write SetSubCaptionField;

    /// <summary>Chance to adjust an item. <c>AItem</c> holds the values read from the record.</summary>
    property OnGetItem: TThumbGetItemEvent read FUserOnGetItem write FUserOnGetItem;
    /// <summary>Chance to adjust the picture bytes. <c>AData</c> holds the bytes read from <see cref="ImageField"/>.</summary>
    property OnGetThumbnailData: TThumbDataEvent read FUserOnGetThumbnailData write FUserOnGetThumbnailData;
    /// <summary>Fired after the selection changes. Before that the dataset has been moved to the picked record.</summary>
    property OnSelectionChange: TNotifyEvent read FUserOnSelectionChange write FUserOnSelectionChange;
  end;

  /// <summary>Timeline where one record is one item.</summary>
  /// <remarks>
  ///   <see cref="TimeField"/> is the time, <see cref="TitleField"/> the title, <see cref="DescriptionField"/> the
  ///   description.
  ///   A record with a value in <see cref="EndTimeField"/> becomes a period item.
  ///   Items are placed in the dataset's record order — to show them in time order, sort the dataset that way.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBTimeLine = class(TTimeLine)
  strict private
    FDescriptionField: string;
    FEndTimeField: string;
    FItems: TArray<TTimelineItem>;
    FLink: TDBListLink;
    FTimeField: string;
    FTitleField: string;
    FUserOnGetItem: TTimelineGetItemEvent;
    function  GetDataSource: TDataSource;
    function  GetRebuildCount: Integer;
    function  GetSelectedIndex: Integer;
    procedure HandleGetItem(ASender: TObject; AIndex: Integer; var AItem: TTimelineItem);
    procedure LoadRecords(const ACursor: IDataCursor; ACount: Integer);
    procedure SelectRow(ARow: Integer);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDescriptionField(const AValue: string);
    procedure SetEndTimeField(const AValue: string);
    procedure SetSelectedIndex(AValue: Integer);
    procedure SetTimeField(const AValue: string);
    procedure SetTitleField(const AValue: string);
  protected
    procedure CreateWnd; override;
    procedure UIAElementInvoke(const AId: Integer); override;
    procedure UIAElementSelect(const AId: Integer); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure Loaded; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>Cuts the data connection and destroys the control.</summary>
    destructor Destroy; override;

    /// <summary>Rereads the records now — call it to reflect changes made without notification.</summary>
    procedure ReloadRecords;

    /// <summary>Number of times the items were rebuilt.</summary>
    property RebuildCount: Integer read GetRebuildCount;
  published
    /// <summary>Data source to get records from.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Field to show as the description.</summary>
    property DescriptionField: string read FDescriptionField write SetDescriptionField;
    /// <summary>Field holding the end time of a period. If empty, or a record with a Null value, it is a point item.</summary>
    property EndTimeField: string read FEndTimeField write SetEndTimeField;
    /// <summary>Index of the selected item (-1 = none). Changing it moves the dataset to that record.</summary>
    /// <remarks>Warning: the current record decides this value, so it is not saved to the form file.</remarks>
    property SelectedIndex: Integer read GetSelectedIndex write SetSelectedIndex stored False;
    /// <summary>Date/time field holding the item's time.</summary>
    property TimeField: string read FTimeField write SetTimeField;
    /// <summary>Field to show as the title.</summary>
    property TitleField: string read FTitleField write SetTitleField;

    /// <summary>Chance to adjust an item (color, icon and so on). <c>AItem</c> holds the values read from the record.</summary>
    property OnGetItem: TTimelineGetItemEvent read FUserOnGetItem write FUserOnGetItem;
  end;

  /// <summary>Simple chart loading the values of one numeric field into one series in record order.</summary>
  /// <remarks>
  ///   Values go into the first series (<c>Series[0]</c>). If there is no series one is created — set kind and color
  ///   with that series' properties. If <see cref="CategoryField"/> is written, category labels are also filled from
  ///   records.
  ///   <para>Warning: the chart has no selection indication. Clicking a point of the first series moves the dataset to
  ///   that record, but nothing is marked on the chart when the dataset moves.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBMiniChart = class(TMiniChart)
  strict private
    FCategoryField: string;
    FLink: TDBListLink;
    FValueField: string;
    function  GetDataSource: TDataSource;
    function  GetRebuildCount: Integer;
    procedure SelectRow(ARow: Integer);
    procedure LoadRecords(const ACursor: IDataCursor; ACount: Integer);
    procedure SetCategoryField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetValueField(const AValue: string);
  protected
    procedure Click; override;
    procedure CreateWnd; override;
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>Cuts the data connection and destroys the control.</summary>
    destructor Destroy; override;

    /// <summary>Rereads the records now — call it to reflect changes made without notification.</summary>
    procedure ReloadRecords;

    /// <summary>Number of times the series values were rebuilt.</summary>
    property RebuildCount: Integer read GetRebuildCount;
  published
    /// <summary>Field to use as category labels. If empty, <c>Categories</c> is not touched.</summary>
    property CategoryField: string read FCategoryField write SetCategoryField;
    /// <summary>Data source to get records from.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Numeric field holding the series values. Null or non-numeric values are loaded as 0.</summary>
    property ValueField: string read FValueField write SetValueField;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.DataSetBinding;
{$ENDREGION}

const
  { BLOB 썸네일의 캐시 열쇠 머리말 — 뒤에 레코드 순번이 붙는다. }
  CBlobKeyPrefix = 'rec:';

{$REGION 'helpers'}

{ ';' 로 구분한 필드 이름 목록을 나눈다. 빈 조각은 버린다 — 끝에 붙은 ';' 가 빈 컬럼을 만들지 않게 한다. }
function SplitFieldNames(const AText: string): TArray<string>;
begin
  Result := nil;

  for var LPart in AText.Split([';']) do
  begin
    var LName := Trim(LPart);
    if LName <> '' then
    begin
      Result := Result + [LName];
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TDBListLink'}

constructor TDBListLink.Create(AControl: TWinControl; AOnLoad: TDBListLoadEvent;
  AOnSelectRow: TDBListRowEvent);
begin
  inherited Create;

  FControl := AControl;
  FOnLoad := AOnLoad;
  FOnSelectRow := AOnSelectRow;
  FRowHashes := TDictionary<Integer, Cardinal>.Create;
end;

destructor TDBListLink.Destroy;
begin
  { 주의: 대기열에 남은 호출은 해제된 링크를 부른다 — 걷어 내고 간다. }
  if FDeferred then
  begin
    TThread.RemoveQueuedEvents(DeferredRebuild);
  end;

  FCursor := nil;
  FreeAndNil(FRowHashes);

  inherited;
end;

function TDBListLink.Usable: Boolean;
begin
  Result := not (csDestroying in FControl.ComponentState);
end;

function TDBListLink.Cursor: IDataCursor;
begin
  { 데이터셋이 바뀌면 커서도 새로 만든다 — 옛 데이터셋을 쥔 커서로 읽으면 닫힌 것을 훑는다. }
  if (FCursor = nil) or (FCursorDataSet <> DataSet) then
  begin
    var LCursor := TDataSetCursor.Create(DataSet);
    LCursor.OnRowEntered := RowEntered;
    FCursor := LCursor;
    FCursorDataSet := DataSet;
  end;

  Result := FCursor;
end;

procedure TDBListLink.ActiveChanged;
begin
  Rebuild;
end;

procedure TDBListLink.DataSetChanged;
begin
  if IsScanEcho(DataSet) then
  begin
    Exit;
  end;

  if FReading or FSyncing then
  begin
    Exit;
  end;

  { 주의: 내용이 바뀐 것과 커서만 옮겨진 것(First·Last·Locate)이 같은 통지로 온다. 가리는 법 —
    레코드 수가 달라졌거나 편집이 막 끝났으면 내용이 바뀐 것이다. 그 밖에는 <b>지금 놓인 레코드의 지문</b>을
    그 자리에서 읽어 둔 지문과 견준다(커서를 옮기지 않고 볼 수 있다). 같으면 커서만 옮겨진 것으로 보고
    선택만 지금 맞춘 뒤 다시 읽기는 메시지 루프로 미뤄 한 번으로 합친다 — 앱이 연달아 옮겨 다녀도 옮길 때마다
    전 레코드를 읽지 않는다. 다르면(다시 정렬·다시 조회) 곧바로 다시 읽는다. 읽어 둔 지문이 없는 행
    (보일 때만 읽는 컨트롤)은 가릴 수 없으므로 곧바로 다시 읽는다.
    미뤄 둔 다시 읽기는 생략하지 않는다 — 지금 놓인 레코드는 그대로인데 다른 레코드만 달라진 경우를 그것이 맞춘다. }
  var LEditEnded := FEditEnded;
  FEditEnded := False;

  var LOnlyMoved := False;
  if not LEditEnded and Active and (DataSet <> nil) and (DataSet.State = dsBrowse) and
     (DataSet.RecordCount = FLoadedCount) then
  begin
    var LKnown: Cardinal;
    LOnlyMoved := FRowHashes.TryGetValue(DataSetCurrentRow(DataSet), LKnown) and
      (LKnown = RecordFingerprint(DataSet));
  end;

  if not LOnlyMoved then
  begin
    Rebuild;

    Exit;
  end;

  FStale := True;
  if not FDeferred then
  begin
    FDeferred := True;
    TThread.ForceQueue(nil, DeferredRebuild);
  end;

  SyncSelection;
end;

procedure TDBListLink.RowEntered(ARow: Integer);
begin
  // 목록을 채우며 읽는 행의 지문을 적어 둔다(DataSetChanged 참조).
  if FReading and (DataSet <> nil) then
  begin
    FRowHashes.AddOrSetValue(ARow, RecordFingerprint(DataSet));
  end;
end;

procedure TDBListLink.DataSetScrolled(ADistance: Integer);
begin
  // 주의: 조상은 스크롤을 DataSetChanged 로 넘긴다 — 한 칸 옮길 때마다 전 레코드를 다시 읽게 된다.
  SyncSelection;
end;

procedure TDBListLink.EditingChanged;
begin
  // 편집이 끝났다(Post·Cancel) — 곧이어 오는 「바뀌었다」는 내용이 바뀐 것이다.
  if not Editing then
  begin
    FEditEnded := True;
  end;

  if Editing or not FStale or FDeferred or not Usable then
  begin
    Exit;
  end;

  { 주의: 여기서 바로 읽지 않는다. 이 통지는 Post·Cancel 의 한가운데(상태만 바뀌고 버퍼는 아직 맞춰지지 않은
    때)에 온다 — 그 틈에 커서를 옮기면 방금 넣은 레코드의 자리를 잃는다. 보통은 곧이어 오는
    DataSetChanged 가 읽고, 그것이 오지 않는 데이터셋을 위해 메시지 루프로 한 번 미뤄 둔다. }
  FDeferred := True;
  TThread.ForceQueue(nil, DeferredRebuild);
end;

procedure TDBListLink.DeferredRebuild;
begin
  FDeferred := False;

  if FStale then
  begin
    Rebuild;
  end;
end;

procedure TDBListLink.LayoutChanged;
begin
  if FReading or FSyncing then
  begin
    Exit;
  end;

  Rebuild;
end;

procedure TDBListLink.RecordChanged(AField: TField);
begin
  if FReading or FSyncing then
  begin
    Exit;
  end;

  Rebuild;
end;

procedure TDBListLink.Rebuild;
begin
  if FReading or not Usable or (csLoading in FControl.ComponentState) then
  begin
    Exit;
  end;

  var LActive := Active and (DataSet <> nil);

  { 주의: 훑을 수 있는 것은 탐색 상태뿐이다. 편집·삽입 중에 커서를 옮기면 미완성 편집이 확정되고,
    키 설정 같은 중간 상태에서는 옮기는 것 자체가 그 상태를 깬다. }
  if LActive and (DataSet.State <> dsBrowse) then
  begin
    FStale := True;
    Exit;
  end;

  FStale := False;
  FRowHashes.Clear;
  FReading := True;
  try
    Inc(FRebuildCount);

    if not LActive then
    begin
      FCursor := nil;
      FCursorDataSet := nil;
      FOnLoad(nil, 0);
    end
    else
    begin
      // 목록은 전 레코드를 한 번에 보인다 — 나눠 가져오는 데이터셋이면 남은 행을 마저 가져온 뒤에 센다.
      FetchAllRows(DataSet);

      var LCursor := Cursor;
      LCursor.BeginScan;
      try
        FOnLoad(LCursor, Max(0, LCursor.RecordCount));

        { 주의: 보일 때만 읽는 컨트롤(섬네일·타임라인)은 채울 때 행을 읽지 않는다 — 지문이 없으면 커서 이동과
          내용 변경을 가릴 수 없어 옮길 때마다 다시 읽게 된다. 읽지 않은 행은 여기서 한 번 훑어 지문만 적는다
          (같은 스캔 안이라 앱에는 보이지 않는다). }
        for var LRow := 0 to LCursor.RecordCount - 1 do
        begin
          if not FRowHashes.ContainsKey(LRow) then
          begin
            LCursor.MoveTo(LRow);
            if LCursor.RecNo = LRow then
            begin
              FRowHashes.AddOrSetValue(LRow, RecordFingerprint(DataSet));
            end;
          end;
        end;
      finally
        LCursor.EndScan;
      end;
    end;
  finally
    FReading := False;
  end;

  FLoadedCount := -1;
  if LActive then
  begin
    FLoadedCount := DataSet.RecordCount;
  end;

  SyncSelection;
end;

function TDBListLink.SeekRow(ARow: Integer): Boolean;
begin
  var LCursor := Cursor;
  LCursor.MoveTo(ARow);
  Result := LCursor.RecNo = ARow;
end;

procedure TDBListLink.SyncSelection;
begin
  if FReading or FSyncing or not Usable or not Assigned(FOnSelectRow) then
  begin
    Exit;
  end;

  { 주의: 창이 생기기 전에는 맞추지 않는다 — 선택을 옮기면 컨트롤이 「보이게 스크롤」하려고 클라이언트 크기를
    묻고, 부모가 아직 없으면 그 물음이 예외다. 창이 생길 때 컨트롤이 다시 부른다. }
  if not FControl.HandleAllocated then
  begin
    Exit;
  end;

  var LRow := -1;
  if Active and (DataSet <> nil) then
  begin
    LRow := DataSetCurrentRow(DataSet);
  end;

  FSyncing := True;
  try
    FOnSelectRow(LRow);
  finally
    FSyncing := False;
  end;
end;

procedure TDBListLink.UserSelected(ARow: Integer);
begin
  if FReading or FSyncing or (ARow < 0) or not Usable then
  begin
    Exit;
  end;

  if not Active or (DataSet = nil) then
  begin
    Exit;
  end;

  if DataSet.State <> dsBrowse then
  begin
    SyncSelection;
    Exit;
  end;

  if DataSetCurrentRow(DataSet) = ARow then
  begin
    Exit;
  end;

  FSyncing := True;
  try
    DataSet.RecNo := ARow + 1;
  finally
    FSyncing := False;

    // 옮기지 못했으면(BeforeScroll 이 막았다) 선택이 실제 현재 레코드로 돌아간다.
    SyncSelection;
  end;
end;

function TDBListLink.FieldIndices(const ANames: TArray<string>): TArray<Integer>;
begin
  SetLength(Result, Length(ANames));

  var LCursor := Cursor;
  for var I := 0 to High(ANames) do
  begin
    Result[I] := LCursor.IndexOfField(ANames[I]);
  end;
end;

function TDBListLink.FieldLabel(AFieldIndex: Integer; const AName: string): string;
begin
  Result := AName;

  if (DataSet <> nil) and (AFieldIndex >= 0) and (AFieldIndex < DataSet.FieldCount) then
  begin
    Result := DataSet.Fields[AFieldIndex].DisplayLabel;
  end;
end;

function TDBListLink.VisibleFieldNames: TArray<string>;
begin
  Result := nil;

  if DataSet = nil then
  begin
    Exit;
  end;

  for var I := 0 to DataSet.FieldCount - 1 do
  begin
    if DataSet.Fields[I].Visible then
    begin
      Result := Result + [DataSet.Fields[I].FieldName];
    end;
  end;
end;

function TDBListLink.CurrentDateTime(AFieldIndex: Integer): TDateTime;
begin
  Result := 0;

  if (DataSet = nil) or (AFieldIndex < 0) or (AFieldIndex >= DataSet.FieldCount) then
  begin
    Exit;
  end;

  var LField := DataSet.Fields[AFieldIndex];
  if LField.IsNull then
  begin
    Exit;
  end;

  { 주의: 글자 필드에 날짜가 아닌 값이 들어 있으면 변환이 예외다. 이 호출은 데이터셋 통지 안에서 돌므로
    예외를 올리면 Post·Open 이 실패한 것으로 보인다 — 그 레코드만 0 으로 둔다. }
  try
    Result := FieldAsDateTime(LField);
  except
    on EConvertError do
    begin
      Result := 0;
    end;

    on EDatabaseError do
    begin
      Result := 0;
    end;
  end;
end;

function TDBListLink.CurrentFloat(AFieldIndex: Integer): Double;
begin
  Result := 0;

  if (DataSet = nil) or (AFieldIndex < 0) or (AFieldIndex >= DataSet.FieldCount) then
  begin
    Exit;
  end;

  var LField := DataSet.Fields[AFieldIndex];
  if LField.IsNull then
  begin
    Exit;
  end;

  // 주의: CurrentDateTime 과 같은 까닭으로 변환 실패를 올리지 않는다.
  try
    Result := LField.AsFloat;
  except
    on EConvertError do
    begin
      Result := 0;
    end;

    on EDatabaseError do
    begin
      Result := 0;
    end;
  end;
end;

function TDBListLink.ReadBytes(ARow: Integer; const AFieldName: string): TBytes;
begin
  Result := nil;

  if not Usable or not Active or (DataSet = nil) or (ARow < 0) then
  begin
    Exit;
  end;

  var LField := DataSet.FindField(AFieldName);
  if LField = nil then
  begin
    Exit;
  end;

  { 그리는 중에 불린다 — 스캔이 끝나며 나가는 통지를 다시 읽기로 받지 않게 읽는 중 표시를 세운다.
    다시 읽기 안에서 불려도 바깥의 표시를 지우지 않도록 이전 값을 되돌린다. }
  var LPrev := FReading;
  FReading := True;
  try
    var LCursor := Cursor;
    LCursor.BeginScan;
    try
      if SeekRow(ARow) then
      begin
        Result := LField.AsBytes;
      end;
    finally
      LCursor.EndScan;
    end;
  finally
    FReading := LPrev;
  end;
end;

{$ENDREGION}

{$REGION 'TDBListView'}

constructor TDBListView.Create(AOwner: TComponent);
begin
  inherited;

  FLink := TDBListLink.Create(Self, LoadRecords, SelectRow);

  { 조상에는 선택이 바뀔 때 불리는 가상 메서드가 없다 — 이벤트 자리를 우리가 쓰고 앱의 핸들러는 뒤에 부른다. }
  inherited OnSelect := HandleSelect;
end;

destructor TDBListView.Destroy;
begin
  { 주의: 조상보다 먼저 끊는다 — 해체 도중에 데이터셋 통지가 들어오면 반쯤 없어진 항목을 다시 만든다. }
  FreeAndNil(FLink);

  inherited;
end;

procedure TDBListView.CreateWnd;
begin
  inherited;

  if FLink <> nil then
  begin
    FLink.SyncSelection;
  end;
end;

procedure TDBListView.Loaded;
begin
  inherited;

  FLink.Rebuild;
end;

procedure TDBListView.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FLink <> nil) and (AComponent = FLink.DataSource) then
  begin
    FLink.DataSource := nil;
  end;
end;

function TDBListView.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBListView.GetRebuildCount: Integer;
begin
  Result := FLink.RebuildCount;
end;

procedure TDBListView.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(Self);
  end;
end;

procedure TDBListView.SetCaptionField(const AValue: string);
begin
  if FCaptionField = AValue then
  begin
    Exit;
  end;

  FCaptionField := AValue;
  FLink.Rebuild;
end;

procedure TDBListView.SetSubItemFields(const AValue: string);
begin
  if FSubItemFields = AValue then
  begin
    Exit;
  end;

  FSubItemFields := AValue;
  FLink.Rebuild;
end;

procedure TDBListView.ReloadRecords;
begin
  FLink.Rebuild;
end;

function TDBListView.RecordOfItem(AItemIndex: Integer): Integer;
begin
  Result := -1;

  { 항목은 레코드 차례대로 넣으므로 「넣은 순서」가 곧 레코드 순번이다 — 정렬·끌어 옮기기로 자리가 바뀌어도 남는다. }
  if (AItemIndex >= 0) and (AItemIndex < Items.Count) then
  begin
    Result := Items[AItemIndex].Seq;
  end;
end;

function TDBListView.ItemOfRecord(ARow: Integer): Integer;
begin
  Result := -1;

  if (ARow < 0) or (ARow >= Items.Count) then
  begin
    Exit;
  end;

  // 정렬하지 않았으면 제자리에 있다 — 대부분은 여기서 끝난다.
  if Items[ARow].Seq = ARow then
  begin
    Exit(ARow);
  end;

  for var I := 0 to Items.Count - 1 do
  begin
    if Items[I].Seq = ARow then
    begin
      Exit(I);
    end;
  end;
end;

procedure TDBListView.HandleSelect(ASender: TObject);
begin
  if FLink <> nil then
  begin
    FLink.UserSelected(RecordOfItem(SelectedIndex));
  end;

  if Assigned(FUserOnSelect) then
  begin
    FUserOnSelect(Self);
  end;
end;

procedure TDBListView.SelectRow(ARow: Integer);
begin
  SelectedIndex := ItemOfRecord(ARow);
end;

procedure TDBListView.SyncColumns(const ANames: TArray<string>; const AIndices: TArray<Integer>);
begin
  // 앱이 만든 컬럼이 있으면 그대로 둔다.
  if (Columns.Count > 0) and (FAutoColumnKey = '') then
  begin
    Exit;
  end;

  { 필드 구성이 그대로면 다시 만들지 않는다 — 다시 읽을 때마다 사용자가 끌어 맞춘 컬럼 폭이 처음으로 돌아간다. }
  var LKey := string.Join(';', ANames);
  if (LKey = FAutoColumnKey) and (Columns.Count = Length(ANames)) then
  begin
    Exit;
  end;

  Columns.BeginUpdate;
  try
    Columns.Clear;

    for var I := 0 to High(ANames) do
    begin
      var LWidth := 80;
      if AIndices[I] >= 0 then
      begin
        LWidth := EnsureRange(FLink.DataSet.Fields[AIndices[I]].DisplayWidth * 8 + 16, 60, 240);
      end;

      Columns.Add(FLink.FieldLabel(AIndices[I], ANames[I]), LWidth);
    end;
  finally
    Columns.EndUpdate;
  end;

  FAutoColumnKey := LKey;
end;

procedure TDBListView.LoadRecords(const ACursor: IDataCursor; ACount: Integer);
begin
  // 항목을 새로 넣으면 정렬이 풀린 순서가 된다 — 걸려 있던 정렬을 끝에서 다시 건다.
  var LSort := SortLevels;

  BeginUpdate;
  try
    Items.BeginUpdate;
    try
      Items.Clear;

      if ACursor <> nil then
      begin
        var LNames: TArray<string>;
        if (FCaptionField = '') and (FSubItemFields = '') then
        begin
          LNames := FLink.VisibleFieldNames;
        end
        else
        begin
          LNames := [FCaptionField] + SplitFieldNames(FSubItemFields);
        end;

        var LIndices := FLink.FieldIndices(LNames);
        SyncColumns(LNames, LIndices);

        for var LRow := 0 to ACount - 1 do
        begin
          var LCaption := '';
          if Length(LIndices) > 0 then
          begin
            LCaption := ACursor.GetAsStringAt(LRow, LIndices[0]);
          end;

          var LItem := Items.Add(LCaption);
          for var I := 1 to High(LIndices) do
          begin
            LItem.SubItems.Add(ACursor.GetAsStringAt(LRow, LIndices[I]));
          end;
        end;
      end;
    finally
      Items.EndUpdate;
    end;

    if Length(LSort) > 0 then
    begin
      SetSortLevels(LSort);
    end;
  finally
    EndUpdate;
  end;
end;

{$ENDREGION}

{$REGION 'TDBCardView'}

constructor TDBCardView.Create(AOwner: TComponent);
begin
  inherited;

  FLink := TDBListLink.Create(Self, LoadRecords, SelectRow);

  // 카드의 값은 조상이 이벤트로만 묻는다 — 그 자리를 우리가 쓰고 앱의 핸들러는 뒤에 부른다.
  inherited OnGetValue := HandleGetValue;
end;

destructor TDBCardView.Destroy;
begin
  // 주의: 조상보다 먼저 끊는다 — 해체 도중의 데이터셋 통지가 카드를 다시 만들지 않게 한다.
  FreeAndNil(FLink);

  inherited;
end;

procedure TDBCardView.CreateWnd;
begin
  inherited;

  if FLink <> nil then
  begin
    FLink.SyncSelection;
  end;
end;

procedure TDBCardView.Loaded;
begin
  inherited;

  FLink.Rebuild;
end;

procedure TDBCardView.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FLink <> nil) and (AComponent = FLink.DataSource) then
  begin
    FLink.DataSource := nil;
  end;
end;

function TDBCardView.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBCardView.GetRebuildCount: Integer;
begin
  Result := FLink.RebuildCount;
end;

function TDBCardView.GetSelectedIndex: Integer;
begin
  Result := inherited SelectedIndex;
end;

procedure TDBCardView.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(Self);
  end;
end;

procedure TDBCardView.SetCaptionField(const AValue: string);
begin
  if FCaptionField = AValue then
  begin
    Exit;
  end;

  FCaptionField := AValue;
  FLink.Rebuild;
end;

procedure TDBCardView.SetDataFields(const AValue: string);
begin
  if FDataFields = AValue then
  begin
    Exit;
  end;

  FDataFields := AValue;
  FLink.Rebuild;
end;

procedure TDBCardView.SetSelectedIndex(AValue: Integer);
begin
  inherited SelectedIndex := AValue;

  if FLink <> nil then
  begin
    FLink.UserSelected(inherited SelectedIndex);
  end;
end;

procedure TDBCardView.ReloadRecords;
begin
  FLink.Rebuild;
end;

procedure TDBCardView.UIAElementInvoke(const AId: Integer);
begin
  inherited;

  // 보조기술로 고른 것도 사용자의 선택이다 — 데이터셋을 그 레코드로 옮긴다.
  if FLink <> nil then
  begin
    FLink.UserSelected(inherited SelectedIndex);
  end;
end;

procedure TDBCardView.UIAElementSelect(const AId: Integer);
begin
  inherited;

  if FLink <> nil then
  begin
    FLink.UserSelected(inherited SelectedIndex);
  end;
end;

procedure TDBCardView.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  { 조상의 선택 세터는 가상이 아니다 — 키와 마우스로 바뀐 선택은 입력이 끝난 자리에서 데이터셋에 알린다. }
  if FLink <> nil then
  begin
    FLink.UserSelected(inherited SelectedIndex);
  end;
end;

procedure TDBCardView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if (AButton = mbLeft) and (FLink <> nil) then
  begin
    FLink.UserSelected(inherited SelectedIndex);
  end;
end;

procedure TDBCardView.HandleGetValue(ASender: TObject; ACardIndex, AFieldIndex: Integer; var AValue: string);
begin
  if (ACardIndex >= 0) and (ACardIndex < Length(FValues)) and
     (AFieldIndex >= 0) and (AFieldIndex < Length(FValues[ACardIndex])) then
  begin
    AValue := FValues[ACardIndex][AFieldIndex];
  end;

  if Assigned(FUserOnGetValue) then
  begin
    FUserOnGetValue(Self, ACardIndex, AFieldIndex, AValue);
  end;
end;

procedure TDBCardView.SelectRow(ARow: Integer);
begin
  inherited SelectedIndex := ARow;
end;

procedure TDBCardView.LoadRecords(const ACursor: IDataCursor; ACount: Integer);
begin
  var LValues: TArray<TArray<string>> := nil;

  BeginUpdate;
  try
    if ACursor <> nil then
    begin
      var LNames: TArray<string>;
      var LTitle := -1;
      if (FCaptionField = '') and (FDataFields = '') then
      begin
        LNames := FLink.VisibleFieldNames;
      end
      else
      if FCaptionField <> '' then
      begin
        LNames := [FCaptionField] + SplitFieldNames(FDataFields);
        LTitle := 0;
      end
      else
      begin
        LNames := SplitFieldNames(FDataFields);
      end;

      var LIndices := FLink.FieldIndices(LNames);

      { 필드 구성이 그대로면 줄 이름을 다시 쓰지 않는다 — 쓸 때마다 조상이 다시 그린다. }
      var LKey := string.Join(';', LNames) + '|' + IntToStr(LTitle);
      if (LKey <> FLineKey) or (Fields.Count <> Length(LNames)) then
      begin
        Fields.BeginUpdate;
        try
          Fields.Clear;
          for var I := 0 to High(LNames) do
          begin
            Fields.Add(FLink.FieldLabel(LIndices[I], LNames[I]));
          end;
        finally
          Fields.EndUpdate;
        end;

        TitleField := LTitle;
        FLineKey := LKey;
      end;

      SetLength(LValues, ACount);
      for var LRow := 0 to ACount - 1 do
      begin
        SetLength(LValues[LRow], Length(LIndices));
        for var I := 0 to High(LIndices) do
        begin
          LValues[LRow][I] := ACursor.GetAsStringAt(LRow, LIndices[I]);
        end;
      end;
    end;

    FValues := LValues;
    CardCount := Length(FValues);
    Invalidate;
  finally
    EndUpdate;
  end;
end;

{$ENDREGION}

{$REGION 'TDBThumbView'}

constructor TDBThumbView.Create(AOwner: TComponent);
begin
  inherited;

  FLink := TDBListLink.Create(Self, LoadRecords, SelectRow);

  { 주의: 조상의 가상 모드로 항목을 공급한다. 항목을 조상에 넣어 두는 길은 통째로 비우는 것 말고는 고칠 방법이
    없어, 레코드 하나가 바뀔 때마다 스크롤이 맨 위로 가고 썸네일을 전부 다시 만든다. }
  inherited OnGetItem := HandleGetItem;
  inherited OnGetThumbnailData := HandleGetThumbnailData;
  inherited OnSelectionChange := HandleSelectionChange;
end;

destructor TDBThumbView.Destroy;
begin
  // 주의: 조상보다 먼저 끊는다 — 해체 도중의 데이터셋 통지가 항목을 다시 만들지 않게 한다.
  FreeAndNil(FLink);

  inherited;
end;

procedure TDBThumbView.CreateWnd;
begin
  inherited;

  if FLink <> nil then
  begin
    FLink.SyncSelection;
  end;
end;

procedure TDBThumbView.Loaded;
begin
  inherited;

  FLink.Rebuild;
end;

procedure TDBThumbView.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FLink <> nil) and (AComponent = FLink.DataSource) then
  begin
    FLink.DataSource := nil;
  end;
end;

function TDBThumbView.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBThumbView.GetRebuildCount: Integer;
begin
  Result := FLink.RebuildCount;
end;

procedure TDBThumbView.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(Self);
  end;
end;

procedure TDBThumbView.SetCaptionField(const AValue: string);
begin
  if FCaptionField = AValue then
  begin
    Exit;
  end;

  FCaptionField := AValue;
  FLink.Rebuild;
end;

procedure TDBThumbView.SetImageField(const AValue: string);
begin
  if FImageField = AValue then
  begin
    Exit;
  end;

  FImageField := AValue;
  FLink.Rebuild;
end;

procedure TDBThumbView.SetPathField(const AValue: string);
begin
  if FPathField = AValue then
  begin
    Exit;
  end;

  FPathField := AValue;
  FLink.Rebuild;
end;

procedure TDBThumbView.SetSubCaptionField(const AValue: string);
begin
  if FSubCaptionField = AValue then
  begin
    Exit;
  end;

  FSubCaptionField := AValue;
  FLink.Rebuild;
end;

procedure TDBThumbView.ReloadRecords;
begin
  FLink.Rebuild;
end;

procedure TDBThumbView.HandleGetItem(ASender: TObject; AIndex: Integer; var AItem: TThumbItem);
begin
  if (AIndex >= 0) and (AIndex < Length(FItems)) then
  begin
    AItem := FItems[AIndex];
  end;

  if Assigned(FUserOnGetItem) then
  begin
    FUserOnGetItem(Self, AIndex, AItem);
  end;
end;

procedure TDBThumbView.HandleGetThumbnailData(ASender: TObject; const AKey: string; var AData: TBytes);
begin
  if (FLink <> nil) and (FImageField <> '') and AKey.StartsWith(CBlobKeyPrefix) then
  begin
    var LRow := StrToIntDef(AKey.Substring(Length(CBlobKeyPrefix)), -1);
    AData := FLink.ReadBytes(LRow, FImageField);
  end;

  if Assigned(FUserOnGetThumbnailData) then
  begin
    FUserOnGetThumbnailData(Self, AKey, AData);
  end;
end;

procedure TDBThumbView.HandleSelectionChange(ASender: TObject);
begin
  if FLink <> nil then
  begin
    FLink.UserSelected(SelectedIndex);
  end;

  if Assigned(FUserOnSelectionChange) then
  begin
    FUserOnSelectionChange(Self);
  end;
end;

procedure TDBThumbView.SelectRow(ARow: Integer);
begin
  if ARow >= Count then
  begin
    ARow := -1;
  end;

  // 같은 자리면 건드리지 않는다 — 조상의 세터는 같은 값에도 선택 이벤트를 낸다.
  if SelectedIndex <> ARow then
  begin
    SelectedIndex := ARow;
  end;
end;

procedure TDBThumbView.LoadRecords(const ACursor: IDataCursor; ACount: Integer);
begin
  var LItems: TArray<TThumbItem> := nil;
  var LBlob := False;

  if ACursor <> nil then
  begin
    var LCaption := ACursor.IndexOfField(FCaptionField);
    var LSubCaption := ACursor.IndexOfField(FSubCaptionField);
    var LPath := ACursor.IndexOfField(FPathField);
    LBlob := (LPath < 0) and (ACursor.IndexOfField(FImageField) >= 0);

    SetLength(LItems, ACount);
    for var LRow := 0 to ACount - 1 do
    begin
      var LItem := Default(TThumbItem);
      LItem.Tag := LRow;
      LItem.Caption := ACursor.GetAsStringAt(LRow, LCaption);
      LItem.SubCaption := ACursor.GetAsStringAt(LRow, LSubCaption);

      if LPath >= 0 then
      begin
        LItem.Source := tsFile;
        LItem.Key := ACursor.GetAsStringAt(LRow, LPath);
        if LCaption < 0 then
        begin
          LItem.Caption := ExtractFileName(LItem.Key);
        end;
      end
      else
      if LBlob then
      begin
        LItem.Source := tsData;
        LItem.Key := CBlobKeyPrefix + IntToStr(LRow);
      end;

      LItems[LRow] := LItem;
    end;
  end;

  BeginUpdate;
  try
    FItems := LItems;
    VirtualCount := Length(FItems);

    if LBlob then
    begin
      Refresh;
    end
    else
    begin
      Invalidate;
    end;
  finally
    EndUpdate;
  end;
end;

{$ENDREGION}

{$REGION 'TDBTimeLine'}

constructor TDBTimeLine.Create(AOwner: TComponent);
begin
  inherited;

  FLink := TDBListLink.Create(Self, LoadRecords, SelectRow);

  { 주의: 조상의 가상 모드로 항목을 공급한다 — 항목을 조상에 넣어 두면 다시 읽을 때마다 비워야 하고,
    비우면 스크롤이 맨 위로 돌아간다. }
  inherited OnGetItem := HandleGetItem;
end;

destructor TDBTimeLine.Destroy;
begin
  // 주의: 조상보다 먼저 끊는다 — 해체 도중의 데이터셋 통지가 항목을 다시 만들지 않게 한다.
  FreeAndNil(FLink);

  inherited;
end;

procedure TDBTimeLine.CreateWnd;
begin
  inherited;

  if FLink <> nil then
  begin
    FLink.SyncSelection;
  end;
end;

procedure TDBTimeLine.Loaded;
begin
  inherited;

  FLink.Rebuild;
end;

procedure TDBTimeLine.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FLink <> nil) and (AComponent = FLink.DataSource) then
  begin
    FLink.DataSource := nil;
  end;
end;

function TDBTimeLine.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBTimeLine.GetRebuildCount: Integer;
begin
  Result := FLink.RebuildCount;
end;

function TDBTimeLine.GetSelectedIndex: Integer;
begin
  Result := inherited SelectedIndex;
end;

procedure TDBTimeLine.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(Self);
  end;
end;

procedure TDBTimeLine.SetDescriptionField(const AValue: string);
begin
  if FDescriptionField = AValue then
  begin
    Exit;
  end;

  FDescriptionField := AValue;
  FLink.Rebuild;
end;

procedure TDBTimeLine.SetEndTimeField(const AValue: string);
begin
  if FEndTimeField = AValue then
  begin
    Exit;
  end;

  FEndTimeField := AValue;
  FLink.Rebuild;
end;

procedure TDBTimeLine.SetTimeField(const AValue: string);
begin
  if FTimeField = AValue then
  begin
    Exit;
  end;

  FTimeField := AValue;
  FLink.Rebuild;
end;

procedure TDBTimeLine.SetTitleField(const AValue: string);
begin
  if FTitleField = AValue then
  begin
    Exit;
  end;

  FTitleField := AValue;
  FLink.Rebuild;
end;

procedure TDBTimeLine.SetSelectedIndex(AValue: Integer);
begin
  // 조상의 세터는 위쪽 범위를 보지 않는다 — 없는 항목을 고른 채로 두지 않는다.
  if AValue >= Count then
  begin
    AValue := -1;
  end;

  inherited SelectedIndex := AValue;

  if FLink <> nil then
  begin
    FLink.UserSelected(inherited SelectedIndex);
  end;
end;

procedure TDBTimeLine.ReloadRecords;
begin
  FLink.Rebuild;
end;

procedure TDBTimeLine.UIAElementInvoke(const AId: Integer);
begin
  inherited;

  // 보조기술로 고른 것도 사용자의 선택이다 — 데이터셋을 그 레코드로 옮긴다.
  if FLink <> nil then
  begin
    FLink.UserSelected(inherited SelectedIndex);
  end;
end;

procedure TDBTimeLine.UIAElementSelect(const AId: Integer);
begin
  inherited;

  if FLink <> nil then
  begin
    FLink.UserSelected(inherited SelectedIndex);
  end;
end;

procedure TDBTimeLine.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  { 조상의 선택 세터는 가상이 아니다 — 키와 마우스로 바뀐 선택은 입력이 끝난 자리에서 데이터셋에 알린다. }
  if FLink <> nil then
  begin
    FLink.UserSelected(inherited SelectedIndex);
  end;
end;

procedure TDBTimeLine.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if (AButton = mbLeft) and (FLink <> nil) then
  begin
    FLink.UserSelected(inherited SelectedIndex);
  end;
end;

procedure TDBTimeLine.HandleGetItem(ASender: TObject; AIndex: Integer; var AItem: TTimelineItem);
begin
  if (AIndex >= 0) and (AIndex < Length(FItems)) then
  begin
    AItem := FItems[AIndex];
  end;

  if Assigned(FUserOnGetItem) then
  begin
    FUserOnGetItem(Self, AIndex, AItem);
  end;
end;

procedure TDBTimeLine.SelectRow(ARow: Integer);
begin
  if ARow >= Count then
  begin
    ARow := -1;
  end;

  inherited SelectedIndex := ARow;
end;

procedure TDBTimeLine.LoadRecords(const ACursor: IDataCursor; ACount: Integer);
begin
  var LItems: TArray<TTimelineItem> := nil;

  if ACursor <> nil then
  begin
    var LTime := ACursor.IndexOfField(FTimeField);
    var LEndTime := ACursor.IndexOfField(FEndTimeField);
    var LTitle := ACursor.IndexOfField(FTitleField);
    var LDescription := ACursor.IndexOfField(FDescriptionField);

    SetLength(LItems, ACount);
    for var LRow := 0 to ACount - 1 do
    begin
      var LItem := Default(TTimelineItem);
      LItem.Tag := LRow;

      if FLink.SeekRow(LRow) then
      begin
        LItem.Time := FLink.CurrentDateTime(LTime);
        LItem.EndTime := FLink.CurrentDateTime(LEndTime);
        if LItem.EndTime <> 0 then
        begin
          LItem.Kind := tikRange;
        end;

        LItem.Title := ACursor.GetAsString(LTitle);
        LItem.Description := ACursor.GetAsString(LDescription);
      end;

      LItems[LRow] := LItem;
    end;
  end;

  BeginUpdate;
  try
    FItems := LItems;
    VirtualCount := Length(FItems);
    Invalidate;
  finally
    EndUpdate;
  end;
end;

{$ENDREGION}

{$REGION 'TDBMiniChart'}

constructor TDBMiniChart.Create(AOwner: TComponent);
begin
  inherited;

  // 데이터셋의 현재 레코드를 차트에서 강조한다.
  FLink := TDBListLink.Create(Self, LoadRecords, SelectRow);
end;

destructor TDBMiniChart.Destroy;
begin
  // 주의: 조상보다 먼저 끊는다 — 해체 도중의 데이터셋 통지가 계열을 다시 채우지 않게 한다.
  FreeAndNil(FLink);

  inherited;
end;

procedure TDBMiniChart.SelectRow(ARow: Integer);
begin
  MarkedPoint := ARow;
end;

procedure TDBMiniChart.CreateWnd;
begin
  inherited;

  // 창이 생기기 전에 묶였으면 강조를 맞출 기회가 없었다 — 여기서 맞춘다.
  if FLink <> nil then
  begin
    FLink.SyncSelection;
  end;
end;

procedure TDBMiniChart.Loaded;
begin
  inherited;

  FLink.Rebuild;
end;

procedure TDBMiniChart.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FLink <> nil) and (AComponent = FLink.DataSource) then
  begin
    FLink.DataSource := nil;
  end;
end;

function TDBMiniChart.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBMiniChart.GetRebuildCount: Integer;
begin
  Result := FLink.RebuildCount;
end;

procedure TDBMiniChart.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(Self);
  end;
end;

procedure TDBMiniChart.SetCategoryField(const AValue: string);
begin
  if FCategoryField = AValue then
  begin
    Exit;
  end;

  FCategoryField := AValue;
  FLink.Rebuild;
end;

procedure TDBMiniChart.SetValueField(const AValue: string);
begin
  if FValueField = AValue then
  begin
    Exit;
  end;

  FValueField := AValue;
  FLink.Rebuild;
end;

procedure TDBMiniChart.ReloadRecords;
begin
  FLink.Rebuild;
end;

procedure TDBMiniChart.Click;
begin
  inherited;

  // 레코드에서 온 것은 첫 계열뿐이다 — 다른 계열의 지점은 레코드와 짝이 없다.
  if (FLink <> nil) and (HoverSeries = 0) and (HoverPoint >= 0) then
  begin
    FLink.UserSelected(HoverPoint);
  end;
end;

procedure TDBMiniChart.LoadRecords(const ACursor: IDataCursor; ACount: Integer);
begin
  var LValues: TArray<Double> := nil;
  var LCategories: TArray<string> := nil;

  if ACursor <> nil then
  begin
    var LValue := ACursor.IndexOfField(FValueField);
    var LCategory := ACursor.IndexOfField(FCategoryField);

    if LValue >= 0 then
    begin
      SetLength(LValues, ACount);
      SetLength(LCategories, ACount);

      for var LRow := 0 to ACount - 1 do
      begin
        if FLink.SeekRow(LRow) then
        begin
          LValues[LRow] := FLink.CurrentFloat(LValue);
          LCategories[LRow] := ACursor.GetAsString(LCategory);
        end;
      end;
    end;
  end;

  BeginUpdate;
  try
    // 계열이 없고 실을 값도 없으면 만들지 않는다 — 빈 계열이 범례에 이름 없는 칸으로 나온다.
    if (Series.Count = 0) and (Length(LValues) > 0) then
    begin
      Series.Add;
    end;

    if Series.Count > 0 then
    begin
      Series[0].SetValues(LValues);
    end;

    if FCategoryField <> '' then
    begin
      Categories.BeginUpdate;
      try
        Categories.Clear;
        for var LText in LCategories do
        begin
          Categories.Add(LText);
        end;
      finally
        Categories.EndUpdate;
      end;
    end;

    Invalidate;
  finally
    EndUpdate;
  end;
end;

{$ENDREGION}

end.
