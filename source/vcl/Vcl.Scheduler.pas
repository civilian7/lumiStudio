/// <summary>
///   TScheduler: a large calendar showing events (month, week and day views).
///   <see cref="Vcl.MonthCalendar.TMonthCalendar"/> is a control for picking a date, while this one is for
///   spreading out the events within a period.
/// </summary>
unit Vcl.Scheduler;

interface

{$REGION 'uses'}
uses
  Vcl.ActionTargets,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.DateUtils,
  System.Generics.Collections,
  System.Generics.Defaults,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.CalendarOptions,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>The period the scheduler shows at once.</summary>
  /// <remarks>
  ///   Warning: <c>svDay</c> must be added at the very end so the existing form file value <c>View = svWeek</c>
  ///   does not shift (enum order = streamed value).
  /// </remarks>
  TSchedulerView = (
    /// <summary>A month: each date cell lists that day's events.</summary>
    svMonth,
    /// <summary>A week: events placed by time on a vertical time axis, split side by side when overlapping.</summary>
    svWeek,
    /// <summary>
    ///   A day: the same vertical time axis as the week view but with a single column (<c>DayColumns</c> = 1).
    /// </summary>
    svDay
  );

  /// <summary>The period at which an event repeats.</summary>
  TRecurrenceFreq = (
    /// <summary>Does not repeat (default).</summary>
    rfNone,
    /// <summary>Every N days.</summary>
    rfDaily,
    /// <summary>Every N weeks. Weekdays can be chosen with <see cref="TRecurrence.ByWeekDays"/>.</summary>
    rfWeekly,
    /// <summary>Every N months, on the same date.</summary>
    rfMonthly,
    /// <summary>Every N years, on the same month and day.</summary>
    rfYearly
  );

  /// <summary>One weekday.</summary>
  TWeekDay = (
    wdSunday,
    wdMonday,
    wdTuesday,
    wdWednesday,
    wdThursday,
    wdFriday,
    wdSaturday
  );

  /// <summary>A set of <see cref="TWeekDay"/>.</summary>
  TWeekDays = set of TWeekDay;

  /// <summary>
  ///   Repetition rule of an event. Attached with <see cref="TSchedulerEvent.Recurrence"/>.
  /// </summary>
  /// <remarks>
  ///   Warning: a repetition is expressed as one original event: even if it appears several times on screen,
  ///   the list (<see cref="TScheduler.Events"/>) has only one. Each one drawn is called an occurrence, a
  ///   temporary object created on every draw.
  ///   <para>Warning: editing or deleting a single occurrence (exceptions) is not supported yet.
  ///   So an occurrence cannot be dragged either: moving it would have to move the whole original, but users usually
  ///   expect "only this one". If needed, edit the original, or turn repetition off and split into separate
  ///   events.</para>
  /// </remarks>
  TRecurrence = class(TPersistent)
  strict private
    FByWeekDays: TWeekDays;
    FCount: Integer;
    FFreq: TRecurrenceFreq;
    FInterval: Integer;
    FUntil: TDate;

    FOnChange: TNotifyEvent;
    procedure Changed;
    procedure SetByWeekDays(const AValue: TWeekDays);
    procedure SetCount(AValue: Integer);
    procedure SetFreq(AValue: TRecurrenceFreq);
    procedure SetInterval(AValue: Integer);
    procedure SetUntil(AValue: TDate);
  public
    constructor Create;

    procedure Assign(ASource: TPersistent); override;

    /// <summary>Occurs when the rule changes (used by the original event to refresh the screen).</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    /// <summary>
    ///   Weekdays to repeat on for <c>rfWeekly</c>. If left empty, the original event's weekday is used.
    /// </summary>
    /// <remarks>Ignored for other periods.</remarks>
    property ByWeekDays: TWeekDays read FByWeekDays write SetByWeekDays default [];
    /// <summary>
    ///   How many times to repeat (including the original). <c>0</c> (default) means no count limit.
    /// </summary>
    /// <remarks>Warning: when set together with <see cref="UntilDate"/>, whichever hits first wins.</remarks>
    property Count: Integer read FCount write SetCount default 0;
    /// <summary>Repetition period. <c>rfNone</c> (default) does not repeat.</summary>
    property Freq: TRecurrenceFreq read FFreq write SetFreq default rfNone;
    /// <summary>Repeat every how many periods (2 = every other day, week, month). Default 1.</summary>
    /// <remarks>Values below 1 are raised to 1; 0 would make an infinite repetition.</remarks>
    property Interval: Integer read FInterval write SetInterval default 1;
    /// <summary>Repeats only up to this date (inclusive). <c>0</c> (default) means no end.</summary>
    property UntilDate: TDate read FUntil write SetUntil;
  end;

  /// <summary>What is being changed while dragging an event.</summary>
  TSchedulerDragMode = (
    /// <summary>Not dragging.</summary>
    sdmNone,
    /// <summary>Moving the whole event (length unchanged).</summary>
    sdmMove,
    /// <summary>Pulling or pushing the start time (end fixed).</summary>
    sdmResizeStart,
    /// <summary>Pulling or pushing the end time (start fixed).</summary>
    sdmResizeEnd
  );

  /// <summary>How much of the day the week/day view time axis covers.</summary>
  TSchedulerHourRange = (
    /// <summary>
    ///   Working hours only: <c>StartHour</c> to <c>EndHour</c> (default 09:00 to 18:00). The default.
    /// </summary>
    shrBusiness,
    /// <summary>
    ///   The whole 24 hours (00:00 to 24:00). <c>StartHour</c>/<c>EndHour</c> are ignored.
    /// </summary>
    shrFullDay
  );

  TScheduler = class;

  /// <summary>
  ///   One event. A <c>TCollectionItem</c>, so it streams into the form file as is.
  /// </summary>
  TSchedulerEvent = class(TCollectionItem)
  private
    FAllDay: Boolean;
    FCaption: string;
    FColor: TColor;
    FFinish: TDateTime;
    FMaster: TSchedulerEvent;   // The original if this object is an occurrence; nil for the original itself
    FRecurrence: TRecurrence;
    FResourceIndex: Integer;
    FStart: TDateTime;
    FTag: NativeInt;

    function  GetMasterEvent: TSchedulerEvent;
    procedure RecurrenceChanged(ASender: TObject);
    procedure SetAllDay(AValue: Boolean);
    procedure SetRecurrence(AValue: TRecurrence);
    procedure SetResourceIndex(AValue: Integer);
    procedure SetCaption(const AValue: string);
    procedure SetColor(AValue: TColor);
    procedure SetFinish(AValue: TDateTime);
    procedure SetStart(AValue: TDateTime);
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    /// <summary>Whether this event covers the day <paramref name="ADate"/>.</summary>
    /// <remarks>Warning: repetition is not considered, only the original span. The check including repetition is
    ///   <see cref="OccursOn"/>.</remarks>
    function  CoversDate(ADate: TDate): Boolean;
    /// <summary>
    ///   Whether this event, including repetition, appears on <paramref name="ADate"/>.
    /// </summary>
    /// <param name="ADate">Date to check.</param>
    /// <param name="AOffsetDays">If it appears, how many days after the original start date (0 for the
    /// original itself).</param>
    /// <returns>True if it appears that day.</returns>
    /// <remarks>
    ///   Same as <see cref="CoversDate"/> when the repetition is <c>rfNone</c>.
    ///   Warning: for repeating events spanning several days, only the first day of each occurrence is
    ///   considered; combining repetition and multi-day is outside the supported range.
    /// </remarks>
    function  OccursOn(ADate: TDate; out AOffsetDays: Integer): Boolean;
    /// <summary>
    ///   The original if this object is a repetition occurrence, otherwise itself.
    /// </summary>
    /// <remarks>
    ///   Warning: occurrences are temporary objects created on every draw. Do not keep what you
    ///   received as an event argument; it is freed at the next repaint. If you need to keep it, take the original
    ///   through this property.
    /// </remarks>
    property MasterEvent: TSchedulerEvent read GetMasterEvent;
    /// <summary>
    ///   The last day shown on screen. If the end time is exactly midnight, the day before.
    /// </summary>
    function  LastDay: TDate;
    /// <summary>Whether the event spans two or more days.</summary>
    function  IsMultiDay: Boolean;
  published
    /// <summary>
    ///   Whether it is an all-day event. When on, in week/day views it is placed in the top band, not on the
    ///   time axis.
    /// </summary>
    property AllDay: Boolean read FAllDay write SetAllDay default False;

    /// <summary>Event title.</summary>
    property Caption: string read FCaption write SetCaption;

    /// <summary>
    ///   Bar color. With <c>clNone</c> (default), the theme accent color.
    /// </summary>
    property Color: TColor read FColor write SetColor default clNone;

    /// <summary>
    ///   End time. If before <c>Start</c>, it is set to <c>Start</c> (a reversed span cannot be drawn anywhere).
    /// </summary>
    /// <remarks>
    ///   Warning: not adjusted while reading <c>.dfm</c>: <c>Finish</c> is read before <c>Start</c>, so adjusting
    ///   would drag it to the current time the constructor set and the end would become today. A reversed span is
    ///   corrected by <c>Start</c>, read afterwards.
    /// </remarks>
    property Finish: TDateTime read FFinish write SetFinish;

    /// <summary>Start time.</summary>
    property Start: TDateTime read FStart write SetStart;

    /// <summary>
    ///   Owner of this event: index into <see cref="TScheduler.Resources"/>. Default -1.
    /// </summary>
    /// <remarks>
    ///   Meaningful only when <c>GroupBy = sgbResource</c>. -1 is a shared event appearing in everyone's
    ///   column (company events, holidays etc.). For a particular person's event, give that person's index. Out of
    ///   range values are treated like -1.
    /// </remarks>
    property ResourceIndex: Integer read FResourceIndex write SetResourceIndex default -1;

    /// <summary>
    ///   Repetition rule. Default <c>Freq = rfNone</c> (no repetition).
    /// </summary>
    /// <remarks>Warning: a repeating event appears several times on screen but there is only one in
    ///   <see cref="TScheduler.Events"/>. For details see <see cref="TRecurrence"/>.</remarks>
    property Recurrence: TRecurrence read FRecurrence write SetRecurrence;

    /// <summary>Arbitrary value used by the host (record ID etc.).</summary>
    property Tag: NativeInt read FTag write FTag default 0;

  end;

  /// <summary>
  ///   One owner of events (person, meeting room, equipment). Becomes one column when <c>GroupBy = sgbResource</c>.
  /// </summary>
  TSchedulerResource = class(TCollectionItem)
  private
    FCaption: string;
    FColor: TColor;
    FTag: NativeInt;

    procedure SetCaption(const AValue: string);
    procedure SetColor(AValue: TColor);
  public
    constructor Create(ACollection: TCollection); override;
  published
    /// <summary>Name used in the column header.</summary>
    property Caption: string read FCaption write SetCaption;

    /// <summary>
    ///   Default event color of this person. With <c>clNone</c> (default), the theme accent color.
    ///   An event's own <c>Color</c> wins if set.
    /// </summary>
    property Color: TColor read FColor write SetColor default clNone;

    /// <summary>Arbitrary value used by the host (employee ID etc.).</summary>
    property Tag: NativeInt read FTag write FTag default 0;
  end;

  /// <summary>Collection of event owners.</summary>
  TSchedulerResources = class(TControlOwnedCollection)
  private
    FOnChanged: TNotifyEvent;

    function  GetItem(AIndex: Integer): TSchedulerResource;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>Adds an owner.</summary>
    /// <param name="ACaption">Name for the column header.</param>
    /// <param name="AColor">Default color (theme accent if omitted).</param>
    function  Add(const ACaption: string; AColor: TColor = clNone): TSchedulerResource;

    /// <summary>Accesses a resource (person, equipment etc.) by index.</summary>
    property Items[AIndex: Integer]: TSchedulerResource read GetItem; default;
    /// <summary>Occurs when the list changes. The path by which the scheduler repaints.</summary>
    property OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
  end;

  /// <summary>By what the week/day view columns are divided.</summary>
  TSchedulerGroupBy = (
    /// <summary>By date: 7 days in week view, one column per day in day view. Default.</summary>
    sgbNone,
    /// <summary>
    ///   By person: one column per <see cref="TScheduler.Resources"/> entry, all showing the same day. Used
    ///   to compare several people's day side by side (day view only).
    /// </summary>
    sgbResource
  );

  /// <summary>Event collection.</summary>
  TSchedulerEvents = class(TControlOwnedCollection)
  private
    FOnChanged: TNotifyEvent;

    function  GetItem(AIndex: Integer): TSchedulerEvent;
  protected
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>Adds an event.</summary>
    /// <param name="ACaption">Title.</param>
    /// <param name="AStart">Start time.</param>
    /// <param name="AFinish">End time.</param>
    function  Add(const ACaption: string; AStart, AFinish: TDateTime): TSchedulerEvent; overload;

    /// <summary>Accesses an event by index.</summary>
    property Items[AIndex: Integer]: TSchedulerEvent read GetItem; default;
    /// <summary>Occurs when the list changes. The path by which the scheduler repaints.</summary>
    property OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
  end;

  /// <summary>Occurs when an event is clicked. <c>AEvent</c> is nil if not on an event.</summary>
  TSchedulerEventClick = procedure(ASender: TObject; AEvent: TSchedulerEvent) of object;

  /// <summary>Occurs when a date cell is clicked.</summary>
  TSchedulerDayClick = procedure(ASender: TObject; ADate: TDate) of object;

  /// <summary>
  ///   Large calendar showing events.
  /// </summary>
  /// <remarks>
  ///   Warning: this control is display only. There is no editing by dragging to change times or resize; that
  ///   is a separate problem with undo and conflict rules, and it is better for the host to open its own edit screen
  ///   from <c>OnEventClick</c>.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TScheduler = class(TCustomControl, IAccessibleControl, INavigateTarget)
  private
    FEvents: TSchedulerEvents;
    FWeekOptions: TCalendarWeekOptions;
    FHotEvent: Integer;
    FSelectedEvent: TSchedulerEvent;
    FShowHeader: Boolean;
    FShowLunar: Boolean;
    FStartHour: Integer;
    FEndHour: Integer;
    FHourRange: TSchedulerHourRange;
    FGroupBy: TSchedulerGroupBy;
    FResources: TSchedulerResources;
    FView: TSchedulerView;
    FViewDate: TDate;
    { Who assigned the reference date: otherwise it is the 'today' the constructor put in and is not written to the form file. }
    FViewDateAssigned: Boolean;

    { Rectangles of the events drawn on screen: filled by the render and read by hit testing.
      Warning: computed in one place only, so drawing and click position do not diverge. }
    FHitRects: TList<TRect>;
    FHitEvents: TList<TSchedulerEvent>;

    { Temporary occurrence objects, repeating events moved to that date.
      Warning: this method is used so as not to change the renderer: occurrences are ordinary events with only start
      and end moved, so the existing drawing, layout and overlap calculations fit as they are. Emptied and rebuilt on every repaint. }
    FOccurrences: TObjectList<TSchedulerEvent>;

    { State of dragging to move and resize. FDragEvent is a non-owned reference. }
    FAllowEventDrag: Boolean;
    FDragEvent: TSchedulerEvent;
    FDragMode: TSchedulerDragMode;
    FDragLastX: Integer;
    FDragLastY: Integer;
    { Values from before the drag: used to restore with Esc and to judge whether they actually changed. }
    FDragOrigStart: TDateTime;
    FDragOrigFinish: TDateTime;
    { Previous value for the UIA value change notification: the baseline for not sending the same value again. }
    FUIAValueLast: string;

    FOnDayClick: TSchedulerDayClick;
    FOnEventClick: TSchedulerEventClick;
    FOnEventChanged: TSchedulerEventClick;
    FOnViewDateChanged: TNotifyEvent;

    function  DayColumns: Integer;
    function  DayHeaderHeight: Integer;
    function  EventAt(AX, AY: Integer): TSchedulerEvent;
    /// <summary>Vertical pixels taken by one hour in week/day views. 0 in month view or if it cannot be
/// computed.</summary>
    /// <remarks>Warning: must be the same formula as <c>LHourH</c> in <see cref="PaintTimeGrid"/>; otherwise
    ///   the drag distance and the drawn position diverge.</remarks>
    function  HourPixelHeight: Integer;
    /// <summary>Horizontal pixels taken by one day (column). 0 if it cannot be computed.</summary>
    function  DayColumnWidth: Integer;
    /// <summary>Whether the current position within an event rectangle is an edge (resize) or the middle
/// (move).</summary>
    /// <param name="ARect">Event rectangle.</param>
    /// <param name="AY">Current Y (in week/day views the vertical is the time axis).</param>
    /// <returns>Kind of drag.</returns>
    function  DragModeAt(const ARect: TRect; AY: Integer): TSchedulerDragMode;
    /// <summary>Ends the drag and raises <see cref="OnEventChanged"/> if anything changed.</summary>
    procedure FinishEventDrag;
    function  EventColorOf(AEvent: TSchedulerEvent): TColor;
    /// <summary>Hint text: the time on the first line, the content on the second.</summary>
    function  EventHintText(AEvent: TSchedulerEvent): string;
    /// <summary>
    ///   Draws only one icon in the event box instead of text. Used when the cell is so narrow that text would flow
    ///   one character per line and be unreadable; the hint stands in for the content.
    /// </summary>
    /// <returns>True if the icon was used instead (the caller does not draw text).</returns>
    function  DrawNarrowEvent(const ARect: TRect; AColor: TColor): Boolean;
    function  EventsOn(ADate: TDate; AAllDayOnly, ATimedOnly: Boolean): TArray<TSchedulerEvent>;
    function  GridRect: TRect;
    function  HeaderHeight: Integer;
    procedure PaintMonth;
    { Shared by week and day views: the time axis, all-day band and overlap layout are the same picture differing only in
      the number of columns (DayColumns), so the name is the view-neutral "TimeGrid" instead of "Week". }
    procedure PaintTimeGrid;
    procedure PushHit(const ARect: TRect; AEvent: TSchedulerEvent);
    procedure SetEndHour(AValue: Integer);
    procedure SetHourRange(AValue: TSchedulerHourRange);
    procedure SetGroupBy(AValue: TSchedulerGroupBy);
    procedure SetResources(AValue: TSchedulerResources);
    procedure ResourcesChanged(ASender: TObject);
    /// <summary>Whether columns are split by person now (day view + sgbResource + there are people).</summary>
    function  IsResourceView: Boolean;
    /// <summary>Number of columns of the time grid: number of people if split by person, otherwise number of
/// dates.</summary>
    function  TimeColumnCount: Integer;
    /// <summary>Date shown by column C: all columns show the same day when split by person.</summary>
    function  TimeColumnDate(AColumn: Integer): TDate;
    /// <summary>Header text of column C.</summary>
    function  TimeColumnCaption(AColumn: Integer): string;
    /// <summary>Events to place in column C: when split by person, only that person's and the shared (-1)
/// ones.</summary>
    function  TimeColumnEvents(AColumn: Integer; AAllDayOnly, ATimedOnly: Boolean): TArray<TSchedulerEvent>;
    /// <summary>Hour at which the time axis actually starts: 0 for 24-hour, otherwise <c>StartHour</c>.</summary>
    function  EffectiveStartHour: Integer;
    /// <summary>Hour at which the time axis actually ends: 24 for 24-hour, otherwise <c>EndHour</c>.</summary>
    function  EffectiveEndHour: Integer;
    procedure SetEvents(AValue: TSchedulerEvents);
    procedure SetWeekOptions(AValue: TCalendarWeekOptions);
    procedure WeekOptionsChanged(ASender: TObject);
    procedure SetShowHeader(AValue: Boolean);
    procedure SetShowLunar(AValue: Boolean);
    procedure SetStartHour(AValue: Integer);
    procedure SetView(AValue: TSchedulerView);
    procedure SetViewDate(AValue: TDate);
    function  IsViewDateStored: Boolean;
    function  VisibleStart: TDate;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure SetSelectedEvent(AValue: TSchedulerEvent);
  protected
    procedure DoViewDateChanged; virtual;
    /// <summary>Whether to write <c>Events</c> to the form file: not written if empty.</summary>
    /// <returns>True if it should be written.</returns>
    function  IsEventsStored: Boolean; virtual;
    /// <summary>Whether to write <c>Resources</c> to the form file: not written if empty.</summary>
    /// <returns>True if it should be written.</returns>
    function  IsResourcesStored: Boolean;
    procedure EventsChanged(ASender: TObject);
    procedure EventRemoving(AEvent: TSchedulerEvent);
    /// <summary>
    ///   Keyboard operation. It must be possible to move periods without a mouse (accessibility).
    /// </summary>
    /// <remarks>
    ///   PageUp/PageDown = previous/next period, Home = today, ← → = one day, ↑ ↓ = one week.
    ///   Warning: added because UI automation caught "nothing can be done by keyboard".
    /// </remarks>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>The control takes arrows and PageUp/Down itself (so a dialog does not eat them as focus
/// moves).</summary>
    function  WantKeyDlgCode: Word; override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    function  KeepsFontOffsets: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;

    // IAccessibleControl: each event is exposed as an element.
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
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Moves so that today is visible.</summary>
    procedure GoToday;
    /// <summary>Whether a navigation command can be done (INavigateTarget).</summary>
    function  CanNavigate(ACommand: TNavigateCommand): Boolean;
    /// <summary>Performs a navigation command (INavigateTarget).</summary>
    procedure ExecuteNavigate(ACommand: TNavigateCommand);

    /// <summary>Moves to the next period (next month in month view, next week in week view, next day in day
/// view).</summary>
    procedure NextPeriod;

    /// <summary>Moves to the previous period.</summary>
    procedure PrevPeriod;

    /// <summary>
    ///   Returns the period being viewed as human-readable text (the same value used in the header).
    /// </summary>
    function  PeriodCaption: string;

    /// <summary>The last clicked event. nil if none.</summary>
    property SelectedEvent: TSchedulerEvent read FSelectedEvent write SetSelectedEvent;
  published
    /// <summary>List of events to show.</summary>
    property Events: TSchedulerEvents read FEvents write SetEvents stored IsEventsStored;

    /// <summary>
    ///   List of event owners (people, meeting rooms, equipment). When <c>GroupBy = sgbResource</c>, one becomes
    ///   one column.
    /// </summary>
    property Resources: TSchedulerResources read FResources write SetResources stored IsResourcesStored;

    /// <summary>
    ///   By what the day view columns are divided: date (default) or person.
    /// </summary>
    /// <remarks>
    ///   With <c>sgbResource</c>, one column per <see cref="Resources"/> entry shows the same day side by
    ///   side: the screen for comparing several people's day.
    ///   <para>Warning: works only in day view; dividing the week view (7 days) by person too would give
    ///   people x 7 columns, none readable. Week/month views divide by date regardless of this value.</para>
    ///   <para>With empty <c>Resources</c> there is nothing to divide, so it stays by date.</para>
    /// </remarks>
    property GroupBy: TSchedulerGroupBy read FGroupBy write SetGroupBy default sgbNone;

    /// <summary>
    ///   Bundle of the week start day and weekend/holiday colors.
    /// </summary>
    /// <remarks>
    ///   Warning: uses the same class as <c>TMonthCalendar</c>. If each calendar control had its own start
    ///   day and weekend color properties, settings would differ when placed side by side on one screen.
    /// </remarks>
    property WeekOptions: TCalendarWeekOptions read FWeekOptions write SetWeekOptions;

    /// <summary>
    ///   Range the week/day view time axis covers: working hours (default) or the whole 24 hours.
    /// </summary>
    /// <remarks>
    ///   With <c>shrFullDay</c>, <c>StartHour</c>/<c>EndHour</c> are ignored and 00:00 to 24:00 is drawn.
    ///   The values are not erased, so returning to <c>shrBusiness</c> brings back the working hours in use.
    /// </remarks>
    property HourRange: TSchedulerHourRange read FHourRange write SetHourRange default shrBusiness;

    /// <summary>
    ///   End hour of working time (0 to 24). Must be greater than <c>StartHour</c>. Default 18.
    ///   Not used when <c>HourRange</c> is <c>shrFullDay</c>.
    /// </summary>
    property EndHour: Integer read FEndHour write SetEndHour default 18;

    /// <summary>
    ///   Start hour of working time (0 to 23). Default 9.
    ///   Not used when <c>HourRange</c> is <c>shrFullDay</c>.
    /// </summary>
    property StartHour: Integer read FStartHour write SetStartHour default 9;

    /// <summary>Whether to show the header row with the period text (default True).</summary>
    property ShowHeader: Boolean read FShowHeader write SetShowHeader default True;

    /// <summary>
    ///   Whether to also show the lunar calendar in month view date cells (default False).
    ///   The month is written on the first day, otherwise only the day.
    /// </summary>
    /// <remarks>Warning: outside the conversion range (lunar years 1881 to 2050) only the solar date is shown,
    ///   without the lunar one.</remarks>
    property ShowLunar: Boolean read FShowLunar write SetShowLunar default False;

    /// <summary>
    ///   Lets events be dragged to move and their edges dragged to change length (default True).
    /// </summary>
    /// <remarks>
    ///   In week/day views, dragging vertically changes the time, horizontally the date. In month view only the date
    ///   changes. Times snap to 15-minute units.
    ///   <para>Grabbing an edge (6px top or bottom) resizes; grabbing the middle moves.
    ///   The month view has no time axis, so only moving works.</para>
    ///   <para>Pressing Esc during a drag restores the values from before the drag.</para>
    /// </remarks>
    property AllowEventDrag: Boolean read FAllowEventDrag write FAllowEventDrag default True;
    /// <summary>Kind of period to show (month/week/day).</summary>
    property View: TSchedulerView read FView write SetView default svMonth;

    /// <summary>
    ///   Reference date. Month view shows the month containing it, week view the week containing it, day view that
    ///   day.
    /// </summary>
    /// <remarks>
    ///   The default is today of the creation day: if not assigned it is not written to the form file. Writing it
    ///   would nail down the design day and show that month on every run.
    /// </remarks>
    property ViewDate: TDate read FViewDate write SetViewDate stored IsViewDateStored;

    /// <summary>Occurs when a date cell is pressed (an empty spot, not an event).</summary>
    property OnDayClick: TSchedulerDayClick read FOnDayClick write FOnDayClick;

    /// <summary>Occurs when an event is pressed.</summary>
    property OnEventClick: TSchedulerEventClick read FOnEventClick write FOnEventClick;
    /// <summary>
    ///   Occurs after the user drags to move an event or change its length (only when the value actually
    ///   differs).
    /// </summary>
    /// <remarks>Does not occur when <c>Start</c>/<c>Finish</c> are changed from code.</remarks>
    property OnEventChanged: TSchedulerEventClick read FOnEventChanged write FOnEventChanged;

    /// <summary>Occurs when the period being viewed changes.</summary>
    property OnViewDateChanged: TNotifyEvent read FOnViewDateChanged write FOnViewDateChanged;

    property Align;
    property Anchors;
    property Enabled;
    property Font;
    property Height;
    property TabOrder;
    property TabStop;
    property Visible;
    property Width;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.StrUtils,
  Vcl.WinForms,         { Application.CancelHint — 옆 일정으로 옮길 때 힌트 재표시 }
  System.Lang,            { SLangDef — '하루 종일' 힌트 문구 }
  System.Lunar,
  Vcl.Style,
  Vcl.Svg,             { SvgIcons — 좁은 칸에서 글자 대신 그리는 시계 아이콘 }
  Vcl.UIAutomation,   { UIA_ValueValuePropertyId }
  Vcl.Themes;
{$ENDREGION}

const
  { 96DPI 논리값 — 사용 시점에 CurrentPPI 로 스케일한다. }
  SCH_HEADER_H     = 34;   // 기간 문구 줄
  SCH_DAYHEAD_H    = 24;   // 요일 이름 줄
  SCH_PAD          = 3;
  SCH_CHIP_H       = 17;   // 월 뷰 일정 막대 높이
  SCH_DATE_H       = 18;   // 월 뷰 날짜 숫자 줄
  SCH_TIME_W       = 44;   // 주/일 뷰 왼쪽 시간축 폭
  SCH_ALLDAY_H     = 20;   // 주/일 뷰 하루종일 띠 한 줄 높이

  DAY_NAMES: array[1..7] of string = ('일', '월', '화', '수', '목', '금', '토');

{$REGION 'TSchedulerEvent'}

{$REGION 'TRecurrence'}

constructor TRecurrence.Create;
begin
  inherited Create;

  FFreq := rfNone;
  FInterval := 1;
  FCount := 0;
  FUntil := 0;
  FByWeekDays := [];
end;

procedure TRecurrence.Assign(ASource: TPersistent);
begin
  if ASource is TRecurrence then
  begin
    var LSrc := TRecurrence(ASource);
    FFreq := LSrc.FFreq;
    FInterval := LSrc.FInterval;
    FCount := LSrc.FCount;
    FUntil := LSrc.FUntil;
    FByWeekDays := LSrc.FByWeekDays;

    Changed;

    Exit;
  end;

  inherited;
end;

procedure TRecurrence.Changed;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TRecurrence.SetByWeekDays(const AValue: TWeekDays);
begin
  if FByWeekDays = AValue then
  begin
    Exit;
  end;

  FByWeekDays := AValue;
  Changed;
end;

procedure TRecurrence.SetCount(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FCount = AValue then
  begin
    Exit;
  end;

  FCount := AValue;
  Changed;
end;

procedure TRecurrence.SetFreq(AValue: TRecurrenceFreq);
begin
  if FFreq = AValue then
  begin
    Exit;
  end;

  FFreq := AValue;
  Changed;
end;

procedure TRecurrence.SetInterval(AValue: Integer);
begin
  { 주의: 0 이나 음수를 그대로 두면 되풀이 판정이 0 으로 나누거나 무한이 된다. }
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FInterval = AValue then
  begin
    Exit;
  end;

  FInterval := AValue;
  Changed;
end;

procedure TRecurrence.SetUntil(AValue: TDate);
begin
  if FUntil = AValue then
  begin
    Exit;
  end;

  FUntil := AValue;
  Changed;
end;

{$ENDREGION}

constructor TSchedulerEvent.Create(ACollection: TCollection);
begin
  inherited;

  FColor := clNone;
  FResourceIndex := -1;   { 주인 미지정 = 공용 일정 }
  FStart := Now;
  FFinish := FStart + (1 / 24);   // 기본 1시간

  FRecurrence := TRecurrence.Create;
  FRecurrence.OnChange := RecurrenceChanged;
end;

destructor TSchedulerEvent.Destroy;
begin
  FreeAndNil(FRecurrence);

  inherited;
end;

function TSchedulerEvent.GetMasterEvent: TSchedulerEvent;
begin
  if FMaster <> nil then
  begin
    Result := FMaster;
  end
  else
  begin
    Result := Self;
  end;
end;

procedure TSchedulerEvent.RecurrenceChanged(ASender: TObject);
begin
  Changed(False);
end;

procedure TSchedulerEvent.SetRecurrence(AValue: TRecurrence);
begin
  FRecurrence.Assign(AValue);
end;

function TSchedulerEvent.OccursOn(ADate: TDate; out AOffsetDays: Integer): Boolean;
begin
  AOffsetDays := 0;

  { 되풀이가 없으면 원본 구간만 본다. }
  if (FRecurrence = nil) or (FRecurrence.Freq = rfNone) then
  begin
    Exit(CoversDate(ADate));
  end;

  var LFirst := DateOf(FStart);

  { 시작 전에는 나타나지 않는다. }
  if ADate < LFirst then
  begin
    Exit(False);
  end;

  { 끝 날짜 제한. }
  if (FRecurrence.UntilDate > 0) and (ADate > FRecurrence.UntilDate) then
  begin
    Exit(False);
  end;

  var LStep := FRecurrence.Interval;
  if LStep < 1 then
  begin
    LStep := 1;
  end;

  var LIndex := -1;   { 원본을 0 번째로 세는 발생 순번 }

  case FRecurrence.Freq of
    rfDaily:
      begin
        var LDays := Trunc(ADate) - Trunc(LFirst);
        if LDays mod LStep = 0 then
        begin
          LIndex := LDays div LStep;
        end;
      end;

    rfWeekly:
      begin
        var LDays := Trunc(ADate) - Trunc(LFirst);

        if FRecurrence.ByWeekDays = [] then
        begin
          { 요일을 고르지 않았으면 원본과 <b>같은 요일</b>에만, LStep 주 간격으로. }
          if (LDays mod 7 = 0) and ((LDays div 7) mod LStep = 0) then
          begin
            LIndex := LDays div (7 * LStep);
          end;
        end
        else
        begin
          { 요일을 골랐으면 주 간격은 <b>주 단위</b>로 세고(원본이 속한 주가 0주차),
            그 주 안에서는 고른 요일마다 나타난다. }
          var LFirstWeek := Trunc(LFirst) - (DayOfWeek(LFirst) - 1);
          var LThisWeek := Trunc(ADate) - (DayOfWeek(ADate) - 1);
          var LWeeks := (LThisWeek - LFirstWeek) div 7;

          if (LWeeks >= 0) and (LWeeks mod LStep = 0) and
            (TWeekDay(DayOfWeek(ADate) - 1) in FRecurrence.ByWeekDays) then
          begin
            { 주의: 발생 순번을 제대로 센다 — <c>Count</c> 는 "몇 <b>번</b>" 이지 "며칠" 이 아니다.
              주당 고른 요일 수 × 지난 주차 + 이번 주에서 몇 번째 요일인지. }
            var LPerWeek := 0;
            var LOrdinal := 0;
            for var LWd := Low(TWeekDay) to High(TWeekDay) do
            begin
              if LWd in FRecurrence.ByWeekDays then
              begin
                if Ord(LWd) < DayOfWeek(ADate) - 1 then
                begin
                  Inc(LOrdinal);
                end;

                Inc(LPerWeek);
              end;
            end;

            LIndex := (LWeeks div LStep) * LPerWeek + LOrdinal;
          end;
        end;
      end;

    rfMonthly:
      begin
        if DayOf(ADate) = DayOf(LFirst) then
        begin
          var LMonths := (YearOf(ADate) - YearOf(LFirst)) * 12 + (MonthOf(ADate) - MonthOf(LFirst));
          if (LMonths >= 0) and (LMonths mod LStep = 0) then
          begin
            LIndex := LMonths div LStep;
          end;
        end;
      end;

    rfYearly:
      begin
        if (DayOf(ADate) = DayOf(LFirst)) and (MonthOf(ADate) = MonthOf(LFirst)) then
        begin
          var LYears := YearOf(ADate) - YearOf(LFirst);
          if (LYears >= 0) and (LYears mod LStep = 0) then
          begin
            LIndex := LYears div LStep;
          end;
        end;
      end;
  end;

  if LIndex < 0 then
  begin
    Exit(False);
  end;

  { 횟수 제한(원본 포함). }
  if (FRecurrence.Count > 0) and (LIndex >= FRecurrence.Count) then
  begin
    Exit(False);
  end;

  AOffsetDays := Trunc(ADate) - Trunc(LFirst);
  Result := True;
end;

procedure TSchedulerEvent.SetResourceIndex(AValue: Integer);
begin
  { 음수는 전부 -1(공용)로 모은다 — -2 와 -1 이 다르게 동작할 이유가 없다. }
  if AValue < 0 then
  begin
    AValue := -1;
  end;

  if FResourceIndex = AValue then
  begin
    Exit;
  end;

  FResourceIndex := AValue;
  Changed(False);
end;

function TSchedulerEvent.LastDay: TDate;
begin
  { 끝 시각이 자정 정각이면 그날은 포함하지 않는다 — 09:00~다음날 00:00 은 하루짜리다. }
  Result := DateOf(FFinish);
  if (Result > DateOf(FStart)) and (TimeOf(FFinish) = 0) then
  begin
    Result := IncDay(Result, -1);
  end;
end;

function TSchedulerEvent.IsMultiDay: Boolean;
begin
  Result := LastDay > DateOf(FStart);
end;

function TSchedulerEvent.CoversDate(ADate: TDate): Boolean;
begin
  Result := (ADate >= DateOf(FStart)) and (ADate <= LastDay);
end;

procedure TSchedulerEvent.SetAllDay(AValue: Boolean);
begin
  if FAllDay <> AValue then
  begin
    FAllDay := AValue;
    Changed(False);
  end;
end;

procedure TSchedulerEvent.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TSchedulerEvent.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed(False);
  end;
end;

procedure TSchedulerEvent.SetStart(AValue: TDateTime);
begin
  if FStart = AValue then
  begin
    Exit;
  end;

  FStart := AValue;

  { 시작이 끝을 넘어서면 끝을 끌고 간다 — 뒤집힌 구간은 어디에도 그릴 수 없다. }
  if FFinish < FStart then
  begin
    FFinish := FStart;
  end;

  Changed(False);
end;

procedure TSchedulerEvent.SetFinish(AValue: TDateTime);
begin
  if FFinish = AValue then
  begin
    Exit;
  end;

  var LLoading := Assigned(Collection) and (Collection.Owner is TComponent) and
    (csLoading in TComponent(Collection.Owner).ComponentState);
  if (AValue < FStart) and not LLoading then
  begin
    AValue := FStart;
  end;

  FFinish := AValue;
  Changed(False);
end;

{$ENDREGION}

{$REGION 'TSchedulerEvents'}

function TSchedulerEvents.GetItem(AIndex: Integer): TSchedulerEvent;
begin
  Result := TSchedulerEvent(inherited Items[AIndex]);
end;

function TSchedulerEvents.Add(const ACaption: string; AStart, AFinish: TDateTime): TSchedulerEvent;
begin
  Result := TSchedulerEvent(inherited Add);
  Result.Caption := ACaption;
  Result.Start := AStart;
  Result.Finish := AFinish;
end;

procedure TSchedulerEvents.Notify(AItem: TCollectionItem; AAction: TCollectionNotification);
begin
  { 주의: 스케줄러는 일정을 가리키는 포인터를 셋 든다(마우스 판정 목록·선택·끌기). 일정이 지워질 때 끊지 않으면
    다음 그리기 전에 온 마우스 메시지가 해제된 일정을 읽고, 끄는 중이면 거기에 쓴다. }
  if (AAction in [cnDeleting, cnExtracting]) and (Owner is TScheduler) then
  begin
    TScheduler(Owner).EventRemoving(TSchedulerEvent(AItem));
  end;

  inherited;
end;

procedure TSchedulerEvents.Update(AItem: TCollectionItem);
begin
  inherited;

  if Assigned(FOnChanged) then
  begin
    FOnChanged(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TSchedulerResource'}

constructor TSchedulerResource.Create(ACollection: TCollection);
begin
  inherited;

  FColor := clNone;
end;

procedure TSchedulerResource.SetCaption(const AValue: string);
begin
  if FCaption = AValue then
  begin
    Exit;
  end;

  FCaption := AValue;
  Changed(False);
end;

procedure TSchedulerResource.SetColor(AValue: TColor);
begin
  if FColor = AValue then
  begin
    Exit;
  end;

  FColor := AValue;
  Changed(False);
end;

{$ENDREGION}

{$REGION 'TSchedulerResources'}

function TSchedulerResources.GetItem(AIndex: Integer): TSchedulerResource;
begin
  Result := TSchedulerResource(inherited Items[AIndex]);
end;

function TSchedulerResources.Add(const ACaption: string; AColor: TColor): TSchedulerResource;
begin
  Result := TSchedulerResource(inherited Add);
  Result.Caption := ACaption;
  Result.Color := AColor;
end;

procedure TSchedulerResources.Update(AItem: TCollectionItem);
begin
  inherited;

  if Assigned(FOnChanged) then
  begin
    FOnChanged(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TScheduler'}

constructor TScheduler.Create(AOwner: TComponent);
begin
  inherited;

  { 키보드로 기간을 옮길 수 있는 컨트롤이므로 기본으로 탭 순서에 든다. }
  TabStop := True;

  ControlStyle := ControlStyle + [csOpaque];

  FEvents := TSchedulerEvents.Create(Self, TSchedulerEvent);
  FEvents.OnChanged := EventsChanged;
  FResources := TSchedulerResources.Create(Self, TSchedulerResource);
  FResources.OnChanged := ResourcesChanged;
  FGroupBy := sgbNone;
  FHitRects := TList<TRect>.Create;
  FHitEvents := TList<TSchedulerEvent>.Create;
  FOccurrences := TObjectList<TSchedulerEvent>.Create(True);

  FWeekOptions := TCalendarWeekOptions.Create(Self);
  FWeekOptions.OnChanged := WeekOptionsChanged;
  FHotEvent := -1;

  { 힌트는 이 컨트롤의 기본 기능이다(좁은 칸의 내용을 이것으로만 확인할 수 있다).
    MouseMove 안에서 켜면 첫 일정에 닿기 전까지 꺼져 있는 셈이라 여기서 한 번 켠다. }
  ShowHint := True;
  FShowHeader := True;
  { 끌어서 옮기기·크기 조절은 일정 컨트롤에서 가장 먼저 기대되는 조작이라 기본으로 켠다. }
  FAllowEventDrag := True;
  FDragMode := sdmNone;
  FStartHour := 9;
  FEndHour := 18;
  FHourRange := shrBusiness;
  FView := svMonth;
  FViewDate := Date;

  Width := 560;
  Height := 420;
end;

destructor TScheduler.Destroy;
begin
  { 주의: 알림을 먼저 끊는다 — 해제 중 Update 가 돌면 이미 사라진 필드를 만진다. }
  FEvents.OnChanged := nil;
  FreeAndNil(FEvents);
  FResources.OnChanged := nil;
  FreeAndNil(FResources);
  FWeekOptions.OnChanged := nil;
  FreeAndNil(FWeekOptions);
  FreeAndNil(FHitRects);
  FreeAndNil(FHitEvents);
  FreeAndNil(FOccurrences);

  inherited;
end;

procedure TScheduler.SetSelectedEvent(AValue: TSchedulerEvent);
begin
  { 코드로 고른 것은 이벤트를 내지 않는다 — 데이터셋의 현재 레코드를 따라 강조만 옮기는 쪽이 쓴다. }
  if FSelectedEvent <> AValue then
  begin
    FSelectedEvent := AValue;
    Invalidate;
  end;
end;

procedure TScheduler.SetEvents(AValue: TSchedulerEvents);
begin
  { 주의: 컬렉션은 참조를 갈아끼우지 않고 Assign 한다(세터 없는 컬렉션은 DFM 읽기에서 실패한다). }
  FEvents.Assign(AValue);
end;

procedure TScheduler.EventsChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TScheduler.EventRemoving(AEvent: TSchedulerEvent);
begin
  if FSelectedEvent = AEvent then
  begin
    FSelectedEvent := nil;
  end;

  if FDragEvent = AEvent then
  begin
    FDragEvent := nil;
  end;

  // 판정 목록은 다음 그리기에서 다시 채워진다 — 그때까지 낡은 포인터를 남기지 않는다.
  if FHitEvents <> nil then
  begin
    FHitEvents.Clear;
  end;

  if FHitRects <> nil then
  begin
    FHitRects.Clear;
  end;
end;

procedure TScheduler.SetView(AValue: TSchedulerView);
begin
  if FView = AValue then
  begin
    Exit;
  end;

  FView := AValue;
  Invalidate;
  { 주의: 값(PeriodCaption)이 보기 종류와 기준 날짜 <b>둘</b>에 의존한다 —
    한쪽만 걸면 나머지 절반이 조용해진다. }
  var LUIANew := UIAValue;
  NotifyUIAProperty(UIA_ValueValuePropertyId, FUIAValueLast, LUIANew);
  FUIAValueLast := LUIANew;
end;

procedure TScheduler.SetViewDate(AValue: TDate);
begin
  FViewDateAssigned := True;

  if FViewDate = AValue then
  begin
    Exit;
  end;

  FViewDate := AValue;
  Invalidate;
  var LUIANew := UIAValue;
  NotifyUIAProperty(UIA_ValueValuePropertyId, FUIAValueLast, LUIANew);
  FUIAValueLast := LUIANew;
  DoViewDateChanged;
end;

function TScheduler.IsViewDateStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, not FViewDateAssigned);
end;

function TScheduler.IsEventsStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FEvents.Count = 0);
end;

function TScheduler.IsResourcesStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FResources.Count = 0);
end;

procedure TScheduler.SetShowLunar(AValue: Boolean);
begin
  if FShowLunar <> AValue then
  begin
    FShowLunar := AValue;
    Invalidate;
  end;
end;

procedure TScheduler.SetShowHeader(AValue: Boolean);
begin
  if FShowHeader <> AValue then
  begin
    FShowHeader := AValue;
    Invalidate;
  end;
end;

procedure TScheduler.SetWeekOptions(AValue: TCalendarWeekOptions);
begin
  { 주의: 참조를 갈아끼우지 않고 Assign — 세터 없는 서브객체는 DFM 스트리밍에서 실패한다. }
  FWeekOptions.Assign(AValue);
end;

procedure TScheduler.WeekOptionsChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TScheduler.SetStartHour(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 0, 23);
  if FStartHour = AValue then
  begin
    Exit;
  end;

  FStartHour := AValue;

  { 시작이 끝을 넘어서면 끝을 밀어낸다 — 뒤집힌 시간축은 높이가 음수가 된다. }
  if FEndHour <= FStartHour then
  begin
    FEndHour := FStartHour + 1;
  end;

  Invalidate;
end;

function TScheduler.EffectiveStartHour: Integer;
begin
  if FHourRange = shrFullDay then
  begin
    Result := 0;
  end
  else
  begin
    Result := FStartHour;
  end;
end;

function TScheduler.EffectiveEndHour: Integer;
begin
  if FHourRange = shrFullDay then
  begin
    Result := 24;
  end
  else
  begin
    Result := FEndHour;
  end;
end;

function TScheduler.IsResourceView: Boolean;
begin
  { 주의: 일 뷰에서만. 주 뷰까지 사람으로 나누면 열이 사람 수 × 7 이 되어 아무것도 안 읽힌다. }
  Result := (FGroupBy = sgbResource) and (FView = svDay) and (FResources.Count > 0);
end;

function TScheduler.TimeColumnCount: Integer;
begin
  if IsResourceView then
  begin
    Result := FResources.Count;
  end
  else
  begin
    Result := DayColumns;
  end;
end;

function TScheduler.TimeColumnDate(AColumn: Integer): TDate;
begin
  if IsResourceView then
  begin
    { 사람별 열은 모두 같은 날 — 나뉘는 것은 날짜가 아니라 주인이다. }
    Result := FViewDate;
  end
  else
  begin
    Result := IncDay(VisibleStart, AColumn);
  end;
end;

function TScheduler.TimeColumnCaption(AColumn: Integer): string;
begin
  if IsResourceView then
  begin
    Result := FResources[AColumn].Caption;
    Exit;
  end;

  var LDate := TimeColumnDate(AColumn);
  Result := Format('%s %d', [DAY_NAMES[DayOfWeek(LDate)], DayOf(LDate)]);
end;

function TScheduler.TimeColumnEvents(AColumn: Integer; AAllDayOnly, ATimedOnly: Boolean): TArray<TSchedulerEvent>;
begin
  Result := EventsOn(TimeColumnDate(AColumn), AAllDayOnly, ATimedOnly);

  if not IsResourceView then
  begin
    Exit;
  end;

  { 그 사람 것 + 공용(-1). 주의: 공용을 모든 열에 함께 놓는 것은 의도다 — 전사 행사·휴일은
    누구의 하루에도 걸려 있어야 "그 시간에 비어 있다"고 잘못 읽히지 않는다. }
  var LKept: TArray<TSchedulerEvent> := nil;
  for var I := 0 to High(Result) do
  begin
    var LOwner := Result[I].ResourceIndex;

    { 범위를 벗어난 인덱스는 공용으로 다룬다 — 사람을 지웠는데 일정이 사라지면 안 된다. }
    if (LOwner < 0) or (LOwner >= FResources.Count) or (LOwner = AColumn) then
    begin
      LKept := LKept + [Result[I]];
    end;
  end;

  Result := LKept;
end;

procedure TScheduler.SetGroupBy(AValue: TSchedulerGroupBy);
begin
  if FGroupBy = AValue then
  begin
    Exit;
  end;

  FGroupBy := AValue;
  Invalidate;
end;

procedure TScheduler.SetResources(AValue: TSchedulerResources);
begin
  FResources.Assign(AValue);
end;

procedure TScheduler.ResourcesChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TScheduler.SetHourRange(AValue: TSchedulerHourRange);
begin
  if FHourRange = AValue then
  begin
    Exit;
  end;

  { 업무 시간 값은 건드리지 않는다 — 24시간제로 갔다가 돌아와도 쓰던 값이 그대로 있어야 한다. }
  FHourRange := AValue;
  Invalidate;
end;

procedure TScheduler.SetEndHour(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 1, 24);
  if FEndHour = AValue then
  begin
    Exit;
  end;

  FEndHour := AValue;

  if FEndHour <= FStartHour then
  begin
    FStartHour := FEndHour - 1;
  end;

  Invalidate;
end;

procedure TScheduler.DoViewDateChanged;
begin
  if Assigned(FOnViewDateChanged) then
  begin
    FOnViewDateChanged(Self);
  end;
end;

procedure TScheduler.GoToday;
begin
  ViewDate := Date;
end;

procedure TScheduler.NextPeriod;
begin
  case FView of
    svMonth:
      begin
        ViewDate := IncMonth(FViewDate, 1);
      end;

    svWeek:
      begin
        ViewDate := IncDay(FViewDate, 7);
      end;

    svDay:
      begin
        ViewDate := IncDay(FViewDate, 1);
      end;
  else
    begin
      { 방어적 폴백 — 열거형에 새 값이 추가돼도 조용히 멈추지 않게 한다. }
      ViewDate := IncDay(FViewDate, 1);
    end;
  end;
end;

procedure TScheduler.PrevPeriod;
begin
  case FView of
    svMonth:
      begin
        ViewDate := IncMonth(FViewDate, -1);
      end;

    svWeek:
      begin
        ViewDate := IncDay(FViewDate, -7);
      end;

    svDay:
      begin
        ViewDate := IncDay(FViewDate, -1);
      end;
  else
    begin
      ViewDate := IncDay(FViewDate, -1);
    end;
  end;
end;

function TScheduler.PeriodCaption: string;
begin
  case FView of
    svMonth:
      begin
        Exit(FormatDateTime('yyyy년 m월', FViewDate));
      end;

    svDay:
      begin
        { 일간 캡션은 그 하루만 가리킨다 — 요일은 DAY_NAMES 로 통일(FormatDateTime 'ddd'
          는 로케일에 걸려 있다). }
        Exit(FormatDateTime('yyyy년 m월 d일', FViewDate) + ' (' + DAY_NAMES[DayOfWeek(FViewDate)] + ')');
      end;

    svWeek:
      begin
        { 아래 공통 로직(주 범위 캡션)으로 진행. }
      end;
  end;

  var LStart := VisibleStart;
  var LEnd := IncDay(LStart, 6);

  { 같은 달이면 뒤쪽 연·월을 생략한다 — "2026년 7월 20일 ~ 2026년 7월 26일" 은 장황하다. }
  if MonthOf(LStart) = MonthOf(LEnd) then
  begin
    Result := FormatDateTime('yyyy년 m월 d일', LStart) + ' ~ ' + FormatDateTime('d일', LEnd);
  end
  else
  begin
    Result := FormatDateTime('yyyy년 m월 d일', LStart) + ' ~ ' + FormatDateTime('m월 d일', LEnd);
  end;
end;

{ 화면 왼쪽 위 칸이 가리키는 날짜. 월 뷰는 그 달 1일이 속한 주의 첫 요일이다. }
function TScheduler.VisibleStart: TDate;
begin
  if FView = svDay then
  begin
    { 일간 뷰는 주 정렬이 없다 — 보이는 열이 하나뿐이라 기준 날짜 그 자체가 시작이다. }
    Exit(FViewDate);
  end;

  var LAnchor := FViewDate;
  if FView = svMonth then
  begin
    LAnchor := StartOfTheMonth(FViewDate);
  end;

  { DayOfWeek 는 1=일 … 7=토. 주 시작 요일까지 거슬러 올라간다(월/주 뷰). }
  var LBack := DayOfWeek(LAnchor) - FWeekOptions.EffectiveFirstDay;
  if LBack < 0 then
  begin
    Inc(LBack, 7);
  end;

  Result := IncDay(LAnchor, -LBack);
end;

function TScheduler.DayColumns: Integer;
begin
  { 월/주 뷰는 7열(요일 수), 일 뷰는 1열 — PaintTimeGrid 는 이 값 하나로 주/일을 겸한다. }
  case FView of
    svDay:
      begin
        Result := 1;
      end;

    svMonth:
      begin
        Result := 7;
      end;

    svWeek:
      begin
        Result := 7;
      end;
  else
    begin
      Result := 7;
    end;
  end;
end;

function TScheduler.HeaderHeight: Integer;
begin
  if FShowHeader then
  begin
    Result := MulDiv(SCH_HEADER_H, CurrentPPI, 96);
  end
  else
  begin
    Result := 0;
  end;
end;

function TScheduler.DayHeaderHeight: Integer;
begin
  Result := MulDiv(SCH_DAYHEAD_H, CurrentPPI, 96);
end;

function TScheduler.GridRect: TRect;
begin
  Result := Rect(0, HeaderHeight + DayHeaderHeight, ClientWidth, ClientHeight);
end;

function TScheduler.EventColorOf(AEvent: TSchedulerEvent): TColor;
begin
  Result := AEvent.Color;
  if Result = clNone then
  begin
    { 일정별 색을 지정하지 않으면 ::chip(배지 개념 재사용) 우선, 없으면 테마 accent }
    ResolveStyleColor(ResolvedPartStyle('chip', ssNormal).Bg, Theme('accent'), Result);
  end;
end;

function TScheduler.DrawNarrowEvent(const ARect: TRect; AColor: TColor): Boolean;
begin
  { 주의: 기준은 "시각 한 덩이(00:00)가 들어가는가" — 그보다 좁으면 무엇을 넣어도 토막난다.
    재는 폰트를 그리는 폰트와 맞춰야 판정과 화면이 어긋나지 않는다. }
  D2D.SetFont(Font.Name, Font.Size);
  var LNeed := D2D.TextWidth('00:00') + MulDiv(8, CurrentPPI, 96);

  Result := ARect.Width < LNeed;
  if not Result then
  begin
    Exit;
  end;

  { 상자보다 큰 아이콘은 그리지 않는다 — 넘치면 옆 칸을 침범한다. }
  var LSize := MulDiv(12, CurrentPPI, 96);
  if LSize > ARect.Width - MulDiv(4, CurrentPPI, 96) then
  begin
    LSize := ARect.Width - MulDiv(4, CurrentPPI, 96);
  end;

  if LSize > ARect.Height - MulDiv(2, CurrentPPI, 96) then
  begin
    LSize := ARect.Height - MulDiv(2, CurrentPPI, 96);
  end;

  if LSize < MulDiv(6, CurrentPPI, 96) then
  begin
    { 아이콘조차 못 넣을 만큼 좁으면 아무것도 안 그린다 — 색 띠만으로 존재를 알린다. }
    Exit;
  end;

  var LIcon := SvgIcons.Get('clock');
  if LIcon = nil then
  begin
    Exit;
  end;

  { 세로는 위쪽에 붙인다 — 긴 일정에서 아이콘이 상자 한가운데 떠 있으면 어느 시각에
    시작하는지 짐작이 안 된다. }
  var LX := ARect.Left + (ARect.Width - LSize) div 2;
  var LY := ARect.Top + MulDiv(2, CurrentPPI, 96);

  LIcon.Draw(D2D, LX, LY, LSize, AColor);
end;

function TScheduler.EventHintText(AEvent: TSchedulerEvent): string;
begin
  if AEvent.AllDay then
  begin
    Result := SLangDef('scheduler.allday', '하루 종일');
  end
  else
  begin
    { 끝 시각까지 준다 — 좁은 칸에서는 시작 시각조차 안 보이므로 힌트가 유일한 단서다. }
    Result := Format('%s - %s', [FormatDateTime('hh:nn', AEvent.Start),
      FormatDateTime('hh:nn', AEvent.Finish)]);
  end;

  if AEvent.Caption <> '' then
  begin
    { 주의: 줄바꿈은 CRLF 로 — 힌트는 CRLF 에서만 줄을 나눈다(자동 줄바꿈 없음). }
    Result := Result + sLineBreak + AEvent.Caption;
  end;
end;

{ 하루에 걸린 일정을 시작 시각 순으로. AAllDayOnly/ATimedOnly 로 종류를 골라 받는다. }
function TScheduler.EventsOn(ADate: TDate; AAllDayOnly, ATimedOnly: Boolean): TArray<TSchedulerEvent>;
var
  LList: TList<TSchedulerEvent>;
begin
  LList := TList<TSchedulerEvent>.Create;
  try
    for var I := 0 to FEvents.Count - 1 do
    begin
      var LEvent := FEvents[I];

      var LOffset := 0;
      if not LEvent.OccursOn(ADate, LOffset) then
      begin
        Continue;
      end;

      if AAllDayOnly and not LEvent.AllDay then
      begin
        Continue;
      end;

      if ATimedOnly and LEvent.AllDay then
      begin
        Continue;
      end;

      { 원본 그대로인 날(되풀이의 첫 회 포함)은 그대로 넘긴다. }
      if LOffset = 0 then
      begin
        LList.Add(LEvent);

        Continue;
      end;

      { 주의: 되풀이의 두 번째 이후 — 시작·끝을 그 날짜로 옮긴 <b>임시 발생</b>을 만들어 넘긴다.
        렌더러는 이것을 보통 일정으로 보고 그리므로 배치·겹침 계산이 그대로 맞는다. }
      var LOcc := TSchedulerEvent.Create(nil);
      FOccurrences.Add(LOcc);

      LOcc.FMaster := LEvent;
      LOcc.FAllDay := LEvent.AllDay;
      LOcc.FCaption := LEvent.Caption;
      LOcc.FColor := LEvent.Color;
      LOcc.FResourceIndex := LEvent.ResourceIndex;
      LOcc.FTag := LEvent.Tag;
      LOcc.FStart := LEvent.Start + LOffset;
      LOcc.FFinish := LEvent.Finish + LOffset;

      LList.Add(LOcc);
    end;

    LList.Sort(TComparer<TSchedulerEvent>.Construct(
      function(const A, B: TSchedulerEvent): Integer
      begin
        Result := CompareDateTime(A.Start, B.Start);
        if Result = 0 then
        begin
          { 시작이 같으면 긴 일정을 먼저 — 짧은 것이 위에 얹혀 읽기 쉽다. }
          Result := CompareDateTime(B.Finish, A.Finish);
        end;
      end));

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TScheduler.PushHit(const ARect: TRect; AEvent: TSchedulerEvent);
begin
  FHitRects.Add(ARect);
  FHitEvents.Add(AEvent);
end;

function TScheduler.HourPixelHeight: Integer;
begin
  Result := 0;
  if FView = svMonth then
  begin
    Exit;
  end;

  var LHours := EffectiveEndHour - EffectiveStartHour;
  if LHours <= 0 then
  begin
    Exit;
  end;

  { PaintTimeGrid 와 같은 식 — 격자 위쪽은 헤더 + 요일줄 + 전일 띠 다음이다. }
  var LGrid := GridRect;
  Result := (ClientHeight - LGrid.Top) div LHours;
end;

function TScheduler.DayColumnWidth: Integer;
begin
  var LCols := DayColumns;
  if LCols <= 0 then
  begin
    Exit(0);
  end;

  Result := GridRect.Width div LCols;
end;

function TScheduler.DragModeAt(const ARect: TRect; AY: Integer): TSchedulerDragMode;
const
  { 가장자리로 볼 두께(96DPI 논리 px). 너무 좁으면 잡기 어렵고, 너무 넓으면 짧은 일정이
    통째로 "가장자리"가 되어 옮길 수가 없다. }
  EDGE_96 = 6;
begin
  { 월 뷰는 세로가 시간축이 아니다 — 크기 조절이 성립하지 않는다. }
  if FView = svMonth then
  begin
    Exit(sdmMove);
  end;

  var LEdge := MulDiv(EDGE_96, CurrentPPI, 96);

  { 일정이 너무 얇으면 가장자리 판정을 아예 하지 않는다(이동이 불가능해지는 것을 막는다). }
  if ARect.Height < LEdge * 3 then
  begin
    Exit(sdmMove);
  end;

  if AY <= ARect.Top + LEdge then
  begin
    Exit(sdmResizeStart);
  end;

  if AY >= ARect.Bottom - LEdge then
  begin
    Exit(sdmResizeEnd);
  end;

  Result := sdmMove;
end;

procedure TScheduler.FinishEventDrag;
begin
  if FDragEvent = nil then
  begin
    Exit;
  end;

  var LEvent := FDragEvent;

  { 주의: 상태를 먼저 턴다 — 아래 콜백이 트리를 다시 그리거나 일정을 지울 수 있다. }
  FDragEvent := nil;
  FDragMode := sdmNone;

  if ((LEvent.Start <> FDragOrigStart) or (LEvent.Finish <> FDragOrigFinish)) and
    Assigned(FOnEventChanged) then
  begin
    FOnEventChanged(Self, LEvent);
  end;
end;

function TScheduler.EventAt(AX, AY: Integer): TSchedulerEvent;
begin
  Result := nil;

  { 뒤에서부터 본다 — 나중에 그린 것이 위에 있으므로 클릭도 그쪽이 먼저다. }
  for var I := FHitRects.Count - 1 downto 0 do
  begin
    if PtInRect(FHitRects[I], Point(AX, AY)) then
    begin
      Exit(FHitEvents[I]);
    end;
  end;
end;

function TScheduler.KeepsFontOffsets: Boolean;
begin
  { 보조 글자(Font.Size - 1 등)가 있다 — 스타일의 크기가 와도 본문과 같아지지 않게 차이를 지킨다 }
  Result := True;
end;

procedure TScheduler.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 히트 목록은 매 렌더마다 다시 만든다 — 남겨 두면 지난 화면의 좌표로 클릭이 잡힌다. }
  FHitRects.Clear;
  FHitEvents.Clear;

  { 주의: 히트 목록을 비운 <b>뒤에</b> 발생 객체를 버린다 — 순서를 바꾸면 히트 목록이 잠시
    해제된 객체를 가리킨다. }
  FOccurrences.Clear;

  { 본체 배경 — 미지정 시 기존 Theme('bg') = 회귀 0(3파 Vcl.Grid/Vcl.LogViewer 와 같은 관용구). }
  var LStyle := ResolvedStyle(ssNormal);
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, STYLE_TRANSPARENT, LBgCol) then
  begin
    D2D.Clear(LBgCol);
  end
  else
  begin
    D2D.Clear(Theme('bg'));
  end;

  D2D.SetFont(Font.Name, Font.Size);

  if FShowHeader then
  begin
    var LHdr := Rect(0, 0, ClientWidth, HeaderHeight);
    var LHdrBg: TColor;
    var LHdrFg: TColor;
    var LHdrBorder: TColor;
    ResolveStyleColor(ResolvedPartStyle('header', ssNormal).Bg, Theme('surface'), LHdrBg);
    ResolveStyleColor(ResolvedPartStyle('header', ssNormal).Fg, Theme('text'), LHdrFg);
    ResolveStyleColor(ResolvedPartStyle('header', ssNormal).BorderColor, Theme('border'), LHdrBorder);
    D2D.FillRect(LHdr, LHdrBg);
    D2D.DrawTextRect(LHdr, PeriodCaption, taCenter, LHdrFg);
    D2D.DrawHLine(0, ClientWidth, LHdr.Bottom - 1, LHdrBorder);
  end;

  { 월 뷰만 별도 경로 — 주/일 뷰는 열 수(DayColumns)만 다를 뿐 같은 시간축 그림이라
    PaintTimeGrid 하나를 공유한다. }
  if FView = svMonth then
  begin
    PaintMonth;
  end
  else
  begin
    PaintTimeGrid;
  end;

  var LOuterBorder: TColor;
  ResolveStyleColor(LStyle.BorderColor, Theme('border'), LOuterBorder);
  D2D.DrawRect(ClientRect, LOuterBorder, 0.6);
end;

procedure TScheduler.PaintMonth;
begin
  var LGrid := GridRect;
  var LCols := DayColumns;
  var LRows := 6;   // 어떤 달이든 6주면 덮인다. 행 수를 고정해야 칸 높이가 달마다 튀지 않는다

  var LColW := LGrid.Width div LCols;
  var LRowH := LGrid.Height div LRows;

  if (LColW <= 0) or (LRowH <= 0) then
  begin
    Exit;
  end;

  var LPad := MulDiv(SCH_PAD, CurrentPPI, 96);
  var LChipH := MulDiv(SCH_CHIP_H, CurrentPPI, 96);
  var LDateH := MulDiv(SCH_DATE_H, CurrentPPI, 96);
  var LStart := VisibleStart;
  var LThisMonth := MonthOf(FViewDate);

  { 이 뷰 안에서 반복 사용할 오버레이 — 셀/행마다 상태가 같으므로 1회씩만 해석한다. }
  var LAccessoryFg: TColor;
  var LGridLine: TColor;
  var LItemFg: TColor;
  var LItemDisabledFg: TColor;
  var LItemDisabledBg: TColor;
  var LTodayBg: TColor;
  var LCellBorder: TColor;
  var LLunarAccent: TColor;
  var LChipTextFg: TColor;
  ResolveStyleColor(ResolvedPartStyle('accessory', ssNormal).Fg, Theme('text.secondary'), LAccessoryFg);
  ResolveStyleColor(ResolvedPartStyle('separator', ssNormal).BorderColor, Theme('border'), LGridLine);
  ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Fg, Theme('text'), LItemFg);
  ResolveStyleColor(ResolvedPartStyle('item', ssDisabled).Fg, Theme('text.disabled'), LItemDisabledFg);
  ResolveStyleColor(ResolvedPartStyle('item', ssDisabled).Bg, Theme('surface'), LItemDisabledBg);
  ResolveStyleColor(ResolvedPartStyle('item', ssChecked).Bg, Theme('accent'), LTodayBg);
  ResolveStyleColor(ResolvedPartStyle('item', ssNormal).BorderColor, Theme('border'), LCellBorder);
  ResolveStyleColor(ResolvedPartStyle('accessory', ssChecked).Fg, Theme('accent'), LLunarAccent);
  ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Fg, Theme('text'), LChipTextFg);

  { 포커스가 없으면 고른 일정의 테두리를 죽인다(Windows 표준). 주의: 그대로 진하면 키보드가 지금
    어디로 가는지 알 수 없다. 지우지는 않는다 — 무엇을 골랐는지는 여전히 읽혀야 한다. }
  var LSelAlpha: Single := 1.0;
  if not Focused then
  begin
    LSelAlpha := 0.45;
  end;

  { 요일 머리글 }
  var LDayHdrTop := HeaderHeight;
  for var C := 0 to LCols - 1 do
  begin
    var LDow := ((FWeekOptions.EffectiveFirstDay - 1 + C) mod 7) + 1;
    var LX := LGrid.Left + C * LColW;

    { 머리글도 주말이면 색을 달리한다. }
    var LHdrColor := LAccessoryFg;
    if (LDow = 1) and (FWeekOptions.SundayColor <> clNone) then
    begin
      LHdrColor := FWeekOptions.SundayColor;
    end
    else
    if (LDow = 7) and (FWeekOptions.SaturdayColor <> clNone) then
    begin
      LHdrColor := FWeekOptions.SaturdayColor;
    end;

    D2D.DrawTextRect(Rect(LX, LDayHdrTop, LX + LColW, LDayHdrTop + DayHeaderHeight),
      DAY_NAMES[LDow], taCenter, LHdrColor);
  end;

  D2D.DrawHLine(0, ClientWidth, LGrid.Top, LGridLine);

  { 주의: 여러 날에 걸친 일정은 <b>주 단위로 이어진 막대</b> 하나로 그린다.
    날마다 따로 칩을 그리면 3일짜리 일정이 제목이 세 번 반복되는 별개 항목처럼 보인다.
    같은 줄(lane)에 겹치지 않도록 자리를 배정하고, 그 아래부터 하루짜리 칩을 쌓는다. }
  var LLaneUsed: TArray<Integer>;   { 열마다 스팬이 차지한 줄 수 }
  SetLength(LLaneUsed, LRows * LCols);

  for var R := 0 to LRows - 1 do
  begin
    var LWeekStart := IncDay(LStart, R * LCols);
    var LWeekEnd := IncDay(LWeekStart, LCols - 1);

    { 이 주에 걸치는 여러 날 일정만 모은다(하루짜리는 아래 칸별 루프가 그린다). }
    var LSpans := TList<TSchedulerEvent>.Create;
    try
      for var I := 0 to FEvents.Count - 1 do
      begin
        var LEvent := FEvents[I];
        if not LEvent.IsMultiDay then
        begin
          Continue;
        end;

        if (LEvent.LastDay < LWeekStart) or (DateOf(LEvent.Start) > LWeekEnd) then
        begin
          Continue;
        end;

        LSpans.Add(LEvent);
      end;

      LSpans.Sort(TComparer<TSchedulerEvent>.Construct(
        function(const A, B: TSchedulerEvent): Integer
        begin
          Result := CompareDateTime(A.Start, B.Start);
          if Result = 0 then
          begin
            { 시작이 같으면 긴 것을 위에 — 짧은 것이 아래에 얹혀야 읽기 쉽다. }
            Result := CompareDateTime(B.Finish, A.Finish);
          end;
        end));

      { 줄 배정 — 각 줄이 어느 열까지 찼는지만 기억하면 된다(좌→우 정렬 순회). }
      var LLaneEnd: TArray<Integer>;   { 줄별로 다음에 비는 열 }

      for var S := 0 to LSpans.Count - 1 do
      begin
        var LEvent := LSpans[S];

        var LFromCol := DaysBetween(LWeekStart, DateOf(LEvent.Start));
        if DateOf(LEvent.Start) < LWeekStart then
        begin
          LFromCol := 0;
        end;

        var LToCol := DaysBetween(LWeekStart, LEvent.LastDay);
        if LEvent.LastDay > LWeekEnd then
        begin
          LToCol := LCols - 1;
        end;

        if (LFromCol < 0) or (LToCol >= LCols) or (LToCol < LFromCol) then
        begin
          Continue;
        end;

        var LLane := -1;
        for var I := 0 to High(LLaneEnd) do
        begin
          if LLaneEnd[I] <= LFromCol then
          begin
            LLane := I;
            Break;
          end;
        end;

        if LLane < 0 then
        begin
          LLane := Length(LLaneEnd);
          SetLength(LLaneEnd, LLane + 1);
        end;

        LLaneEnd[LLane] := LToCol + 1;

        var LBarTop := LGrid.Top + R * LRowH + LDateH + LLane * (LChipH + 1);
        if LBarTop + LChipH > LGrid.Top + (R + 1) * LRowH then
        begin
          Continue;   { 이 줄은 칸 밖 — 그리지 않는다(칸별 "+N" 이 개수를 알린다) }
        end;

        var LBar := Rect(LGrid.Left + LFromCol * LColW + LPad, LBarTop,
          LGrid.Left + (LToCol + 1) * LColW - LPad, LBarTop + LChipH);

        var LColor := EventColorOf(LEvent);
        var LRadius := MulDiv(3, CurrentPPI, 96);

        D2D.FillRoundRect(LBar, LRadius, LColor, 0.3);
        D2D.FillRect(Rect(LBar.Left, LBar.Top, LBar.Left + MulDiv(3, CurrentPPI, 96), LBar.Bottom),
          LColor);

        if LEvent = FSelectedEvent then
        begin
          D2D.DrawRoundRectOutline(LBar, LRadius, LColor, LSelAlpha, STROKE_THIN);
        end;

        { 제목은 이 주 구간에 <b>한 번만</b> 쓴다 — 이어진 막대의 의미가 여기에 있다. }
        var LText := LEvent.Caption;
        if DateOf(LEvent.Start) < LWeekStart then
        begin
          LText := '… ' + LText;   { 지난 주에서 이어짐 }
        end;

        if not DrawNarrowEvent(LBar, LColor) then
        begin
          D2D.DrawTextRect(Rect(LBar.Left + LPad * 2, LBar.Top, LBar.Right - LPad, LBar.Bottom),
            LText, taLeftJustify, LChipTextFg);
        end;

        PushHit(LBar, LEvent);

        for var C := LFromCol to LToCol do
        begin
          LLaneUsed[R * LCols + C] := LLane + 1;
        end;
      end;
    finally
      LSpans.Free;
    end;
  end;

  for var R := 0 to LRows - 1 do
  begin
    for var C := 0 to LCols - 1 do
    begin
      var LDate := IncDay(LStart, R * LCols + C);
      var LCell := Rect(LGrid.Left + C * LColW, LGrid.Top + R * LRowH,
        LGrid.Left + (C + 1) * LColW, LGrid.Top + (R + 1) * LRowH);

      { 주말·공휴일 색을 먼저 잡고, 이번 달이 아니면 아래에서 옅은 색으로 덮는다 —
        "이 달이 아니다"가 "주말이다"보다 먼저 읽혀야 한다. }
      var LTextColor := FWeekOptions.TextColorFor(LDate, LItemFg);

      if (FWeekOptions.WeekendBackColor <> clNone) and FWeekOptions.IsWeekend(LDate) and
         (MonthOf(LDate) = LThisMonth) then
      begin
        D2D.FillRect(LCell, FWeekOptions.WeekendBackColor);
      end;

      if MonthOf(LDate) <> LThisMonth then
      begin
        LTextColor := LItemDisabledFg;
        D2D.FillRect(LCell, LItemDisabledBg, 0.5);
      end;

      if LDate = Date then
      begin
        D2D.FillRect(LCell, LTodayBg, 0.10);
      end;

      D2D.DrawRect(LCell, LCellBorder, 0.4);

      { 키보드 커서 — 화살표가 옮기는 것은 <b>날짜</b>(FViewDate)다. 그 칸을 점선으로 두른다.
        주의: Focused 일 때만 — 포커스가 없는데 점선이 남으면 되레 헷갈린다. }
      if Focused and (LDate = DateOf(FViewDate)) then
      begin
        D2D.DrawFocusRect(Rect(LCell.Left + 1, LCell.Top + 1, LCell.Right - 1, LCell.Bottom - 1),
          LItemFg, 0.55);
      end;

      D2D.DrawTextRect(Rect(LCell.Left + LPad, LCell.Top, LCell.Right - LPad, LCell.Top + LDateH),
        IntToStr(DayOf(LDate)), taRightJustify, LTextColor);

      { 음력은 날짜 숫자 <b>왼쪽</b>에 작게. 오른쪽은 양력 자리라 겹친다. }
      if FShowLunar and IsLunarConvertible(LDate) then
      begin
        var LLunar := SolarToLunar(LDate);
        var LLunarText := IntToStr(LLunar.Day);
        var LLunarColor := LAccessoryFg;

        if LLunar.Day = 1 then
        begin
          LLunarText := IfThen(LLunar.IsLeapMonth, '윤', '') + IntToStr(LLunar.Month) + '월';
          LLunarColor := LLunarAccent;
        end;

        D2D.SetFont(Font.Name, Font.Size - 2);
        D2D.DrawTextRect(Rect(LCell.Left + LPad, LCell.Top,
          LCell.Left + LCell.Width div 2, LCell.Top + LDateH),
          LLunarText, taLeftJustify, LLunarColor);
        D2D.SetFont(Font.Name, Font.Size);
      end;

      { 칸에 들어갈 수 있는 막대 수를 먼저 센다 — 넘치면 마지막 줄을 "+N" 으로 쓴다. }
      var LAvail := LCell.Height - LDateH - LPad;
      var LMaxChips := LAvail div (LChipH + 1);
      if LMaxChips < 0 then
      begin
        LMaxChips := 0;
      end;

      { 스팬 막대가 이미 쓴 줄 수만큼 아래에서 시작한다 — 겹쳐 쓰면 둘 다 안 읽힌다. }
      var LUsed := LLaneUsed[R * LCols + C];
      var LY := LCell.Top + LDateH + LUsed * (LChipH + 1);
      LMaxChips := LMaxChips - LUsed;
      if LMaxChips < 0 then
      begin
        LMaxChips := 0;
      end;

      { 여러 날 일정은 위에서 이어진 막대로 이미 그렸다 — 여기서는 하루짜리만. }
      var LAll := EventsOn(LDate, False, False);
      var LDayEvents: TArray<TSchedulerEvent> := nil;
      for var I := 0 to High(LAll) do
      begin
        if not LAll[I].IsMultiDay then
        begin
          LDayEvents := LDayEvents + [LAll[I]];
        end;
      end;

      for var I := 0 to High(LDayEvents) do
      begin
        { 남은 칸이 1이고 아직 더 남았으면 그 자리에 "+N" 을 쓴다. }
        if (I >= LMaxChips) or ((I = LMaxChips - 1) and (Length(LDayEvents) > LMaxChips)) then
        begin
          if LMaxChips > 0 then
          begin
            D2D.DrawTextRect(Rect(LCell.Left + LPad, LY, LCell.Right - LPad, LY + LChipH),
              Format('+%d', [Length(LDayEvents) - I]), taLeftJustify, LAccessoryFg);
          end;

          Break;
        end;

        var LEvent := LDayEvents[I];
        var LChip := Rect(LCell.Left + LPad, LY, LCell.Right - LPad, LY + LChipH);
        var LColor := EventColorOf(LEvent);
        var LRadius := MulDiv(3, CurrentPPI, 96);

        D2D.FillRoundRect(LChip, LRadius, LColor, 0.22);

        { 왼쪽 색 막대 — 옅은 채움만으로는 색 구분이 약하다. }
        D2D.FillRect(Rect(LChip.Left, LChip.Top, LChip.Left + MulDiv(3, CurrentPPI, 96), LChip.Bottom),
          LColor);

        if LEvent = FSelectedEvent then
        begin
          D2D.DrawRoundRectOutline(LChip, LRadius, LColor, LSelAlpha, STROKE_THIN);
        end;

        var LText := LEvent.Caption;
        if not LEvent.AllDay then
        begin
          LText := FormatDateTime('hh:nn', LEvent.Start) + ' ' + LText;
        end;

        if not DrawNarrowEvent(LChip, LColor) then
        begin
          D2D.DrawTextRect(Rect(LChip.Left + LPad * 2, LChip.Top, LChip.Right - LPad, LChip.Bottom),
            LText, taLeftJustify, LChipTextFg);
        end;

        PushHit(LChip, LEvent);
        Inc(LY, LChipH + 1);
      end;
    end;
  end;
end;

procedure TScheduler.PaintTimeGrid;
begin
  { 열은 날짜일 수도 사람일 수도 있다 - 어느 쪽인지는 TimeColumn* 세 함수만 안다. }
  var LCols := TimeColumnCount;
  var LTimeW := MulDiv(SCH_TIME_W, CurrentPPI, 96);
  var LPad := MulDiv(SCH_PAD, CurrentPPI, 96);
  var LAllDayH := MulDiv(SCH_ALLDAY_H, CurrentPPI, 96);

  { 이 뷰 안에서 반복 사용할 오버레이 — PaintMonth 와 같은 part 를 공유(같은 컨트롤의 다른 뷰) }
  var LAccessoryFg: TColor;
  var LTodayFg: TColor;
  var LGridLine: TColor;
  var LItemFg: TColor;
  ResolveStyleColor(ResolvedPartStyle('accessory', ssNormal).Fg, Theme('text.secondary'), LAccessoryFg);
  ResolveStyleColor(ResolvedPartStyle('accessory', ssChecked).Fg, Theme('accent'), LTodayFg);
  ResolveStyleColor(ResolvedPartStyle('separator', ssNormal).BorderColor, Theme('border'), LGridLine);
  ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Fg, Theme('text'), LItemFg);

  { 포커스가 없으면 고른 일정의 테두리를 죽인다(Windows 표준). 주의: 그대로 진하면 키보드가 지금
    어디로 가는지 알 수 없다. 지우지는 않는다 — 무엇을 골랐는지는 여전히 읽혀야 한다. }
  var LSelAlpha: Single := 1.0;
  if not Focused then
  begin
    LSelAlpha := 0.45;
  end;

  { 하루종일 띠의 높이는 그 주에서 가장 많은 날 기준으로 잡는다 — 날마다 다르면 칸이 어긋난다. }
  var LMaxAllDay := 0;
  for var C := 0 to LCols - 1 do
  begin
    var LCount := Length(TimeColumnEvents(C, True, False));
    if LCount > LMaxAllDay then
    begin
      LMaxAllDay := LCount;
    end;
  end;

  var LStripH := LMaxAllDay * (LAllDayH + 1);
  var LGridTop := HeaderHeight + DayHeaderHeight + LStripH;
  var LColW := (ClientWidth - LTimeW) div LCols;

  if LColW <= 0 then
  begin
    Exit;
  end;

  { 요일 + 날짜 머리글 }
  var LDayHdrTop := HeaderHeight;
  for var C := 0 to LCols - 1 do
  begin
    var LDate := TimeColumnDate(C);
    var LX := LTimeW + C * LColW;

    var LColor := LAccessoryFg;
    if (LDate = Date) and not IsResourceView then
    begin
      LColor := LTodayFg;
    end;

    D2D.DrawTextRect(Rect(LX, LDayHdrTop, LX + LColW, LDayHdrTop + DayHeaderHeight),
      TimeColumnCaption(C), taCenter, LColor);
  end;

  { 하루종일 띠 }
  for var C := 0 to LCols - 1 do
  begin
    var LX := LTimeW + C * LColW;
    var LAllDay := TimeColumnEvents(C, True, False);

    for var I := 0 to High(LAllDay) do
    begin
      var LEvent := LAllDay[I];
      var LR := Rect(LX + 1, HeaderHeight + DayHeaderHeight + I * (LAllDayH + 1),
        LX + LColW - 1, HeaderHeight + DayHeaderHeight + I * (LAllDayH + 1) + LAllDayH);
      var LColor := EventColorOf(LEvent);

      D2D.FillRoundRect(LR, MulDiv(3, CurrentPPI, 96), LColor, 0.28);
      D2D.DrawTextRect(Rect(LR.Left + LPad, LR.Top, LR.Right - LPad, LR.Bottom),
        LEvent.Caption, taLeftJustify, LItemFg);

      PushHit(LR, LEvent);
    end;
  end;

  if LStripH > 0 then
  begin
    D2D.DrawHLine(0, ClientWidth, LGridTop - 1, LGridLine);
  end;

  { 시간 격자 }
  { 시간축 범위는 HourRange 가 정한다 — 24시간제면 StartHour/EndHour 를 건너뛴다. }
  var LFromHour := EffectiveStartHour;
  var LHours := EffectiveEndHour - LFromHour;
  if LHours <= 0 then
  begin
    Exit;
  end;

  var LGridH := ClientHeight - LGridTop;
  var LHourH := LGridH div LHours;
  if LHourH <= 0 then
  begin
    Exit;
  end;

  { 주의: 한 칸이 글자 높이보다 낮으면 시각을 건너뛰며 적는다 — 24시간을 좁은 높이에 담으면
    라벨이 서로 겹쳐 뭉개진다. 격자선은 그대로 다 긋는다(칸 수는 알아볼 수 있어야 한다). }
  var LLabelStep := 1;
  var LLabelH := Round(D2D.TextHeight('00:00') * 1.2);
  while (LLabelStep < LHours) and (LHourH * LLabelStep < LLabelH) do
  begin
    Inc(LLabelStep);
  end;

  for var H := 0 to LHours do
  begin
    var LY := LGridTop + H * LHourH;
    D2D.DrawHLine(LTimeW, ClientWidth, LY, LGridLine, 0.5);

    if (H < LHours) and (H mod LLabelStep = 0) then
    begin
      D2D.DrawTextRect(Rect(0, LY, LTimeW - LPad, LY + LHourH),
        Format('%.2d:00', [LFromHour + H]), taRightJustify, LAccessoryFg, 0.9, 0, False);
    end;
  end;

  for var C := 0 to LCols do
  begin
    var LX := LTimeW + C * LColW;
    D2D.DrawVLine(LX, LGridTop, ClientHeight, LGridLine, 0.5);
  end;

  { 시간 일정 — 하루씩 겹침을 풀어 나란히 놓는다. }
  for var C := 0 to LCols - 1 do
  begin
    var LDate := TimeColumnDate(C);
    var LX := LTimeW + C * LColW;
    var LTimed := TimeColumnEvents(C, False, True);

    if Length(LTimed) = 0 then
    begin
      Continue;
    end;

    { 겹침 배치 — 시작 시각 순으로 훑으며 "이미 끝난 열"을 재사용한다.
      주의: 열 수를 미리 알 수 없어 두 번 훑는다. 먼저 각 일정의 열과 그 무리의 열 수를 정하고,
        그 다음에 그린다. 한 번에 그리면 무리의 마지막 일정을 만나기 전까지 폭을 모른다. }
    var LColOf: TArray<Integer>;
    var LGroupOf: TArray<Integer>;
    var LGroupCols: TArray<Integer>;
    SetLength(LColOf, Length(LTimed));
    SetLength(LGroupOf, Length(LTimed));

    var LColEnd: TArray<TDateTime>;   // 열별 현재 끝 시각
    var LGroup := 0;
    var LGroupStartIdx := 0;

    for var I := 0 to High(LTimed) do
    begin
      { 앞선 모든 일정이 끝났으면 새 무리를 시작한다. }
      var LOverlaps := False;
      for var J := LGroupStartIdx to I - 1 do
      begin
        if CompareDateTime(LTimed[J].Finish, LTimed[I].Start) > 0 then
        begin
          LOverlaps := True;
          Break;
        end;
      end;

      if (I > 0) and not LOverlaps then
      begin
        SetLength(LGroupCols, LGroup + 1);
        LGroupCols[LGroup] := Length(LColEnd);
        Inc(LGroup);
        LGroupStartIdx := I;
        SetLength(LColEnd, 0);
      end;

      { 비어 있는(이미 끝난) 열을 찾는다. 없으면 열을 하나 늘린다. }
      var LSlot := -1;
      for var K := 0 to High(LColEnd) do
      begin
        if CompareDateTime(LColEnd[K], LTimed[I].Start) <= 0 then
        begin
          LSlot := K;
          Break;
        end;
      end;

      if LSlot < 0 then
      begin
        LSlot := Length(LColEnd);
        SetLength(LColEnd, LSlot + 1);
      end;

      LColEnd[LSlot] := LTimed[I].Finish;
      LColOf[I] := LSlot;
      LGroupOf[I] := LGroup;
    end;

    SetLength(LGroupCols, LGroup + 1);
    LGroupCols[LGroup] := Length(LColEnd);

    for var I := 0 to High(LTimed) do
    begin
      var LEvent := LTimed[I];

      { 이 날짜 안으로 잘라 낸다 — 여러 날에 걸친 일정은 날마다 그 날 몫만 그린다. }
      var LDayStart := LDate + EffectiveStartHour / 24;
      var LDayEnd := LDate + EffectiveEndHour / 24;

      var LFrom := System.Math.Max(Double(LEvent.Start), Double(LDayStart));
      var LTo := System.Math.Min(Double(LEvent.Finish), Double(LDayEnd));

      if LTo <= LFrom then
      begin
        Continue;
      end;

      var LTop := LGridTop + Round((LFrom - LDayStart) * 24 * LHourH);
      var LBottom := LGridTop + Round((LTo - LDayStart) * 24 * LHourH);

      { 아주 짧은 일정도 제목이 보이도록 최소 높이를 준다. }
      if LBottom - LTop < LHourH div 3 then
      begin
        LBottom := LTop + LHourH div 3;
      end;

      var LCount := LGroupCols[LGroupOf[I]];
      if LCount < 1 then
      begin
        LCount := 1;
      end;

      var LSubW := (LColW - 2) div LCount;
      var LR := Rect(LX + 1 + LColOf[I] * LSubW, LTop,
        LX + 1 + (LColOf[I] + 1) * LSubW - 1, LBottom);

      var LColor := EventColorOf(LEvent);
      var LRadius := MulDiv(3, CurrentPPI, 96);

      D2D.FillRoundRect(LR, LRadius, LColor, 0.30);
      D2D.FillRect(Rect(LR.Left, LR.Top, LR.Left + MulDiv(3, CurrentPPI, 96), LR.Bottom), LColor);

      if LEvent = FSelectedEvent then
      begin
        D2D.DrawRoundRectOutline(LR, LRadius, LColor, LSelAlpha, STROKE_THICK);
      end;

      { 칸이 좁으면 글자 대신 아이콘 하나 — 내용은 힌트(시간 + 내용)가 대신한다. }
      if not DrawNarrowEvent(LR, LColor) then
      begin
        D2D.DrawTextRect(Rect(LR.Left + LPad * 2, LR.Top, LR.Right - LPad, LR.Bottom),
          Format('%s %s', [FormatDateTime('hh:nn', LEvent.Start), LEvent.Caption]),
          taLeftJustify, LItemFg, 1.0, 0, False);
      end;

      PushHit(LR, LEvent);
    end;
  end;

  { 키보드 커서 — 화살표가 옮기는 것은 <b>날짜</b>(FViewDate)다. 그 열을 점선으로 두른다.
    주의: 자원 보기에서는 열이 사람이라 날짜와 대응하지 않는다 — 그때는 가리킬 것이 없으므로
      그리지 않는다.
    주의: 일정보다 <b>나중에</b> 그린다 — 먼저 그리면 칩에 덮여 사라진다. }
  if Focused and not IsResourceView then
  begin
    for var C := 0 to LCols - 1 do
    begin
      if TimeColumnDate(C) = DateOf(FViewDate) then
      begin
        var LCurX := LTimeW + C * LColW;
        D2D.DrawFocusRect(Rect(LCurX, HeaderHeight, LCurX + LColW, ClientHeight - 1),
          LItemFg, 0.55);

        Break;
      end;
    end;
  end;
end;

function TScheduler.WantKeyDlgCode: Word;
begin
  Result := DLGC_WANTARROWS;
end;

procedure TScheduler.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  FinishEventDrag;
end;

procedure TScheduler.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  { 끌고 있는 도중 Esc — 끌기 전 값으로 되돌린다. }
  if (AKey = VK_ESCAPE) and Assigned(FDragEvent) then
  begin
    FDragEvent.Start := FDragOrigStart;
    FDragEvent.Finish := FDragOrigFinish;
    FDragEvent := nil;
    FDragMode := sdmNone;

    Invalidate;
    AKey := 0;

    Exit;
  end;

  case AKey of
    VK_PRIOR:
      begin
        PrevPeriod;
        AKey := 0;
      end;

    VK_NEXT:
      begin
        NextPeriod;
        AKey := 0;
      end;

    VK_HOME:
      begin
        GoToday;
        AKey := 0;
      end;

    VK_LEFT:
      begin
        ViewDate := IncDay(FViewDate, -1);
        AKey := 0;
      end;

    VK_RIGHT:
      begin
        ViewDate := IncDay(FViewDate, 1);
        AKey := 0;
      end;

    VK_UP:
      begin
        ViewDate := IncDay(FViewDate, -7);
        AKey := 0;
      end;

    VK_DOWN:
      begin
        ViewDate := IncDay(FViewDate, 7);
        AKey := 0;
      end;
  end;
end;

procedure TScheduler.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  { 주의: 클릭하면 포커스를 가져온다 — 안 그러면 KeyDown 이 영영 호출되지 않아
    키보드 조작이 통째로 죽는다(자동화가 잡아냈다). }
  if TabStop and CanFocus then
  begin
    SetFocus;
  end;

  var LEvent := EventAt(AX, AY);

  { 주의: 선택에는 <b>원본</b>을 담는다 — 되풀이의 발생 객체는 다시 그릴 때 해제되므로,
    그것을 들고 있으면 다음 렌더 뒤에 해제된 메모리를 가리킨다. }
  if Assigned(LEvent) then
  begin
    FSelectedEvent := LEvent.MasterEvent;
  end
  else
  begin
    FSelectedEvent := nil;
  end;

  Invalidate;

  if Assigned(LEvent) then
  begin
    { 끌기 준비 — 실제 이동은 MouseMove 에서 일어난다. 전일(AllDay) 일정은 시간축이 없어 뺀다.
      주의: 되풀이의 <b>발생</b>은 끌 수 없다 — 임시 객체라 옮겨 봐야 다음 렌더에 사라지고,
      원본을 옮기면 "이번 것만"이라는 사용자의 기대와 어긋난다(TRecurrence 설명 참조). }
    if FAllowEventDrag and not LEvent.AllDay and (LEvent.MasterEvent = LEvent) then
    begin
      FDragEvent := LEvent;
      FDragLastX := AX;
      FDragLastY := AY;
      FDragOrigStart := LEvent.Start;
      FDragOrigFinish := LEvent.Finish;

      { 잡은 자리가 가장자리면 크기 조절, 가운데면 이동. }
      for var I := FHitRects.Count - 1 downto 0 do
      begin
        if (FHitEvents[I] = LEvent) and PtInRect(FHitRects[I], Point(AX, AY)) then
        begin
          FDragMode := DragModeAt(FHitRects[I], AY);

          Break;
        end;
      end;
    end;

    if Assigned(FOnEventClick) then
    begin
      { 앱에는 <b>원본</b>을 넘긴다 — 발생 객체는 임시라 앱이 보관하면 곧 dangling 이 된다. }
      FOnEventClick(Self, LEvent.MasterEvent);
    end;

    Exit;
  end;

  { 일정이 아닌 곳 — 월 뷰에서만 날짜를 알 수 있다(주/일 뷰는 시각까지 필요해 별도 문제다). }
  if (FView <> svMonth) or not Assigned(FOnDayClick) then
  begin
    Exit;
  end;

  var LGrid := GridRect;
  if not PtInRect(LGrid, Point(AX, AY)) then
  begin
    Exit;
  end;

  var LColW := LGrid.Width div DayColumns;
  var LRowH := LGrid.Height div 6;

  if (LColW <= 0) or (LRowH <= 0) then
  begin
    Exit;
  end;

  var LCol := (AX - LGrid.Left) div LColW;
  var LRow := (AY - LGrid.Top) div LRowH;

  FOnDayClick(Self, IncDay(VisibleStart, LRow * DayColumns + LCol));
end;

procedure TScheduler.MouseMove(AShift: TShiftState; AX, AY: Integer);
const
  { 시각을 맞출 단위(분). 픽셀 그대로 두면 09:03 같은 값이 나와 쓰기 어렵다. }
  SNAP_MINUTES = 15;
begin
  inherited;

  { 일정을 끌고 있는 중 — 호버·힌트 갱신보다 먼저 처리한다. }
  if Assigned(FDragEvent) and (FDragMode <> sdmNone) then
  begin
    var LDeltaDays: Double := 0;
    var LDeltaTime: Double := 0;

    { 가로 이동 = 날짜. 열 하나가 하루다. }
    var LColW := DayColumnWidth;
    if (LColW > 0) and (FView <> svDay) then
    begin
      LDeltaDays := (AX - FDragLastX) / LColW;
    end;

    { 세로 이동 = 시각(월 뷰는 시간축이 없으므로 주(週) 단위 날짜 이동으로 본다). }
    if FView = svMonth then
    begin
      var LRowH := GridRect.Height div 6;
      if LRowH > 0 then
      begin
        LDeltaDays := LDeltaDays + ((AY - FDragLastY) / LRowH) * 7;
      end;
    end
    else
    begin
      var LHourH := HourPixelHeight;
      if LHourH > 0 then
      begin
        LDeltaTime := ((AY - FDragLastY) / LHourH) / 24;
      end;
    end;

    var LDelta := LDeltaDays + LDeltaTime;

    { 15분 단위로 맞춘다 — 남는 만큼은 기준점에 남겨 두어야 천천히 끌어도 반응한다. }
    var LSnap := SNAP_MINUTES / (24 * 60);
    var LSteps := Round(LDelta / LSnap);
    if LSteps <> 0 then
    begin
      var LApply := LSteps * LSnap;

      case FDragMode of
        sdmMove:
          begin
            FDragEvent.Start := FDragEvent.Start + LApply;
            FDragEvent.Finish := FDragEvent.Finish + LApply;
          end;

        sdmResizeStart:
          begin
            { 시작이 끝을 넘어서지 않게 — 최소 한 칸(15분)은 남긴다. }
            var LNew := FDragEvent.Start + LApply;
            if LNew < FDragEvent.Finish - LSnap then
            begin
              FDragEvent.Start := LNew;
            end;
          end;

        sdmResizeEnd:
          begin
            var LNew := FDragEvent.Finish + LApply;
            if LNew > FDragEvent.Start + LSnap then
            begin
              FDragEvent.Finish := LNew;
            end;
          end;
      end;

      FDragLastX := AX;
      FDragLastY := AY;
      Invalidate;
    end;

    Exit;
  end;

  var LHot := -1;
  for var I := FHitRects.Count - 1 downto 0 do
  begin
    if PtInRect(FHitRects[I], Point(AX, AY)) then
    begin
      LHot := I;
      Break;
    end;
  end;

  if LHot <> FHotEvent then
  begin
    FHotEvent := LHot;

    { 시간과 제목을 두 줄로 — 칸이 좁아 글자를 아예 못 그렸을 때(아이콘만 남았을 때)
      이 힌트가 유일한 확인 수단이다. 힌트는 CRLF 에서만 줄을 나눈다. }
    var LNewHint := '';
    if (LHot >= 0) and (LHot < FHitEvents.Count) then
    begin
      LNewHint := EventHintText(FHitEvents[LHot]);
    end;

    { 주의: 일정 밖으로 나가면 <b>지운다</b> — 안 지우면 빈 칸 위에서도 직전 일정의 힌트가
      남아 엉뚱한 것을 가리킨다. }
    if Hint <> LNewHint then
    begin
      Hint := LNewHint;

      { 주의: 이미 떠 있던(또는 뜨기를 기다리던) 힌트를 접는다. Hint 만 갈아 끼우면 VCL 은
        "같은 컨트롤 위에 그대로 있다"고 보아 새 문구로 다시 띄우지 않는다 — 옆 일정으로
        옮겨도 힌트가 안 나오거나 한참 뒤에야 나오던 원인이 이것이다. }
      Application.CancelHint;
    end;
  end;
end;

procedure TScheduler.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  FHotEvent := -1;

  { 컨트롤을 벗어나면 힌트도 놓는다 — 다음에 들어올 때 첫 일정에서 곧바로 뜬다. }
  if Hint <> '' then
  begin
    Hint := '';
    Application.CancelHint;
  end;
end;

function TScheduler.UIARole: TUIARole;
begin
  Result := urTable;
end;

function TScheduler.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TScheduler.UIAValue: string;
begin
  Result := PeriodCaption;
end;

function TScheduler.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue];
end;

function TScheduler.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TScheduler.UIAInvoke;
begin
  // Invoke 패턴 미지원 — 무동작.
end;

function TScheduler.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TScheduler.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TScheduler.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TScheduler.UIASetValue(const AValue: string);
begin
  // 읽기 전용 — 무동작.
end;

function TScheduler.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  Result := nil;
  if FHitRects.Count = 0 then
  begin
    Exit;
  end;

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FHitRects.Count - 1 do
    begin
      var LEvent := FHitEvents[I];
      var LR := FHitRects[I];
      var LTopLeft := ClientToScreen(LR.TopLeft);
      var LBotRight := ClientToScreen(LR.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urListItem;
      LElement.Name := LEvent.Caption;
      { 주의: UIA 값은 자동화가 읽는 <b>기계 판독용</b> 문자열이다. 기본 FormatSettings 를 쓰면
        TimeSeparator 가 로케일을 따라가 어떤 지역에서는 '20.30' 이 된다. }
      LElement.Value := FormatDateTime('yyyy-mm-dd hh:nn', LEvent.Start, TFormatSettings.Invariant);
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upInvoke, upSelectionItem];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := (LEvent = FSelectedEvent);
      LElement.Enabled := Enabled;
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TScheduler.UIAElementInvoke(const AId: Integer);
begin
  if (AId < 0) or (AId >= FHitEvents.Count) then
  begin
    Exit;
  end;

  // 되풀이 일정의 회차는 다음 그리기에서 해제되는 임시 객체다 — 원본을 담는다(마우스 경로와 같다).
  FSelectedEvent := FHitEvents[AId].MasterEvent;
  Invalidate;

  if Assigned(FOnEventClick) then
  begin
    FOnEventClick(Self, FSelectedEvent);
  end;
end;

procedure TScheduler.UIAElementSelect(const AId: Integer);
begin
  if (AId < 0) or (AId >= FHitEvents.Count) then
  begin
    Exit;
  end;

  FSelectedEvent := FHitEvents[AId].MasterEvent;
  Invalidate;
end;

procedure TScheduler.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TScheduler.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TScheduler.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TScheduler.UIAElementToggle(const AId: Integer);
begin
  // 토글 개념 없음(no-op).
end;

function TScheduler.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TScheduler.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TScheduler.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TScheduler.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

{$REGION 'TScheduler (INavigateTarget)'}
function TScheduler.CanNavigate(ACommand: TNavigateCommand): Boolean;
begin
  Result := ACommand in [nvPrior, nvNext, nvToday];
end;

procedure TScheduler.ExecuteNavigate(ACommand: TNavigateCommand);
begin
  case ACommand of
    nvPrior:
      PrevPeriod;
    nvNext:
      NextPeriod;
    nvToday:
      GoToday;
  end;
end;
{$ENDREGION}

end.
