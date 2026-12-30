/// <summary>
///   Themed month calendar selection control based on Direct2D.
///   An own implementation replacing the VCL TMonthCalendar wrapper.
/// </summary>
unit Vcl.MonthCalendar;

interface

{$REGION 'uses'}
uses
  Vcl.ActionTargets,
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.DateUtils,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.PropertyTypes,     { TProperty: Lunar group properties }
  Vcl.Controls,
  Vcl.CalendarOptions,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

const
  /// <summary>
  ///   Height of the bottom "today" strip (96DPI logical px). The side showing the calendar as a drop-down adds it when
  ///   sizing the popup (see <see cref="TMonthCalendar.ShowToday"/>).
  /// </summary>
  CAL_TODAY_H_96 = 26;

type
  /// <summary>Where in the date cell to put the lunar notation.</summary>
  TLunarPosition = (
    /// Below the solar date (default).
    lpBottom,
    /// Above the solar date.
    lpTop,
    /// Right of the solar date.
    lpRight
  );

  /// <summary>
  ///   Calendar view kind.
  /// </summary>
  TCalendarView = (
    cvMonth,
    cvYear,
    cvDecade
  );

  /// <summary>
  ///   One <c>dot mark</c> drawn at the top right of a date cell. Indicates that the day has a schedule or record.
  /// </summary>
  /// <remarks>
  ///   The calendar does not know <c>what</c> the mark is: it only receives the color and hint and draws.
  ///   Interpreting schedule content and counts is up to the app (the component offers only a general API).
  /// </remarks>
  TCalendarMark = class(TCollectionItem)
  private
    FColor: TColor;
    FDate: TDate;
    FHint: string;
    procedure SetColor(AValue: TColor);
    procedure SetDate(AValue: TDate);
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Dot color. With <c>clNone</c> (default), the accent color is used.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>Date to mark.</summary>
    property Date: TDate read FDate write SetDate;
    /// <summary>Free string for tooltips etc. (the calendar does not interpret it).</summary>
    property Hint: string read FHint write FHint;
  end;

  /// <summary>Collection of date marks. Several on the same day are drawn side by side.</summary>
  TCalendarMarks = class(TControlOwnedCollection)
  private
    FOnChange: TNotifyEvent;
    function  GetItem(AIndex: Integer): TCalendarMark;
    procedure SetItem(AIndex: Integer; AValue: TCalendarMark);
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>Adds one mark.</summary>
    function  Add: TCalendarMark; overload;
    /// <summary>Adds a mark, specifying date, color and hint (for assembling in code).</summary>
    /// <param name="ADate">Date to mark.</param>
    /// <param name="AColor">Mark color. With <c>clNone</c> (default), follows the theme.</param>
    /// <param name="AHint">Tooltip text for that date.</param>
    /// <returns>The added mark.</returns>
    function  Add(const ADate: TDate; AColor: TColor = clNone;
      const AHint: string = ''): TCalendarMark; overload;
    /// <summary>List of dot colors of that date (an empty array if none).</summary>
    function  ColorsOn(const ADate: TDate): TArray<TColor>;
    /// <summary>Accesses a date mark by index.</summary>
    property Items[AIndex: Integer]: TCalendarMark read GetItem write SetItem; default;
    /// <summary>Fires when the mark list changes. The channel by which the calendar redraws.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  /// <summary>
  ///   Event letting the app decide the <c>subtitle</c> (small text) of a date cell.
  /// </summary>
  /// <param name="ADate">Date of the cell</param>
  /// <param name="AText">Default is the lunar notation. Changing it draws that string (nothing if empty)</param>
  /// <param name="AColor">Text color. Left as is, the lunar color is used</param>
  /// <remarks>The place for <c>descriptions that differ per date</c>, such as solar terms ("소서", "초복"), anniversaries
  /// and holiday names.</remarks>
  TCalendarSubTextEvent = procedure(ASender: TObject; const ADate: TDate;
    var AText: string; var AColor: TColor) of object;

  /// <summary>Event where the app supplies the string for the info panel and status line.</summary>
  /// <param name="ADate">Currently selected date</param>
  /// <param name="AText">Default string. May be changed or appended to</param>
  TCalendarInfoEvent = procedure(ASender: TObject; const ADate: TDate;
    var AText: string) of object;

  /// <summary>
  ///   Group property bundling the placement, font and color of the lunar notation.
  /// </summary>
  /// <remarks>
  ///   Warning: <c>whether to show it is not here</c>: <c>ShowLunar</c>/<c>ShowLunarMonthOnFirst</c> are kept in the
  ///   <c>Show*</c> family (unrelated on/off switches are not grouped just by prefix). This group holds only <c>how to
  ///   draw</c>.
  /// </remarks>
  TCalendarLunar = class(TProperty)
  strict private
    FAccentColor: TColor;
    FColor: TColor;
    FFontDelta: Integer;
    FPosition: TLunarPosition;
    FSplitPercent: Integer;
    procedure SetAccentColor(const AValue: TColor);
    procedure SetColor(const AValue: TColor);
    procedure SetFontDelta(const AValue: Integer);
    procedure SetPosition(const AValue: TLunarPosition);
    procedure SetSplitPercent(const AValue: Integer);
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>
    ///   Text color of the first day of a lunar month (the day the month changes). With <c>clNone</c> (default),
    ///   follows the sheet/theme.
    /// </summary>
    property AccentColor: TColor read FAccentColor write SetAccentColor default clNone;
    /// <summary>Lunar text color. With <c>clNone</c> (default), follows the sheet/theme.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>
    ///   How many pt to reduce the lunar font size from the body (negative means smaller). Default -2.
    /// </summary>
    property FontDelta: Integer read FFontDelta write SetFontDelta default -2;
    /// <summary>Where in the cell to write the lunar date. Default <c>lpBottom</c> (below the solar date).</summary>
    property Position: TLunarPosition read FPosition write SetPosition default lpBottom;
    /// <summary>
    ///   Share (%) the solar date takes when splitting top/bottom. Default 60. Clamped to 10~90.
    ///   With <c>Position = lpRight</c> it is the left/right ratio.
    /// </summary>
    property SplitPercent: Integer read FSplitPercent write SetSplitPercent default 60;
  end;

  /// <summary>How many dates can be selected.</summary>
  /// <remarks>
  ///   Warning: <c>Date</c> is in every mode <c>the day last touched</c> (the reference point of keyboard movement).
  ///   In multiple selection modes, read "what is selected" from <see cref="TMonthCalendar.SelectedDates"/>: treating
  ///   the two as the same leads to selecting a range and then reading only <c>Date</c>.
  /// </remarks>
  TCalendarSelectMode = (
    /// <summary>Selects only one (default, existing behavior).</summary>
    csmSingle,
    /// <summary>Selects several. Ctrl+click adds and removes one by one, and Shift+click is a range.</summary>
    csmMulti,
    /// <summary>Selects only a contiguous range. The clicked day is the anchor, and the range runs to the
/// Shift+click.</summary>
    csmRange
  );

  /// <summary>
  ///   Calendar. Shows one month as a grid and lets a date be picked. Specific dates can be marked.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TMonthCalendar = class(TCustomControl, IAccessibleControl, INavigateTarget)
  private
    FDate: TDate;
    { Whether someone assigned the date: otherwise it is the "today" the constructor put in, not written to the form file. }
    FDateAssigned: Boolean;
    FNoDate: Boolean;   // No day selected: no highlight is drawn
    /// <summary>Selected dates (normalized date values, kept sorted). Empty in single mode.</summary>
    FSelected: TList<TDate>;
    /// <summary>Anchor date of range selection: Shift+click and Shift+arrow keys measure from here.</summary>
    FSelAnchor: TDate;
    FExtendsByKeys: Boolean;
    FSelectMode: TCalendarSelectMode;
    /// <summary>Whether a range is being dragged with the mouse held.</summary>
    FRangeDragging: Boolean;
    FOnSelectionChange: TNotifyEvent;
    FMaxDate: TDate;
    FMinDate: TDate;
    FPageDate: TDate;
    FShowLunar: Boolean;
    FLunar: TCalendarLunar;
    FShowLunarMonthOnFirst: Boolean;
    FHolidayBackColor: TColor;
    FHolidayBadge: string;
    FMarks: TCalendarMarks;
    FMarkSize: Integer;
    FShowHolidayNames: Boolean;
    FShowInfoPanel: Boolean;
    FShowMarks: Boolean;
    FShowStatusBar: Boolean;
    FShowToday: Boolean;
    FTodayHot: Boolean;
    { For hover display only: all places that preview "what happens if pressed". }
    FHotDay: TDate;        // Date cell under the mouse (0=none, month view)
    FHotCell12: Integer;   // One of the 12 cells under the mouse (-1=none, year/decade view)
    FHotHeader: Integer;   // Header spot under the mouse (-1=none, 0=◀ 1=title 2=▶)
    FCalColors: TMonthCalColors;
    FWeekOptions: TCalendarWeekOptions;
    FToday: TDate;
    FView: TCalendarView;
    { Previous value for the UIA value change notification: the baseline for not sending the same value again. }
    FUIAValueLast: string;

    FOnDateChange: TNotifyEvent;
    FOnDateSelect: TNotifyEvent;
    FOnGetDaySubText: TCalendarSubTextEvent;
    FOnGetInfoText: TCalendarInfoEvent;
    FOnGetStatusText: TCalendarInfoEvent;

    function  GetHasDate: Boolean;
    function  GridStartDate: TDate;
    function  IsInRange(ADate: TDate): Boolean;
    procedure SetDate(AValue: TDate);
    function  IsDateStored: Boolean;
    function  IsMarksStored: Boolean;
    procedure SetSelectMode(AValue: TCalendarSelectMode);
    function  GetSelectedCount: Integer;
    /// <summary>Reports that the selection changed (notified after sorting).</summary>
    procedure DoSelectionChange;
    /// <summary>Follows the selection after an arrow key move (with Shift, extends the range).</summary>
    procedure NavSelect(AShift: TShiftState);
    procedure SetShowLunar(AValue: Boolean);
    procedure LunarChanged(ASender: TObject);
    procedure SetLunar(const AValue: TCalendarLunar);
    procedure SetShowLunarMonthOnFirst(AValue: Boolean);
    procedure SetShowToday(AValue: Boolean);
    procedure SetHolidayBackColor(AValue: TColor);
    procedure SetHolidayBadge(const AValue: string);
    procedure SetMarks(AValue: TCalendarMarks);
    procedure SetMarkSize(AValue: Integer);
    procedure SetShowHolidayNames(AValue: Boolean);
    procedure SetShowInfoPanel(AValue: Boolean);
    procedure SetShowMarks(AValue: Boolean);
    procedure SetShowStatusBar(AValue: Boolean);
    procedure MarksChanged(ASender: TObject);
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
    /// <summary>Re-determines the hover target (header, date cell, 12 cells) from the cursor position.</summary>
    procedure UpdateHotSpots(AX, AY: Integer);
    /// <summary>Turns off all hover display.</summary>
    procedure ClearHotSpots;
    procedure SetCalColors(AValue: TMonthCalColors);
    procedure CalColorsChanged(ASender: TObject);
    procedure SetWeekOptions(AValue: TCalendarWeekOptions);
    procedure WeekOptionsChanged(ASender: TObject);
    procedure SetMaxDate(AValue: TDate);
    procedure SetMinDate(AValue: TDate);
    procedure WMGetDlgCode(var AMessage: TMessage); message WM_GETDLGCODE;
    procedure CMDialogKey(var AMessage: TCMDialogKey); message CM_DIALOGKEY;
  protected
    /// <summary>Returns the header area (title, previous/next buttons) rectangle.</summary>
    function  HeaderRect: TRect;
    /// <summary>Returns the rectangle of the whole date grid area below the header.</summary>
    function  GridRect: TRect;
    /// <summary>Rectangle of the bottom "today" strip. An empty rectangle if <see cref="ShowToday"/>=False.</summary>
    function  TodayRect: TRect;
    /// <summary>Top info panel area (an empty rectangle if hidden).</summary>
    function  InfoPanelRect: TRect;
    /// <summary>Bottom status line area (an empty rectangle if hidden).</summary>
    function  StatusBarRect: TRect;
    /// <summary>Default text for the info panel (weekday, day, year and month, day of year/week number).</summary>
    function  InfoCaption: string;
    /// <summary>Text for the status line (empty string by default: the app fills it through an event).</summary>
    function  StatusCaption: string;
    /// <summary>Gets the subtitle of that cell (default = lunar notation). The event has the final say.</summary>
    function  DaySubText(const ADate: TDate; var AColor: TColor): string;
    /// <summary>Renders the top info panel.</summary>
    procedure PaintInfoPanel(AD2D: TD2DCanvas);
    /// <summary>Renders the bottom status line.</summary>
    procedure PaintStatusBar(AD2D: TD2DCanvas);
    /// <summary>Draws dot marks at the top right of a date cell.</summary>
    procedure PaintDayMarks(AD2D: TD2DCanvas; const ACell: TRect; const ADate: TDate);
    /// <summary>Text for the "today" strip (of the form <c>'오늘: yyyy-mm-dd'</c>).</summary>
    function  TodayCaption: string;
    /// <summary>Renders the "today" strip (separator + text, background highlight on hover).</summary>
    /// <param name="AD2D">D2D canvas to render on.</param>
    procedure PaintToday(AD2D: TD2DCanvas);
    /// <summary>
    ///   Returns the rectangle of a month view day cell (below the weekday header row).
    /// </summary>
    /// <param name="ARow">Row index (0..5, 0=first week).</param>
    /// <param name="ACol">Column index (0..6, 0=Sunday).</param>
    function  CellRectAt(ARow, ACol: Integer): TRect;
    /// <summary>
    ///   Returns the rectangle of a cell of the 4 rows × 3 columns of the year/decade view.
    /// </summary>
    /// <param name="AIdx">Cell index (0..11, 0=row 1 column 1).</param>
    function  Cell12RectAt(AIdx: Integer): TRect;
    /// <summary>
    ///   Returns the hit test result of the header area.
    /// </summary>
    /// <param name="AX">Click X coordinate (control client).</param>
    /// <param name="AY">Click Y coordinate (control client).</param>
    /// <returns>-1=outside the area, 0=previous button, 1=title, 2=next button.</returns>
    function  HitTestHeader(AX, AY: Integer): Integer;
    /// <summary>
    ///   Returns the hit test result of the 4×3 cells of the year/decade view.
    /// </summary>
    /// <param name="AX">Click X coordinate.</param>
    /// <param name="AY">Click Y coordinate.</param>
    /// <returns>Cell index (0..11). -1 if outside the grid area.</returns>
    function  HitTestCell12(AX, AY: Integer): Integer;
    /// <summary>Raises the date change event.</summary>
    procedure DoDateChange; virtual;
    /// <summary>Raises the date selection event.</summary>
    procedure DoDateSelect; virtual;
    /// <summary>Draws the background of the header spot under the mouse (◀, title, ▶). Shared by the three
/// views.</summary>
    /// <param name="AD2D">D2D canvas to render on.</param>
    procedure PaintHeaderHot(AD2D: TD2DCanvas);
    /// <summary>Renders the month view (header, weekday header, 6 weeks of day cells).</summary>
    /// <param name="AD2D">D2D canvas to render on.</param>
    procedure PaintMonth(AD2D: TD2DCanvas);
    /// <summary>Renders the year view (header, 12 months in 4×3 cells).</summary>
    /// <param name="AD2D">D2D canvas to render on.</param>
    procedure PaintYear(AD2D: TD2DCanvas);
    /// <summary>Renders the decade view (header, 12 years in 4×3 cells).</summary>
    /// <param name="AD2D">D2D canvas to render on.</param>
    procedure PaintDecade(AD2D: TD2DCanvas);
    // IAccessibleControl: exposes a UIA calendar (role + selected date value). A day cell Grid is deferred to a later task.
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
    function  UsesStyleFont: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>
    ///   Handles keyboard input. Supports date navigation per view and drill up/down.
    /// </summary>
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { Wheel: moves the visible month in month view (same as the Windows calendar) }
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure DoExit; override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Moves to today's date and selects it.</summary>
    procedure GotoToday;
    /// <summary>Whether a navigation command can be done (INavigateTarget).</summary>
    function  CanNavigate(ACommand: TNavigateCommand): Boolean;
    /// <summary>Performs a navigation command (INavigateTarget).</summary>
    procedure ExecuteNavigate(ACommand: TNavigateCommand);

    /// <summary>Whether that date is selected.</summary>
    /// <remarks>In single mode, True only for the same day as <c>Date</c>.</remarks>
    function  IsDateSelected(ADate: TDate): Boolean;
    /// <summary>Selects or deselects one date (meaningful only in multiple selection modes).</summary>
    /// <param name="ADate">Target date.</param>
    /// <param name="ASelected">True selects, False deselects.</param>
    procedure SelectDate(ADate: TDate; ASelected: Boolean = True);
    /// <summary>Selects between two dates (both ends included). The existing selection is cleared.</summary>
    /// <remarks>Order does not matter: giving the larger date first makes the same range.</remarks>
    procedure SelectRange(AFrom, ATo: TDate);
    /// <summary>Level visible now (one month, the months of a year, the years of a decade).</summary>
    property View: TCalendarView read FView;
    /// <summary>
    ///   Takes the current day (<c>Date</c>) as the first day of a range. From here <c>ExtendsByKeys</c> is on, so
    ///   moving without Shift extends the range.
    /// </summary>
    procedure StartRange;
    /// <summary>Moving with arrow keys extends the range as if Shift were held. False until pressed or
/// <see cref="StartRange"/>.</summary>
    property ExtendsByKeys: Boolean read FExtendsByKeys write FExtendsByKeys;
    /// <summary>Clears the whole selection.</summary>
    procedure ClearSelection;
    /// <summary>Leaves no day selected (no event). The month being viewed is unchanged. Picking a day ends it.</summary>
    procedure ClearDate;
    /// <summary>Whether a day is selected. While False, <c>Date</c> keeps returning the last value.</summary>
    property HasDate: Boolean read GetHasDate;
    /// <summary>Returns the selected dates in <c>ascending order</c>.</summary>
    /// <remarks>
    ///   Warning: in single mode it returns the one <c>Date</c>, so that reading code is the same after changing
    ///   modes.
    /// </remarks>
    function  SelectedDates: TArray<TDate>;
    /// <summary>
    ///   Returns the date at click coordinates (AX, AY).
    ///   Returns 0 (miss) outside the grid or on the weekday header row.
    /// </summary>
    /// <param name="AX">Click X coordinate (control client).</param>
    /// <param name="AY">Click Y coordinate (control client).</param>
    /// <returns>Date. 0 means outside date cells.</returns>
    function  HitTestDay(AX, AY: Integer): TDate;
  published
    /// <summary>Current date (the day last touched). If several are selected see <see cref="SelectedDates"/>.</summary>
    /// <remarks>
    ///   The default is today at creation: if not assigned, not written to the form file. Writing it would fix the
    ///   design day into it, and every run would show that day.
    /// </remarks>
    property Date: TDate read FDate write SetDate stored IsDateStored;
    /// <summary>How many dates can be selected. Default <c>csmSingle</c>.</summary>
    /// <remarks>
    ///   <list type="bullet">
    ///     <item><c>csmMulti</c>: Ctrl+click adds and removes one by one, Shift+click is a range</item>
    ///     <item><c>csmRange</c>: the clicked day is the anchor, the range runs to Shift+click (or Shift+arrow
    ///     keys)</item>
    ///   </list>
    ///   Warning: going back to single <c>clears</c> the selection: a selection not visible on screen must not linger
    ///     and pop out later from <c>SelectedDates</c>.
    /// </remarks>
    property SelectMode: TCalendarSelectMode read FSelectMode write SetSelectMode default csmSingle;
    /// <summary>Number of selected dates. In single mode 1 (0 if there is no date).</summary>
    property SelectedCount: Integer read GetSelectedCount;
    /// <summary>Fires when the set of selected dates changes.</summary>
    /// <remarks>
    ///   Warning: differs from <c>OnDateChange</c> and <c>OnDateSelect</c>: those come when <c>Date</c> moves, and this
    ///     comes when the <c>set</c> changes.
    /// </remarks>
    property OnSelectionChange: TNotifyEvent read FOnSelectionChange write FOnSelectionChange;
    /// <summary>Minimum selectable date. 0 means no limit.</summary>
    property MinDate: TDate read FMinDate write SetMinDate;
    /// <summary>Maximum selectable date. 0 means no limit.</summary>
    property MaxDate: TDate read FMaxDate write SetMaxDate;
    /// <summary>
    ///   Whether to also show the <c>lunar date</c> small in date cells (default False).
    ///   On lunar day 1 the month is written like <c>'8월'</c>, otherwise only the day like <c>'15'</c>: writing
    ///   <c>'8.15'</c> in every cell would give two sets of numbers, hard to read.
    /// </summary>
    /// <remarks>
    ///   Warning: dates outside the conversion range (<c>System.Lunar</c>: lunar years 1881~2050) show <c>only the
    ///   solar date</c>. Leaving it quietly empty is better than raising an exception per cell.
    /// </remarks>
    property ShowLunar: Boolean read FShowLunar write SetShowLunar default False;
    /// <summary>Group of placement, font and color of the lunar notation (whether to show it is
/// <see cref="ShowLunar"/>).</summary>
    property Lunar: TCalendarLunar read FLunar write SetLunar;
    /// <summary>
    ///   Whether to write the month like <c>'8월'</c> on the first day of a lunar month. Default True.
    ///   If False, writes only the day as on other days.
    /// </summary>
    property ShowLunarMonthOnFirst: Boolean read FShowLunarMonthOnFirst
      write SetShowLunarMonthOnFirst default True;

    /// <summary>Background color of holiday cells. With <c>clNone</c> (default), not painted.</summary>
    /// <remarks>Holidays are judged by the <c>Holidays</c> list of <see cref="WeekOptions"/>.</remarks>
    property HolidayBackColor: TColor read FHolidayBackColor write SetHolidayBackColor default clNone;

    /// <summary>Badge text at the top left of holiday cells (e.g. <c>'휴'</c>). Empty (default) means not drawn.</summary>
    property HolidayBadge: string read FHolidayBadge write SetHolidayBadge;

    /// <summary>Collection of date dot marks (marks days with schedules).</summary>
    /// <remarks>Several on the same day are drawn side by side, up to 3 visible.</remarks>
    property Marks: TCalendarMarks read FMarks write SetMarks stored IsMarksStored;

    /// <summary>Diameter of the dot mark (96DPI logical px). Default 6.</summary>
    property MarkSize: Integer read FMarkSize write SetMarkSize default 6;

    /// <summary>Whether to show the holiday name in the subtitle place. When on, that day shows the holiday name instead
/// of the lunar date.</summary>
    property ShowHolidayNames: Boolean read FShowHolidayNames write SetShowHolidayNames default False;

    /// <summary>Whether to show the top info panel (weekday, day and day of year of the selected date).</summary>
    /// <remarks>To change or append text, use <see cref="OnGetInfoText"/>.</remarks>
    property ShowInfoPanel: Boolean read FShowInfoPanel write SetShowInfoPanel default False;

    /// <summary>Whether to draw dot marks. Default True (nothing is drawn without marks).</summary>
    property ShowMarks: Boolean read FShowMarks write SetShowMarks default True;

    /// <summary>Whether to show the bottom status line. Its content is supplied by
/// <see cref="OnGetStatusText"/>.</summary>
    property ShowStatusBar: Boolean read FShowStatusBar write SetShowStatusBar default False;

    /// <summary>Event letting the app decide the subtitle of date cells (solar terms, anniversaries etc.).</summary>
    property OnGetDaySubText: TCalendarSubTextEvent read FOnGetDaySubText write FOnGetDaySubText;

    /// <summary>Event to change or append to the info panel text.</summary>
    property OnGetInfoText: TCalendarInfoEvent read FOnGetInfoText write FOnGetInfoText;

    /// <summary>Event supplying the status line text.</summary>
    property OnGetStatusText: TCalendarInfoEvent read FOnGetStatusText write FOnGetStatusText;
    /// <summary>
    ///   Whether to show the <c>"오늘: yyyy-mm-dd"</c> strip at the bottom (default True).
    ///   Clicking moves to and selects today's date and raises <see cref="OnDateSelect"/>: when opened as a drop-down,
    ///   this event closes the popup and applies the value.
    /// </summary>
    /// <remarks>
    ///   Warning: the date grid shrinks by the strip height. If you set the control height yourself, add
    ///   <c>CAL_TODAY_H_96</c> (96DPI logical px) more or cells are squeezed.
    ///   The keyboard <c>T</c> key does the same (<see cref="GotoToday"/>).
    /// </remarks>
    property ShowToday: Boolean read FShowToday write SetShowToday default True;
    /// <summary>
    ///   Week start day and weekend/holiday color bundle.
    /// </summary>
    /// <remarks>
    ///   Warning: a <c>TProperty</c> sub-group property. The setter does <c>Assign</c>, so it is written in the
    ///   form file in nested notation like <c>WeekOptions.FirstDay = dowMonday</c>.
    /// </remarks>
    property WeekOptions: TCalendarWeekOptions read FWeekOptions write SetWeekOptions;
    /// <summary>Calendar colors: Delphi's name. With <c>clNone</c> (default), theme colors.</summary>
    property CalColors: TMonthCalColors read FCalColors write SetCalColors;
    property Align;
    property Anchors;
    property Font;
    property TabOrder;
    property TabStop default True;
    /// <summary>Fires when the selected date changes.</summary>
    property OnDateChange: TNotifyEvent read FOnDateChange write FOnDateChange;
    /// <summary>Fires when the user selects a date by clicking.</summary>
    property OnDateSelect: TNotifyEvent read FOnDateSelect write FOnDateSelect;
  end;

resourcestring
  SMonthCalendarInfoCaptionFormat = '%s %d일 · %d년 %d월 · %d일째, %d주째';
  SMonthCalendarYearMonthTitleFormat = '%d년 %d월';
  SMonthCalendarYearTitleFormat = '%d년';
  SMonthCalendarMonthCellFormat = '%d월';
  SMonthCalendarLunarMonthFormat = '%d월';
  SMonthCalendarLunarLeapMonthFormat = '윤%d월';
  SMonthCalendarTodaySuffix = ' · 오늘';
  SMonthCalendarWeekDaySun = '일';
  SMonthCalendarWeekDayMon = '월';
  SMonthCalendarWeekDayTue = '화';
  SMonthCalendarWeekDayWed = '수';
  SMonthCalendarWeekDayThu = '목';
  SMonthCalendarWeekDayFri = '금';
  SMonthCalendarWeekDaySat = '토';

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.StrUtils,
  System.Lang,        { SLangDef — "오늘" 스트립 문구 다국어 }
  System.Lunar,
  Vcl.UIAutomation,   { UIA_ValueValuePropertyId }
  Vcl.Style;
{$ENDREGION}

const
  // 외곽 패딩 (96DPI 논리 픽셀)
  CAL_PAD_96       = 6;
  // 헤더 높이 (96DPI 논리 픽셀)
  CAL_HEADER_H_96  = 28;
  /// 상단 정보 패널 높이(96DPI 논리 px)
  CAL_INFO_H_96    = 56;
  /// 하단 상태줄 높이(96DPI 논리 px)
  CAL_STATUS_H_96  = 22;
  // 요일 헤더 행 높이 (96DPI 논리 픽셀)
  CAL_WEEKDAY_H_96 = 20;


{$REGION 'TCalendarMark'}

constructor TCalendarMark.Create(ACollection: TCollection);
begin
  inherited;

  FColor := clNone;
  FDate := 0;
end;

procedure TCalendarMark.Assign(ASource: TPersistent);
begin
  if ASource is TCalendarMark then
  begin
    FColor := TCalendarMark(ASource).Color;
    FDate := TCalendarMark(ASource).Date;
    FHint := TCalendarMark(ASource).Hint;
    Changed(False);

    Exit;
  end;

  inherited;
end;

procedure TCalendarMark.SetColor(AValue: TColor);
begin
  if FColor = AValue then
  begin
    Exit;
  end;

  FColor := AValue;
  Changed(False);
end;

procedure TCalendarMark.SetDate(AValue: TDate);
begin
  if SameValue(FDate, AValue) then
  begin
    Exit;
  end;

  FDate := AValue;
  Changed(False);
end;

{$ENDREGION}

{$REGION 'TCalendarMarks'}

function TCalendarMarks.Add: TCalendarMark;
begin
  Result := TCalendarMark(inherited Add);
end;

function TCalendarMarks.Add(const ADate: TDate; AColor: TColor;
  const AHint: string): TCalendarMark;
begin
  Result := Add;
  Result.Date := ADate;
  Result.Color := AColor;
  Result.Hint := AHint;
end;

function TCalendarMarks.ColorsOn(const ADate: TDate): TArray<TColor>;
begin
  Result := nil;
  for var I := 0 to Count - 1 do
  begin
    if Trunc(GetItem(I).Date) = Trunc(ADate) then
    begin
      Result := Result + [GetItem(I).Color];
    end;
  end;
end;

function TCalendarMarks.GetItem(AIndex: Integer): TCalendarMark;
begin
  Result := TCalendarMark(inherited Items[AIndex]);
end;

procedure TCalendarMarks.SetItem(AIndex: Integer; AValue: TCalendarMark);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TCalendarMarks.Update(AItem: TCollectionItem);
begin
  inherited;

  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TCalendarLunar'}

constructor TCalendarLunar.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);

  FAccentColor := clNone;
  FColor := clNone;
  FFontDelta := -2;
  FPosition := lpBottom;
  FSplitPercent := 60;   { 3/5 }
end;

procedure TCalendarLunar.Assign(ASource: TPersistent);
begin
  if ASource is TCalendarLunar then
  begin
    var LSrc := TCalendarLunar(ASource);
    FAccentColor := LSrc.FAccentColor;
    FColor := LSrc.FColor;
    FFontDelta := LSrc.FFontDelta;
    FPosition := LSrc.FPosition;
    FSplitPercent := LSrc.FSplitPercent;
    Change(pcRepaint);

    Exit;
  end;

  inherited;
end;

procedure TCalendarLunar.SetAccentColor(const AValue: TColor);
begin
  if FAccentColor <> AValue then
  begin
    FAccentColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TCalendarLunar.SetColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TCalendarLunar.SetFontDelta(const AValue: Integer);
begin
  if FFontDelta <> AValue then
  begin
    FFontDelta := AValue;
    Change(pcRepaint);
  end;
end;

procedure TCalendarLunar.SetPosition(const AValue: TLunarPosition);
begin
  if FPosition <> AValue then
  begin
    FPosition := AValue;
    Change(pcRepaint);
  end;
end;

procedure TCalendarLunar.SetSplitPercent(const AValue: Integer);
begin
  var LNew := EnsureRange(AValue, 10, 90);
  if FSplitPercent <> LNew then
  begin
    FSplitPercent := LNew;
    Change(pcRepaint);
  end;
end;

{$ENDREGION}

{$REGION 'TMonthCalendar'}

constructor TMonthCalendar.Create(AOwner: TComponent);
begin
  inherited;
  FToday    := System.SysUtils.Date;
  FDate     := FToday;
  FSelected := TList<TDate>.Create;
  FSelectMode := csmSingle;
  FSelAnchor := FToday;
  FPageDate := FToday;
  FView     := cvMonth;
  FMinDate  := 0;
  FMaxDate  := 0;
  FShowToday := True;
  FHotDay    := 0;
  FHotCell12 := -1;
  FHotHeader := -1;
  TabStop   := True;
  Width     := 240;
  { 기본 높이는 그리드 220 + "오늘" 스트립 — 스트립을 켠 채로 220 을 쓰면 마지막 주가 눌린다. }
  Height    := 220 + CAL_TODAY_H_96;

  { 음력 표기 기본값. }
  FLunar := TCalendarLunar.Create(Self);
  FLunar.OnChanged := LunarChanged;
  FShowLunarMonthOnFirst := True;

  FHolidayBackColor := clNone;
  FMarkSize := 6;
  FShowMarks := True;

  FMarks := TCalendarMarks.Create(Self, TCalendarMark);
  FMarks.OnChange := MarksChanged;

  FCalColors := TMonthCalColors.Create(Self);
  FCalColors.OnChanged := CalColorsChanged;

  FWeekOptions := TCalendarWeekOptions.Create(Self);
  FWeekOptions.OnChanged := WeekOptionsChanged;
end;

destructor TMonthCalendar.Destroy;
begin
  { 주의: 알림을 먼저 끊는다 — 해제 중 Changed 가 돌면 이미 사라진 컨트롤을 다시 그리려 한다. }
  FWeekOptions.OnChanged := nil;
  FreeAndNil(FWeekOptions);
  FCalColors.OnChanged := nil;
  FreeAndNil(FCalColors);

  FMarks.OnChange := nil;
  FreeAndNil(FMarks);

  FLunar.OnChanged := nil;
  FreeAndNil(FLunar);

  FreeAndNil(FSelected);

  inherited;
end;

function TMonthCalendar.IsInRange(ADate: TDate): Boolean;
begin
  Result :=
    ((FMinDate = 0) or (ADate >= FMinDate)) and
    ((FMaxDate = 0) or (ADate <= FMaxDate));
end;

{ 격자 왼쪽 위 칸이 가리키는 날짜.

  주의: PaintMonth 와 HitTestDay 가 모두 이 함수를 쓴다. 시작 요일이 프로퍼티라 각자 계산하면
    두 곳이 어긋난다. }
function TMonthCalendar.GridStartDate: TDate;
begin
  var LFirst := StartOfTheMonth(FPageDate);
  var LBack := DayOfWeek(LFirst) - FWeekOptions.EffectiveFirstDay;

  if LBack < 0 then
  begin
    Inc(LBack, 7);
  end;

  Result := IncDay(LFirst, -LBack);
end;

procedure TMonthCalendar.SetCalColors(AValue: TMonthCalColors);
begin
  FCalColors.Assign(AValue);
end;

procedure TMonthCalendar.CalColorsChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TMonthCalendar.SetWeekOptions(AValue: TCalendarWeekOptions);
begin
  { 주의: 참조를 갈아끼우지 않고 Assign — 세터 없는 서브객체는 DFM 스트리밍에서 실패한다. }
  FWeekOptions.Assign(AValue);
end;

procedure TMonthCalendar.WeekOptionsChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TMonthCalendar.LunarChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TMonthCalendar.SetLunar(const AValue: TCalendarLunar);
begin
  FLunar.Assign(AValue);
end;

procedure TMonthCalendar.SetShowLunarMonthOnFirst(AValue: Boolean);
begin
  if FShowLunarMonthOnFirst <> AValue then
  begin
    FShowLunarMonthOnFirst := AValue;
    Invalidate;
  end;
end;

procedure TMonthCalendar.SetShowLunar(AValue: Boolean);
begin
  if FShowLunar = AValue then
  begin
    Exit;
  end;

  FShowLunar := AValue;
  Invalidate;
end;

procedure TMonthCalendar.SetShowToday(AValue: Boolean);
begin
  if FShowToday = AValue then
  begin
    Exit;
  end;

  FShowToday := AValue;
  FTodayHot := False;
  Invalidate;   // 그리드 높이(GridRect)가 달라지므로 전체 재렌더
end;

procedure TMonthCalendar.SetHolidayBackColor(AValue: TColor);
begin
  if FHolidayBackColor = AValue then
  begin
    Exit;
  end;

  FHolidayBackColor := AValue;
  Invalidate;
end;

procedure TMonthCalendar.SetHolidayBadge(const AValue: string);
begin
  if FHolidayBadge = AValue then
  begin
    Exit;
  end;

  FHolidayBadge := AValue;
  Invalidate;
end;

procedure TMonthCalendar.SetMarks(AValue: TCalendarMarks);
begin
  FMarks.Assign(AValue);
end;

function TMonthCalendar.IsMarksStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FMarks.Count = 0);
end;

function TMonthCalendar.IsDateStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, not FDateAssigned);
end;

procedure TMonthCalendar.SetMarkSize(AValue: Integer);
begin
  if AValue < 2 then
  begin
    AValue := 2;
  end;

  if FMarkSize = AValue then
  begin
    Exit;
  end;

  FMarkSize := AValue;
  Invalidate;
end;

procedure TMonthCalendar.SetShowHolidayNames(AValue: Boolean);
begin
  if FShowHolidayNames = AValue then
  begin
    Exit;
  end;

  FShowHolidayNames := AValue;
  Invalidate;
end;

procedure TMonthCalendar.SetShowInfoPanel(AValue: Boolean);
begin
  if FShowInfoPanel = AValue then
  begin
    Exit;
  end;

  FShowInfoPanel := AValue;
  Invalidate;
end;

procedure TMonthCalendar.SetShowMarks(AValue: Boolean);
begin
  if FShowMarks = AValue then
  begin
    Exit;
  end;

  FShowMarks := AValue;
  Invalidate;
end;

procedure TMonthCalendar.SetShowStatusBar(AValue: Boolean);
begin
  if FShowStatusBar = AValue then
  begin
    Exit;
  end;

  FShowStatusBar := AValue;
  Invalidate;
end;

procedure TMonthCalendar.MarksChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TMonthCalendar.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  { 누른 채 끄는 중이면 지나가는 칸까지가 구간이다 — 구간 선택은 Shift+클릭보다
    이쪽이 먼저 손에 익는다. }
  if FRangeDragging and (ssLeft in AShift) and (FView = cvMonth) then
  begin
    var LDay := HitTestDay(AX, AY);
    if (LDay > 0) and IsInRange(LDay) and (Trunc(LDay) <> Trunc(FDate)) then
    begin
      SelectRange(FSelAnchor, LDay);
      SetDate(LDay);
    end;

    Exit;
  end;

  var LHot := FShowToday and TodayRect.Contains(Point(AX, AY));
  if LHot <> FTodayHot then
  begin
    FTodayHot := LHot;
    Invalidate;
  end;

  UpdateHotSpots(AX, AY);
end;

procedure TMonthCalendar.UpdateHotSpots(AX, AY: Integer);
begin
  { 판정은 MouseDown 과 <b>같은 히트테스트</b>를 쓴다 — 강조된 자리를 눌렀는데 아무 일도
    일어나지 않으면 호버가 거짓말이 된다. 그래서 눌러도 소용없는 자리는 강조하지 않는다:
    범위 밖 날짜, 그리고 더 올라갈 곳이 없는 년대뷰의 제목. }
  var LHdr := HitTestHeader(AX, AY);
  if (LHdr = 1) and (FView = cvDecade) then
  begin
    LHdr := -1;
  end;

  var LDay: TDate := 0;
  var LCell12 := -1;

  if LHdr < 0 then
  begin
    case FView of
      cvMonth:
        begin
          var LHitDay := HitTestDay(AX, AY);
          if (LHitDay > 0) and IsInRange(LHitDay) then
          begin
            LDay := LHitDay;
          end;
        end;
    else
      LCell12 := HitTestCell12(AX, AY);
    end;
  end;

  if (FHotHeader <> LHdr) or (Trunc(FHotDay) <> Trunc(LDay)) or (FHotCell12 <> LCell12) then
  begin
    FHotHeader := LHdr;
    FHotDay := LDay;
    FHotCell12 := LCell12;
    Invalidate;
  end;
end;

procedure TMonthCalendar.ClearHotSpots;
begin
  if (FHotHeader >= 0) or (FHotDay > 0) or (FHotCell12 >= 0) then
  begin
    FHotHeader := -1;
    FHotDay := 0;
    FHotCell12 := -1;
    Invalidate;
  end;
end;

procedure TMonthCalendar.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if FRangeDragging then
  begin
    FRangeDragging := False;
    MouseCapture := False;

    { 주의: 확정 통지는 여기서 <b>한 번만</b> 낸다. 끄는 동안에는 OnSelectionChange 가 계속
      오지만 "골랐다"는 손을 뗄 때 한 번이다. }
    DoDateSelect;
  end;

  inherited;
end;

procedure TMonthCalendar.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  if FTodayHot then
  begin
    FTodayHot := False;
    Invalidate;
  end;

  ClearHotSpots;
end;

procedure TMonthCalendar.SetDate(AValue: TDate);
begin
  FDateAssigned := True;

  // MinDate/MaxDate 범위 클램프
  if (FMinDate > 0) and (AValue < FMinDate) then
  begin
    AValue := FMinDate;
  end;

  if (FMaxDate > 0) and (AValue > FMaxDate) then
  begin
    AValue := FMaxDate;
  end;

  if (not FNoDate) and (Trunc(FDate) = Trunc(AValue)) then
  begin
    Exit;
  end;

  FNoDate   := False;
  FDate     := AValue;
  FPageDate := FDate;
  var LUIANew := UIAValue;
  NotifyUIAProperty(UIA_ValueValuePropertyId, FUIAValueLast, LUIANew);
  FUIAValueLast := LUIANew;

  Invalidate;
  DoDateChange;
end;

procedure TMonthCalendar.ClearDate;
begin
  if not FNoDate then
  begin
    FNoDate := True;
    Invalidate;
  end;
end;

procedure TMonthCalendar.SetSelectMode(AValue: TCalendarSelectMode);
begin
  if FSelectMode = AValue then
  begin
    Exit;
  end;

  FSelectMode := AValue;

  { 주의: 단일로 돌아가면 골라 둔 것을 버린다. 남겨 두면 화면에는 한 칸만 강조되는데
    SelectedDates 는 여러 개를 돌려주는, 눈과 값이 어긋난 상태가 된다. }
  if FSelectMode = csmSingle then
  begin
    ClearSelection;
  end;

  FSelAnchor := FDate;
  Invalidate;
end;

function TMonthCalendar.GetHasDate: Boolean;
begin
  Result := not FNoDate;
end;

function TMonthCalendar.IsDateSelected(ADate: TDate): Boolean;
begin
  if FSelectMode = csmSingle then
  begin
    Result := (not FNoDate) and (Trunc(ADate) = Trunc(FDate));

    Exit;
  end;

  Result := FSelected.IndexOf(Trunc(ADate)) >= 0;
end;

procedure TMonthCalendar.SelectDate(ADate: TDate; ASelected: Boolean);
begin
  if FSelectMode = csmSingle then
  begin
    Exit;
  end;

  if not IsInRange(ADate) then
  begin
    Exit;
  end;

  var LKey := Trunc(ADate);
  var LIdx := FSelected.IndexOf(LKey);

  if ASelected and (LIdx < 0) then
  begin
    FSelected.Add(LKey);
    DoSelectionChange;
  end
  else
  if (not ASelected) and (LIdx >= 0) then
  begin
    FSelected.Delete(LIdx);
    DoSelectionChange;
  end;
end;

procedure TMonthCalendar.StartRange;
begin
  if FSelectMode = csmSingle then
  begin
    Exit;
  end;

  FSelAnchor := FDate;
  FExtendsByKeys := True;
  SelectRange(FDate, FDate);
end;

procedure TMonthCalendar.SelectRange(AFrom, ATo: TDate);
begin
  if FSelectMode = csmSingle then
  begin
    Exit;
  end;

  { 큰 날짜를 먼저 줘도 같은 구간이 되게 한다 — 부르는 쪽이 순서를 신경 쓰지 않도록. }
  var LFrom := Trunc(AFrom);
  var LTo := Trunc(ATo);
  if LFrom > LTo then
  begin
    var LTmp := LFrom;
    LFrom := LTo;
    LTo := LTmp;
  end;

  FSelected.Clear;
  for var LDay := LFrom to LTo do
  begin
    if IsInRange(LDay) then
    begin
      FSelected.Add(LDay);
    end;
  end;

  DoSelectionChange;
end;

procedure TMonthCalendar.ClearSelection;
begin
  if FSelected.Count = 0 then
  begin
    Exit;
  end;

  FSelected.Clear;
  DoSelectionChange;
end;

function TMonthCalendar.SelectedDates: TArray<TDate>;
begin
  { 주의: 단일 모드에서도 <b>같은 모양</b>으로 돌려준다 — 모드를 바꿔도 읽는 코드가 그대로다. }
  if FSelectMode = csmSingle then
  begin
    if FDate = 0 then
    begin
      Result := nil;

      Exit;
    end;

    Result := [FDate];

    Exit;
  end;

  FSelected.Sort;
  Result := FSelected.ToArray;
end;

function TMonthCalendar.GetSelectedCount: Integer;
begin
  if FSelectMode = csmSingle then
  begin
    Result := Ord(FDate <> 0);

    Exit;
  end;

  Result := FSelected.Count;
end;

procedure TMonthCalendar.NavSelect(AShift: TShiftState);
begin
  if FSelectMode = csmSingle then
  begin
    Exit;
  end;

  { 주의: Shift 를 누른 채 옮기면 기준일부터 구간이 늘어난다. 안 누르면 옮긴 날 하나만 —
    마우스의 '그냥 클릭'과 같은 규칙이라 키보드만 다르게 기억할 것이 없다. }
  if FExtendsByKeys or (ssShift in AShift) then
  begin
    SelectRange(FSelAnchor, FDate);

    Exit;
  end;

  FSelAnchor := FDate;
  SelectRange(FDate, FDate);
end;

procedure TMonthCalendar.DoSelectionChange;
begin
  Invalidate;

  if Assigned(FOnSelectionChange) then
  begin
    FOnSelectionChange(Self);
  end;
end;

procedure TMonthCalendar.SetMaxDate(AValue: TDate);
begin
  if FMaxDate = AValue then
  begin
    Exit;
  end;

  FMaxDate := AValue;

  { 주의: 고른 날이 새 범위 밖이면 범위 안으로 옮기고 알린다 — 두면 화면은 선택할 수 없다고 그리는 날이 값으로 남는다. }
  if not (csLoading in ComponentState) and not FNoDate and (FMaxDate > 0) and (FDate > FMaxDate) then
  begin
    SetDate(FMaxDate);
  end;

  Invalidate;
end;

procedure TMonthCalendar.SetMinDate(AValue: TDate);
begin
  if FMinDate = AValue then
  begin
    Exit;
  end;

  FMinDate := AValue;

  // 범위 밖이 된 고른 날은 안으로 옮긴다(SetMaxDate 와 같다).
  if not (csLoading in ComponentState) and not FNoDate and (FMinDate > 0) and (FDate < FMinDate) then
  begin
    SetDate(FMinDate);
  end;

  Invalidate;
end;

procedure TMonthCalendar.GotoToday;
begin
  FPageDate := FToday;
  FView     := cvMonth;
  Invalidate;
  SetDate(FToday);
  { 기간이나 여러 날을 고르는 달력에서도 오늘이 골라진다 }
  NavSelect([]);
  DoDateSelect;
end;

procedure TMonthCalendar.DoDateChange;
begin
  if Assigned(FOnDateChange) then
  begin
    FOnDateChange(Self);
  end;
end;

procedure TMonthCalendar.DoDateSelect;
begin
  if Assigned(FOnDateSelect) then
  begin
    FOnDateSelect(Self);
  end;
end;

procedure TMonthCalendar.WMGetDlgCode(var AMessage: TMessage);
begin
  inherited;
  // 화살표·문자 키 입력을 직접 수신하도록 등록
  AMessage.Result := AMessage.Result or DLGC_WANTARROWS or DLGC_WANTCHARS;
end;

procedure TMonthCalendar.CMDialogKey(var AMessage: TCMDialogKey);
begin
  // ESC 는 다이얼로그 키라 WMGetDlgCode(DLGC_WANTCHARS) 만으론 KeyDown 까지 오지 않는다.
  // 드릴업(년/년대) 상태에서 ESC → 한 단계 드릴다운으로 되돌리고 키를 소비한다.
  // 월뷰에선 소비하지 않고 inherited 로 넘겨, 단독 사용 시엔 폼 기본동작, picker 드롭다운
  // 안에선 호스트 TPopupControl 의 CMDialogKey 가 팝업을 닫도록 한다(ESC 계층 백아웃).
  if (AMessage.CharCode = VK_ESCAPE) and (FView <> cvMonth) then
  begin
    if FView = cvDecade then
    begin
      FView := cvYear;
    end
    else
    begin
      FView := cvMonth;
    end;

    Invalidate;
    AMessage.Result := 1;
    Exit;
  end;

  inherited;
end;

function TMonthCalendar.InfoPanelRect: TRect;
begin
  if not FShowInfoPanel then
  begin
    Result := TRect.Empty;

    Exit;
  end;

  var LPad := MulDiv(CAL_PAD_96, CurrentPPI, 96);
  var LH   := MulDiv(CAL_INFO_H_96, CurrentPPI, 96);
  Result := Rect(LPad, LPad, ClientWidth - LPad, LPad + LH);
end;

function TMonthCalendar.StatusBarRect: TRect;
begin
  if not FShowStatusBar then
  begin
    Result := TRect.Empty;

    Exit;
  end;

  var LPad := MulDiv(CAL_PAD_96, CurrentPPI, 96);
  var LH   := MulDiv(CAL_STATUS_H_96, CurrentPPI, 96);
  Result := Rect(LPad, ClientHeight - LPad - LH, ClientWidth - LPad, ClientHeight - LPad);
end;

function TMonthCalendar.HeaderRect: TRect;
begin
  var LPad := MulDiv(CAL_PAD_96, CurrentPPI, 96);
  var LH   := MulDiv(CAL_HEADER_H_96, CurrentPPI, 96);

  { 정보 패널이 있으면 그 아래에서 시작한다 — 겹치면 제목이 패널에 묻힌다. }
  var LTop := LPad;
  if FShowInfoPanel then
  begin
    LTop := InfoPanelRect.Bottom + LPad;
  end;

  Result := Rect(LPad, LTop, ClientWidth - LPad, LTop + LH);
end;

function TMonthCalendar.GridRect: TRect;
begin
  var LPad := MulDiv(CAL_PAD_96, CurrentPPI, 96);
  var LHdr := HeaderRect;

  { "오늘" 스트립·상태줄이 있으면 그만큼 그리드를 줄인다 — 겹치면 마지막 주가 잘린다. }
  var LBottom := ClientHeight - LPad;
  if FShowToday then
  begin
    LBottom := LBottom - MulDiv(CAL_TODAY_H_96, CurrentPPI, 96);
  end;

  if FShowStatusBar then
  begin
    LBottom := LBottom - MulDiv(CAL_STATUS_H_96, CurrentPPI, 96);
  end;

  Result := Rect(LPad, LHdr.Bottom, ClientWidth - LPad, LBottom);
end;

function TMonthCalendar.TodayRect: TRect;
begin
  if not FShowToday then
  begin
    Result := TRect.Empty;

    Exit;
  end;

  var LPad := MulDiv(CAL_PAD_96, CurrentPPI, 96);
  var LH   := MulDiv(CAL_TODAY_H_96, CurrentPPI, 96);

  { 상태줄이 있으면 그 위에 놓는다. }
  var LBottom := ClientHeight - LPad;
  if FShowStatusBar then
  begin
    LBottom := LBottom - MulDiv(CAL_STATUS_H_96, CurrentPPI, 96);
  end;

  Result := Rect(LPad, LBottom - LH, ClientWidth - LPad, LBottom);
end;

function TMonthCalendar.DaySubText(const ADate: TDate; var AColor: TColor): string;
begin
  Result := '';

  { 기본값 ① 공휴일 이름(켜져 있으면 음력보다 우선한다 — 그 날의 의미가 더 중요하다). }
  var LName := '';
  if FShowHolidayNames and FWeekOptions.IsHoliday(ADate, LName) and (LName <> '') then
  begin
    Result := LName;
    if FWeekOptions.HolidayColor <> clNone then
    begin
      AColor := FWeekOptions.HolidayColor;
    end;
  end
  else
  if FShowLunar and IsLunarConvertible(ADate) then
  begin
    { 기본값 ② 음력. 초하루에만 달을 적는다 — 매 칸에 '8.15' 를 다 쓰면 숫자가 두 벌이라 읽기 어렵다. }
    var LLunar := SolarToLunar(ADate);
    Result := IntToStr(LLunar.Day);

    if LLunar.Day = 1 then
    begin
      if FShowLunarMonthOnFirst then
      begin
        if LLunar.IsLeapMonth then
        begin
          Result := SRes(@SMonthCalendarLunarLeapMonthFormat, [LLunar.Month]);
        end
        else
        begin
          Result := SRes(@SMonthCalendarLunarMonthFormat, [LLunar.Month]);
        end;
      end;

      ResolveStyleColor(FLunar.AccentColor, Theme('accent'), AColor);
    end;
  end;

  { 최종 결정권은 앱에 있다 — 절기·기념일처럼 달력이 알 수 없는 것을 넣는 자리다. }
  if Assigned(FOnGetDaySubText) then
  begin
    FOnGetDaySubText(Self, ADate, Result, AColor);
  end;
end;

function TMonthCalendar.InfoCaption: string;
begin
  { 달력이 스스로 아는 것만 만든다 — 연중 며칠째·몇 주째는 날짜만으로 계산된다. }
  Result := SRes(@SMonthCalendarInfoCaptionFormat, [FormatSettings.LongDayNames[DayOfWeek(FDate)], DayOf(FDate),
     YearOf(FDate), MonthOf(FDate), DayOfTheYear(FDate), WeekOfTheYear(FDate)]);

  if Trunc(FDate) = Trunc(FToday) then
  begin
    Result := Result + SRes(@SMonthCalendarTodaySuffix);
  end;

  if Assigned(FOnGetInfoText) then
  begin
    FOnGetInfoText(Self, FDate, Result);
  end;
end;

function TMonthCalendar.StatusCaption: string;
begin
  { 상태줄은 전적으로 앱의 것이다 — 간지·별자리 같은 것을 달력이 알 리 없다. }
  Result := '';
  if Assigned(FOnGetStatusText) then
  begin
    FOnGetStatusText(Self, FDate, Result);
  end;
end;

procedure TMonthCalendar.PaintInfoPanel(AD2D: TD2DCanvas);
begin
  var LRect := InfoPanelRect;
  if LRect.IsEmpty then
  begin
    Exit;
  end;

  var LStyle := ResolvedPartStyle('info', ssNormal);

  var LBg: TColor;
  if ResolveStyleColor(LStyle.Bg, Theme('bg.subtle'), LBg) then
  begin
    AD2D.FillRoundRect(LRect, ControlRadius(LStyle.Radius, CurrentPPI), LBg);
  end;

  var LPad := MulDiv(CAL_PAD_96, CurrentPPI, 96);

  { 왼쪽 — 큰 숫자로 일자. 한눈에 "며칠"이 읽혀야 한다. }
  var LBig := LRect;
  LBig.Right := LBig.Left + MulDiv(56, CurrentPPI, 96);
  LBig.Inflate(-LPad, -LPad);

  var LBigFg: TColor;
  ResolveStyleColor(LStyle.Fg, Theme('text'), LBigFg);

  AD2D.SetFont(Font.Name, Font.Size + 8, True, False);
  AD2D.DrawTextRect(LBig, IntToStr(DayOf(FDate)), taCenter, LBigFg, 1.0, 0);

  { 오른쪽 — 나머지 설명. }
  var LText := LRect;
  LText.Left := LBig.Right + LPad;
  LText.Inflate(0, -LPad);

  AD2D.SetFont(Font.Name, Font.Size);
  AD2D.DrawTextRect(LText, InfoCaption, taLeftJustify, LBigFg, 1.0, 0);
end;

procedure TMonthCalendar.PaintStatusBar(AD2D: TD2DCanvas);
begin
  var LRect := StatusBarRect;
  if LRect.IsEmpty then
  begin
    Exit;
  end;

  var LText := StatusCaption;
  if LText = '' then
  begin
    Exit;
  end;

  var LFg: TColor;
  ResolveStyleColor(ResolvedPartStyle('status', ssNormal).Fg, Theme('text.secondary'), LFg);

  var LBorder: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).BorderColor, Theme('border'), LBorder);
  AD2D.DrawHLine(LRect.Left, LRect.Right, LRect.Top, LBorder, 0.5);

  AD2D.SetFont(Font.Name, Font.Size);
  AD2D.DrawTextRect(LRect, LText, taLeftJustify, LFg, 1.0, 0);
end;

procedure TMonthCalendar.PaintDayMarks(AD2D: TD2DCanvas; const ACell: TRect; const ADate: TDate);
begin
  if not FShowMarks or (FMarks = nil) or (FMarks.Count = 0) then
  begin
    Exit;
  end;

  var LColors := FMarks.ColorsOn(ADate);
  if Length(LColors) = 0 then
  begin
    Exit;
  end;

  var LSize := MulDiv(System.Math.Max(2, FMarkSize), CurrentPPI, 96);
  var LGap  := System.Math.Max(1, LSize div 3);

  { 최대 3개까지만 — 그 이상은 칸을 덮어 날짜를 가린다. }
  var LCount := System.Math.Min(Length(LColors), 3);

  { 오른쪽 위에서 왼쪽으로 쌓는다. }
  var LRight := ACell.Right - LGap;
  var LTop := ACell.Top + LGap;

  for var I := 0 to LCount - 1 do
  begin
    var LColor: TColor;
    ResolveStyleColor(LColors[I], Theme('accent'), LColor);

    var LDot := Rect(LRight - LSize, LTop, LRight, LTop + LSize);
    AD2D.FillEllipse(LDot, LColor);

    LRight := LDot.Left - LGap;
  end;
end;

function TMonthCalendar.TodayCaption: string;
begin
  Result := Format('%s: %s', [SLangDef('calendar.today', '오늘'),
    FormatDateTime('yyyy-mm-dd', FToday)]);
end;

procedure TMonthCalendar.PaintToday(AD2D: TD2DCanvas);
begin
  var LR := TodayRect;
  if LR.IsEmpty then
  begin
    Exit;
  end;

  { 그리드와 분리하는 구분선 — 스트립 위쪽에 한 줄. "오늘" 스트립은 하단 고정 밴드라
    ::footer(3파 Vcl.ContentPanel/Vcl.SplitPanel 재사용) 개념과 정확히 일치한다. }
  var LFooterBorder: TColor;
  var LFooterFg: TColor;
  ResolveStyleColor(ResolvedPartStyle('footer', ssNormal).BorderColor, Theme('border'), LFooterBorder);
  ResolveStyleColor(ResolvedPartStyle('footer', ssNormal).Fg, Theme('text'), LFooterFg);
  if FCalColors.TextColor <> clNone then
  begin
    LFooterFg := FCalColors.TextColor;
  end;

  AD2D.DrawHLine(LR.Left, LR.Right, LR.Top, LFooterBorder);

  var LColor := LFooterFg;
  if FTodayHot then
  begin
    { 호버 배경 — 구분선을 덮지 않도록 한 줄 아래부터 채운다. }
    var LFooterHoverBg: TColor;
    var LFooterHoverFg: TColor;
    ResolveStyleColor(ResolvedPartStyle('footer', ssHover).Bg, Theme('accent.subtle'), LFooterHoverBg);
    ResolveStyleColor(ResolvedPartStyle('footer', ssHover).Fg, Theme('accent'), LFooterHoverFg);
    AD2D.FillRect(Rect(LR.Left, LR.Top + 1, LR.Right, LR.Bottom), LFooterHoverBg);
    LColor := LFooterHoverFg;
  end;

  AD2D.DrawTextRect(LR, TodayCaption, taCenter, LColor);
end;

function TMonthCalendar.CellRectAt(ARow, ACol: Integer): TRect;
begin
  var LGrid    := GridRect;
  var LWeekH   := MulDiv(CAL_WEEKDAY_H_96, CurrentPPI, 96);
  var LBodyTop := LGrid.Top + LWeekH;
  var LBodyH   := LGrid.Bottom - LBodyTop;
  var LCellW   := LGrid.Width div 7;
  var LCellH   := LBodyH div 6;

  Result := Rect(
    LGrid.Left + ACol * LCellW,
    LBodyTop   + ARow * LCellH,
    LGrid.Left + (ACol + 1) * LCellW,
    LBodyTop   + (ARow + 1) * LCellH
  );
end;

function TMonthCalendar.Cell12RectAt(AIdx: Integer): TRect;
begin
  var LGrid  := GridRect;
  var LRow   := AIdx div 3;
  var LCol   := AIdx mod 3;
  var LCellW := LGrid.Width div 3;
  var LCellH := LGrid.Height div 4;

  Result := Rect(
    LGrid.Left + LCol * LCellW,
    LGrid.Top  + LRow * LCellH,
    LGrid.Left + (LCol + 1) * LCellW,
    LGrid.Top  + (LRow + 1) * LCellH
  );
end;

function TMonthCalendar.HitTestHeader(AX, AY: Integer): Integer;
begin
  Result := -1;
  var LHdr  := HeaderRect;
  var LBtnW := LHdr.Height;

  if (AY < LHdr.Top) or (AY >= LHdr.Bottom) then
  begin
    Exit;
  end;

  if (AX >= LHdr.Left) and (AX < LHdr.Left + LBtnW) then
  begin
    Result := 0;  // ◀ prev
    Exit;
  end;

  if (AX >= LHdr.Right - LBtnW) and (AX < LHdr.Right) then
  begin
    Result := 2;  // ▶ next
    Exit;
  end;

  if (AX >= LHdr.Left + LBtnW) and (AX < LHdr.Right - LBtnW) then
  begin
    Result := 1;  // 타이틀
  end;
end;

function TMonthCalendar.HitTestCell12(AX, AY: Integer): Integer;
begin
  Result := -1;
  var LGrid := GridRect;

  if (AX < LGrid.Left) or (AX >= LGrid.Right) or
     (AY < LGrid.Top)  or (AY >= LGrid.Bottom) then
  begin
    Exit;
  end;

  var LCellW := LGrid.Width div 3;
  var LCellH := LGrid.Height div 4;

  if (LCellW <= 0) or (LCellH <= 0) then
  begin
    Exit;
  end;

  var LCol := (AX - LGrid.Left) div LCellW;
  var LRow := (AY - LGrid.Top)  div LCellH;

  // 나머지 잔차로 범위 초과 가능 — 클램프
  if LCol > 2 then
  begin
    LCol := 2;
  end;

  if LRow > 3 then
  begin
    LRow := 3;
  end;

  Result := LRow * 3 + LCol;
end;

function TMonthCalendar.HitTestDay(AX, AY: Integer): TDate;
begin
  Result := 0;

  if FView <> cvMonth then
  begin
    Exit;
  end;

  var LGrid    := GridRect;
  var LWeekH   := MulDiv(CAL_WEEKDAY_H_96, CurrentPPI, 96);
  var LBodyTop := LGrid.Top + LWeekH;

  // 날짜 그리드 본문 영역 바깥이면 miss
  if (AX < LGrid.Left) or (AX >= LGrid.Right) or
     (AY < LBodyTop)   or (AY >= LGrid.Bottom) then
  begin
    Exit;
  end;

  var LBodyH := LGrid.Bottom - LBodyTop;
  var LCellW := LGrid.Width div 7;
  var LCellH := LBodyH div 6;

  if (LCellW <= 0) or (LCellH <= 0) then
  begin
    Exit;
  end;

  var LCol := (AX - LGrid.Left) div LCellW;
  var LRow := (AY - LBodyTop)   div LCellH;

  // 반올림 잔차로 범위 초과 가능 — 클램프
  if LCol > 6 then
  begin
    LCol := 6;
  end;

  if LRow > 5 then
  begin
    LRow := 5;
  end;

  Result := IncDay(GridStartDate, LRow * 7 + LCol);
end;

procedure TMonthCalendar.PaintHeaderHot(AD2D: TD2DCanvas);
begin
  if FHotHeader < 0 then
  begin
    Exit;
  end;

  var LHotBg: TColor;
  ResolveStyleColor(ResolvedPartStyle('button', ssHover).Bg, Theme('button.hover'), LHotBg);

  var LHdr := HeaderRect;
  var LBtnW := LHdr.Height;
  var LRect := Rect(LHdr.Left + LBtnW, LHdr.Top, LHdr.Right - LBtnW, LHdr.Bottom);

  case FHotHeader of
    0:
      begin
        LRect := Rect(LHdr.Left, LHdr.Top, LHdr.Left + LBtnW, LHdr.Bottom);
      end;

    2:
      begin
        LRect := Rect(LHdr.Right - LBtnW, LHdr.Top, LHdr.Right, LHdr.Bottom);
      end;
  end;

  AD2D.FillRoundRect(LRect, ControlRadius(-1, CurrentPPI), LHotBg);
end;

procedure TMonthCalendar.PaintMonth(AD2D: TD2DCanvas);
var
  LWeekDay: string;
begin
  AD2D.SetFont(Font.Name, Font.Size, False, False);

  { 이 뷰 안에서 반복 사용할 오버레이 — 1회씩만 해석해 재사용한다. }
  var LNavFg: TColor;
  var LHeaderFg: TColor;
  var LAccessoryFg: TColor;
  var LItemFg: TColor;
  var LItemDisabledFg: TColor;
  var LSelBg: TColor;
  var LTodayBorder: TColor;
  var LLunarFg: TColor;
  var LLunarAccent: TColor;
  ResolveStyleColor(ResolvedPartStyle('button', ssNormal).Fg, Theme('text.secondary'), LNavFg);
  if FCalColors.TitleTextColor <> clNone then
  begin
    LNavFg := FCalColors.TitleTextColor;
  end;

  ResolveStyleColor(ResolvedPartStyle('header', ssNormal).Fg, Theme('input.fg'), LHeaderFg);
  if FCalColors.TitleTextColor <> clNone then
  begin
    LHeaderFg := FCalColors.TitleTextColor;
  end;

  ResolveStyleColor(ResolvedPartStyle('accessory', ssNormal).Fg, Theme('text.secondary'), LAccessoryFg);
  if FCalColors.TextColor <> clNone then
  begin
    LAccessoryFg := FCalColors.TextColor;
  end;

  ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Fg, Theme('input.fg'), LItemFg);
  if FCalColors.TextColor <> clNone then
  begin
    LItemFg := FCalColors.TextColor;
  end;

  ResolveStyleColor(ResolvedPartStyle('item', ssDisabled).Fg, Theme('text.secondary'), LItemDisabledFg);
  if FCalColors.TrailingTextColor <> clNone then
  begin
    LItemDisabledFg := FCalColors.TrailingTextColor;
  end;

  ResolveStyleColor(ResolvedPartStyle('item', ssSelected).Bg, Theme('input.border.focus'), LSelBg);
  ResolveStyleColor(ResolvedPartStyle('item', ssChecked).BorderColor, Theme('accent'), LTodayBorder);
  ResolveStyleColor(ResolvedPartStyle('accessory', ssNormal).Fg, Theme('text.secondary'), LLunarFg);
  ResolveStyleColor(ResolvedPartStyle('accessory', ssChecked).Fg, Theme('accent'), LLunarAccent);

  { 앱이 직접 지정한 색이 시트/테마보다 우선한다(프로퍼티 > 시트 > 테마). }
  if FLunar.Color <> clNone then
  begin
    LLunarFg := FLunar.Color;
  end;

  if FLunar.AccentColor <> clNone then
  begin
    LLunarAccent := FLunar.AccentColor;
  end;

  var LHdr  := HeaderRect;
  var LBtnW := LHdr.Height;

  { 호버 바탕은 글자보다 <b>먼저</b> — 뒤에 그리면 화살표·제목을 덮는다. }
  PaintHeaderHot(AD2D);

  // ◀ 이전 달 버튼
  AD2D.DrawTextRect(
    Rect(LHdr.Left, LHdr.Top, LHdr.Left + LBtnW, LHdr.Bottom),
    '<',
    taCenter,
    LNavFg,
    1.0,
    0
  );

  // 헤더 타이틀 (년도·월)
  var LTitle := SRes(@SMonthCalendarYearMonthTitleFormat, [YearOf(FPageDate), MonthOf(FPageDate)]);
  AD2D.DrawTextRect(LHdr, LTitle, taCenter, LHeaderFg, 1.0, 0);

  // ▶ 다음 달 버튼
  AD2D.DrawTextRect(
    Rect(LHdr.Right - LBtnW, LHdr.Top, LHdr.Right, LHdr.Bottom),
    '>',
    taCenter,
    LNavFg,
    1.0,
    0
  );

  // 요일 헤더 행 (일~토)
  var LGrid    := GridRect;
  var LCellW   := LGrid.Width div 7;
  var LWeekH   := MulDiv(CAL_WEEKDAY_H_96, CurrentPPI, 96);
  var LBodyTop := LGrid.Top + LWeekH;
  var LBodyH   := LGrid.Bottom - LBodyTop;
  var LCellH   := LBodyH div 6;

  var LFirstDow := FWeekOptions.EffectiveFirstDay;

  for var I := 0 to 6 do
  begin
    { 시작 요일만큼 돌린다 — 머리글과 아래 칸이 같은 규칙을 써야 한다. }
    var LDow := (LFirstDow - 1 + I) mod 7 + 1;

    case LDow of
      1: LWeekDay := SRes(@SMonthCalendarWeekDaySun);
      2: LWeekDay := SRes(@SMonthCalendarWeekDayMon);
      3: LWeekDay := SRes(@SMonthCalendarWeekDayTue);
      4: LWeekDay := SRes(@SMonthCalendarWeekDayWed);
      5: LWeekDay := SRes(@SMonthCalendarWeekDayThu);
      6: LWeekDay := SRes(@SMonthCalendarWeekDayFri);
    else
      LWeekDay := SRes(@SMonthCalendarWeekDaySat);
    end;

    { 머리글도 주말이면 색을 달리한다 — 칸만 빨갛고 머리글은 검으면 어색하다. }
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

    AD2D.DrawTextRect(
      Rect(LGrid.Left + I * LCellW, LGrid.Top,
           LGrid.Left + (I + 1) * LCellW, LGrid.Top + LWeekH),
      LWeekDay,
      taCenter,
      LHdrColor,
      1.0,
      0
    );
  end;

  // 6주 × 7일 일 셀 렌더링
  var LStart  := GridStartDate;
  var LRadius := ControlRadius(-1, CurrentPPI);

  for var LRow := 0 to 5 do
  begin
    for var LCol := 0 to 6 do
    begin
      var LDay  := IncDay(LStart, LRow * 7 + LCol);
      var LCell := CellRectAt(LRow, LCol);
      var LFg   := LItemFg;

      // 당월이 아닌 날짜: 흐리게
      if MonthOf(LDay) <> MonthOf(FPageDate) then
      begin
        LFg := LItemDisabledFg;
      end;

      { 주말·공휴일 색. 당월이 아니거나 범위 밖이면 아래에서 다시 흐리게 덮는다 —
        "이 달이 아니다"가 "주말이다"보다 먼저 읽혀야 한다. }
      LFg := FWeekOptions.TextColorFor(LDay, LFg);

      if MonthOf(LDay) <> MonthOf(FPageDate) then
      begin
        LFg := LItemDisabledFg;
      end;

      // 범위 밖 날짜: 흐리게
      if not IsInRange(LDay) then
      begin
        LFg := LItemDisabledFg;
      end;

      { 주말 배경 — 선택/오늘 표시보다 먼저 깔아 강조가 위에 얹히게 한다. }
      if (FWeekOptions.WeekendBackColor <> clNone) and FWeekOptions.IsWeekend(LDay) and
         (MonthOf(LDay) = MonthOf(FPageDate)) then
      begin
        AD2D.FillRect(LCell, FWeekOptions.WeekendBackColor);
      end;

      { 공휴일 배경·배지. 당월 밖에는 칠하지 않는다 — 흐린 칸에 색을 넣으면 당월처럼 읽힌다. }
      var LHolidayName := '';
      var LIsHoliday := FWeekOptions.IsHoliday(LDay, LHolidayName) and
                        (MonthOf(LDay) = MonthOf(FPageDate));

      if LIsHoliday and (FHolidayBackColor <> clNone) then
      begin
        AD2D.FillRoundRect(LCell, LRadius, FHolidayBackColor);
      end;

      if LIsHoliday and (FHolidayBadge <> '') then
      begin
        var LBadge := LCell;
        LBadge.Right := LBadge.Left + MulDiv(14, CurrentPPI, 96);
        LBadge.Bottom := LBadge.Top + MulDiv(14, CurrentPPI, 96);

        AD2D.SetFont(Font.Name, System.Math.Max(1, Font.Size - 2));
        AD2D.DrawTextRect(LBadge, FHolidayBadge, taCenter, LFg, 1.0, 0);
        AD2D.SetFont(Font.Name, Font.Size);
      end;

      { 호버 — 선택보다 <b>옅게</b> 깔아 「고른 날」과 「지금 가리키는 날」이 섞이지 않게 한다.
        고른 날에는 덧칠하지 않는다(이미 같은 색이 진하게 깔려 있어 더 어두워질 뿐이다). }
      if (FHotDay > 0) and (Trunc(LDay) = Trunc(FHotDay)) and not IsDateSelected(LDay) then
      begin
        AD2D.FillRoundRect(LCell, LRadius, LSelBg, 0.18);
      end;

      { 선택된 날짜: 채운 둥근 사각형.
        주의: 여러 개를 고르는 모드에서는 <b>고른 날 전부</b>가 같은 표시를 받는다 — 그렇지
          않으면 무엇이 골라졌는지 화면으로 알 수 없다. 그 위에 현재 날(Date)은 테두리로
          한 겹 더 구분해 "여기서 키보드가 움직인다"를 남긴다. }
      if IsDateSelected(LDay) then
      begin
        AD2D.FillRoundRect(LCell, LRadius, LSelBg, 0.45);

        if (FSelectMode <> csmSingle) and (Trunc(LDay) = Trunc(FDate)) then
        begin
          AD2D.DrawRoundRectOutline(LCell, LRadius, LSelBg, 1.0, 1.0);
        end;
      end
      else
      if (not FNoDate) and (Trunc(LDay) = Trunc(FDate)) then
      begin
        { 고르지 않았지만 현재 날인 경우(여러 개 모드에서 Ctrl 로 뺀 날) — 테두리만. }
        AD2D.DrawRoundRectOutline(LCell, LRadius, LSelBg, 1.0, 1.0);
      end
      else
      if Trunc(LDay) = Trunc(FToday) then
      begin
        // 오늘 날짜: 테두리 링만 표시
        AD2D.DrawRoundRectOutline(LCell, LRadius, LTodayBorder, 1.0, 1.0);
      end;

      { 점 표식은 날짜 글자보다 먼저 — 오른쪽 위 구석이라 겹치지 않는다. }
      PaintDayMarks(AD2D, LCell, LDay);

      var LSubColor := LLunarFg;
      var LSub := DaySubText(LDay, LSubColor);

      if LSub = '' then
      begin
        AD2D.DrawTextRect(LCell, IntToStr(DayOf(LDay)), taCenter, LFg, 1.0, 0);
        Continue;
      end;

      { 부제를 곁들일 때 칸을 둘로 나눈다. 어느 쪽에 둘지·비율은 프로퍼티다. }
      var LSolarRect := LCell;
      var LLunarRect := LCell;
      var LRatio := EnsureRange(FLunar.SplitPercent, 10, 90);

      case FLunar.Position of
        lpTop:
          begin
            LLunarRect.Bottom := LCell.Top + LCell.Height * (100 - LRatio) div 100;
            LSolarRect.Top := LLunarRect.Bottom;
          end;

        lpRight:
          begin
            LSolarRect.Right := LCell.Left + LCell.Width * LRatio div 100;
            LLunarRect.Left := LSolarRect.Right;
          end;

        else  { lpBottom }
          begin
            LSolarRect.Bottom := LCell.Top + LCell.Height * LRatio div 100;
            LLunarRect.Top := LSolarRect.Bottom;
          end;
      end;

      AD2D.DrawTextRect(LSolarRect, IntToStr(DayOf(LDay)), taCenter, LFg, 1.0, 0);

      { 당월이 아닌 칸의 부제는 날짜와 같이 흐리게 — 부제만 또렷하면 시선이 엉뚱한 데로 간다. }
      if (MonthOf(LDay) <> MonthOf(FPageDate)) or not IsInRange(LDay) then
      begin
        LSubColor := LItemDisabledFg;
      end;

      { 글꼴 크기는 본문 대비 델타. 1pt 밑으로는 내려가지 않게 막는다. }
      AD2D.SetFont(Font.Name, System.Math.Max(1, Font.Size + FLunar.FontDelta));
      AD2D.DrawTextRect(LLunarRect, LSub, taCenter, LSubColor, 1.0, 0);
      AD2D.SetFont(Font.Name, Font.Size);
    end;
  end;
end;

procedure TMonthCalendar.PaintYear(AD2D: TD2DCanvas);
begin
  AD2D.SetFont(Font.Name, Font.Size, False, False);

  { PaintMonth 와 같은 part 를 공유(같은 컨트롤의 다른 뷰) }
  var LNavFg: TColor;
  var LHeaderFg: TColor;
  var LItemFg: TColor;
  var LSelBg: TColor;
  var LCursorBorder: TColor;
  ResolveStyleColor(ResolvedPartStyle('button', ssNormal).Fg, Theme('text.secondary'), LNavFg);
  if FCalColors.TitleTextColor <> clNone then
  begin
    LNavFg := FCalColors.TitleTextColor;
  end;

  ResolveStyleColor(ResolvedPartStyle('header', ssNormal).Fg, Theme('input.fg'), LHeaderFg);
  if FCalColors.TitleTextColor <> clNone then
  begin
    LHeaderFg := FCalColors.TitleTextColor;
  end;

  ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Fg, Theme('input.fg'), LItemFg);
  if FCalColors.TextColor <> clNone then
  begin
    LItemFg := FCalColors.TextColor;
  end;

  ResolveStyleColor(ResolvedPartStyle('item', ssSelected).Bg, Theme('input.border.focus'), LSelBg);
  ResolveStyleColor(ResolvedPartStyle('item', ssFocus).BorderColor, Theme('accent'), LCursorBorder);

  var LHdr         := HeaderRect;
  var LBtnW        := LHdr.Height;
  var LCurYear     := YearOf(FPageDate);
  var LCursorMonth := MonthOf(FPageDate);

  PaintHeaderHot(AD2D);

  // ◀ 이전 년도 버튼
  AD2D.DrawTextRect(
    Rect(LHdr.Left, LHdr.Top, LHdr.Left + LBtnW, LHdr.Bottom),
    '<',
    taCenter,
    LNavFg,
    1.0,
    0
  );

  // 헤더 타이틀 (년도)
  var LTitle := SRes(@SMonthCalendarYearTitleFormat, [LCurYear]);
  AD2D.DrawTextRect(LHdr, LTitle, taCenter, LHeaderFg, 1.0, 0);

  // ▶ 다음 년도 버튼
  AD2D.DrawTextRect(
    Rect(LHdr.Right - LBtnW, LHdr.Top, LHdr.Right, LHdr.Bottom),
    '>',
    taCenter,
    LNavFg,
    1.0,
    0
  );

  var LRadius := ControlRadius(-1, CurrentPPI);

  // 12개 월 셀 (4행×3열)
  for var I := 0 to 11 do
  begin
    var LMonth := I + 1;
    var LCell  := Cell12RectAt(I);

    // 선택 강조: FDate 가 같은 년도의 해당 월
    var LIsSel := (LCurYear = YearOf(FDate)) and (LMonth = MonthOf(FDate));
    if LIsSel then
    begin
      AD2D.FillRoundRect(LCell, LRadius, LSelBg, 0.45);
    end
    else
    if I = FHotCell12 then
    begin
      AD2D.FillRoundRect(LCell, LRadius, LSelBg, 0.18);   // 호버는 선택보다 옅게
    end;

    // 키보드 커서: 현재 페이지 월 위치에 윤곽선
    if LMonth = LCursorMonth then
    begin
      AD2D.DrawRoundRectOutline(LCell, LRadius, LCursorBorder, 1.0, 1.0);
    end;

    AD2D.DrawTextRect(LCell, SRes(@SMonthCalendarMonthCellFormat, [LMonth]), taCenter, LItemFg, 1.0, 0);
  end;
end;

procedure TMonthCalendar.PaintDecade(AD2D: TD2DCanvas);
begin
  AD2D.SetFont(Font.Name, Font.Size, False, False);

  { PaintMonth/PaintYear 와 같은 part 를 공유(같은 컨트롤의 다른 뷰) }
  var LNavFg: TColor;
  var LHeaderFg: TColor;
  var LItemFg: TColor;
  var LItemDisabledFg: TColor;
  var LSelBg: TColor;
  var LCursorBorder: TColor;
  ResolveStyleColor(ResolvedPartStyle('button', ssNormal).Fg, Theme('text.secondary'), LNavFg);
  if FCalColors.TitleTextColor <> clNone then
  begin
    LNavFg := FCalColors.TitleTextColor;
  end;

  ResolveStyleColor(ResolvedPartStyle('header', ssNormal).Fg, Theme('input.fg'), LHeaderFg);
  if FCalColors.TitleTextColor <> clNone then
  begin
    LHeaderFg := FCalColors.TitleTextColor;
  end;

  ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Fg, Theme('input.fg'), LItemFg);
  if FCalColors.TextColor <> clNone then
  begin
    LItemFg := FCalColors.TextColor;
  end;

  ResolveStyleColor(ResolvedPartStyle('item', ssDisabled).Fg, Theme('text.secondary'), LItemDisabledFg);
  if FCalColors.TrailingTextColor <> clNone then
  begin
    LItemDisabledFg := FCalColors.TrailingTextColor;
  end;

  ResolveStyleColor(ResolvedPartStyle('item', ssSelected).Bg, Theme('input.border.focus'), LSelBg);
  ResolveStyleColor(ResolvedPartStyle('item', ssFocus).BorderColor, Theme('accent'), LCursorBorder);

  var LHdr         := HeaderRect;
  var LBtnW        := LHdr.Height;
  var LDecadeStart := (YearOf(FPageDate) div 10) * 10;
  var LSelYear     := YearOf(FDate);
  var LCursorYear  := YearOf(FPageDate);

  PaintHeaderHot(AD2D);

  // ◀ 이전 년대 버튼
  AD2D.DrawTextRect(
    Rect(LHdr.Left, LHdr.Top, LHdr.Left + LBtnW, LHdr.Bottom),
    '<',
    taCenter,
    LNavFg,
    1.0,
    0
  );

  // 헤더 타이틀 (년대 범위)
  var LTitle := Format('%d-%d', [LDecadeStart, LDecadeStart + 9]);
  AD2D.DrawTextRect(LHdr, LTitle, taCenter, LHeaderFg, 1.0, 0);

  // ▶ 다음 년대 버튼
  AD2D.DrawTextRect(
    Rect(LHdr.Right - LBtnW, LHdr.Top, LHdr.Right, LHdr.Bottom),
    '>',
    taCenter,
    LNavFg,
    1.0,
    0
  );

  var LRadius := ControlRadius(-1, CurrentPPI);

  // 12개 연도 셀: (DecadeStart-1) .. (DecadeStart+10)
  // I=0: lead(흐림), I=1..10: 본 년대, I=11: trail(흐림)
  for var I := 0 to 11 do
  begin
    var LYear := LDecadeStart - 1 + I;
    var LCell := Cell12RectAt(I);
    var LFg   := LItemFg;

    // 앞뒤 패딩 연도 흐리게
    if (I = 0) or (I = 11) then
    begin
      LFg := LItemDisabledFg;
    end;

    // FDate 연도 강조
    if LYear = LSelYear then
    begin
      AD2D.FillRoundRect(LCell, LRadius, LSelBg, 0.45);
    end
    else
    if I = FHotCell12 then
    begin
      AD2D.FillRoundRect(LCell, LRadius, LSelBg, 0.18);   // 호버는 선택보다 옅게
    end;

    // 키보드 커서: 현재 FPageDate 년도 위치에 윤곽선
    if LYear = LCursorYear then
    begin
      AD2D.DrawRoundRectOutline(LCell, LRadius, LCursorBorder, 1.0, 1.0);
    end;

    AD2D.DrawTextRect(LCell, IntToStr(LYear), taCenter, LFg, 1.0, 0);
  end;
end;

function TMonthCalendar.UsesStyleFont: Boolean;
begin
  { 글자마다 크기·굵기·글꼴을 따로 정하는 그림이다 — 글꼴 덮어쓰기를 받으면 모두 같아진다 }
  Result := False;
end;

procedure TMonthCalendar.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LRadius := ControlRadius(-1, CurrentPPI);

  { 본체 배경/테두리 — 미지정 시 기존 Theme 값 = 회귀 0(3파 Vcl.Grid 와 같은 관용구). }
  var LStyle := ResolvedStyle(ssNormal);
  var LBgCol: TColor;
  ResolveStyleColor(LStyle.Bg, Theme('bg.input'), LBgCol);
  D2D.FillRect(ClientRect, if FCalColors.BackColor <> clNone then FCalColors.BackColor else LBgCol);

  if FCalColors.MonthBackColor <> clNone then
  begin
    D2D.FillRect(GridRect, FCalColors.MonthBackColor);
  end;

  if FCalColors.TitleBackColor <> clNone then
  begin
    D2D.FillRect(HeaderRect, FCalColors.TitleBackColor);
  end;

  var LBorderCol: TColor;
  ResolveStyleColor(LStyle.BorderColor, Theme('input.border'), LBorderCol);
  D2D.DrawRoundRectOutline(ClientRect, LRadius, LBorderCol);

  case FView of
    cvMonth:
      PaintMonth(D2D);
    cvYear:
      PaintYear(D2D);
    cvDecade:
      PaintDecade(D2D);
  end;

  { 정보 패널·상태줄은 뷰와 무관하게 항상 제자리에 — 월/년/년대 어디서든 같은 자리다. }
  PaintInfoPanel(D2D);
  PaintStatusBar(D2D);

  { "오늘" 스트립은 뷰와 무관하게 항상 맨 아래에 — 년/년대 뷰에서도 한 번에 돌아올 수 있어야 한다. }
  PaintToday(D2D);
end;

procedure TMonthCalendar.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if CanFocus then
  begin
    SetFocus;
  end;

  { "오늘" 스트립 — 뷰와 무관하게 먼저 본다. GotoToday 가 월뷰로 되돌리고 날짜를 확정한다. }
  if FShowToday and TodayRect.Contains(Point(AX, AY)) then
  begin
    GotoToday;

    Exit;
  end;

  var LHitHdr := HitTestHeader(AX, AY);

  // 헤더 영역 클릭 처리
  if LHitHdr >= 0 then
  begin
    case LHitHdr of
      0:  // ◀ 이전
      begin
        case FView of
          cvMonth:
            FPageDate := IncMonth(FPageDate, -1);
          cvYear:
            FPageDate := IncYear(FPageDate, -1);
          cvDecade:
            FPageDate := IncYear(FPageDate, -10);
        end;
        Invalidate;
      end;
      1:  // 타이틀 → 드릴업
      begin
        case FView of
          cvMonth:
          begin
            FView := cvYear;
            Invalidate;
          end;
          cvYear:
          begin
            FView := cvDecade;
            Invalidate;
          end;
          // cvDecade: 더 이상 올라갈 수 없음 — 무시
        end;
      end;
      2:  // ▶ 다음
      begin
        case FView of
          cvMonth:
            FPageDate := IncMonth(FPageDate, 1);
          cvYear:
            FPageDate := IncYear(FPageDate, 1);
          cvDecade:
            FPageDate := IncYear(FPageDate, 10);
        end;
        Invalidate;
      end;
    end;
    Exit;
  end;

  // 본문 영역 클릭 처리 (드릴다운 또는 날짜 선택)
  case FView of
    cvMonth:
    begin
      var LDay := HitTestDay(AX, AY);
      if (LDay > 0) and IsInRange(LDay) then
      begin
        case FSelectMode of
          csmMulti:
          begin
            if ssShift in AShift then
            begin
              { 기준일부터 여기까지 — 기준은 그대로 두어 다시 Shift+클릭하면 늘었다 줄었다 한다. }
              SelectRange(FSelAnchor, LDay);
            end
            else
            if ssCtrl in AShift then
            begin
              { 하나씩 더하고 뺀다. 주의: 같은 날을 다시 누르면 빠져야 한다 —
                "고르기"만 되고 "빼기"가 없으면 잘못 고른 날을 되돌릴 방법이 없다. }
              SelectDate(LDay, not IsDateSelected(LDay));
              FSelAnchor := LDay;
            end
            else
            begin
              { 그냥 누르면 그 날 하나만 — 윈도우 목록과 같은 규칙이다.
                여기서부터 끌면 구간이 된다. }
              SelectRange(LDay, LDay);
              FSelAnchor := LDay;
              FRangeDragging := True;
            end;
          end;

          csmRange:
          begin
            if ssShift in AShift then
            begin
              SelectRange(FSelAnchor, LDay);
            end
            else
            begin
              FSelAnchor := LDay;
              SelectRange(LDay, LDay);
              FRangeDragging := True;
            end;
          end;
        end;

        { 주의: 끌기를 시작했으면 <b>손을 뗄 때</b> 캡처를 놓는다. 캡처가 없으면 컨트롤 밖에서
          손을 뗐을 때 MouseUp 이 오지 않아 끌기 상태가 그대로 남는다. }
        if FRangeDragging then
        begin
          MouseCapture := True;
        end;

        SetDate(LDay);

        { 끌기 중이면 확정은 MouseUp 이 낸다 — 여기서도 내면 한 번 고르는 데 두 번 온다. }
        if not FRangeDragging then
        begin
          DoDateSelect;
        end;
      end;
    end;
    cvYear:
    begin
      var LHit12Year := HitTestCell12(AX, AY);
      if LHit12Year >= 0 then
      begin
        // 셀 인덱스 → 월(1..12) → 월뷰로 드릴다운
        var LMonth := LHit12Year + 1;
        FPageDate  := EncodeDate(YearOf(FPageDate), LMonth, 1);
        FView      := cvMonth;
        Invalidate;
      end;
    end;
    cvDecade:
    begin
      var LHit12Dec := HitTestCell12(AX, AY);
      if LHit12Dec >= 0 then
      begin
        // 셀 인덱스 → 연도 → 년뷰로 드릴다운
        var LDecadeStart := (YearOf(FPageDate) div 10) * 10;
        var LYear        := LDecadeStart - 1 + LHit12Dec;
        FPageDate        := EncodeDate(LYear, MonthOf(FPageDate), 1);
        FView            := cvYear;
        Invalidate;
      end;
    end;
  end;
end;

procedure TMonthCalendar.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;

  case FView of
    cvMonth:
    begin
      case Key of
        VK_LEFT:
        begin
          var LNew := IncDay(FDate, -1);
          if IsInRange(LNew) then
          begin
            SetDate(LNew);
            NavSelect(Shift);
          end;
          Key := 0;
        end;
        VK_RIGHT:
        begin
          var LNew := IncDay(FDate, 1);
          if IsInRange(LNew) then
          begin
            SetDate(LNew);
            NavSelect(Shift);
          end;
          Key := 0;
        end;
        VK_UP:
        begin
          var LNew := IncDay(FDate, -7);
          if IsInRange(LNew) then
          begin
            SetDate(LNew);
            NavSelect(Shift);
          end;
          Key := 0;
        end;
        VK_DOWN:
        begin
          var LNew := IncDay(FDate, 7);
          if IsInRange(LNew) then
          begin
            SetDate(LNew);
            NavSelect(Shift);
          end;
          Key := 0;
        end;
        VK_PRIOR, VK_NEXT:
        begin
          // PgUp/PgDn: 선택한 날을 한 달(Ctrl 이면 한 해) 앞뒤로 — 윈도우 달력과 같다
          var LStep := 1;
          if Key = VK_PRIOR then
          begin
            LStep := -1;
          end;

          var LNew := IncMonth(FDate, LStep);
          if ssCtrl in Shift then
          begin
            LNew := IncYear(FDate, LStep);
          end;

          if IsInRange(LNew) then
          begin
            SetDate(LNew);
            NavSelect(Shift);
          end;
          Key := 0;
        end;
        VK_HOME, VK_END:
        begin
          // Home/End: 그 달의 첫날/마지막 날
          var LNew := StartOfTheMonth(FDate);
          if Key = VK_END then
          begin
            LNew := Trunc(EndOfTheMonth(FDate));
          end;

          if IsInRange(LNew) then
          begin
            SetDate(LNew);
            NavSelect(Shift);
          end;
          Key := 0;
        end;
        VK_RETURN:
        begin
          DoDateSelect;
          Key := 0;
        end;
        Ord('T'):
        begin
          // T/t: 오늘로 이동
          GotoToday;
          Key := 0;
        end;
      end;
    end;
    cvYear:
    begin
      case Key of
        VK_LEFT:
        begin
          // 셀 커서를 한 칸 왼쪽(이전 월)으로 이동
          FPageDate := IncMonth(FPageDate, -1);
          Invalidate;
          Key := 0;
        end;
        VK_RIGHT:
        begin
          // 셀 커서를 한 칸 오른쪽(다음 월)으로 이동
          FPageDate := IncMonth(FPageDate, 1);
          Invalidate;
          Key := 0;
        end;
        VK_UP:
        begin
          // 한 행 위(3칸 이전 월)로 이동
          FPageDate := IncMonth(FPageDate, -3);
          Invalidate;
          Key := 0;
        end;
        VK_DOWN:
        begin
          // 한 행 아래(3칸 다음 월)로 이동
          FPageDate := IncMonth(FPageDate, 3);
          Invalidate;
          Key := 0;
        end;
        VK_RETURN:
        begin
          // Enter: 현재 커서 월로 월뷰 드릴다운
          FView := cvMonth;
          Invalidate;
          Key := 0;
        end;
      end;
    end;
    cvDecade:
    begin
      case Key of
        VK_LEFT:
        begin
          // 셀 커서를 한 칸 왼쪽(이전 연도)으로 이동
          FPageDate := IncYear(FPageDate, -1);
          Invalidate;
          Key := 0;
        end;
        VK_RIGHT:
        begin
          // 셀 커서를 한 칸 오른쪽(다음 연도)으로 이동
          FPageDate := IncYear(FPageDate, 1);
          Invalidate;
          Key := 0;
        end;
        VK_UP:
        begin
          // 한 행 위(3칸 이전 연도)로 이동
          FPageDate := IncYear(FPageDate, -3);
          Invalidate;
          Key := 0;
        end;
        VK_DOWN:
        begin
          // 한 행 아래(3칸 다음 연도)로 이동
          FPageDate := IncYear(FPageDate, 3);
          Invalidate;
          Key := 0;
        end;
        VK_RETURN:
        begin
          // Enter: 현재 커서 연도로 년뷰 드릴다운
          FView := cvYear;
          Invalidate;
          Key := 0;
        end;
      end;
    end;
  end;
end;

function TMonthCalendar.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  if FView <> cvMonth then
  begin
    Exit(inherited DoMouseWheel(AShift, AWheelDelta, AMousePos));
  end;

  { 위로 굴리면(양수) 이전 달 }
  if AWheelDelta > 0 then
  begin
    FPageDate := IncMonth(FPageDate, -1);
  end
  else
  begin
    FPageDate := IncMonth(FPageDate, 1);
  end;

  Invalidate;
  Result := True;
end;

procedure TMonthCalendar.DoExit;
begin
  inherited;
  // 포커스를 잃으면(다른 곳 클릭 등) 드릴업(년/년대) 상태를 월뷰로 되돌린다.
  if FView <> cvMonth then
  begin
    FView := cvMonth;
    Invalidate;
  end;
end;

procedure TMonthCalendar.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;
  Invalidate;
end;

{$ENDREGION}

{$REGION 'TMonthCalendar UIA'}
function TMonthCalendar.UIARole: TUIARole;
begin
  Result := urCalendar;
end;

function TMonthCalendar.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TMonthCalendar.UIAValue: string;
begin
  // 현재 선택된 날짜의 표시 텍스트.
  Result := DateToStr(FDate);
end;

function TMonthCalendar.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue];
end;

function TMonthCalendar.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TMonthCalendar.UIAInvoke;
begin
  // 달력 루트는 Invoke 대상 아님(no-op).
end;

function TMonthCalendar.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TMonthCalendar.UIAToggle;
begin
  // no-op.
end;

function TMonthCalendar.UIAReadOnly: Boolean;
begin
  // Value 는 선택 날짜 표시용(읽기 전용). 날짜 변경은 셀 클릭/키보드로 수행.
  Result := True;
end;

procedure TMonthCalendar.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TMonthCalendar.UIAElements: TUIAElements;
begin
  Result := nil;

  { 일자 셀은 월 보기에서만 존재한다. 연/십년 보기는 드릴다운 격자라 날짜가 아니다. }
  if FView <> cvMonth then
  begin
    Exit;
  end;

  var LStart := GridStartDate;

  { 6주 x 7일 고정 격자 — CellRectAt·HitTestDay 와 같은 배치다(그리기·클릭·자동화 일치). }
  SetLength(Result, 42);
  for var LRow := 0 to 5 do
  begin
    for var LCol := 0 to 6 do
    begin
      var LIdx := LRow * 7 + LCol;
      var LDate := IncDay(LStart, LIdx);
      var LRect := CellRectAt(LRow, LCol);
      var LTopLeft := ClientToScreen(LRect.TopLeft);
      var LBotRight := ClientToScreen(LRect.BottomRight);

      Result[LIdx] := Default(TUIAElement);
      Result[LIdx].Id := LIdx;
      Result[LIdx].ParentId := -1;
      Result[LIdx].Role := urCell;
      { 이름은 <b>날짜 전체</b>다 — 화면에는 일(日)만 보이지만 그 숫자만 읽어 주면
        어느 달인지 알 수 없다(격자 앞뒤로 이웃 달이 섞여 있다). }
      Result[LIdx].Name := DateToStr(LDate);
      Result[LIdx].Value := IntToStr(DayOf(LDate));
      Result[LIdx].Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      Result[LIdx].Row := LRow;
      Result[LIdx].Col := LCol;
      Result[LIdx].Level := 0;
      Result[LIdx].Selected := SameDate(LDate, FDate);
      { 범위 밖 날짜는 클릭해도 선택되지 않는다(MouseUp 의 IsInRange) — 그대로 보고한다. }
      Result[LIdx].Enabled := Enabled and IsInRange(LDate);
      Result[LIdx].Patterns := [upInvoke, upSelectionItem, upGridItem];
    end;
  end;
end;

procedure TMonthCalendar.UIAElementInvoke(const AId: Integer);
begin
  { 주의: 클릭(MouseUp)과 같은 경로 — SetDate 후 DoDateSelect. 따로 흉내 내면 갈라진다.
    범위 밖 날짜를 걸러 내는 IsInRange 검사까지 그대로 가져온다. }
  if not Enabled then
  begin
    Exit;
  end;

  if (FView <> cvMonth) or (AId < 0) or (AId > 41) then
  begin
    Exit;
  end;

  var LDate := IncDay(GridStartDate, AId);
  if not IsInRange(LDate) then
  begin
    Exit;
  end;

  SetDate(LDate);
  DoDateSelect;
end;

procedure TMonthCalendar.UIAElementSelect(const AId: Integer);
begin
  // 날짜 선택 = 날짜 활성화와 같다(클릭 경로 재사용).
  UIAElementInvoke(AId);
end;

procedure TMonthCalendar.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // no-op.
end;

function TMonthCalendar.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TMonthCalendar.UIASelectSelf;
begin
  // no-op.
end;

procedure TMonthCalendar.UIAElementToggle(const AId: Integer);
begin
  // no-op.
end;

function TMonthCalendar.UIARange: TUIARange;
begin
  // RangeValue 패턴 미지원 — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TMonthCalendar.UIARangeSetValue(const AValue: Double);
begin
  // no-op.
end;

function TMonthCalendar.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원.
  Result := False;
end;

procedure TMonthCalendar.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;
{$ENDREGION}

{$REGION 'TMonthCalendar (INavigateTarget)'}
function TMonthCalendar.CanNavigate(ACommand: TNavigateCommand): Boolean;
begin
  Result := ACommand in [nvPrior, nvNext, nvToday];
end;

procedure TMonthCalendar.ExecuteNavigate(ACommand: TNavigateCommand);
begin
  { 이전·다음은 한 달씩 — 달력이 한 화면에 보여 주는 단위다. }
  case ACommand of
    nvPrior:
      Date := IncMonth(Date, -1);
    nvNext:
      Date := IncMonth(Date, 1);
    nvToday:
      GotoToday;
  end;
end;
{$ENDREGION}

var
  MonthCalendarResStrings: array[0..13] of TResStringItem;

initialization
  MonthCalendarResStrings[0].Res := @SMonthCalendarInfoCaptionFormat; MonthCalendarResStrings[0].Name := 'SMonthCalendarInfoCaptionFormat';
  MonthCalendarResStrings[1].Res := @SMonthCalendarYearMonthTitleFormat; MonthCalendarResStrings[1].Name := 'SMonthCalendarYearMonthTitleFormat';
  MonthCalendarResStrings[2].Res := @SMonthCalendarYearTitleFormat; MonthCalendarResStrings[2].Name := 'SMonthCalendarYearTitleFormat';
  MonthCalendarResStrings[3].Res := @SMonthCalendarMonthCellFormat; MonthCalendarResStrings[3].Name := 'SMonthCalendarMonthCellFormat';
  MonthCalendarResStrings[4].Res := @SMonthCalendarLunarMonthFormat; MonthCalendarResStrings[4].Name := 'SMonthCalendarLunarMonthFormat';
  MonthCalendarResStrings[5].Res := @SMonthCalendarLunarLeapMonthFormat; MonthCalendarResStrings[5].Name := 'SMonthCalendarLunarLeapMonthFormat';
  MonthCalendarResStrings[6].Res := @SMonthCalendarTodaySuffix; MonthCalendarResStrings[6].Name := 'SMonthCalendarTodaySuffix';
  MonthCalendarResStrings[7].Res := @SMonthCalendarWeekDaySun; MonthCalendarResStrings[7].Name := 'SMonthCalendarWeekDaySun';
  MonthCalendarResStrings[8].Res := @SMonthCalendarWeekDayMon; MonthCalendarResStrings[8].Name := 'SMonthCalendarWeekDayMon';
  MonthCalendarResStrings[9].Res := @SMonthCalendarWeekDayTue; MonthCalendarResStrings[9].Name := 'SMonthCalendarWeekDayTue';
  MonthCalendarResStrings[10].Res := @SMonthCalendarWeekDayWed; MonthCalendarResStrings[10].Name := 'SMonthCalendarWeekDayWed';
  MonthCalendarResStrings[11].Res := @SMonthCalendarWeekDayThu; MonthCalendarResStrings[11].Name := 'SMonthCalendarWeekDayThu';
  MonthCalendarResStrings[12].Res := @SMonthCalendarWeekDayFri; MonthCalendarResStrings[12].Name := 'SMonthCalendarWeekDayFri';
  MonthCalendarResStrings[13].Res := @SMonthCalendarWeekDaySat; MonthCalendarResStrings[13].Name := 'SMonthCalendarWeekDaySat';
  RegisterLangStrings('Vcl.MonthCalendar', MonthCalendarResStrings);
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TMonthCalendar]);

finalization
  UnregisterLangStrings(MonthCalendarResStrings);

end.
