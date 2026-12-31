/// <summary>
///   Gantt chart - task list on the left and duration bars placed on a time axis on the right.
/// </summary>
/// <remarks>
///   The place in project or production schedules that shows "what, from when to when" on one screen.
///   <para>Warning: how it differs from <see cref="TScheduler"/> - the scheduler is a calendar (one day is one cell)
///   while in Gantt tasks are rows. Even with the same data the viewing axis differs, so the controls are
///   separate.</para>
///   <para>Warning: bars connect precedence relations (dependencies) with arrows. Without dependencies only bars are
///   shown.</para>
/// </remarks>
unit Vcl.Gantt;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,   { VK_* · DLGC_WANTARROWS · MulDiv }
  Winapi.Messages,
  System.Classes,
  System.Types,
  System.UITypes,
  Vcl.WinControls,
  Vcl.Canvas,        { TCanvasBase: canvas of IPrintable.PrintPage }
  Vcl.Direct2D,
  Vcl.Printers,         { IPrintable: printing contract }
  Vcl.Controls,
  Vcl.ScrollControl,
  Vcl.UIAProvider,
  Vcl.Color;   { IAccessibleControl: accessibility contract }
{$ENDREGION}

type
  TGantt = class;

  /// <summary>One task of the Gantt.</summary>
  TGanttTask = class(TCollectionItem)
  private
    FCaption: string;
    FColor: TColor;
    FDependsOn: Integer;
    FFinish: TDateTime;
    FProgress: Double;
    FStart: TDateTime;
    FTag: NativeInt;

    procedure SetCaption(const AValue: string);
    procedure SetColor(AValue: TColor);
    procedure SetFinish(AValue: TDateTime);
    procedure SetProgress(AValue: Double);
    procedure SetStart(AValue: TDateTime);
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
  published
    /// <summary>Task name - shown in the left list.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>Bar color. <c>clNone</c> (default) uses the theme accent color.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>
    ///   Index of the preceding task (-1 = none). An arrow connects the end of that task to the start of this one.
    /// </summary>
    /// <remarks>Warning: pointing at itself or a later task is not blocked - the arrow just looks odd; it is not a
    ///   structure where traversal loops (only one level is drawn).</remarks>
    property DependsOn: Integer read FDependsOn write FDependsOn default -1;
    /// <summary>End time. If before the start it is set to the start.</summary>
    property Finish: TDateTime read FFinish write SetFinish;
    /// <summary>Progress 0 to 1. Shown as the filled part inside the bar.</summary>
    property Progress: Double read FProgress write SetProgress;
    /// <summary>Start time.</summary>
    property Start: TDateTime read FStart write SetStart;
    /// <summary>Arbitrary value used by the caller.</summary>
    property Tag: NativeInt read FTag write FTag default 0;
  end;

  /// <summary>Task list.</summary>
  TGanttTasks = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TGanttTask;
    procedure SetItem(AIndex: Integer; AValue: TGanttTask);
  protected
    { Warning: <c>TCollection</c> has no change event that can be hooked from outside - overriding <c>Update</c> is the
      only path. Without it <c>TasksChanged</c> is never called, and adding tasks at run time does not update the
      scroll range. }
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>Adds a task.</summary>
    /// <param name="ACaption">Name.</param>
    /// <param name="AStart">Start.</param>
    /// <param name="AFinish">End.</param>
    /// <returns>The added task.</returns>
    function  Add(const ACaption: string; AStart, AFinish: TDateTime): TGanttTask; overload;

    /// <summary>Accesses a task by index.</summary>
    property Items[AIndex: Integer]: TGanttTask read GetItem write SetItem; default;
  end;

  /// <summary>Task related event.</summary>
  TGanttTaskEvent = procedure(ASender: TObject; ATask: TGanttTask) of object;

  /// <summary>Gantt chart control.</summary>
  /// <remarks>
  ///   Warning: accessibility: one task row is one list item (<c>urList</c> + <c>urListItem</c>).
  ///   The value read is the period and progress - it puts into words what the bar length and fill show to the eye,
  ///   so without it a screen reader has only the name and it is no longer a Gantt.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TGantt = class(TScrollControl, IPrintable, IAccessibleControl)
  private
    FDayWidth: Integer;
    FRowHeight: Integer;
    FSelectedIndex: Integer;
    FShowDependencies: Boolean;
    FTaskListWidth: Integer;
    FPrintRowsPerPage: Integer;   // Values measured by PreparePrint: PrintPage uses them as they are
    FPrintDaysPerPage: Integer;
    FTasks: TGanttTasks;
    { Date range held for one frame (see DoPaintD2D). }
    FRangeHeld: Boolean;
    FHeldStart: TDateTime;
    FHeldFinish: TDateTime;

    { Bar dragging - index of the dragged task (-1 = none), pressed X, start and end before dragging, date range held
      while dragging. }
    FAllowTaskDrag: Boolean;
    FDragIndex: Integer;
    FDragStartX: Integer;
    FDragOrigStart: TDateTime;
    FDragOrigFinish: TDateTime;
    FDragRangeStart: TDateTime;
    FDragRangeFinish: TDateTime;
    FDragMoved: Boolean;

    FOnTaskClick: TGanttTaskEvent;
    FOnTaskChanged: TGanttTaskEvent;
    function  GetSelectedTask: TGanttTask;
    procedure SetDayWidth(AValue: Integer);
    procedure SetRowHeight(AValue: Integer);
    procedure SetShowDependencies(AValue: Boolean);
    procedure SetTaskListWidth(AValue: Integer);
    procedure TasksChanged(ASender: TObject);
  protected
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>The earliest start among all tasks (today if there are no tasks).</summary>
    function  RangeStart: TDateTime;
    /// <summary>The latest end (today if there are no tasks).</summary>
    function  RangeFinish: TDateTime;
    /// <summary>Rectangle where the task bar is placed (client coordinates).</summary>
    function  BarRect(AIndex: Integer): TRect;
    procedure PaintGantt;
    /// <summary>X dividing list and chart (client coordinates).</summary>
    function  SplitX: Integer;
    /// <summary>Measures the content size again (when the number of tasks or the period changes).</summary>
    procedure UpdateContentSize;

    /// <summary>Adjusts vertical scroll so the given task row is visible.</summary>
    /// <param name="AIndex">Index of the task to make visible.</param>
    procedure EnsureTaskVisible(AIndex: Integer);
    /// <summary>Moves up and down between tasks and chooses with Enter/Space.</summary>
    /// <remarks>
    ///   Warning: if <c>TabStop</c> is on, keys must be handled - otherwise Tab brings focus in and nothing can be
    ///   done.
    ///   <para>Choosing and firing <see cref="OnTaskClick"/> are kept apart - arrows only move and execution is
    ///   Enter/Space (the same rule as <c>TTimeLine</c>).</para>
    /// </remarks>
    /// <param name="AKey">Pressed virtual key code. Cleared to 0 if handled.</param>
    /// <param name="AShift">Modifier key state.</param>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure WMGetDlgCode(var AMessage: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure CancelPointerTracking; override;
    /// <summary>Called right after a task's period changed by dragging a bar - raises <c>OnTaskChanged</c>.</summary>
    /// <param name="ATask">The moved task (start and end already hold the new values).</param>
    procedure DoTaskChanged(ATask: TGanttTask); virtual;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { IPrintable - prints with tasks split vertically and periods horizontally. }
    /// <summary>
    ///   Computes the print layout for the given page and returns the total number of pages (<c>IPrintable</c>).
    /// </summary>
    /// <param name="APage">Page information.</param>
    /// <returns>Total number of pages (task pages x period pages). 0 if there are no tasks.</returns>
    /// <remarks>
    ///   Warning: a long period is split horizontally too. Then the task name column repeats on every page - if from
    ///   the second sheet you cannot tell which bar is which task, it is not a table.
    ///   The page order is "periods of the same task group first" (joining left to right makes one row).
    /// </remarks>
    function  PreparePrint(const APage: TPrintPageInfo): Integer;
    /// <summary>Draws one page onto the canvas with the calculated layout (<c>IPrintable</c>).</summary>
    /// <param name="ACanvas">Canvas to draw on.</param>
    /// <param name="APage">Page information to draw.</param>
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);

    { IAccessibleControl - task list (Selection FragmentRoot + task fragments). }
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
    procedure UIAElementInvoke(const AId: Integer); virtual;
    procedure UIAElementSelect(const AId: Integer); virtual;
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);

    /// <summary>The task chosen now (nil if none).</summary>
    /// <remarks>Changes when a bar or task name is pressed. To choose from code, handle
    ///   <see cref="Tasks"/> directly - selection is only display state.</remarks>
    property SelectedTask: TGanttTask read GetSelectedTask;
  published
    /// <summary>Horizontal pixels one day takes (96 DPI logical value). Default 24.</summary>
    property DayWidth: Integer read FDayWidth write SetDayWidth default 24;
    /// <summary>Height of one task row (96 DPI logical value). Default 24.</summary>
    property RowHeight: Integer read FRowHeight write SetRowHeight default 24;
    /// <summary>Whether to draw arrows from preceding tasks. Default True.</summary>
    property ShowDependencies: Boolean read FShowDependencies write SetShowDependencies default True;
    /// <summary>Width of the left task list (96 DPI logical value). Default 160.</summary>
    property TaskListWidth: Integer read FTaskListWidth write SetTaskListWidth default 160;
    /// <summary>Task list.</summary>
    property Tasks: TGanttTasks read FTasks;

    /// <summary>Whether a task's period can be moved in day units by dragging its bar left or right (default
/// False).</summary>
    /// <remarks>Keeps the length of the period and moves start and end together. If capture is lost while dragging, it
    /// reverts.</remarks>
    property AllowTaskDrag: Boolean read FAllowTaskDrag write FAllowTaskDrag default False;
    /// <summary>Raised when a task (name or bar) is pressed.</summary>
    property OnTaskClick: TGanttTaskEvent read FOnTaskClick write FOnTaskClick;
    /// <summary>Raised after the user moved a period by dragging a bar (not raised for changes made in code).</summary>
    property OnTaskChanged: TGanttTaskEvent read FOnTaskChanged write FOnTaskChanged;

    property Align;
    property Anchors;
    property Color;
    property Font;
    property Height;
    property TabOrder;
    property TabStop default True;
    property Visible;
    property Width;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.DateUtils,
  System.Math,
  Vcl.Themes,
  Vcl.Style;
{$ENDREGION}

const
  { 96DPI 기준 논리값 — 쓰는 자리에서 CurrentPPI 로 올린다. }
  GANTT_HEADER_H_96 = 22;   // 날짜 눈금 줄 높이
  GANTT_PAD_96 = 4;

{$REGION 'TGanttTask'}

constructor TGanttTask.Create(ACollection: TCollection);
begin
  inherited;

  FColor := clNone;
  FDependsOn := -1;
  FStart := Date;
  FFinish := Date + 1;
end;

function TGanttTask.GetDisplayName: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
  end
  else
  begin
    Result := inherited GetDisplayName;
  end;
end;

procedure TGanttTask.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TGanttTask.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed(False);
  end;
end;

procedure TGanttTask.SetFinish(AValue: TDateTime);
begin
  { 뒤집힌 기간은 어디에도 그릴 수 없다 — 시작으로 맞춘다(스케줄러와 같은 규칙). }
  if AValue < FStart then
  begin
    AValue := FStart;
  end;

  if FFinish <> AValue then
  begin
    FFinish := AValue;
    Changed(False);
  end;
end;

procedure TGanttTask.SetProgress(AValue: Double);
begin
  AValue := EnsureRange(AValue, 0, 1);

  if FProgress <> AValue then
  begin
    FProgress := AValue;
    Changed(False);
  end;
end;

procedure TGanttTask.SetStart(AValue: TDateTime);
begin
  if FStart <> AValue then
  begin
    FStart := AValue;

    if FFinish < FStart then
    begin
      FFinish := FStart;
    end;

    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TGanttTasks'}

constructor TGanttTasks.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TGanttTask);
end;

function TGanttTasks.Add(const ACaption: string; AStart, AFinish: TDateTime): TGanttTask;
begin
  Result := TGanttTask(inherited Add);
  Result.Caption := ACaption;
  Result.Start := AStart;
  Result.Finish := AFinish;
end;

procedure TGanttTasks.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  var LOwner := GetOwner;
  if LOwner is TGantt then
  begin
    TGantt(LOwner).TasksChanged(Self);
  end;
end;

function TGanttTasks.GetItem(AIndex: Integer): TGanttTask;
begin
  Result := TGanttTask(inherited Items[AIndex]);
end;

procedure TGanttTasks.SetItem(AIndex: Integer; AValue: TGanttTask);
begin
  inherited SetItem(AIndex, AValue);
end;

{$ENDREGION}

{$REGION 'TGantt'}

procedure TGantt.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  // 주의: FRowHeight·FDayWidth 는 96DPI 논리값이고 쓰는 자리에서 Sc() 로 올린다. 여기서
  //   M/D 로 또 곱하면 150% 에서 행 높이가 2.25배가 된다.
  inherited;

  // 배율이 바뀌면 행·칸의 화면 크기가 달라지므로 스크롤 범위를 다시 잡는다.
  UpdateContentSize;
end;

constructor TGantt.Create(AOwner: TComponent);
begin
  inherited;
  FDragIndex := -1;

  ControlStyle := ControlStyle + [csOpaque];

  FTasks := TGanttTasks.Create(Self);
  FDayWidth := 24;
  FRowHeight := 24;
  FTaskListWidth := 160;
  FShowDependencies := True;
  FSelectedIndex := -1;

  ScrollBarVisible := sbvBoth;
  TabStop := True;

  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 0×0 이면 폼에서 보이지 않는다. }
  Width := 480;
  Height := 240;
end;

destructor TGantt.Destroy;
begin
  inherited;

  { 주의: inherited 이후에 해제한다 — 소멸 중 Paint 경로가 목록을 만질 수 있다(KI-1 패턴). }
  FreeAndNil(FTasks);
end;

function TGantt.GetSelectedTask: TGanttTask;
begin
  if (FSelectedIndex >= 0) and (FSelectedIndex < FTasks.Count) then
  begin
    Result := FTasks[FSelectedIndex];
  end
  else
  begin
    Result := nil;
  end;
end;

function TGantt.RangeStart: TDateTime;
begin
  if FRangeHeld then
  begin
    Exit(FHeldStart);
  end;

  { 주의: 막대를 끄는 동안은 날짜 범위를 붙든다. 끄는 작업이 맨 앞·맨 뒤 작업이면 옮길 때마다 범위가 달라져
    눈금 전체가 밀리고, 막대는 손을 따라오지 못한 채 제자리에서 떤다. }
  if FDragIndex >= 0 then
  begin
    Exit(FDragRangeStart);
  end;

  Result := Date;
  if FTasks.Count = 0 then
  begin
    Exit;
  end;

  Result := FTasks[0].Start;
  for var I := 1 to FTasks.Count - 1 do
  begin
    if FTasks[I].Start < Result then
    begin
      Result := FTasks[I].Start;
    end;
  end;

  Result := DateOf(Result);
end;

function TGantt.RangeFinish: TDateTime;
begin
  if FRangeHeld then
  begin
    Exit(FHeldFinish);
  end;

  if FDragIndex >= 0 then
  begin
    Exit(FDragRangeFinish);
  end;

  Result := Date;
  if FTasks.Count = 0 then
  begin
    Exit;
  end;

  Result := FTasks[0].Finish;
  for var I := 1 to FTasks.Count - 1 do
  begin
    if FTasks[I].Finish > Result then
    begin
      Result := FTasks[I].Finish;
    end;
  end;

  { 끝나는 날도 한 칸을 차지한다 — 안 더하면 마지막 막대가 화면 끝에 붙어 잘려 보인다. }
  Result := DateOf(Result) + 1;
end;

function TGantt.SplitX: Integer;
begin
  Result := Sc(FTaskListWidth);
end;

function TGantt.BarRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= FTasks.Count) then
  begin
    Exit;
  end;

  var LDayW := Sc(FDayWidth);
  var LRowH := Sc(FRowHeight);
  var LHeaderH := Sc(GANTT_HEADER_H_96);
  var LPad := Sc(GANTT_PAD_96);

  var LTask := FTasks[AIndex];
  var LFrom := RangeStart;

  { 하루를 한 칸으로 놓는다 — 시작/끝의 시:분은 칸 안의 비율로 반영한다. }
  var LX0 := SplitX + Round((LTask.Start - LFrom) * LDayW) - ScrollLeft;
  var LX1 := SplitX + Round((LTask.Finish - LFrom) * LDayW) - ScrollLeft;

  { 0폭 막대는 보이지 않는다 — 최소 한 칸의 1/4 은 남긴다. }
  if LX1 - LX0 < LDayW div 4 then
  begin
    LX1 := LX0 + LDayW div 4;
  end;

  var LY := LHeaderH + AIndex * LRowH - ScrollTop;

  Result := Rect(LX0, LY + LPad, LX1, LY + LRowH - LPad);
end;

procedure TGantt.UpdateContentSize;
begin
  var LDayW := Sc(FDayWidth);
  var LRowH := Sc(FRowHeight);
  var LDays := Trunc(RangeFinish - RangeStart);

  if LDays < 1 then
  begin
    LDays := 1;
  end;

  SetContentSize(SplitX + LDays * LDayW, FTasks.Count * LRowH);
end;

procedure TGantt.TasksChanged(ASender: TObject);
begin
  { 해제 중에는 손대지 않는다 — 컬렉션이 비워지며 알림이 한 번 더 온다. }
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  UpdateContentSize;
  Invalidate;
end;

procedure TGantt.SetDayWidth(AValue: Integer);
begin
  if AValue < 4 then
  begin
    AValue := 4;
  end;

  if FDayWidth = AValue then
  begin
    Exit;
  end;

  FDayWidth := AValue;
  UpdateContentSize;
  Invalidate;
end;

procedure TGantt.SetRowHeight(AValue: Integer);
begin
  if AValue < 8 then
  begin
    AValue := 8;
  end;

  if FRowHeight = AValue then
  begin
    Exit;
  end;

  FRowHeight := AValue;
  UpdateContentSize;
  Invalidate;
end;

procedure TGantt.SetShowDependencies(AValue: Boolean);
begin
  if FShowDependencies = AValue then
  begin
    Exit;
  end;

  FShowDependencies := AValue;
  Invalidate;
end;

procedure TGantt.SetTaskListWidth(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FTaskListWidth = AValue then
  begin
    Exit;
  end;

  FTaskListWidth := AValue;
  UpdateContentSize;
  Invalidate;
end;

function TGantt.PreparePrint(const APage: TPrintPageInfo): Integer;
const
  PRINT_ROW_H = 18;
  PRINT_NAME_W = 140;   { 작업 이름 칸 폭(논리 단위) — 페이지마다 반복한다 }
  PRINT_DAY_W = 14;
begin
  FPrintRowsPerPage := 0;
  FPrintDaysPerPage := 0;

  if FTasks.Count = 0 then
  begin
    Exit(0);
  end;

  { 머리글 한 줄을 뺀 나머지가 작업 줄이다. }
  var LBodyH := APage.ContentRect.Height - PRINT_ROW_H;
  var LChartW := APage.ContentRect.Width - PRINT_NAME_W;
  if (LBodyH <= 0) or (LChartW <= 0) then
  begin
    Exit(0);
  end;

  FPrintRowsPerPage := Trunc(LBodyH / PRINT_ROW_H);
  FPrintDaysPerPage := Trunc(LChartW / PRINT_DAY_W);
  if (FPrintRowsPerPage <= 0) or (FPrintDaysPerPage <= 0) then
  begin
    Exit(0);
  end;

  var LDays := Trunc(RangeFinish) - Trunc(RangeStart) + 1;
  if LDays <= 0 then
  begin
    LDays := 1;
  end;

  var LRowPages := (FTasks.Count + FPrintRowsPerPage - 1) div FPrintRowsPerPage;
  var LColPages := (LDays + FPrintDaysPerPage - 1) div FPrintDaysPerPage;

  Result := LRowPages * LColPages;
end;

procedure TGantt.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
const
  PRINT_ROW_H = 18;
  PRINT_NAME_W = 140;
  PRINT_DAY_W = 14;
  PRINT_FONT_PT = 9;
  PRINT_PAD = 3;
begin
  if (FPrintRowsPerPage <= 0) or (FPrintDaysPerPage <= 0) then
  begin
    Exit;
  end;

  var LDays := Trunc(RangeFinish) - Trunc(RangeStart) + 1;
  if LDays <= 0 then
  begin
    LDays := 1;
  end;

  var LColPages := (LDays + FPrintDaysPerPage - 1) div FPrintDaysPerPage;
  if LColPages <= 0 then
  begin
    LColPages := 1;
  end;

  { 페이지 번호를 (작업 묶음, 기간 묶음)으로 되돌린다 — 기간이 안쪽 축이다. }
  var LPage := APage.PageIndex - 1;
  var LRowPage := LPage div LColPages;
  var LColPage := LPage mod LColPages;

  var LFirstDay := LColPage * FPrintDaysPerPage;
  var LBase := Trunc(RangeStart) + LFirstDay;

  ACanvas.SetFont(Font.Name, PRINT_FONT_PT);

  var LChartLeft := APage.ContentRect.Left + PRINT_NAME_W;
  var LY := APage.ContentRect.Top;

  { 머리글 — 이 페이지가 맡은 기간의 시작·끝 날짜. }
  ACanvas.DrawText('작업', APage.ContentRect.Left + PRINT_PAD, LY, TColorArgb.FromColor(clBlack));

  var LLastDay := LFirstDay + FPrintDaysPerPage - 1;
  if LLastDay > LDays - 1 then
  begin
    LLastDay := LDays - 1;
  end;

  ACanvas.DrawText(Format('%s ~ %s',
    [FormatDateTime('yyyy-mm-dd', LBase),
     FormatDateTime('yyyy-mm-dd', Trunc(RangeStart) + LLastDay)]),
    LChartLeft + PRINT_PAD, LY, TColorArgb.FromColor(clBlack));

  LY := LY + PRINT_ROW_H;
  ACanvas.DrawLine(APage.ContentRect.Left, LY - 2, APage.ContentRect.Right, LY - 2,
    TColorArgb.FromColor(clBlack), 0.7);

  var LFirst := LRowPage * FPrintRowsPerPage;
  var LLast := LFirst + FPrintRowsPerPage - 1;
  if LLast >= FTasks.Count then
  begin
    LLast := FTasks.Count - 1;
  end;

  for var I := LFirst to LLast do
  begin
    var LTask := FTasks[I];

    { 이름 칸은 페이지마다 반복한다 — 두 번째 장부터 어느 막대인지 알 수 없으면 표가 아니다. }
    ACanvas.DrawText(LTask.Caption, APage.ContentRect.Left + PRINT_PAD, LY,
      TColorArgb.FromColor(clBlack));

    { 막대 — 이 페이지가 맡은 기간과 겹치는 부분만. }
    var LStartDay := Trunc(LTask.Start) - Trunc(RangeStart);
    var LFinishDay := Trunc(LTask.Finish) - Trunc(RangeStart);

    if (LFinishDay >= LFirstDay) and (LStartDay <= LLastDay) then
    begin
      var LFrom := LStartDay;
      if LFrom < LFirstDay then
      begin
        LFrom := LFirstDay;
      end;

      var LTo := LFinishDay;
      if LTo > LLastDay then
      begin
        LTo := LLastDay;
      end;

      var LX1 := LChartLeft + (LFrom - LFirstDay) * PRINT_DAY_W;
      var LX2 := LChartLeft + (LTo - LFirstDay + 1) * PRINT_DAY_W;
      var LBar := TRectF.Create(LX1, LY + 2, LX2, LY + PRINT_ROW_H - 3);

      ACanvas.StrokeRect(LBar, TColorArgb.FromColor(clBlack), 0.5);

      { 진행률은 채움이 아니라 <b>안쪽 막대</b>로 그린다 — 흑백 인쇄에서 회색 채움은
        옆 막대와 구분되지 않는다. }
      if LTask.Progress > 0 then
      begin
        var LDone := TRectF.Create(LX1 + 1, LY + 5,
          LX1 + 1 + (LX2 - LX1 - 2) * LTask.Progress, LY + PRINT_ROW_H - 6);
        ACanvas.FillRect(LDone, TColorArgb.FromColor(clGray));
      end;
    end;

    LY := LY + PRINT_ROW_H;
  end;
end;

procedure TGantt.Resize;
begin
  inherited;

  UpdateContentSize;
end;

procedure TGantt.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  if FTasks.Count > 0 then
  begin
    var LNew := FSelectedIndex;

    case AKey of
      VK_UP:    LNew := FSelectedIndex - 1;
      VK_DOWN:  LNew := FSelectedIndex + 1;
      VK_HOME:  LNew := 0;
      VK_END:   LNew := FTasks.Count - 1;

      VK_RETURN, VK_SPACE:
      begin
        if (FSelectedIndex >= 0) and (FSelectedIndex < FTasks.Count) and Assigned(FOnTaskClick) then
        begin
          FOnTaskClick(Self, FTasks[FSelectedIndex]);
        end;

        AKey := 0;
        Exit;
      end;
    end;

    if LNew <> FSelectedIndex then
    begin
      { 아직 아무것도 고르지 않았으면 첫 작업부터. }
      if FSelectedIndex < 0 then
      begin
        LNew := 0;
      end;

      { 끝에서 순환하지 않는다. }
      if (LNew >= 0) and (LNew < FTasks.Count) then
      begin
        FSelectedIndex := LNew;
        EnsureTaskVisible(LNew);
        Invalidate;
      end;

      AKey := 0;
      Exit;
    end;
  end;

  inherited KeyDown(AKey, AShift);
end;

procedure TGantt.EnsureTaskVisible(AIndex: Integer);
begin
  { 주의: 핸들이 없으면 굴리지 않는다 — ClientHeight 가 핸들을 강제로 만들어, 부모가 아직 없으면
    「has no parent window」 로 터진다. 코드로 만든 간트에 부모를 붙이기 전에 데이터 소스를 이으면
    선택 동기화가 이 길을 탄다. 화면이 없으니 보이게 할 것도 없다. }
  if not HandleAllocated then
  begin
    Exit;
  end;

  var LRowH := Sc(FRowHeight);
  var LHeaderH := Sc(GANTT_HEADER_H_96);

  if LRowH <= 0 then
  begin
    Exit;
  end;

  var LTop := AIndex * LRowH;

  if LTop < ScrollTop then
  begin
    ScrollTop := LTop;
    Exit;
  end;

  { 아래로 벗어났으면 그 행이 마지막이 되도록 내린다(머리글 높이를 뺀 본문 기준). }
  var LViewH := ClientHeight - LHeaderH;
  if LTop + LRowH > ScrollTop + LViewH then
  begin
    ScrollTop := LTop + LRowH - LViewH;
  end;
end;

procedure TGantt.WMGetDlgCode(var AMessage: TWMGetDlgCode);
begin
  inherited;

  AMessage.Result := AMessage.Result or DLGC_WANTARROWS;
end;

procedure TGantt.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if CanFocus and not Focused then
  begin
    SetFocus;
  end;

  var LRowH := Sc(FRowHeight);
  var LHeaderH := Sc(GANTT_HEADER_H_96);

  if (LRowH <= 0) or (AY < LHeaderH) then
  begin
    Exit;
  end;

  var LIndex := (AY - LHeaderH + ScrollTop) div LRowH;
  if (LIndex < 0) or (LIndex >= FTasks.Count) then
  begin
    Exit;
  end;

  FSelectedIndex := LIndex;
  Invalidate;

  // 막대 위를 눌렀으면 끌기를 준비한다 — 실제로 옮기는 것은 하루 폭 이상 움직였을 때부터다.
  if FAllowTaskDrag and BarRect(LIndex).Contains(Point(AX, AY)) then
  begin
    FDragRangeStart := RangeStart;
    FDragRangeFinish := RangeFinish;
    FDragOrigStart := FTasks[LIndex].Start;
    FDragOrigFinish := FTasks[LIndex].Finish;
    FDragStartX := AX;
    FDragMoved := False;
    FDragIndex := LIndex;
  end;

  if Assigned(FOnTaskClick) then
  begin
    FOnTaskClick(Self, FTasks[LIndex]);
  end;
end;

procedure TGantt.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if (FDragIndex < 0) or not (ssLeft in AShift) or (FDragIndex >= FTasks.Count) then
  begin
    Exit;
  end;

  var LDayW := Sc(FDayWidth);
  if LDayW <= 0 then
  begin
    Exit;
  end;

  var LDays := Round((AX - FDragStartX) / LDayW);
  var LTask := FTasks[FDragIndex];
  if LTask.Start <> FDragOrigStart + LDays then
  begin
    LTask.Start := FDragOrigStart + LDays;
    LTask.Finish := FDragOrigFinish + LDays;
    FDragMoved := LDays <> 0;
    Invalidate;
  end;
end;

procedure TGantt.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if (AButton <> mbLeft) or (FDragIndex < 0) then
  begin
    Exit;
  end;

  var LIndex := FDragIndex;
  var LMoved := FDragMoved;
  FDragIndex := -1;
  FDragMoved := False;

  // 붙들어 둔 범위를 놓았다 — 새 기간에 맞춰 눈금과 스크롤 범위를 다시 잡는다.
  UpdateContentSize;
  Invalidate;

  if LMoved and (LIndex < FTasks.Count) then
  begin
    DoTaskChanged(FTasks[LIndex]);
  end;
end;

procedure TGantt.CancelPointerTracking;
begin
  inherited;

  // 끄는 도중 캡처를 잃었다 — 놓은 것이 아니므로 원래 기간으로 되돌린다.
  if FDragIndex >= 0 then
  begin
    var LIndex := FDragIndex;
    FDragIndex := -1;

    if FDragMoved and (LIndex < FTasks.Count) then
    begin
      FTasks[LIndex].Start := FDragOrigStart;
      FTasks[LIndex].Finish := FDragOrigFinish;
    end;

    FDragMoved := False;
    UpdateContentSize;
    Invalidate;
  end;
end;

procedure TGantt.DoTaskChanged(ATask: TGanttTask);
begin
  if Assigned(FOnTaskChanged) then
  begin
    FOnTaskChanged(Self, ATask);
  end;
end;

procedure TGantt.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 주의: 날짜 범위는 작업을 전부 훑어 구한다. 막대마다 다시 구하면 그리기가 작업 수의 제곱이 된다 —
    한 프레임 동안은 처음 구한 값을 붙들어 쓴다. 앞 프레임이 예외로 끝났어도 여기서 다시 구한다. }
  FRangeHeld := False;
  FHeldStart := RangeStart;
  FHeldFinish := RangeFinish;
  FRangeHeld := True;
  try
    PaintGantt;
  finally
    FRangeHeld := False;
  end;
end;

procedure TGantt.PaintGantt;
begin
  D2D.SetFont(Font.Name, Font.Size);

  var LBg := PlainColor;
  if (LBg = clNone) or (LBg = clDefault) then
  begin
    { 시트(background-color)가 값을 주면 그것을, 없으면 기존 테마 토큰 그대로 }
    ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBg);
  end;

  D2D.FillRect(ClientRect, LBg);

  var LDayW := Sc(FDayWidth);
  var LRowH := Sc(FRowHeight);
  var LHeaderH := Sc(GANTT_HEADER_H_96);
  var LPad := Sc(GANTT_PAD_96);
  var LSplit := SplitX;

  var LFrom := RangeStart;
  var LDays := Trunc(RangeFinish - LFrom);
  if LDays < 1 then
  begin
    LDays := 1;
  end;

  { ── 날짜 눈금 ── }
  D2D.FillRect(Rect(0, 0, Width, LHeaderH), Theme('bg.secondary'));

  for var D := 0 to LDays - 1 do
  begin
    var LX := LSplit + D * LDayW - ScrollLeft;
    if LX > Width then
    begin
      Break;
    end;

    if LX + LDayW < LSplit then
    begin
      Continue;
    end;

    D2D.DrawVLine(LX, 0, Height, Theme('border.subtle'), 0.5);

    { 칸이 좁으면 날짜를 건너뛰며 적는다 — 겹쳐 뭉개지느니 띄엄띄엄이 낫다. }
    if LDayW >= Sc(20) then
    begin
      D2D.DrawTextRect(Rect(LX, 0, LX + LDayW, LHeaderH),
        FormatDateTime('d', LFrom + D), taCenter, Theme('text.secondary'));
    end;
  end;

  { ── 작업 행 ── 화면에 걸친 첫 행부터. }
  var LFirstRow := 0;
  if LRowH > 0 then
  begin
    LFirstRow := System.Math.Max(0, ScrollTop div LRowH - 1);
  end;

  for var I := LFirstRow to FTasks.Count - 1 do
  begin
    var LY := LHeaderH + I * LRowH - ScrollTop;
    if LY > Height then
    begin
      Break;
    end;

    if LY + LRowH < LHeaderH then
    begin
      Continue;
    end;

    if I = FSelectedIndex then
    begin
      { 주의: 포커스가 없으면 선택 강조를 죽인다(Windows 표준) — 그대로 진하면 키보드가 지금
        어디로 가는지 알 수 없고, 탭으로 들어와도 화면이 달라지지 않는다. 지우지는 않는다. }
      var LSelAlpha: Single := 0.5;
      if not Focused then
      begin
        LSelAlpha := 0.22;
      end;

      D2D.FillRect(Rect(0, LY, Width, LY + LRowH), Theme('selection'), LSelAlpha);

      { 키보드 커서 — 화살표가 옮기는 행을 점선으로 두른다. Focused 일 때만. }
      if Focused then
      begin
        D2D.DrawFocusRect(Rect(1, LY + 1, Width - 1, LY + LRowH - 1), Theme('text'), 0.55);
      end;
    end;

    { 왼쪽 목록 — 이름. }
    if LSplit > 0 then
    begin
      D2D.DrawTextRect(Rect(LPad, LY, LSplit - LPad, LY + LRowH),
        FTasks[I].Caption, taLeftJustify, Theme('text'), 1.0, 0, True);
    end;

    { 막대 — 목록 영역을 침범하지 않게 자른다. }
    var LBar := BarRect(I);
    if not LBar.IsEmpty and (LBar.Right > LSplit) then
    begin
      if LBar.Left < LSplit then
      begin
        LBar.Left := LSplit;
      end;

      var LColor := FTasks[I].Color;
      if LColor = clNone then
      begin
        LColor := Theme('accent');
      end;

      D2D.FillRoundRect(LBar, Sc(3), LColor, 0.35);

      { 진행률 — 막대 안을 진하게 채운다. }
      if FTasks[I].Progress > 0 then
      begin
        var LDone := LBar;
        LDone.Right := LBar.Left + Round(LBar.Width * FTasks[I].Progress);
        D2D.FillRoundRect(LDone, Sc(3), LColor);
      end;

      D2D.DrawRoundRectOutline(LBar, Sc(3), LColor, 1.0, 1);
    end;
  end;

  { ── 선후 관계 화살표 ── }
  if FShowDependencies then
  begin
    for var I := 0 to FTasks.Count - 1 do
    begin
      var LFromIdx := FTasks[I].DependsOn;
      if (LFromIdx < 0) or (LFromIdx >= FTasks.Count) or (LFromIdx = I) then
      begin
        Continue;
      end;

      var LA := BarRect(LFromIdx);
      var LB := BarRect(I);
      if LA.IsEmpty or LB.IsEmpty then
      begin
        Continue;
      end;

      // 두 막대가 모두 화면 위나 아래에 있으면 선도 보이지 않는다 — 그리지 않는다.
      if ((LA.Bottom < 0) and (LB.Bottom < 0)) or ((LA.Top > Height) and (LB.Top > Height)) then
      begin
        Continue;
      end;

      { 선행의 <b>끝</b>에서 후행의 <b>시작</b>으로 — ㄱ 자로 꺾어 잇는다. }
      var LC := Theme('text.secondary');
      D2D.DrawHLine(LA.Right, LB.Left, LA.CenterPoint.Y, LC, 0.8);
      D2D.DrawVLine(LB.Left, LA.CenterPoint.Y, LB.CenterPoint.Y, LC, 0.8);
    end;
  end;

  { 목록과 차트를 가르는 선 — 스크롤과 무관하게 제자리에 둔다. }
  if LSplit > 0 then
  begin
    D2D.DrawVLine(LSplit, 0, Height, Theme('border'), 1.0);
  end;

  PaintScrollBars(D2D);
end;

{$ENDREGION}

{$REGION 'TGantt — IAccessibleControl'}

function TGantt.UIARole: TUIARole;
begin
  Result := urList;
end;

function TGantt.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TGantt.UIAValue: string;
begin
  Result := '';
end;

function TGantt.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection, upScroll];
end;

function TGantt.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TGantt.UIAInvoke;
begin
  // 목록 루트는 Invoke 대상이 아니다.
end;

function TGantt.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TGantt.UIAToggle;
begin
  // no-op.
end;

function TGantt.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TGantt.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TGantt.UIAElements: TUIAElements;
begin
  Result := nil;
  if FTasks.Count = 0 then
  begin
    Exit;
  end;

  var LRowH := Sc(FRowHeight);
  if LRowH <= 0 then
  begin
    LRowH := 1;
  end;

  { 주의: 작업이 적으면 전부 낸다 — 화면 밖을 빼면 「세 번째 작업」이 스크롤 위치에 따라
    갈린다. 많으면 보이는 줄만 낸다. }
  var LFirst := 0;
  var LLast := FTasks.Count - 1;
  if not UIAEmitAll(FTasks.Count) then
  begin
    LFirst := ScrollTop div LRowH;
    LLast := LFirst + (ClientHeight div LRowH) + 2;
    if LFirst < 0 then
    begin
      LFirst := 0;
    end;

    if LLast > FTasks.Count - 1 then
    begin
      LLast := FTasks.Count - 1;
    end;
  end;

  for var I := LFirst to LLast do
  begin
    var LTask := FTasks[I];

    { 주의: 행 전체를 경계로 낸다 — 막대만 내면 <b>기간이 짧은 작업의 초점 사각형이
      점처럼</b> 작아지고, 이름 칸(왼쪽)이 경계 밖으로 빠진다. }
    var LHeaderH := Sc(GANTT_HEADER_H_96);
    var LTop := LHeaderH + I * LRowH - ScrollTop;
    var LRect := Rect(0, LTop, ClientWidth, LTop + LRowH);
    var LTopLeft := ClientToScreen(LRect.TopLeft);
    var LBotRight := ClientToScreen(LRect.BottomRight);

    var LElement := Default(TUIAElement);
    LElement.Id := I;
    LElement.Role := urListItem;
    LElement.Name := LTask.Caption;

    { 주의: <b>값이 기간과 진척이다.</b> 막대의 길이·채움이 눈으로 주는 정보를 말로 옮긴
      것이라, 비워 두면 낭독기에는 이름만 남아 <b>간트가 아니게 된다</b>. }
    LElement.Value := Format('%s ~ %s, %.0f%%',
      [DateToStr(LTask.Start), DateToStr(LTask.Finish), LTask.Progress * 100]);

    LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
    LElement.Patterns := [upSelectionItem, upInvoke];
    LElement.Row := I;
    LElement.Col := -1;
    LElement.Selected := I = FSelectedIndex;
    LElement.Enabled := True;
    LElement.Level := -1;
    LElement.ParentId := -1;

    Result := Result + [LElement];
  end;
end;

procedure TGantt.UIAElementInvoke(const AId: Integer);
begin
  if (AId < 0) or (AId >= FTasks.Count) then
  begin
    Exit;
  end;

  FSelectedIndex := AId;
  EnsureTaskVisible(AId);
  Invalidate;

  if Assigned(FOnTaskClick) then
  begin
    FOnTaskClick(Self, FTasks[AId]);
  end;
end;

procedure TGantt.UIAElementSelect(const AId: Integer);
begin
  if (AId < 0) or (AId >= FTasks.Count) then
  begin
    Exit;
  end;

  { 주의: 고르기와 실행을 가른다 — 키보드에서 화살표가 옮기기만 하고 Enter 가 쏘는 것과
    같은 규칙이다(그쪽과 어긋나면 낭독기 조작과 키보드 조작이 다르게 동작한다). }
  FSelectedIndex := AId;
  EnsureTaskVisible(AId);
  Invalidate;
end;

procedure TGantt.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 작업은 펼침이 없다.
end;

function TGantt.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TGantt.UIASelectSelf;
begin
  // no-op.
end;

procedure TGantt.UIAElementToggle(const AId: Integer);
begin
  // 작업은 체크 상태가 없다.
end;

function TGantt.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TGantt.UIARangeSetValue(const AValue: Double);
begin
  // no-op.
end;

function TGantt.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TGantt.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
