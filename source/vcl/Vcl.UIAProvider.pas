// Vcl.UIAProvider.pas
//
// Unit underlying the UI Automation (UIA) providers for platform controls.
// Exposes platform custom controls to the Windows UI Automation tree through a COM bridge
// (IRawElementProviderSimple/Fragment/FragmentRoot).
//
// - IAccessibleControl: opt-in interface a control implements to provide its own UIA semantics (role, name,
//   value, patterns and so on).
// - TUIAProvider: root provider for answering WM_GETOBJECT (single element = no children).
//   WM_GETOBJECT handling is done inline by the consumer (Vcl.Controls.TCustomControl.WMGetObject).

unit Vcl.UIAProvider;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,   { TMessage — TUIAHost.HandleGetObject }
  Winapi.ActiveX,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.UIAutomation;
{$ENDREGION}

type
  /// <summary>UIA control role. Specifies which UIA ControlType a platform control exposes itself as.</summary>
  TUIARole = (
    urPane,
    urGroup,
    urButton,
    urEdit,
    urText,
    urCheckBox,
    urRadioButton,
    urComboBox,
    urList,
    urListItem,
    urDataGrid,
    urDataItem,
    urCell,
    urTree,
    urTreeItem,
    urTab,
    urTabItem,
    urSlider,
    urProgressBar,
    urScrollBar,
    urCustom,
    urDocument,
    urImage,
    urTable,
    urCalendar,
    urToolBar,
    urMenuBar,
    urMenu,
    urStatusBar,
    urMenuItem,
    urTitleBar,
    // Header area (container) of a grid/list and individual column headers. Added after the existing roles to avoid
// changing ordinals.
    urHeader,
    urHeaderItem,
    /// <summary>Pure decoration such as separators and borders. Neither a target of operation nor of reading.</summary>
    /// <remarks>
    ///   Warning: with this role the provider answers <c>IsControlElement</c> and <c>IsContentElement</c> as False,
    ///   so it drops out of assistive technology traversal. Hiding is accessibility work too — reading out
    ///   meaningless things buries the important ones, and an agent gets more candidates and picks wrong.
    /// </remarks>
    urSeparator
  );

  /// <summary>Kinds of UIA patterns a platform control supports.</summary>
  TUIAPattern = (
    upInvoke,
    upValue,
    upToggle,
    upSelection,
    upSelectionItem,
    upGrid,
    { Warning: same as upText — GetPatternProvider does not handle it. Implement before advertising.
      (No control advertises it now. tools/check-uia-patterns.py cross-checks.) }
    upGridItem,
    upExpandCollapse,
    upRangeValue,
    upScroll,
    { Warning: not implemented yet — do not advertise it. GetPatternProvider does not handle this value, so if
      advertised a client believes TextPattern exists, requests it and fails. A silent defect neither the compiler
      nor the gate catches. Use it after implementing ITextProvider. }
    upText
  );
  /// <summary>Set of UIA pattern kinds to advertise. For a pattern not advertised, GetPatternProvider returns
/// nil.</summary>
  TUIAPatterns = set of TUIAPattern;

  /// <summary>Toggle (check box and so on) state.</summary>
  TUIAToggle = (
    utOff,
    utOn,
    utIndeterminate
  );

  /// <summary>Scroll increment of the Scroll pattern (platform enumeration corresponding to UIA ScrollAmount).</summary>
  TUIAScrollAmount = (
    saNoAmount,
    saSmallDecrement,
    saLargeDecrement,
    saSmallIncrement,
    saLargeIncrement
  );

  /// <summary>
  /// Bundle of scroll state needed by the Scroll pattern (IScrollProvider).
  /// Percent and view size are in the 0 to 100 range per the UIA convention; if the axis cannot scroll, percent is
  /// reported as <c>UIA_ScrollPatternNoScroll</c> (-1) and view size as 100.
  /// </summary>
  TUIAScrollInfo = record
    HorizontallyScrollable: Boolean;
    VerticallyScrollable: Boolean;
    HorizontalScrollPercent: Double;
    VerticalScrollPercent: Double;
    HorizontalViewSize: Double;
    VerticalViewSize: Double;
  end;

  /// <summary>UIA metadata of one logical element (cell, item and so on) inside a control.</summary>
  TUIAElement = record
    Id: Integer;
    Role: TUIARole;
    Name: string;
    Value: string;
    AutomationId: string; // UIA AutomationId. Not reported (VT_EMPTY) if an empty string — zero-fill safe by design, so
                          // existing producers that do not fill this field (grid cells and so on) are as before.
    Bounds: TRect;
    Patterns: TUIAPatterns;
    Row: Integer;
    Col: Integer;
    Selected: Boolean;
    Checked: Boolean;     // Check state of check box style items (default False, no effect on existing consumers)
    Editable: Boolean;    // Whether writing the item value (ValuePattern.SetValue) is allowed.
                          // Warning: zero-fill safe design: Default(TUIAElement) is False = read-only, so
                          // existing producers that do not fill this field report read-only as before
                          // (named inverted on purpose so that the default is not on the "dangerous side", as with
                          // ParentId).
    Enabled: Boolean;     // Enabled state of the item. Warning: the zero fill of Default(TUIAElement) is False, so
                          // every producer that creates an element must set it explicitly (True or the real value).
                          // If not set, the fragment is misreported as disabled.
    Focused: Boolean;     // Whether this item now has keyboard focus (UIA HasKeyboardFocus).
                          // Warning: zero-fill safe design: Default is False = "no focus", so existing producers that
                          // do not fill this field report as before (no regression).

    // Tree hierarchy/expansion state (list and flat elements keep the defaults, not applicable). Existing grid consumers
// may leave it unfilled.
    Level: Integer;       // Tree depth (-1=not applicable)
    Expandable: Boolean;  // Whether the node is expandable
    Expanded: Boolean;    // Whether currently expanded
    ParentId: Integer;    // Id of the tree parent element (-1=root/not applicable)
    HelpText: string;     // UIA HelpText (tooltip). Warning: zero-fill safe — not reported if an empty string, so
                          // existing producers that do not fill this field are as before.
                          // Tags are stripped when the fragment passes it to UIA, so put the original hint as is.
  end;
  TUIAElements = TArray<TUIAElement>;

  /// <summary>
  /// Bundle of values needed by the RangeValue pattern (IRangeValueProvider). To keep the interface from bloating,
  /// value, minimum, maximum and increments are bundled in one record and returned as
  /// <see cref="IAccessibleControl.UIARange"/>. A control that does not support the RangeValue pattern just returns
  /// the default (Default(TUIARange), all 0/True), and in fact if <see cref="TUIAPatterns"/> does not contain
  /// upRangeValue, GetPatternProvider skips the query altogether.
  /// </summary>
  TUIARange = record
    Value: Double;
    Min: Double;
    Max: Double;
    SmallChange: Double;
    LargeChange: Double;
    ReadOnly: Boolean;
  end;

  /// <summary>
  /// Lightweight opt-in interface a control implements when it provides the UIA AutomationId itself.
  /// Why it is separate instead of widening <see cref="IAccessibleControl"/>: that interface has more than 70
  /// implementing controls, and extending the contract would mean changing them all. The provider queries it
  /// optionally with <c>Supports</c>, and if not implemented (or empty) falls back to the component <c>Name</c>.
  /// </summary>
  IUIAAutomationId = interface
    ['{3F2A1C64-9E5B-4D77-8A31-6C0E2B4F91D5}']
    /// <summary>UIA AutomationId property value (if an empty string the provider falls back to the component
/// Name).</summary>
    function UIAAutomationId: string;
  end;

  /// <summary>
  ///   Tells that this control serves as the name of another control (a label).
  /// </summary>
  /// <remarks>
  ///   Warning: this is the proper place to give a name to a box without a caption. Combos, text boxes and sliders
  ///   have no name of their own to say, so without this they fall back to <c>Hint</c>, and without that to the
  ///   component name — a screen reader then reads something like "F Cmb Device".
  ///
  ///   Warning: using <c>Hint</c> as the name collides in two ways: (1) <c>ShowHint</c> is on by default, so just
  ///   hovering shows a tooltip; (2) the same text goes into both <c>Name</c> and <c>HelpText</c>, so a screen
  ///   reader reads it twice.
  ///
  ///   Warning: there is nothing new to add in the designer — the label's <c>FocusControl</c> is a value already
  ///   connected for the Alt accelerator. That connection is used for the name too.
  /// </remarks>
  /// <seealso cref="IUIALabelHost"/>
  IUIALabelFor = interface
    ['{7A5C1E42-9D31-4B6A-8C0F-2E4B7D915AC3}']
    /// <summary>Target the name is given to. <c>nil</c> if none.</summary>
    function UIALabelTarget: TWinControl;
    /// <summary>Name to give the target (the caption without the accelerator <c>&amp;</c>).</summary>
    function UIALabelText: string;
  end;

  /// <summary>Container that names the controls inside it (the field box <c>TFieldBox</c> of an input form).</summary>
  /// <remarks>
  ///   Warning: for when one label has two or more inputs — with <see cref="IUIALabelFor"/> only the first input
  ///   gets the name and the later ones become unnamed boxes. It is asked before the control's own name (usually
  ///   <c>Hint</c>).
  /// </remarks>
  IUIALabelHost = interface
    ['{52D8E3B7-6C0A-4B19-9F4E-A1C7D03E8B66}']
    /// <summary>Name of a control inside. An empty string for one with its own caption (button, check box).</summary>
    function UIALabelOf(AControl: TControl): string;
  end;

  /// <summary>
  ///   Opt-in interface a control implements to report the UIA <c>AccessKey</c> (for example <c>Alt+C</c>).
  /// </summary>
  /// <remarks>
  ///   The reason it is separate instead of widening <see cref="IAccessibleControl"/> is the same as for
  ///   <see cref="IUIAAutomationId"/>. The value is usually made with <see cref="UIACaptionAccessKey"/>.
  /// </remarks>
  IUIAAccessKey = interface
    ['{C4E1B7A2-5D93-4F0E-9B6A-1F2D8C3E7A40}']
    /// <summary>UIA AccessKey property value. An empty string if none.</summary>
    function UIAAccessKey: string;
  end;

  /// <summary>
  /// Opt-in interface platform controls implement to provide UIA semantics.
  /// If a control implements it, TUIAProvider queries role, name, value and patterns through it; if not, the basic
  /// fallback (Hint/Name, urPane) is used.
  /// </summary>
  IAccessibleControl = interface
    ['{66B79D45-0720-40F4-912D-13C43E0EA52B}']
    /// <summary>UIA role of the control (source of the ControlType mapping).</summary>
    function  UIARole: TUIARole;
    /// <summary>UIA Name property value.</summary>
    function  UIAName: string;
    /// <summary>Current value of the UIA Value pattern.</summary>
    function  UIAValue: string;
    /// <summary>Set of UIA patterns the control supports.</summary>
    function  UIAPatterns: TUIAPatterns;
    /// <summary>Whether the control is enabled (IsEnabled).</summary>
    function  UIAEnabled: Boolean;
    /// <summary>Executes the Invoke pattern (button click and so on).</summary>
    procedure UIAInvoke;
    /// <summary>Current state of the Toggle pattern.</summary>
    function  UIAToggleState: TUIAToggle;
    /// <summary>Switches the state of the Toggle pattern.</summary>
    procedure UIAToggle;
    /// <summary>Whether the Value pattern is read-only.</summary>
    function  UIAReadOnly: Boolean;
    /// <summary>Sets the value of the Value pattern.</summary>
    /// <param name="AValue">New value to set.</param>
    procedure UIASetValue(const AValue: string);
    /// <summary>List of the logical elements (cells, items and so on) inside the control.</summary>
    function  UIAElements: TUIAElements;
    /// <summary>Invokes the given inner element.</summary>
    /// <param name="AId">Target element Id.</param>
    procedure UIAElementInvoke(const AId: Integer);
    /// <summary>Selects the given inner element.</summary>
    /// <param name="AId">Target element Id.</param>
    procedure UIAElementSelect(const AId: Integer);
    /// <summary>Expands or collapses the given inner element (tree node and so on). A no-op for controls that do not
/// support it.</summary>
    /// <param name="AId">Target element Id.</param>
    /// <param name="AExpand">True=expand, False=collapse.</param>
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    /// <summary>Selection state when this control itself is a selection item (radio and so on). False for controls it
/// does not apply to.</summary>
    function  UIASelected: Boolean;
    /// <summary>Selects this control itself as a selection item (radio check and so on). A no-op for controls it does
/// not apply to.</summary>
    procedure UIASelectSelf;
    /// <summary>Switches the toggle (check) state of the given inner element. A no-op for controls that do not support
/// it.</summary>
    /// <param name="AId">Target element Id.</param>
    procedure UIAElementToggle(const AId: Integer);
    /// <summary>Current value bundle of the RangeValue pattern (IRangeValueProvider). A control that does not support
    /// it returns the default (Default(TUIARange)) (harmless — not queried when upRangeValue is not
    /// advertised).</summary>
    function  UIARange: TUIARange;
    /// <summary>Handles a SetValue request of the RangeValue pattern (clamped to the range, then applied). A no-op for
    /// unsupporting or read-only controls.</summary>
    /// <param name="AValue">New value to set.</param>
    procedure UIARangeSetValue(const AValue: Double);
    /// <summary>Expanded state of the ExpandCollapse pattern (IExpandCollapseProvider) of this control (root) itself,
    /// such as whether a combo box is dropped down. Fixed False for unsupporting controls (harmless — not queried
    /// when upExpandCollapse is not advertised).</summary>
    function  UIAExpanded: Boolean;
    /// <summary>Expands or collapses this control (root) itself (opening and closing a combo box drop-down and so on).
    /// A no-op for unsupporting controls.</summary>
    /// <param name="AExpand">True=Expand, False=Collapse.</param>
    procedure UIAExpandSelf(const AExpand: Boolean);
  end;

  /// <summary>
  /// Extension interface that list type controls supporting multiple selection optionally implement together with
  /// <see cref="IAccessibleControl"/>. CanSelectMultiple of the SelectionPattern reflects the real value according
  /// to whether this interface is implemented (Supports). Controls that do not implement it report False as before.
  /// </summary>
  IAccessibleMultiSelect = interface
    ['{B0C75D8B-25D4-4253-85F5-694DDE2B9897}']
    /// <summary>Whether this control currently allows multiple selection (for example FMultiSelect).</summary>
    function UIACanSelectMultiple: Boolean;
  end;

  /// <summary>
  ///   Extension interface that a control reporting the selection state independently of the viewport optionally
  ///   implements together with <see cref="IAccessibleControl"/>.
  /// </summary>
  /// <remarks>
  ///   By convention in this library <c>UIAElements</c> holds only the elements on screen, for performance.
  ///   But if <c>ISelectionProvider.GetSelection</c> walks that snapshot, selections outside the scroll area are
  ///   left out entirely — automation reads "no selection".
  ///   <para>If this interface is implemented, the provider answers with the elements received from here instead of
  ///   the snapshot. A selection is usually a few items, so this is far cheaper than a full snapshot.</para>
  ///   <para>Controls that do not implement it walk the snapshot as before (no regression).</para>
  /// </remarks>
  IAccessibleSelectionState = interface
    ['{5D3E9A47-1C86-4B02-9F5D-7A24E8B0C316}']
    /// <summary>All currently selected elements, including those off screen.</summary>
    /// <returns>Array of selected elements. An empty array if nothing is selected.</returns>
    function UIASelectedElements: TUIAElements;
  end;

  /// <summary>Optional interface for writing inner element values. Controls that do not implement it do not support
/// value writing.</summary>
  IAccessibleEditable = interface
    ['{9C1D4E3A-5B77-42F0-9E58-1D6B0C7A4F82}']
    /// <summary>Sets a new value on the given inner element (using the official commit path). Read-only and disabled
/// elements are ignored (no-op).</summary>
    /// <param name="AId">Target element Id.</param>
    /// <param name="AValue">New value to set.</param>
    procedure UIAElementSetValue(const AId: Integer; const AValue: string);
  end;

  /// <summary>
  /// Extension interface that grid type controls optionally implement together with <see cref="IAccessibleControl"/>.
  /// It reports the row and column counts of IGridProvider as the actual totals of the control, and provides a path
  /// to realize (scroll to) off-screen cells.
  /// </summary>
  /// <remarks>
  /// Controls that do not implement it fall back to max(Row/Col)+1 of the element snapshot as before (no
  /// regression). The snapshot holds only visible elements, so that value changes with the scroll position — a grid
  /// must implement this interface.
  /// </remarks>
  IAccessibleGrid = interface
    ['{2E7B8A15-6F04-4C9B-B3D1-0A5E9C2F7B64}']
    /// <summary>Total number of rows of the grid (independent of the scroll position).</summary>
    function  UIAGridRowCount: Integer;
    /// <summary>Total number of columns of the grid (including hidden columns — the same as the element Row/Col index
/// space).</summary>
    function  UIAGridColumnCount: Integer;
    /// <summary>Scrolls so that the given (row, column) cell is visible on screen (the selection state does not
/// change).</summary>
    /// <param name="ARow">Target row (the same coordinate system as Row of the element snapshot).</param>
    /// <param name="ACol">Target column.</param>
    procedure UIAGridScrollCellIntoView(const ARow, ACol: Integer);
  end;

  /// <summary>
  /// Extension interface that scrollable controls optionally implement together with
  /// <see cref="IAccessibleControl"/> (the source of the Scroll pattern = IScrollProvider and the ScrollItem
  /// pattern = IScrollItemProvider).
  /// </summary>
  /// <remarks>
  /// The provider attaches the Scroll pattern only to controls that have <c>upScroll</c> in <c>UIAPatterns</c> and
  /// implement this interface (if either is missing the pattern is not advertised — prevents dead patterns).
  /// </remarks>
  IAccessibleScroll = interface
    ['{7A4F0C36-9B21-4D58-8E0A-3C6D1B7E52F9}']
    /// <summary>Current scroll state (whether possible, percent, view size).</summary>
    function  UIAScrollInfo: TUIAScrollInfo;
    /// <summary>Scrolls by the given increment.</summary>
    /// <param name="AHorz">Horizontal increment (saNoAmount=no change).</param>
    /// <param name="AVert">Vertical increment (saNoAmount=no change).</param>
    procedure UIAScroll(const AHorz, AVert: TUIAScrollAmount);
    /// <summary>Sets the scroll position in percent (0 to 100). A negative value (UIA_ScrollPatternNoScroll) means no
/// change on that axis.</summary>
    /// <param name="AHorzPercent">Horizontal position (0 to 100); kept if negative.</param>
    /// <param name="AVertPercent">Vertical position (0 to 100); kept if negative.</param>
    procedure UIAScrollToPercent(const AHorzPercent, AVertPercent: Double);
    /// <summary>Scrolls so that the given inner element is visible on screen (the selection state does not
/// change).</summary>
    /// <param name="AId">Target element Id.</param>
    procedure UIAElementScrollIntoView(const AId: Integer);
  end;

  /// <summary>
  /// Extension interface that controls able to move keyboard focus to an inner logical element (cell, item)
  /// optionally implement together with <see cref="IAccessibleControl"/> (the element version of
  /// IRawElementProviderFragment.SetFocus).
  /// </summary>
  /// <remarks>
  /// For controls that do not implement it, fragment SetFocus is a no-op (S_OK) as before (no regression). An
  /// implementing control must give window focus to itself, then make that element the current item (the current
  /// cell of a grid and so on), and report that state in the <c>Focused</c> field of the element snapshot
  /// (HasKeyboardFocus).
  /// </remarks>
  IAccessibleFocus = interface
    ['{5D3E6B21-08AF-4C1E-9B72-4E1F8A0D63C7}']
    /// <summary>Gives keyboard focus to the given inner element (control focus + moving the current item). A no-op for
/// elements it does not apply to.</summary>
    /// <param name="AId">Target element Id.</param>
    procedure UIAElementSetFocus(const AId: Integer);
  end;

  /// <summary>
  /// Extension interface that controls able to actually add to or remove from the selection set of inner logical
  /// elements (cells, rows, items) optionally implement together with <see cref="IAccessibleControl"/>
  /// (AddToSelection / RemoveFromSelection of the SelectionItemPattern).
  /// </summary>
  /// <remarks>
  /// For controls that do not implement it, AddToSelection is demoted to a single Select as before, and
  /// RemoveFromSelection returns <c>UIA_E_INVALIDOPERATION</c> instead of a false success (honestly reporting that
  /// nothing was actually done).
  /// </remarks>
  IAccessibleSelectionEdit = interface
    ['{4A9F2D70-3C18-4E6B-9F45-8B27C1E0D5A3}']
    /// <summary>Adds the given element to the current selection set.</summary>
    /// <param name="AId">Target element Id.</param>
    /// <returns>True if actually added to the selection. False when multiple selection is not allowed, for a wrong
    ///   Id and so on (the caller reports failure).</returns>
    function UIAElementAddToSelection(const AId: Integer): Boolean;
    /// <summary>Removes the given element from the current selection set.</summary>
    /// <param name="AId">Target element Id.</param>
    /// <returns>True if actually removed from the selection. False if it cannot be deselected (the current item and
    ///   so on) or for a wrong Id.</returns>
    function UIAElementRemoveFromSelection(const AId: Integer): Boolean;
  end;

  /// <summary>Result of handling a request to add or remove element selection.</summary>
  TUIASelectResult = (
    usrNotSupported,  // The control does not implement IAccessibleSelectionEdit
    usrFailed,        // Implemented but refused (multiple selection not allowed and so on)
    usrOk             // Handled
  );

  /// <summary>Cell fragment (inner element of a composite control) — forward declaration.</summary>
  TUIAFragment = class;

  /// <summary>
  ///   Common ancestor of the root providers returned for <c>WM_GETOBJECT</c>.
  /// </summary>
  /// <remarks>
  ///   There are two kinds of root — <see cref="TUIAProvider"/> for controls and <see cref="TUIAFormProvider"/> for
  ///   forms. Their implementations are completely different, but seen from the hosting side, the way they are
  ///   created (one target control) and released (<c>Invalidate</c>) is the same.
  ///   Only that common part is gathered here, so that <see cref="TUIAHost"/> handles both with one class
  ///   reference.
  ///   <para>Warning: <c>Invalidate</c> must be called before the target is destroyed — otherwise a UIA client
  ///   comes in through an already freed control, causing UAF.</para>
  /// </remarks>
  TUIARootProvider = class(TInterfacedObject)
  public
    /// <summary>Created with the target control (not owned).</summary>
    /// <param name="AControl">Target to expose. Kept only as a raw reference.</param>
    constructor Create(AControl: TWinControl); virtual;

    /// <summary>Cuts the target reference. Afterwards every query answers that there is no element.</summary>
    procedure Invalidate; virtual; abstract;
  end;

  /// <summary>Root provider class reference — <see cref="TUIAHost"/> creates with it.</summary>
  TUIARootProviderClass = class of TUIARootProvider;

  /// <summary>
  /// Root UIA provider of a platform control, returned for WM_GETOBJECT.
  /// It implements the three IRawElementProviderSimple/Fragment/FragmentRoot; a single element control acts as a
  /// root without children, and a composite control (IAccessibleControl.UIAElements not empty) as a grid
  /// FragmentRoot (IGridProvider) + on-demand cell fragment tree.
  /// </summary>
  /// <remarks>
  /// Derived from TInterfacedObject, so the interface references of the UIA framework manage its lifetime.
  /// FControl is a non-owning raw reference (weak in intent), and when the target control is destroyed Invalidate
  /// must be called to set FControl to nil (all methods have a nil guard).
  /// Cell fragments are created on demand and hold the root by interface to keep the root alive
  /// (one way, root→cell, no circular reference).
  /// </remarks>
  TUIAProvider = class(TUIARootProvider, IRawElementProviderSimple,
    IRawElementProviderFragment, IRawElementProviderFragmentRoot,
    IInvokeProvider, IValueProvider, IToggleProvider, IGridProvider, ITableProvider, IItemContainerProvider,
    ISelectionProvider, ISelectionItemProvider, IRangeValueProvider,
    IExpandCollapseProvider, IScrollProvider)
  strict private
    FControl: TWinControl;
    { Short-lived cache of the element snapshot. Read and written only inside closures on the main thread (see
  SnapshotElements). }
    FSnapshot: TUIAElements;
    FSnapshotTick: UInt64;
    FSnapshotValid: Boolean;
    { Mark saying to discard the cache (interlocked 0/1) — set by the UIA thread and collected by the main thread. }
    FSnapshotStale: Integer;
    function  Acc(out AAcc: IAccessibleControl): Boolean;
    function  RootAutomationId: string;
    function  RootName: string;
    function  RootRole: TUIARole;
    /// <summary>Total row and column counts of the control (IAccessibleGrid). Returns False if not implemented and the
/// snapshot fallback is used.</summary>
    function  GridCounts(out ARowCount, AColCount: Integer): Boolean;
    /// <summary>Current scroll state of the control (IAccessibleScroll). The default "cannot scroll" if not
/// implemented.</summary>
    function  ScrollInfo: TUIAScrollInfo;
    /// <summary>Appends child controls without HWND (labels and so on) to the element snapshot. Must be called on the
/// main thread.</summary>
    procedure AppendGraphicChildren(var AElements: TUIAElements);
  strict protected
    /// <summary>Exposed target. <c>nil</c> after <c>Invalidate</c>.</summary>
    /// <remarks>
    ///   Warning: <c>FControl</c> is kept <c>strict private</c> — if a descendant assigns it, the lifetime
    ///   convention (cut only by <c>Invalidate</c>) breaks. Only reading is opened.
    /// </remarks>
    function  Control: TWinControl;
  public
    /// <summary>Creates a provider for the given control.</summary>
    /// <param name="AControl">Control to expose (not owned).</param>
    constructor Create(AControl: TWinControl); override;
    /// <summary>Call when the target control is destroyed to invalidate the internal reference (afterwards all methods
/// return UIA_E_ELEMENTNOTAVAILABLE).</summary>
    procedure Invalidate; override;
    /// <summary>Returns whether the target control is still valid (before Invalidate). Any thread (atomic pointer nil
/// check).</summary>
    function  IsControlValid: Boolean;
    /// <summary>Parent of the elements: the control's UIA element (of the Vcl.Automation tree), or this root itself if
/// there is none.</summary>
    function  ParentFragment: IRawElementProviderFragment;
    /// <summary>Element of the first control the control holds. It comes after the inner elements (nil if
/// none).</summary>
    function  FirstChildControl: IRawElementProviderFragment;
    /// <summary>Queries the inner element (cell) snapshot of the target control on the main thread and returns it by
/// value copy.</summary>
    function  SnapshotElements: TUIAElements;
    /// <summary>Makes the cached element snapshot be discarded — called right after an accessibility action changes the
/// control.</summary>
    procedure MarkSnapshotStale;
    /// <summary>Selects the inner element of the given Id (marshalled to the main thread).</summary>
    /// <param name="AId">Target element Id.</param>
    procedure SelectElement(const AId: Integer);
    /// <summary>Runs AProc on the main thread after the UIA request ends (so that a modal does not block the
/// request).</summary>
    procedure RunLater(AProc: TThreadProcedure);
    /// <summary>Invokes (activates) the inner element of the given Id (marshalled to the main thread).</summary>
    /// <param name="AId">Target element Id.</param>
    procedure InvokeElement(const AId: Integer);
    /// <summary>Expands or collapses the inner element of the given Id (marshalled to the main thread).</summary>
    /// <param name="AId">Target element Id.</param>
    /// <param name="AExpand">True=expand, False=collapse.</param>
    procedure ExpandElement(const AId: Integer; AExpand: Boolean);
    /// <summary>Toggles (switches the check of) the inner element of the given Id (marshalled to the main
/// thread).</summary>
    /// <param name="AId">Target element Id.</param>
    procedure ToggleElement(const AId: Integer);
    /// <summary>Sets a value on the inner element of the given Id (marshalled to the main thread).</summary>
    /// <param name="AId">Target element Id.</param>
    /// <param name="AValue">New value to set.</param>
    /// <returns>True if the control implements <see cref="IAccessibleEditable"/> and handled it without an
    ///   exception.</returns>
    function  SetElementValue(const AId: Integer; const AValue: string): Boolean;
    /// <summary>Scrolls so that the inner element of the given Id is visible (marshalled to the main
/// thread).</summary>
    /// <param name="AId">Target element Id.</param>
    /// <returns>True if the control implements <see cref="IAccessibleScroll"/>.</returns>
    function  ScrollElementIntoView(const AId: Integer): Boolean;
    /// <summary>Whether the target control implements <see cref="IAccessibleScroll"/> (gate for advertising the
/// ScrollItem pattern).</summary>
    function  SupportsScroll: Boolean;
    /// <summary>Whether the target control implements <see cref="IAccessibleFocus"/> (gate for reporting
/// IsKeyboardFocusable).</summary>
    /// <returns>True if implemented — the fragment must report IsKeyboardFocusable=True for UIA to allow
    ///   SetFocus.</returns>
    function  SupportsFocus: Boolean;
    /// <summary>Gives keyboard focus to the inner element of the given Id (marshalled to the main thread).</summary>
    /// <param name="AId">Target element Id.</param>
    /// <returns>True if the control implements <see cref="IAccessibleFocus"/> and handled it without an
    ///   exception.</returns>
    function  FocusElement(const AId: Integer): Boolean;
    /// <summary>Adds the inner element of the given Id to the selection set (marshalled to the main thread).</summary>
    /// <param name="AId">Target element Id.</param>
    /// <returns>Result of handling (unsupported/refused/success).</returns>
    function  AddElementToSelection(const AId: Integer): TUIASelectResult;
    /// <summary>Removes the inner element of the given Id from the selection set (marshalled to the main
/// thread).</summary>
    /// <param name="AId">Target element Id.</param>
    /// <returns>Result of handling (unsupported/refused/success).</returns>
    function  RemoveElementFromSelection(const AId: Integer): TUIASelectResult;
    // IRawElementProviderSimple
    /// <summary>Advertises that it is a server side provider that uses COM threading.</summary>
    /// <remarks>
    ///   Warning: do not remove <c>UseComThreading</c> — without it, cross-process calls are not gathered on the
    ///   main thread but called directly on COM RPC worker threads.
    /// </remarks>
    function get_ProviderOptions(out pRetVal: ProviderOptions): HRESULT; stdcall;
    /// <summary>Returns the interface of a pattern the role advertised. nil for a pattern not advertised.</summary>
    function GetPatternProvider(patternId: UIA_PATTERN_ID; out pRetVal: IUnknown): HRESULT; stdcall;
    /// <summary>Returns a property value. A property without a value is left Unassigned for the UIA default.</summary>
    function GetPropertyValue(propertyId: UIA_PROPERTY_ID; out pRetVal: OleVariant): HRESULT; stdcall;
    /// <summary>Returns the host provider of the control HWND.</summary>
    function get_HostRawElementProvider(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
    // IRawElementProviderFragment
    /// <summary>A root has no parent or sibling. For a composite control only FirstChild and LastChild answer with
    /// the top level elements.</summary>
    function Navigate(direction: NavigateDirection; out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
    /// <summary>The host provides the runtime Id, so nil is returned.</summary>
    function GetRuntimeId(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>Returns the control's rectangle in screen coordinates.</summary>
    function get_BoundingRectangle(out pRetVal: UiaRect): HRESULT; stdcall;
    /// <summary>There are no embedded fragment roots, so nil is returned.</summary>
    function GetEmbeddedFragmentRoots(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>Actually moves focus if the control implements IAccessibleFocus. Returns failure if it cannot be
/// moved.</summary>
    function SetFocus: HRESULT; stdcall;
    /// <summary>This provider itself is the fragment root.</summary>
    function get_FragmentRoot(out pRetVal: IRawElementProviderFragmentRoot): HRESULT; stdcall;
    // IRawElementProviderFragmentRoot
    /// <summary>The root has no children, so the coordinate hit test result is always nil.</summary>
    function ElementProviderFromPoint(x: Double; y: Double; out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
    /// <summary>There is no focused sub-fragment, so it always returns nil.</summary>
    function GetFocus(out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
    // IInvokeProvider
    /// <summary>Performs the control's default action on the main thread (IInvokeProvider).</summary>
    function Invoke: HRESULT; stdcall;
    // IValueProvider — SetValue/get_Value share names with IRangeValueProvider but differ in parameter type (PChar vs
    // Double), so they are distinguished by overload. get_IsReadOnly has the same signature (out BOOL) in both
    // interfaces, so one implementation is shared.
    /// <summary>Sets a string value (IValueProvider).</summary>
    function SetValue(val: PChar): HRESULT; overload; stdcall;
    /// <summary>Returns the string value (IValueProvider). An empty string if there is no value.</summary>
    function get_Value(out pRetVal: PChar): HRESULT; overload; stdcall;
    /// <summary>Returns whether it is read-only. The default is True.</summary>
    function get_IsReadOnly(out pRetVal: BOOL): HRESULT; stdcall;
    // IToggleProvider
    /// <summary>Switches the check state on the main thread.</summary>
    function Toggle: HRESULT; stdcall;
    /// <summary>Returns the check state converted to a UIA ToggleState. The default is off (utOff).</summary>
    function get_ToggleState(out pRetVal: ToggleState): HRESULT; stdcall;
    // IItemContainerProvider — AutomationId <grid>.r<row>.<column key> finds off-screen rows too by realizing them with
    // GetItem. Other properties (Name, Value, AutomationId in general) are searched in the current elements. With
    // propertyId 0, the element after pStartAfter.
    /// <summary>Finds an item with the same property value starting from the element after pStartAfter. pFound is
    /// nil if none.</summary>
    function FindItemByProperty(pStartAfter: IRawElementProviderSimple; propertyId: UIA_PROPERTY_ID;
      value: OleVariant; out pFound: IRawElementProviderSimple): HRESULT; stdcall;
    // ITableProvider — header items (urHeaderItem) as column headers. There are no row headers.
    /// <summary>There are no row headers, so it always returns an empty array.</summary>
    function GetRowHeaders(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>Returns the column header items (urHeaderItem).</summary>
    function GetColumnHeaders(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>Always answers row major (RowMajor).</summary>
    function get_RowOrColumnMajor(out pRetVal: RowOrColumnMajor): HRESULT; stdcall;
    /// <summary>Those of the element list matching a condition, as a fragment SAFEARRAY (including an empty
/// array).</summary>
    function  FragmentArray(const AElements: TUIAElements; const AWhere: TFunc<TUIAElement, Boolean>;
      out pRetVal: SAFEARRAY): HRESULT;
    // IGridProvider
    /// <summary>Finds and returns the cell fragment at the row and column position.</summary>
    function GetItem(row: Integer; column: Integer; out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
    /// <summary>Returns the grid row count: the largest row index plus 1.</summary>
    function get_RowCount(out pRetVal: Integer): HRESULT; stdcall;
    /// <summary>Returns the grid column count: the largest column index plus 1.</summary>
    function get_ColumnCount(out pRetVal: Integer): HRESULT; stdcall;
    // ISelectionProvider
    /// <summary>Returns the array of selected cell fragments. An empty array if nothing is selected.</summary>
    function GetSelection(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>Returns whether multiple selection is possible. Only controls that implement IAccessibleMultiSelect
/// follow their actual setting.</summary>
    function get_CanSelectMultiple(out pRetVal: BOOL): HRESULT; stdcall;
    /// <summary>Returns whether selection is required. Always False.</summary>
    function get_IsSelectionRequired(out pRetVal: BOOL): HRESULT; stdcall;
    // ISelectionItemProvider — when the control itself is a selection item (radio and so on).
    /// <summary>Selects the control itself (when it is a selection item such as a radio, main thread).</summary>
    function Select: HRESULT; stdcall;
    /// <summary>It is a single selection item, so it is handled like Select.</summary>
    function AddToSelection: HRESULT; stdcall;
    /// <summary>Individual deselection is not supported, so it is ignored and success is returned.</summary>
    function RemoveFromSelection: HRESULT; stdcall;
    /// <summary>Returns whether it is selected. The default is False.</summary>
    function get_IsSelected(out pRetVal: BOOL): HRESULT; stdcall;
    /// <summary>There is no selection container provider, so nil is returned.</summary>
    function get_SelectionContainer(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
    // IRangeValueProvider — follows the IRangeValueProvider signature of RTL Winapi.UIAutomation.pas as is
    // (SetValue/get_Value pair with the IValueProvider overloads above).
    /// <summary>Sets the range value on the main thread (IRangeValueProvider).</summary>
    function SetValue(val: Double): HRESULT; overload; stdcall;
    /// <summary>Returns the current range value (IRangeValueProvider).</summary>
    function get_Value(out pRetVal: Double): HRESULT; overload; stdcall;
    /// <summary>Returns the maximum.</summary>
    function get_Maximum(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>Returns the minimum.</summary>
    function get_Minimum(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>Returns the large increment.</summary>
    function get_LargeChange(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>Returns the small increment.</summary>
    function get_SmallChange(out pRetVal: Double): HRESULT; stdcall;
    // IExpandCollapseProvider — expanding and collapsing the root itself (combo box drop-down and so on). The same RTL
    // signature as TUIAFragment (Winapi.UIAutomation.IExpandCollapseProvider).
    /// <summary>Expands the control itself (main thread).</summary>
    function Expand: HRESULT; stdcall;
    /// <summary>Collapses the control itself (main thread).</summary>
    function Collapse: HRESULT; stdcall;
    /// <summary>Returns the expanded state.</summary>
    function get_ExpandCollapseState(out pRetVal: ExpandCollapseState): HRESULT; stdcall;
    // IScrollProvider — the pattern is attached only when the control advertises upScroll and implements
// IAccessibleScroll.
    /// <summary>Converts the UIA scroll increment to the platform increment and delegates to the control.</summary>
    function Scroll(horizontalAmount: ScrollAmount; verticalAmount: ScrollAmount): HRESULT; stdcall;
    /// <summary>Scrolls to the given percent (0 to 100) position.</summary>
    function SetScrollPercent(horizontalPercent: Double; verticalPercent: Double): HRESULT; stdcall;
    /// <summary>Returns the horizontal scroll position (0 to 100). UIA_ScrollPatternNoScroll (-1) if it cannot scroll
/// horizontally.</summary>
    function get_HorizontalScrollPercent(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>Returns the vertical scroll position (0 to 100). UIA_ScrollPatternNoScroll (-1) if it cannot scroll
/// vertically.</summary>
    function get_VerticalScrollPercent(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>Returns the horizontal view size (0 to 100). 100 if it cannot scroll.</summary>
    function get_HorizontalViewSize(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>Returns the vertical view size (0 to 100). 100 if it cannot scroll.</summary>
    function get_VerticalViewSize(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>Returns whether horizontal scrolling is possible.</summary>
    function get_HorizontallyScrollable(out pRetVal: BOOL): HRESULT; stdcall;
    /// <summary>Returns whether vertical scrolling is possible.</summary>
    function get_VerticallyScrollable(out pRetVal: BOOL): HRESULT; stdcall;
  end;

  /// <summary>
  /// UIA provider of a form (window) — leaves properties and patterns to the OS default window provider, and we
  /// give only the AutomationId and the child tree.
  /// </summary>
  /// <remarks>
  /// Warning: we must not speak the properties. Using <c>GetPropertyValue</c> of <see cref="TUIAProvider"/> as is
  /// reports the window's ControlType as <c>Pane</c> instead of <c>Window</c> and overwrites the caption too,
  /// breaking the UIA tree. So only <c>GetPropertyValue</c> and <c>GetPatternProvider</c> are reimplemented to
  /// return <c>Unassigned</c>/<c>nil</c> for everything but the AutomationId.
  ///
  /// Warning: that does not mean the fragments can be thrown away too. Implementing
  /// <c>IRawElementProviderSimple</c> alone gives no <c>Navigate</c>, so windowless children (labels) placed
  /// directly under the form never get into the UIA tree. Labels inside a container (tab page, panel) are given by
  /// that container's <see cref="TUIAProvider"/> and so are visible by chance; only the form's direct labels
  /// silently disappear — neither screen reading nor NVDA can read them.
  /// So it derives from <see cref="TUIAProvider"/> and inherits <c>AppendGraphicChildren</c> as is.
  /// </remarks>
  TUIAFormProvider = class(TUIAProvider, IRawElementProviderSimple)
  public
    // IRawElementProviderSimple — only these two are overridden with the form convention.
    /// <summary>Gives no pattern at all. The window's Window and Transform patterns are handled by the OS default
    /// provider.</summary>
    function GetPatternProvider(patternId: UIA_PATTERN_ID; out pRetVal: IUnknown): HRESULT; stdcall;
    /// <summary>This provider gives only the AutomationId; other properties are left Unassigned for the OS.</summary>
    function GetPropertyValue(propertyId: UIA_PROPERTY_ID; out pRetVal: OleVariant): HRESULT; stdcall;
  end;

  /// <summary>
  /// Fragment (leaf element) that exposes one inner cell of a composite control (grid) in the UIA tree.
  /// It implements IRawElementProviderSimple/Fragment + IGridItemProvider + ISelectionItemProvider.
  /// It refers to the root (TUIAProvider) on demand, and the cell snapshot (FElement) is a value copy.
  /// </summary>
  /// <remarks>
  /// It holds the root as an interface (FRootIntf) to keep the root alive — the FRoot (typed) pointer is valid
  /// while FRootIntf lives. The root does not hold cells (created on demand), so there is no circular reference.
  /// When the root control is invalidated (Invalidate), the cell methods return UIA_E_ELEMENTNOTAVAILABLE too.
  /// </remarks>
  TUIAFragment = class(TInterfacedObject, IRawElementProviderSimple,
    IRawElementProviderFragment, IGridItemProvider, ITableItemProvider, ISelectionItemProvider,
    IValueProvider, IInvokeProvider, IExpandCollapseProvider, IToggleProvider,
    IScrollItemProvider, IVirtualizedItemProvider)
  strict private
    FRoot: TUIAProvider;
    FRootIntf: IRawElementProviderFragmentRoot;
    FElement: TUIAElement;
    /// <summary>Sibling fragment ADelta away in document order within the same ParentId (sibling) group.</summary>
    function  SiblingAt(const AElements: TUIAElements; ADelta: Integer): IRawElementProviderFragment;
    /// <summary>The first (AFirst=True)/last fragment among child elements whose ParentId is the current element
/// Id.</summary>
    function  ChildEdge(const AElements: TUIAElements; AFirst: Boolean): IRawElementProviderFragment;
  public
    /// <summary>Creates a cell fragment from the root provider and the cell snapshot.</summary>
    /// <param name="ARoot">Parent root provider (held as an interface to keep it alive).</param>
    /// <param name="AElement">Cell metadata snapshot (value copy).</param>
    constructor Create(ARoot: TUIAProvider; const AElement: TUIAElement);
    /// <summary>Call before reading state (selection, check, expansion) — if this element's value copy still has the
    ///   old value after an action, a client reading the same element again sees no change. It is fetched again by
    ///   the same Id from the control's current snapshot.</summary>
    procedure RefreshElement;
    // IRawElementProviderSimple
    /// <summary>Like the root, advertises that it is a server side provider that uses COM threading.</summary>
    function get_ProviderOptions(out pRetVal: ProviderOptions): HRESULT; stdcall;
    /// <summary>Returns only the patterns the cell's role advertised (per FElement.Patterns). nil if not
/// applicable.</summary>
    function GetPatternProvider(patternId: UIA_PATTERN_ID; out pRetVal: IUnknown): HRESULT; stdcall;
    /// <summary>Returns properties from the values of the cell snapshot (FElement).</summary>
    function GetPropertyValue(propertyId: UIA_PROPERTY_ID; out pRetVal: OleVariant): HRESULT; stdcall;
    /// <summary>A cell has no HWND of its own, so nil is returned.</summary>
    function get_HostRawElementProvider(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
    // IRawElementProviderFragment
    /// <summary>Finds and returns, according to the direction, a sibling (SiblingAt) or the first or last child
    /// (ChildEdge).</summary>
    function Navigate(direction: NavigateDirection; out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
    /// <summary>Makes the runtime Id array from the cell element Id.</summary>
    function GetRuntimeId(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>Returns the cell's rectangle in screen coordinates. The snapshot Bounds are already screen
/// coordinates.</summary>
    function get_BoundingRectangle(out pRetVal: UiaRect): HRESULT; stdcall;
    /// <summary>There are no embedded fragment roots, so nil is returned.</summary>
    function GetEmbeddedFragmentRoots(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>Actually moves focus if the control implements IAccessibleFocus. A grid moves to that cell.</summary>
    function SetFocus: HRESULT; stdcall;
    /// <summary>Returns the root fragment (FRootIntf).</summary>
    function get_FragmentRoot(out pRetVal: IRawElementProviderFragmentRoot): HRESULT; stdcall;
    // IGridItemProvider
    /// <summary>Returns the row index of the cell.</summary>
    function get_Row(out pRetVal: Integer): HRESULT; stdcall;
    /// <summary>Returns the column index of the cell.</summary>
    function get_Column(out pRetVal: Integer): HRESULT; stdcall;
    /// <summary>Cell merging is not supported, so it is always 1.</summary>
    function get_RowSpan(out pRetVal: Integer): HRESULT; stdcall;
    /// <summary>Cell merging is not supported, so it is always 1.</summary>
    function get_ColumnSpan(out pRetVal: Integer): HRESULT; stdcall;
    /// <summary>Returns the root provider, which is the grid it belongs to.</summary>
    function get_ContainingGrid(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
    // ITableItemProvider — the header item of the same column.
    /// <summary>There are no row headers, so it always returns an empty array.</summary>
    function GetRowHeaderItems(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>Returns the header item of the same column (Col).</summary>
    function GetColumnHeaderItems(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    // ISelectionItemProvider
    /// <summary>Selects this cell with the root's SelectElement.</summary>
    function Select: HRESULT; stdcall;
    /// <summary>Adds to the multiple selection. A control without a multiple selection path is demoted to single
/// selection, and UIA_E_INVALIDOPERATION is returned if refused.</summary>
    function AddToSelection: HRESULT; stdcall;
    /// <summary>Actually deselects. Returns UIA_E_INVALIDOPERATION instead of a false success if it cannot.</summary>
    function RemoveFromSelection: HRESULT; stdcall;
    /// <summary>Returns whether the cell is selected (FElement.Selected).</summary>
    function get_IsSelected(out pRetVal: BOOL): HRESULT; stdcall;
    /// <summary>Returns the root provider as the selection container.</summary>
    function get_SelectionContainer(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
    // IValueProvider
    /// <summary>Writes a value through the root only for elements marked Editable. Otherwise returns
    /// UIA_E_NOTSUPPORTED.</summary>
    function SetValue(val: PChar): HRESULT; stdcall;
    /// <summary>Returns the cell value (snapshot).</summary>
    function get_Value(out pRetVal: PChar): HRESULT; stdcall;
    /// <summary>Returns according to whether the cell is actually editable (column ReadOnly and so on).</summary>
    function get_IsReadOnly(out pRetVal: BOOL): HRESULT; stdcall;
    // IInvokeProvider
    /// <summary>Delegates item activation to the root's InvokeElement (main thread).</summary>
    function Invoke: HRESULT; stdcall;
    // IExpandCollapseProvider
    /// <summary>Delegates expanding to the root's ExpandElement.</summary>
    function Expand: HRESULT; stdcall;
    /// <summary>Delegates collapsing to the root's ExpandElement.</summary>
    function Collapse: HRESULT; stdcall;
    /// <summary>Returns the expanded state of the snapshot.</summary>
    function get_ExpandCollapseState(out pRetVal: ExpandCollapseState): HRESULT; stdcall;
    // IToggleProvider — check box style items (CheckListBox items and so on).
    /// <summary>Delegates switching the check to the root's ToggleElement (main thread).</summary>
    function Toggle: HRESULT; stdcall;
    /// <summary>Returns the check state of the snapshot.</summary>
    function get_ToggleState(out pRetVal: ToggleState): HRESULT; stdcall;
    // IScrollItemProvider — scrolls an off-screen element into view (advertised only when the control implements
// IAccessibleScroll).
    /// <summary>Scrolls so that the cell is visible with the root's ScrollElementIntoView.</summary>
    function ScrollIntoView: HRESULT; stdcall;
    // IVirtualizedItemProvider — realizes (= scrolls into view) an off-screen cell found through ItemContainer.
    /// <summary>The same as ScrollIntoView. Scrolls into view to realize an off-screen cell.</summary>
    function Realize: HRESULT; stdcall;
  end;

  /// <summary>
  ///   Helper used when a control that is not of the <c>TCustomControl</c> family (inherits
  ///   <c>TWinControl</c>/<c>TCustomWinControl</c> directly) hosts a UIA root provider. Gathers the provider's
  ///   creation, lifetime and release (including the UAF guard) in one place.
  /// </summary>
  /// <remarks>
  ///   Descendants of <c>TCustomControl</c> do not need it — the base <c>WMGetObject</c> already does the same.
  ///   This record is for controls without that infrastructure.
  ///   <para>Usage — put one field in the control and call it from two places.</para>
  ///   <code>
  ///   procedure TFoo.WMGetObject(var AMessage: TMessage);
  ///   begin
  ///     if not FUIAHost.HandleGetObject(Self, AMessage) then
  ///     begin
  ///       inherited;
  ///     end;
  ///   end;
  ///
  ///   destructor TFoo.Destroy;
  ///   begin
  ///     FUIAHost.Release;
  ///     inherited;
  ///   end;
  ///   </code>
  ///   Warning: <c>Release</c> must be called before <c>inherited Destroy</c>. After the handle is gone, UIA can
  ///   come in through an already freed control.
  /// </remarks>
  TUIAHost = record
  private
    FProvider: IRawElementProviderSimple;   { Holds the RC — the control holds the provider's lifetime }
    FProviderObj: TUIARootProvider;       { Raw reference for calling Invalidate (not owned) }
  public
    /// <summary>
    ///   Handles <c>WM_GETOBJECT</c>. For a root request it creates the provider (once), fills the response into
    ///   <c>AMessage.Result</c> and returns True. For other requests it returns False, so the caller must pass it
    ///   to <c>inherited</c>.
    /// </summary>
    /// <param name="AControl">Control the provider points to. Does nothing if it is being destroyed.</param>
    /// <param name="AMessage">Message to handle. Result is filled only when True is returned.</param>
    /// <param name="AProviderClass">Root provider class to create. If omitted, <see cref="TUIAProvider"/>
    ///   (for controls). A form passes <see cref="TUIAFormProvider"/>.</param>
    /// <returns>True if this helper answered.</returns>
    function  HandleGetObject(AControl: TWinControl; var AMessage: TMessage;
      AProviderClass: TUIARootProviderClass = nil): Boolean;

    /// <summary>
    ///   Invalidates and disconnects the provider and drops the reference. Safe to call several times.
    /// </summary>
    procedure Release;

    /// <summary>Whether the provider has already been created (= whether someone has ever accessed this control through
/// UIA).</summary>
    /// <returns>True if so.</returns>
    /// <remarks>
    ///   The provider is created only when <c>WM_GETOBJECT</c> arrives. In an app without assistive technology it
    ///   stays nil to the end, and so all notifications are silently skipped.
    ///   Warning: a query for instrumentation (why a notification was not sent) — do not use it to decide
    ///   behavior.
    /// </remarks>
    function  HasProvider: Boolean;

    /// <summary>Creates the provider now if there is none yet (does nothing if it exists).</summary>
    /// <param name="AControl">Control the provider points to. Not created if it is being destroyed.</param>
    /// <param name="AProviderClass">Root provider class to create. If omitted,
    ///   <see cref="TUIAProvider"/>.</param>
    /// <remarks>
    ///   Warning: this must be called before sending a notification. A provider normally appears only when
    ///   <c>WM_GETOBJECT</c> arrives, and that question can come later than the notification. Then the control's
    ///   first notification is lost entirely — for example the selection change of the first item picked in a list
    ///   is not delivered.
    ///   <para>Warning: nothing is created if nobody is listening (<c>UiaClientsAreListening</c>). That check is
    ///   placed here so that callers cannot leave it out — no COM object is planted in apps that do not use
    ///   UIA.</para>
    ///   <para>If it already exists, it returns before even calling <c>UiaClientsAreListening</c>, so calling it
    ///   for every notification costs nothing.</para>
    /// </remarks>
    procedure EnsureProvider(AControl: TWinControl;
      AProviderClass: TUIARootProviderClass = nil);

    /// <summary>
    ///   Tells assistive technology that focus has come to this control.
    /// </summary>
    /// <remarks>
    ///   Warning: if this is not sent, a screen reader thinks the screen is unchanged. A provider only answers when
    ///   asked, which is enough for automation and tests, but to NVDA, Narrator or SenseReader it is as if nothing
    ///   happened.
    ///   <para>Warning: it does not create the provider if there is none yet. With nobody listening, creating it is
    ///   itself waste, and it would plant a COM object in apps that do not use UIA.</para>
    /// </remarks>
    procedure NotifyFocus;

    /// <summary>
    ///   Reports that a property changed (value, toggle state and so on).
    /// </summary>
    /// <param name="APropertyId">UIA_*PropertyId.</param>
    /// <param name="AOld">Previous value.</param>
    /// <param name="ANew">New value.</param>
    /// <remarks>
    ///   Warning: not sent if the value is the same — a screen reader would repeat the same words.
    /// </remarks>
    procedure NotifyPropertyChanged(APropertyId: Cardinal; const AOld, ANew: OleVariant);

    /// <summary>Reports one event (selection change and so on).</summary>
    /// <param name="AEventId">UIA_*EventId.</param>
    procedure NotifyEvent(AEventId: Integer);

    /// <summary>Reports that the child list changed entirely (items added, deleted, sorted, filtered).</summary>
    /// <remarks>
    ///   Warning: UIA clients cache children — without notice they keep the old list, so a screen reader reads
    ///   items that do not exist and an agent tries to operate vanished elements.
    ///   <para>Warning: it is sent as <c>ChildrenInvalidated</c> — meaning "read again", so no RuntimeId is needed
    ///   and there is no need to track which item changed how. The exact kinds (ChildAdded and so on) require
    ///   making a RuntimeId per item, which is expensive.</para>
    ///   <para>If nobody is listening or there is no provider yet, it returns at once (no cost).</para>
    /// </remarks>
    procedure NotifyStructureChanged;
  end;

const
  /// <summary>
  ///   Start value of the Id given when child controls without HWND (graphic controls — labels and so on) are exposed
  ///   as fragments. It is set far enough up so as not to collide with the control's own element Ids sent out with
  ///   <see cref="IAccessibleControl.UIAElements"/>. Control implementers must keep element Ids below this value.
  /// </summary>
  UIA_GRAPHIC_CHILD_ID_BASE = $10000000;

  /// <summary>If the number of items is this or less, all of them are sent out. Above it, only those on
/// screen.</summary>
  /// <remarks>
  ///   Warning: leaving out items outside the scroll area makes the same instruction behave differently depending on
  ///   the screen state — "pick the third one in the list" succeeds or fails with the scroll position.
  ///   Selection change notification also becomes half done (the notification goes out but the client cannot find
  ///   that item).
  ///   <para>Warning: still, sending everything unconditionally is wrong too — UIA queries properties often, so
  ///   building a full snapshot every time in a grid of tens of thousands of rows freezes the app. So it is divided
  ///   by count: most lists and combos have a few hundred items and are all sent, and only large ones keep the
  ///   previous behavior.</para>
  ///   <para>The proper way is to announce "virtualized" with <c>IItemContainerProvider</c> and realize on the
  ///   client's request — the implementation cost is large, so it is left as a separate matter.</para>
  /// </remarks>
  UIA_FULL_EMIT_LIMIT = 1000;

/// <summary>Maps a TUIARole to a UIA ControlType Id.</summary>
/// <param name="ARole">platform UIA role.</param>
/// <returns>The matching UIA_*ControlTypeId constant (Pane for unassigned roles).</returns>
function UIARoleToControlTypeId(ARole: TUIARole): Integer;

/// <summary>Decides whether to send out all elements (True) or only those on screen (False).</summary>
/// <param name="ACount">Total number of items the control has.</param>
/// <returns>True if it is fine to send all. For the criterion see <see cref="UIA_FULL_EMIT_LIMIT"/>.</returns>
function UIAEmitAll(ACount: Integer): Boolean;

/// <summary>
///   Reads the current value of a control according to its kind.
/// </summary>
/// <param name="AAcc">Control to read.</param>
/// <returns>A string that people can read or that can be stored. An empty string if there is no value.</returns>
/// <remarks>
///   Warning: do not read <c>UIAValue</c> directly. UIA uses a different pattern per kind of box, and only the text
///   box family uses the Value pattern — a check box is Toggle, a list is Selection, a radio is SelectionItem, so
///   <c>UIAValue</c> there is always an empty string.
///   Read as is, it becomes "흡연: 비어 있음" (Smoking: empty) or "진료과: 비어 있음" (Department: empty).
///
///   Warning: two places must get the same answer, so it is put here (where the contract is) — if the side that
///   reads a form aloud and the side that hands it out as JSON diverge, the same screen gives a heard value that
///   differs from the sent value.
/// </remarks>
function UIAReadValue(const AAcc: IAccessibleControl): string;

/// <summary>Whether the role is decoration (something that can be neither picked nor read, like a
/// separator).</summary>
/// <param name="ARole">Role to judge.</param>
/// <returns>True for decoration — put neither in the automation tree nor in reading.</returns>
/// <remarks>
///   Warning: keep the judgment in one place. If "leave out separators" is scattered over several places, only one
///   side is fixed when they grow — the provider leaves it out while reading reads it.
/// </remarks>
function UIARoleIsDecorative(ARole: TUIARole): Boolean;

type
  /// <summary>Type of a function that strips presentational tags and returns plain text.</summary>
  /// <param name="AText">Original text that may contain tags.</param>
  /// <returns>Plain text equal to the characters visible on screen.</returns>
  TUIAPlainTextFunc = function(const AText: string): string;

/// <summary>
///   Registers the function that strips presentational tags from names and help text.
/// </summary>
/// <param name="AFunc">Plain text conversion function. If nil, the original is used without conversion.</param>
/// <remarks>
///   Names must be plain text. Hints can be rendered as HTML by <c>THintWindow</c>, so they may contain
///   <c>&lt;b&gt;</c>, <c>&lt;kbd&gt;</c> and <c>&lt;br&gt;</c>, and passed as is a screen reader reads the tags
///   too.
///   <para>Warning: the reason this unit does not call <c>Vcl.HtmlText</c> (FBControls) directly is the package
///   direction — FBUIA must be below FBControls so that packages that do not use the control library, such as
///   multimedia and serial, can add UIA too. The wiring is done by the initialization of <c>Vcl.Controls</c> in
///   FBControls (a unit that is always linked when that package is used).</para>
///   <para>When not registered the original is used as is — harmless for controls without tags, and better than
///   the feature dying in an app that does not link FBControls.</para>
/// </remarks>
procedure UIASetPlainTextFunc(const AFunc: TUIAPlainTextFunc);

/// <summary>Judges whether focus can actually be given to the control.</summary>
/// <param name="AControl">Control to judge. May be <c>nil</c> (returns False).</param>
/// <returns>True if focus may be given; False if hidden, disabled, without a parent or being destroyed.</returns>
/// <remarks>
///   Warning: VCL <c>TWinControl.SetFocus</c> does not check validity and raises
///   <c>EInvalidOperation('Cannot focus a disabled or invisible window')</c>.
///   Focus is a convenience action, so there is no reason for failure to be an exception — if it cannot be given,
///   just do not give it.
///   <para>The judgment has two branches.
///   (1) <c>CanFocus</c> — the Visible and Enabled chain from itself up to the parent form is unbroken and there is
///   a parent form.
///   (2) <c>ParentWindow</c> — placed on a window that is not a VCL form. <c>CanFocus</c> is False but focus can be
///   given, and VCL handles this path separately too (<c>TWinControl.SetFocus</c>).</para>
///   <para>Warning: the reason this judgment is in FBUIA is the package direction — controls of packages that do
///   not use FBControls, such as multimedia and serial, also guard <c>SetFocus</c> with it.
///   If the same expression is copied into each unit, only one side gets fixed.</para>
/// </remarks>
function CanTakeFocus(AControl: TWinControl): Boolean;

/// <summary>Returns the caption of the sibling label pointing to it (<see cref="IUIALabelFor"/>) as the control's
/// name.</summary>
/// <param name="AControl">Control whose name to find.</param>
/// <returns>An empty string if there is no connected label.</returns>
/// <remarks>
///   Warning: searches only within the same parent — searching the whole form could make a label of another group
///   the name of the wrong box, and the cost grows as the screen grows.
/// </remarks>
function UIALabelNameOf(AControl: TControl): string;

/// <summary>Converts a caption containing accelerator notation (<c>&amp;</c>) to a UIA name.</summary>
/// <param name="ACaption">Original caption of the control or item (for example <c>'취소(&amp;C)'</c>,
///   <c>&amp;Open</c>, <c>A&amp;&amp;B</c>).</param>
/// <returns>
///   The name with the notation removed. The Korean style <c>(&amp;X)</c> tail is removed whole, including the
///   space before it; in the English style <c>&amp;X</c> only the <c>&amp;</c> is removed, and <c>&amp;&amp;</c>
///   becomes a single <c>&amp;</c> character
///   (<c>'취소(&amp;C)'</c> → <c>'취소'</c>, <c>&amp;Open</c> → <c>Open</c>, <c>A&amp;&amp;B</c> →
///   <c>A&amp;B</c>).
/// </returns>
/// <remarks>
///   Warning: controls and items that give the caption as the name must go through this. Given as is, a screen
///   reader reads "취소 앰퍼샌드 C" (Cancel ampersand C), and automation that looks up by name cannot find "취소"
///   (if it goes out as "취소(&amp;C)", an e2e that looks for "취소" fails).
///   <para>Warning: why the provider does not apply it to every name in bulk: sometimes the name is not a caption —
///   the <c>&amp;</c> in an address (<c>?a=1&amp;b=2</c>), a hint or a data item (list or grid cell) is a
///   character, not notation. Only that control knows whether its caption follows the notation.</para>
///   <para>Warning: the Win32 proxy removes only the <c>&amp;</c> of <c>(&amp;C)</c> and gives "취소(C)". Removing
///   the whole tail here matches the names of VCL <c>StripHotkey</c> (East Asian locales) and platform menu items —
///   the letter in parentheses is only a mark attached because there is no Latin letter to underline, and the key
///   is told separately by <c>AccessKey</c>.</para>
/// </remarks>
function UIACaptionName(const ACaption: string): string;

/// <summary>Returns the accelerator of a caption in UIA <c>AccessKey</c> form (<c>Alt+C</c>).</summary>
/// <param name="ACaption">Original caption of the control.</param>
/// <returns>An empty string if there is no notation.</returns>
/// <remarks>
///   Warning: only controls that actually handle that key (<c>CM_DIALOGCHAR</c>) should give it. If a key that is
///   not listened to is announced, the key the screen reader told does nothing.
/// </remarks>
function UIACaptionAccessKey(const ACaption: string): string;

resourcestring
  SUIAProviderCallbackException = 'UIA 콜백 실행 중 예외 발생: %s: %s%s%s';

implementation

{$REGION 'uses'}
uses
  System.Variants,
  System.TypInfo,
  System.Generics.Collections,
  System.Log,
  System.Lang,
  System.Utils,
  Vcl.Base.Controls,
  Vcl.Automation;
{$ENDREGION}

function UIACaptionName(const ACaption: string): string;
begin
  Result := StripCaptionAccelerator(ACaption);
end;

function UIACaptionAccessKey(const ACaption: string): string;
begin
  var LKey := GetCaptionAccelerator(ACaption);
  if LKey = #0 then
  begin
    Exit('');
  end;

  Result := 'Alt+' + LKey;
end;

var
  { 표현용 태그 제거기. Vcl.Controls(FBControls) 의 initialization 이 등록한다 —
    이 유닛은 Vcl.HtmlText 를 직접 알지 않는다(UIASetPlainTextFunc 의 remarks 참조). }
  GPlainTextFunc: TUIAPlainTextFunc = nil;

function CanTakeFocus(AControl: TWinControl): Boolean;
begin
  Result := False;

  if not Assigned(AControl) or (csDestroying in AControl.ComponentState) then
  begin
    Exit;
  end;

  if AControl.CanFocusOnceShown then
  begin
    { 아직 뜨지 않은 폼(FormCreate)에서도 준다 — 창이 없어도 포커스는 폼 안의 값이라 예외가 없고, 뜰 때 그 컨트롤이 갖는다.
      주의: 대화상자는 뜨기 전과 닫힌 뒤에 자기 Visible 이 False 라 CanFocus 로 물으면 여기서 준 포커스가 버려졌다 —
        예·아니오 물음에서 「아니오」 대신 먼저 만든 「예」가 포커스를 가졌다. }
    var LForm := GetParentForm(AControl);
    Result := not Assigned(LForm) or LForm.Enabled or (csDesigning in LForm.ComponentState);
    Exit;
  end;

  Result := (AControl.ParentWindow <> 0) and AControl.HandleAllocated and
    AControl.Visible and AControl.Enabled;
end;

procedure UIASetPlainTextFunc(const AFunc: TUIAPlainTextFunc);
begin
  GPlainTextFunc := AFunc;
end;

{ 등록돼 있으면 태그를 걷고, 아니면 원문 그대로. 이름을 만드는 모든 자리가 이것만 쓴다 —
  자리마다 걷게 하면 반드시 빠뜨린다. }
function PlainText(const AText: string): string;
begin
  if Assigned(GPlainTextFunc) then
  begin
    Result := GPlainTextFunc(AText);
  end
  else
  begin
    Result := AText;
  end;
end;

type
  // TWinControl.TabStop 은 protected 다 — 포커스 가능 여부 판정에만 쓰는 캐스트 액세서.
  TTabStopAccess = class(TWinControl);

// 주의: oleaut32 SafeArrayPutElement 의 pv 는 요소 타입에 따라 의미가 다르다(문서화된 예외).
//   - 값 타입(VT_I4 등): pv = **데이터의 주소** — 포인터를 따라가 cbElements 바이트를 복사한다.
//   - VT_UNKNOWN / VT_DISPATCH / VT_BSTR: pv = **포인터 값 그 자체**. 내부에서 pv 를 곧바로 IUnknown*
//     로 간주해 AddRef 한 뒤 배열 슬롯에 저장한다(주소를 한 번 더 따라가지 않는다).
//
//   그런데 Winapi.ActiveX 의 선언은 `const pv`(무형 파라미터)라 Delphi 는 **인자의 주소**를 넘긴다.
//   따라서 인터페이스(또는 그 포인터를 담은 지역변수)를 그대로 넘기면 pv = @지역변수 가 되고, oleaut32 는
//   그 **스택 주소**를 IUnknown 객체로 오인해 AddRef 를 호출한다 → 가짜 VMT 를 타고 널 함수 포인터를
//   호출(주소 0 실행 AV) → stdcall 경계를 넘어 클라이언트에는 RPC_E_SERVERFAULT 로 보인다.
//   VT_I4 배열(GetRuntimeId)은 주소 전달이 정답이므로 같은 선언으로도 정상 동작한다 — 이 함정은
//   **인터페이스 요소 배열에서만** 드러난다.
//
//   해결: 인터페이스 요소 전용으로 pv 를 **값 전달(Pointer)** 하는 별도 임포트를 둔다.
function SafeArrayPutIntfElement(psa: PSafeArray; const rgIndices; pv: Pointer): HRESULT; stdcall;
  external 'oleaut32.dll' name 'SafeArrayPutElement';

// VCL(스레드 비안전) 접근을 항상 메인 스레드에서 실행하도록 마샬링한다.
// 주의: UIA COM stdcall 예외 배리어: AProc(사용자 콜백 — OnClick/UIASetValue 파싱/SetFocus 등)에서
// 발생한 Delphi 예외가 stdcall 경계를 넘어 UIAutomationCore.dll 로 탈출하면 프로세스가
// 크래시(UB)하므로, 여기서 전역적으로 흡수한다. 예외를 삼키는 대신 로깅하고, 호출자에게는
// 성공 여부를 Boolean 으로 알려 필요 시 HRESULT(E_FAIL)로 매핑할 수 있게 한다.
function RunMain(AProc: TThreadProcedure): Boolean;
begin
  Result := True;
  try
    if GetCurrentThreadId = MainThreadID then
    begin
      AProc();
    end
    else
    begin
      // TThread.Synchronize 는 워커 스레드 호출 시 대상 프로시저의 예외를 호출 스레드로
      // 재발생시키므로, 이 try 블록이 동기/비동기 경로 모두를 포괄한다.
      TThread.Synchronize(nil, AProc);
    end;
  except
    on E: Exception do
    begin
      // UIA 콜백 예외는 COM 경계 밖(UIAutomationCore)으로 전파시키지 않고 여기서 흡수한다
      // (정당한 예외 삼킴 — stdcall 경계 방어). 원인 추적을 위해 로그는 남긴다.
      { 주의: 스택까지 남긴다. 여기서 삼킨 예외는 <b>다른 어디에도 나타나지 않으므로</b>
        (COM 경계 밖으로 내보내지 않는다) 이 한 줄이 유일한 단서다. 클래스명과 메시지만으로는
        「AV 가 난다」는 사실만 알 뿐 <b>어느 컨트롤인지 알 길이 없다</b>.
        <c>E.StackTrace</c> 는 크래시 리포터가 채우며, 미설치 앱에서는 빈 문자열이라
        클래스명·메시지만 남는다. }
      TLog.Instance.Error(SRes(@SUIAProviderCallbackException, [E.ClassName, E.Message, sLineBreak, E.StackTrace]), 'UIA');
      Result := False;
    end;
  end;
end;

{ 주의: <b>UIA 조회가 <u>창을 만들게 해서는 안 된다</u>.</b>
  부모가 없는 컨트롤에 <c>Handle</c>·<c>ClientToScreen</c> 을 물으면 VCL 이
  <c>CreateWnd</c> 로 들어가 <c>EInvalidOperation('has no parent window')</c> 를 던진다.
  <c>RunMain</c> 이 그것을 흡수하고 로그만 남기므로 <b>UIA 는 조용히 빈손</b>이 되고,
  로그에는 같은 예외가 수십 줄 쌓인다.

  주의: <b>드롭다운이 정확히 이 모양이다.</b> <c>TComboBox</c> 의 목록은
  <c>TListBox.Create(nil)</c> 로 태어나 <b>펼쳐질 때만</b> 팝업에 붙는다 —
  닫히면 다시 부모가 없다. 그런데 열려 있는 동안 만들어진 프로바이더를 UIA 가
  <b>닫힌 뒤에도</b> 쥐고 물어본다.
  (거르지 않으면 콤보에서 항목을 고를 때 호스트 24건 · 리더 6건이 쏟아진다 —
   콤보가 있는 <b>모든 SC 앱</b>에 해당한다.)

  주의: <b>「핸들이 없다」로 판정하지 않는다</b> — 아직 안 만들어졌을 뿐 부모가 있으면
  만들 수 있고, 그때는 만들어서 제 좌표를 내는 것이 맞다. 여기서 걸러야
  하는 것은 <b>만들 수가 없는</b> 것뿐이다. }
function UIACanRealizeWindow(AControl: TControl): Boolean;
begin
  Result := False;
  if not Assigned(AControl) then
  begin
    Exit;
  end;

  { 주의: <b>부모 사슬 끝까지</b> 본다. 부모가 있어도 그 부모가 창 없이 떠 있으면(접힌 사이드바 판처럼
    떼어 둔 그릇) 핸들을 만들다 맨 위에서 같은 예외가 난다 — 바로 위 부모만 보면 그 경우를 놓친다.
    창을 이미 가졌거나 바깥 창(ParentWindow)에 붙은 조상이 있으면 그 아래는 만들 수 있다.
    그래픽 컨트롤은 부모의 창으로 좌표를 옮기므로 자기는 건너뛰고 부모부터 본다. }
  var LNode: TControl := AControl;
  if not (LNode is TWinControl) then
  begin
    LNode := LNode.Parent;
  end;

  while Assigned(LNode) do
  begin
    var LWin := LNode as TWinControl;
    if LWin.HandleAllocated or (LWin.ParentWindow <> 0) then
    begin
      Exit(True);
    end;

    if not Assigned(LWin.Parent) then
    begin
      // 맨 위다. 폼은 부모 없이 제 창을 만들 수 있고, 그 밖의 것은 만들 수 없다.
      Exit(LWin.InheritsFrom(TCustomWinForm));
    end;

    LNode := LWin.Parent;
  end;
end;


function UIARoleToControlTypeId(ARole: TUIARole): Integer;
begin
  case ARole of
    urButton:
      Result := UIA_ButtonControlTypeId;
    urEdit:
      Result := UIA_EditControlTypeId;
    urText:
      Result := UIA_TextControlTypeId;
    urCheckBox:
      Result := UIA_CheckBoxControlTypeId;
    urRadioButton:
      Result := UIA_RadioButtonControlTypeId;
    urComboBox:
      Result := UIA_ComboBoxControlTypeId;
    urList:
      Result := UIA_ListControlTypeId;
    urListItem:
      Result := UIA_ListItemControlTypeId;
    urDataGrid:
      Result := UIA_DataGridControlTypeId;
    urDataItem:
      Result := UIA_DataItemControlTypeId;
    urCell:
      Result := UIA_DataItemControlTypeId;
    urTree:
      Result := UIA_TreeControlTypeId;
    urTreeItem:
      Result := UIA_TreeItemControlTypeId;
    urTab:
      Result := UIA_TabControlTypeId;
    urTabItem:
      Result := UIA_TabItemControlTypeId;
    urSlider:
      Result := UIA_SliderControlTypeId;
    urProgressBar:
      Result := UIA_ProgressBarControlTypeId;
    urScrollBar:
      Result := UIA_ScrollBarControlTypeId;
    urGroup:
      Result := UIA_GroupControlTypeId;
    urCustom:
      Result := UIA_CustomControlTypeId;
    urDocument:
      Result := UIA_DocumentControlTypeId;
    urImage:
      Result := UIA_ImageControlTypeId;
    urTable:
      Result := UIA_TableControlTypeId;
    urCalendar:
      Result := UIA_CalendarControlTypeId;
    urToolBar:
      Result := UIA_ToolBarControlTypeId;
    urMenuBar:
      Result := UIA_MenuBarControlTypeId;
    urMenu:
      Result := UIA_MenuControlTypeId;
    urStatusBar:
      Result := UIA_StatusBarControlTypeId;
    urMenuItem:
      Result := UIA_MenuItemControlTypeId;
    urTitleBar:
      Result := UIA_TitleBarControlTypeId;
    urHeader:
      Result := UIA_HeaderControlTypeId;
    urHeaderItem:
      Result := UIA_HeaderItemControlTypeId;
    urSeparator:
      Result := UIA_SeparatorControlTypeId;
  else
    Result := UIA_PaneControlTypeId;
  end;
end;

function UIAEmitAll(ACount: Integer): Boolean;
begin
  Result := (ACount >= 0) and (ACount <= UIA_FULL_EMIT_LIMIT);
end;

function UIARoleIsDecorative(ARole: TUIARole): Boolean;
begin
  { 지금은 구분선 하나뿐이지만, 장식 판정을 <b>한 곳</b>에 두어 늘릴 때 흩어지지 않게 한다. }
  Result := ARole = urSeparator;
end;

function UIAReadValue(const AAcc: IAccessibleControl): string;
begin
  Result := '';
  if not Assigned(AAcc) then
  begin
    Exit;
  end;

  var LPatterns := AAcc.UIAPatterns;

  { 주의: upValue 를 가장 먼저 본다 — 글상자 계열이 가장 흔하고, Value 와 RangeValue 를 함께
    광고하는 칸(스핀에디트)도 여기서 제 값을 낸다. }
  if upValue in LPatterns then
  begin
    Exit(AAcc.UIAValue);
  end;

  if upToggle in LPatterns then
  begin
    if AAcc.UIAToggleState = utOn then
    begin
      Exit('true');
    end;

    Exit('false');
  end;

  if upSelection in LPatterns then
  begin
    for var LEl in AAcc.UIAElements do
    begin
      if LEl.Selected then
      begin
        Exit(LEl.Name);
      end;
    end;

    Exit('');
  end;

  if upSelectionItem in LPatterns then
  begin
    if AAcc.UIASelected then
    begin
      Exit('true');
    end;

    Exit('false');
  end;

  if upRangeValue in LPatterns then
  begin
    Exit(FloatToStr(AAcc.UIARange.Value));
  end;

  { 아무 패턴도 광고하지 않는 칸 — 종전처럼 값 세터를 읽어 본다. }
  Result := AAcc.UIAValue;
end;

{$REGION 'TUIAProvider'}
constructor TUIARootProvider.Create(AControl: TWinControl);
begin
  inherited Create;
  { 대상 보관은 파생 쪽 몫이다 — 컨트롤 루트와 폼 루트가 서로 다른 필드를 쓴다. }
end;

constructor TUIAProvider.Create(AControl: TWinControl);
begin
  inherited Create(AControl);
  FControl := AControl;
end;

function TUIAProvider.Acc(out AAcc: IAccessibleControl): Boolean;
begin
  Result := Supports(FControl, IAccessibleControl, AAcc);
end;

function TUIAProvider.ElementProviderFromPoint(x: Double; y: Double;
  out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 루트는 단일요소 → 좌표 히트테스트 대상 자식 없음.
  pRetVal := nil;
  Result := S_OK;
end;

function TUIAProvider.get_BoundingRectangle(out pRetVal: UiaRect): HRESULT; stdcall;
var
  LRect: TRect;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LRect := TRect.Empty;
  RunMain(
    procedure
    var
      LTopLeft: TPoint;
    begin
      if FControl = nil then
      begin
        Exit;
      end;

      if not UIACanRealizeWindow(FControl) then
      begin
        Exit;
      end;

      LTopLeft := FControl.ClientToScreen(Point(0, 0));
      LRect := TRect.Create(LTopLeft.X, LTopLeft.Y,
        LTopLeft.X + FControl.Width, LTopLeft.Y + FControl.Height);
    end);

  pRetVal.left := LRect.Left;
  pRetVal.top := LRect.Top;
  pRetVal.width := LRect.Width;
  pRetVal.height := LRect.Height;
  Result := S_OK;
end;

function TUIAProvider.GetEmbeddedFragmentRoots(out pRetVal: SAFEARRAY): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 임베디드 프래그먼트 루트 없음 → null SAFEARRAY 포인터 슬롯.
  PPointer(@pRetVal)^ := nil;
  Result := S_OK;
end;

function TUIAProvider.GetFocus(out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := nil;
  Result := S_OK;
end;

function TUIAProvider.get_FragmentRoot(out pRetVal: IRawElementProviderFragmentRoot): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := Self;
  Result := S_OK;
end;

function TUIAProvider.get_HostRawElementProvider(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
var
  LHost: IRawElementProviderSimple;
  LHandle: HWND;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LHandle := 0;
  RunMain(
    procedure
    begin
      if FControl = nil then
      begin
        Exit;
      end;

      if not UIACanRealizeWindow(FControl) then
      begin
        Exit;
      end;

      LHandle := FControl.Handle;
    end);

  LHost := nil;
  if LHandle <> 0 then
  begin
    // 기본 HWND 프로바이더 체인으로 폴백(호스트 프로바이더).
    UiaHostProviderFromHwnd(LHandle, LHost);
  end;

  pRetVal := LHost;
  Result := S_OK;
end;

function TUIAProvider.get_IsReadOnly(out pRetVal: BOOL): HRESULT; stdcall;
var
  LReadOnly: Boolean;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LReadOnly := True;
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LReadOnly := LAcc.UIAReadOnly;
      end;
    end);

  pRetVal := LReadOnly;
  Result := S_OK;
end;

function TUIAProvider.GetPatternProvider(patternId: UIA_PATTERN_ID; out pRetVal: IUnknown): HRESULT; stdcall;
var
  LPatterns: TUIAPatterns;
  LHasAcc: Boolean;
  LHasScroll: Boolean;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LPatterns := [];
  LHasAcc := False;
  LHasScroll := False;
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LHasAcc := True;
        LPatterns := LAcc.UIAPatterns;
      end;

      LHasScroll := Supports(FControl, IAccessibleScroll);
    end);

  // Self 로부터의 인터페이스 캐스팅은 VCL 무관 → 클로저 밖에서 수행해도 안전.
  pRetVal := nil;
  if LHasAcc then
  begin
    case patternId of
      UIA_InvokePatternId:
        if upInvoke in LPatterns then
        begin
          pRetVal := Self as IInvokeProvider;
        end;
      UIA_ValuePatternId:
        if upValue in LPatterns then
        begin
          pRetVal := Self as IValueProvider;
        end;
      UIA_TogglePatternId:
        if upToggle in LPatterns then
        begin
          pRetVal := Self as IToggleProvider;
        end;
      UIA_GridPatternId:
        if upGrid in LPatterns then
        begin
          pRetVal := Self as IGridProvider;
        end;
      UIA_TablePatternId:
        { 머리글이 있는 격자 — Grid 를 광고하는 곳에서 함께. }
        if upGrid in LPatterns then
        begin
          pRetVal := Self as ITableProvider;
        end;
      UIA_ItemContainerPatternId:
        if upGrid in LPatterns then
        begin
          pRetVal := Self as IItemContainerProvider;
        end;
      UIA_SelectionPatternId:
        if upSelection in LPatterns then
        begin
          pRetVal := Self as ISelectionProvider;
        end;
      UIA_SelectionItemPatternId:
        if upSelectionItem in LPatterns then
        begin
          pRetVal := Self as ISelectionItemProvider;
        end;
      UIA_RangeValuePatternId:
        if upRangeValue in LPatterns then
        begin
          pRetVal := Self as IRangeValueProvider;
        end;
      UIA_ExpandCollapsePatternId:
        if upExpandCollapse in LPatterns then
        begin
          pRetVal := Self as IExpandCollapseProvider;
        end;
      UIA_ScrollPatternId:
        // upScroll 광고 + IAccessibleScroll 구현이 둘 다 있을 때만 부착(죽은 패턴 방지).
        if (upScroll in LPatterns) and LHasScroll then
        begin
          pRetVal := Self as IScrollProvider;
        end;
    end;
  end;

  Result := S_OK;
end;

function TUIAProvider.GetPropertyValue(propertyId: UIA_PROPERTY_ID; out pRetVal: OleVariant): HRESULT; stdcall;
var
  LValue: OleVariant;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LValue := Unassigned;
  RunMain(
    procedure
    begin
      if FControl = nil then
      begin
        Exit;
      end;

      case propertyId of
        UIA_NamePropertyId:
          LValue := RootName;
        UIA_IsRequiredForFormPropertyId:
          { 입력의 Required. 라벨의 Required 는 별표를 그리라는 뜻일 뿐이다. }
          if RootRole <> urText then
          begin
            var LInfo := GetPropInfo(FControl, 'Required');
            LValue := Assigned(LInfo) and (LInfo^.PropType^.Kind = tkBool) and (GetOrdProp(FControl, LInfo) <> 0);
          end;
        UIA_HelpTextPropertyId:
          { 주의: 툴팁의 제자리는 Name 이 아니라 HelpText 다. 지금까지 힌트는 오직 Name 으로만
            소비돼(RootName 폴백) '이름이 곧 툴팁'이 되어 있었다 — 이름은 짧은 라벨,
            HelpText 는 보충 설명이라는 UIA 구분이 무너진 상태였다.
            힌트는 HTML 일 수 있으므로 여기서도 태그를 걷는다. }
          LValue := PlainText(TControl(FControl).Hint);
        UIA_AutomationIdPropertyId:
          LValue := RootAutomationId;
        UIA_AccessKeyPropertyId:
          begin
            var LKey: IUIAAccessKey;
            if Supports(FControl, IUIAAccessKey, LKey) then
            begin
              LValue := LKey.UIAAccessKey;
            end;
          end;
        UIA_ControlTypePropertyId:
          LValue := UIARoleToControlTypeId(RootRole);
        UIA_IsEnabledPropertyId:
          LValue := FControl.Enabled;
        UIA_HasKeyboardFocusPropertyId:
          LValue := FControl.Focused;
        UIA_IsKeyboardFocusablePropertyId:
          // 주의: UIA 는 IsKeyboardFocusable=True 인 요소에만 SetFocus 를 허용한다 — 미보고하면
          // 클라이언트가 "대상 요소가 포커스를 받을 수 없습니다"로 거부한다(에디트에 포커스를
          // 주고 타이핑하는 가장 흔한 자동화 시나리오가 막힌다).
          // TabStop 을 함께 보는 이유: 패널·그룹박스 같은 컨테이너도 CanFocus 는 True 라
          // CanFocus 만으로는 포커스 대상이 아닌 것까지 광고하게 된다.
          LValue := FControl.CanFocus and TTabStopAccess(FControl).TabStop;
        { 주의: 순수 장식(구분선 등)은 훑기에서 뺀다 — 의미 없는 것을 읽어 주면 정작
          중요한 것이 묻히고, 에이전트는 후보가 늘어 잘못 고른다. }
        UIA_IsControlElementPropertyId:
          LValue := not UIARoleIsDecorative(RootRole);
        UIA_IsContentElementPropertyId:
          LValue := not UIARoleIsDecorative(RootRole);
      end;
    end);

  pRetVal := LValue;
  Result := S_OK;
end;

function TUIAProvider.get_ProviderOptions(out pRetVal: ProviderOptions): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  { 주의: UseComThreading 를 빼지 마라 — 이 한 비트가 크로스 프로세스 호출을 <b>메인 스레드로</b>
    모아 준다. 빼면 UIA 가 COM RPC 워커 스레드에서 곧바로 부르는데, 우리 프로바이더는 거기서
    문자열·클로저 캡처 레코드를 델파이 힙에 할당한다. 그 스레드는 BeginThread 를 거치지 않아
    IsMultiThread 가 꺼져 있고, 그러면 FastMM 이 잠금을 건너뛰어 힙이 깨진다(System.Service 의
    IsMultiThread 주석 참조). 컴파일도 게이트도 잡지 못하고, 증상은 원인에서 멀리 떨어져 나온다.
    같은 등록 방식에서 이 비트만 빼면 다른 프로세스의 조회 64회 중 <b>37회를 워커 스레드로</b>
    받는다. 비트가 있으면 0회다.
    파생·새 프래그먼트 프로바이더도 마찬가지다(TUIAFragment 의 같은 메서드 참조). }
  pRetVal := ProviderOptions_ServerSideProvider or ProviderOptions_UseComThreading;
  Result := S_OK;
end;

function TUIAProvider.GetRuntimeId(out pRetVal: SAFEARRAY): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 런타임 Id 는 호스트 프로바이더가 제공 → null SAFEARRAY 포인터 슬롯.
  PPointer(@pRetVal)^ := nil;
  Result := S_OK;
end;

function TUIAProvider.Control: TWinControl;
begin
  Result := FControl;
end;

procedure TUIAProvider.Invalidate;
begin
  FControl := nil;
end;

{ 주의: UIA 의 Invoke·Toggle 은 바로 돌아와야 한다. 호출은 주 스레드에서 COM 요청 안으로 들어오므로(UseComThreading),
  OnClick 이 모달 창을 열면 그 창이 닫힐 때까지 요청이 끝나지 않고 이 프로그램으로 오는 다른 UIA 요청도 모두 멈춘다.
  그래서 요청이 끝난 뒤의 메시지에서 실행한다 — 다음 UIA 요청보다는 먼저 돈다. }
procedure TUIAProvider.RunLater(AProc: TThreadProcedure);
var
  LKeep: IRawElementProviderSimple;
begin
  LKeep := Self;   // 요청이 끝나면 클라이언트가 이 공급자를 놓을 수 있다
  TThread.ForceQueue(nil,
    procedure
    begin
      RunMain(AProc);
      LKeep := nil;
    end);
end;

function TUIAProvider.Invoke: HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  RunLater(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIAInvoke;
      end;
    end);

  Result := S_OK;
end;

function TUIAProvider.Navigate(direction: NavigateDirection; out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
var
  LElements: TUIAElements;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 루트는 부모/형제 없음. 복합(셀 스냅샷 존재)이면 FirstChild/LastChild 를 최상위 요소로.
  // 최상위 = ParentId < 0 인 요소. 플랫 컨트롤(그리드·리스트·탭 등)은 모든 요소가 ParentId=-1
  // 이라 곧 첫/마지막 배열 원소가 되어 기존 동작과 동일하다(무회귀). 트리는 루트 노드만 -1 이므로
  // 첫/마지막 루트 노드가 선택된다.
  pRetVal := nil;
  case direction of
    NavigateDirection_FirstChild:
      begin
        LElements := SnapshotElements;
        for var I := 0 to High(LElements) do
        begin
          if LElements[I].ParentId < 0 then
          begin
            pRetVal := TUIAFragment.Create(Self, LElements[I]) as IRawElementProviderFragment;
            Break;
          end;
        end;
      end;
    NavigateDirection_LastChild:
      begin
        LElements := SnapshotElements;
        for var I := High(LElements) downto 0 do
        begin
          if LElements[I].ParentId < 0 then
          begin
            pRetVal := TUIAFragment.Create(Self, LElements[I]) as IRawElementProviderFragment;
            Break;
          end;
        end;
      end;
  end;

  Result := S_OK;
end;

/// <summary>
///   UIA AutomationId — 컨트롤이 <see cref="IUIAAutomationId"/> 로 지정한 값을 우선하고,
///   없거나 비었으면 컴포넌트 <c>Name</c>(예: <c>btnSave</c>)으로 폴백한다. 이 폴백 덕분에
///   기존 폼들은 아무 수정 없이도 안정적인 automationId 셀렉터를 갖는다(캡션·언어 변경에
///   흔들리는 Name 속성보다 견고).
/// </summary>
function TUIAProvider.RootAutomationId: string;
var
  LAid: IUIAAutomationId;
begin
  Result := '';

  if Supports(FControl, IUIAAutomationId, LAid) then
  begin
    Result := LAid.UIAAutomationId;
  end;

  if Result = '' then
  begin
    Result := FControl.Name;
  end;
end;

function UIALabelNameOf(AControl: TControl): string;
begin
  Result := '';
  if not Assigned(AControl) or not Assigned(AControl.Parent) then
  begin
    Exit;
  end;

  var LParent := AControl.Parent;
  var LHost: IUIALabelHost;
  if Supports(LParent, IUIALabelHost, LHost) then
  begin
    Exit(LHost.UIALabelOf(AControl));
  end;

  for var I := 0 to LParent.ControlCount - 1 do
  begin
    var LLabel: IUIALabelFor;
    if not Supports(LParent.Controls[I], IUIALabelFor, LLabel) then
    begin
      Continue;
    end;

    if LLabel.UIALabelTarget <> AControl then
    begin
      Continue;
    end;

    Result := LLabel.UIALabelText;
    if Result <> '' then
    begin
      Exit;
    end;
  end;
end;

function TUIAProvider.RootName: string;
var
  LAcc: IAccessibleControl;
begin
  { 칸 안의 입력은 칸이 이름을 짓는다 — 힌트는 그 이름의 일부거나 HelpText 다. }
  var LHost: IUIALabelHost;
  if Assigned(FControl.Parent) and Supports(FControl.Parent, IUIALabelHost, LHost) then
  begin
    Result := LHost.UIALabelOf(FControl);
    if Result <> '' then
    begin
      Exit(PlainText(Result));
    end;
  end;

  var LSelf := '';
  if Acc(LAcc) then
  begin
    LSelf := PlainText(LAcc.UIAName);
  end;

  { 주의: <b>컨트롤이 <u>컴포넌트 이름</u>을 돌려준 것은 「이름이 없다」는 뜻이다.</b>
    캡션 없는 칸(콤보·글상자·슬라이더)의 <c>UIAName</c> 은 대개 <c>Hint</c> → <c>Name</c> 으로
    물러선다 — 그 값을 이름으로 받아들이면 「에프 씨엠비 디바이스」를 읽게 되고,
    <b>형제 라벨을 볼 기회조차 사라진다</b>. 그래서 여기서 한 번 걸러 낸다. }
  if (LSelf <> '') and not SameText(LSelf, FControl.Name) then
  begin
    Exit(LSelf);
  end;

  Result := UIALabelNameOf(FControl);
  if Result <> '' then
  begin
    Exit(PlainText(Result));
  end;

  { 주의: <b>컴포넌트 이름으로 물러서지 않는다.</b> <c>FPages</c>·<c>FCmbDevice</c> 같은
    델파이 식별자는 <b>사람에게 읽어 줄 이름이 아니다</b> — 스크린리더가 「에프 페이지스,
    탭」이라고 읽느니 <b>이름 없이</b> 두는 편이 낫다. 그러면 클라이언트가 컨트롤 종류
    (「탭」)로 말해 주고, 그것이 정직하다.
    주의: <b>자동화는 <c>AutomationId</c> 로 찾는다</b> — 거기에는 컴포넌트 이름이 그대로
    들어간다(<c>RootAutomationId</c>). 이름과 식별자는 다른 것이고, 섞으면 둘 다 나빠진다.
    주의: 이름을 주고 싶으면 라벨을 <c>FocusControl</c> 로 잇는다(<c>IUIALabelFor</c>). }
  Result := TControl(FControl).Hint;

  { 주의: 이름은 <b>평문</b>이어야 한다. 힌트는 THintWindow 가 HTML 로 렌더할 수 있어
    <c>&lt;b&gt;</c>·<c>&lt;kbd&gt;</c>·<c>&lt;br&gt;</c> 가 들어 있을 수 있는데, 그대로
    넘기면 화면 리더가 태그까지 읽는다.
    주의: 여기서 한 번 걷으면 <b>모든 컨트롤</b>이 덮인다 — 컨트롤마다 걷게 하면 빠뜨린 곳이
    생기고, 접근성 전용 프로퍼티를 새로 두면 라이브러리 관례(이름 = Hint)와 어긋난다. }
  Result := PlainText(Result);
end;

function TUIAProvider.RootRole: TUIARole;
var
  LAcc: IAccessibleControl;
begin
  if Acc(LAcc) then
  begin
    Exit(LAcc.UIARole);
  end;

  Result := urPane;
end;

/// <summary>
///   컨트롤에 키보드 포커스를 준다(IRawElementProviderFragment.SetFocus).
/// </summary>
/// <remarks>
///   종전에는 S_OK 만 돌려주는 no-op 이었다 — 클라이언트는 성공했다고 믿는데 포커스는
///   그대로여서, 뒤이은 키 입력이 엉뚱한 컨트롤로 갔다. 거짓 성공 대신 실제로 옮기고,
///   옮길 수 없으면 실패를 정직하게 보고한다.
/// </remarks>
function TUIAProvider.SetFocus: HRESULT; stdcall;
var
  LFocused: Boolean;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LFocused := False;
  RunMain(
    procedure
    begin
      if FControl = nil then
      begin
        Exit;
      end;

      if not FControl.CanFocus then
      begin
        Exit;
      end;

      FControl.SetFocus;
      LFocused := FControl.Focused;
    end);

  if not LFocused then
  begin
    Exit(HRESULT(UIA_E_INVALIDOPERATION));
  end;

  Result := S_OK;
end;

function TUIAProvider.SetValue(val: PChar): HRESULT; stdcall;
var
  LValue: string;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LValue := val;
  if not RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIASetValue(LValue);
      end;
    end) then
  begin
    // UIASetValue 파싱 등에서 예외 발생 → RunMain 이 흡수하고 실패를 알림. 호출측에는 실패로 보고.
    Exit(E_FAIL);
  end;

  Result := S_OK;
end;

function TUIAProvider.Toggle: HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  RunLater(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIAToggle;
      end;
    end);

  Result := S_OK;
end;

function TUIAProvider.get_ToggleState(out pRetVal: ToggleState): HRESULT; stdcall;
var
  LState: TUIAToggle;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LState := utOff;
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LState := LAcc.UIAToggleState;
      end;
    end);

  case LState of
    utOn:
      pRetVal := ToggleState_On;
    utIndeterminate:
      pRetVal := ToggleState_Indeterminate;
  else
    pRetVal := ToggleState_Off;
  end;

  Result := S_OK;
end;

function TUIAProvider.get_Value(out pRetVal: PChar): HRESULT; stdcall;
var
  LValue: string;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LValue := '';
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LValue := LAcc.UIAValue;
      end;
    end);

  pRetVal := SysAllocString(PWideChar(LValue));
  Result := S_OK;
end;

function TUIAProvider.SetValue(val: Double): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  if not RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIARangeSetValue(val);
      end;
    end) then
  begin
    // UIARangeSetValue 콜백 예외 → RunMain 이 흡수하고 실패를 알림. 호출측에는 실패로 보고.
    Exit(E_FAIL);
  end;

  Result := S_OK;
end;

function TUIAProvider.get_Value(out pRetVal: Double): HRESULT; stdcall;
var
  LRange: TUIARange;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LRange := Default(TUIARange);
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LRange := LAcc.UIARange;
      end;
    end);

  pRetVal := LRange.Value;
  Result := S_OK;
end;

function TUIAProvider.get_Maximum(out pRetVal: Double): HRESULT; stdcall;
var
  LRange: TUIARange;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LRange := Default(TUIARange);
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LRange := LAcc.UIARange;
      end;
    end);

  pRetVal := LRange.Max;
  Result := S_OK;
end;

function TUIAProvider.get_Minimum(out pRetVal: Double): HRESULT; stdcall;
var
  LRange: TUIARange;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LRange := Default(TUIARange);
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LRange := LAcc.UIARange;
      end;
    end);

  pRetVal := LRange.Min;
  Result := S_OK;
end;

function TUIAProvider.get_LargeChange(out pRetVal: Double): HRESULT; stdcall;
var
  LRange: TUIARange;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LRange := Default(TUIARange);
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LRange := LAcc.UIARange;
      end;
    end);

  pRetVal := LRange.LargeChange;
  Result := S_OK;
end;

function TUIAProvider.get_SmallChange(out pRetVal: Double): HRESULT; stdcall;
var
  LRange: TUIARange;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LRange := Default(TUIARange);
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LRange := LAcc.UIARange;
      end;
    end);

  pRetVal := LRange.SmallChange;
  Result := S_OK;
end;

function TUIAProvider.ParentFragment: IRawElementProviderFragment;
begin
  Result := nil;
  if FControl <> nil then
  begin
    // Vcl.Automation speaks the Win32 binding's interfaces, this unit Vcl.UIAutomation's - the same COM interfaces
    var Element: TAutomationFragment := AutomationFragment(FControl);
    if Assigned(Element) then
      Supports(Element, IRawElementProviderFragment, Result);
  end;
  if Result = nil then
    Result := Self as IRawElementProviderFragment;
end;

function TUIAProvider.FirstChildControl: IRawElementProviderFragment;
begin
  Result := nil;
  if FControl <> nil then
  begin
    var Element: TAutomationFragment := AutomationFirstChild(FControl);
    if Assigned(Element) then
      Supports(Element, IRawElementProviderFragment, Result);
  end;
end;

function TUIAProvider.IsControlValid: Boolean;
begin
  // 포인터 nil 검사만 수행 — Invalidate 의 단일 대입과 원자적이라 스레드 무관하게 안전.
  Result := FControl <> nil;
end;

const
  // 요소 스냅숏을 다시 쓰는 시한(밀리초). 한 번의 훑기(형제 순회)가 이어지는 동안만 살아 있으면 된다.
  SNAPSHOT_CACHE_MS = 50;

function TUIAProvider.SnapshotElements: TUIAElements;
var
  LResult: TUIAElements;
begin
  LResult := nil;
  if FControl = nil then
  begin
    Exit(nil);
  end;

  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      { 주의: 스냅숏을 <b>잠깐 캐시한다</b>. 형제로 한 칸 옮길 때마다 컨트롤 전체를 다시 훑으면, 요소가 n 개인
        컨트롤을 끝까지 걷는 데 n 번의 전체 훑기가 든다(요소 781개 그리드에서 2초).
        주의: 오래 쥐지 않는다 — 화면이 바뀌었는데 옛 요소를 돌려주면 자동화가 없는 것을 누르려 한다.
          접근성 동작과 이벤트는 캐시를 곧바로 버리고(MarkSnapshotStale), 그 밖의 변화는 이 짧은 시한이 덮는다. }
      var LNow := GetTickCount64;
      if AtomicExchange(FSnapshotStale, 0) <> 0 then
      begin
        FSnapshotValid := False;
      end;

      if FSnapshotValid and (LNow - FSnapshotTick <= SNAPSHOT_CACHE_MS) then
      begin
        LResult := FSnapshot;
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LResult := LAcc.UIAElements;
      end;

      AppendGraphicChildren(LResult);

      FSnapshot := LResult;
      FSnapshotTick := LNow;
      FSnapshotValid := True;
    end);

  Result := LResult;
end;

procedure TUIAProvider.MarkSnapshotStale;
begin
  AtomicExchange(FSnapshotStale, 1);
end;

/// <summary>
///   HWND 가 없는 자식 컨트롤(그래픽 컨트롤 — 라벨 등)을 요소 스냅샷 뒤에 덧붙인다.
/// </summary>
/// <remarks>
///   <para><b>왜 필요한가.</b> UIA 는 HWND 를 가진 컨트롤만 스스로 발견한다. 그래픽 컨트롤은 부모의
///   서피스에 직접 그리므로 창이 없고, 따라서 접근성 트리에서 통째로 사라진다. 그렇다고 창을 주면
///   부모 픽셀이 비치는 <b>진짜 투명</b>을 잃는다(창은 자기 클라이언트 영역을 소유하므로, 부모의
///   그라디언트·이미지 배경을 단색 하나로만 흉내낼 수 있다). 그래서 그리드 셀과 같은 길을 쓴다 —
///   창 없이 <b>부모의 프래그먼트</b>로 노출한다.</para>
///
///   <para><b>타입이 아니라 창 유무로 판별하는 이유.</b> 이 유닛은 <c>Vcl.Controls</c> 를 uses 할 수 없다
///   (그쪽이 <c>IAccessibleControl</c> 을 쓰므로 순환). 그래서 <c>TGraphicControl</c> 을 직접 참조하지
///   않고 <c>not (… is TWinControl)</c> 로 판별하는데, 이는 우회가 아니라 오히려 정확한 정의다 —
///   "OS 가 스스로 발견하지 못하는 자식"이 바로 우리가 채워야 할 대상이기 때문이다.</para>
///
///   <para><b>패턴을 붙이지 않는 이유.</b> 프래그먼트의 조작은 <c>UIAElementInvoke(AId)</c> 처럼
///   Id 로 <b>부모 컨트롤</b>에 위임되는데, 부모는 이 Id 를 모른다(자식이 소유한 요소가 아니다).
///   위임 경로 없이 패턴만 광고하면 죽은 패턴이 되므로 <c>Patterns</c> 를 비워 둔다. 라벨은 조작
///   대상이 아니라 <b>읽히는</b> 요소라 Name/Value 만으로 충분하다. 조작 가능한 그래픽 컨트롤이
///   생기면 그때 Id 라우팅을 추가한다.</para>
/// </remarks>
procedure TUIAProvider.AppendGraphicChildren(var AElements: TUIAElements);
var
  LAcc: IAccessibleControl;
  LAid: IUIAAutomationId;
begin
  if FControl = nil then
  begin
    Exit;
  end;

  { 자식 좌표를 스크린으로 옮기려면 이 컨트롤의 창이 필요하다 — 위 헬퍼 주석 참조. }
  if not UIACanRealizeWindow(FControl) then
  begin
    Exit;
  end;

  for var I := 0 to FControl.ControlCount - 1 do
  begin
    var LChild := FControl.Controls[I];

    // HWND 가 있으면 UIA 가 알아서 찾는다 — 중복 노출 금지.
    if LChild is TWinControl then
    begin
      Continue;
    end;

    if not LChild.Visible then
    begin
      Continue;
    end;

    if not Supports(LChild, IAccessibleControl, LAcc) then
    begin
      Continue;
    end;

    var LElement := Default(TUIAElement);
    LElement.Id := UIA_GRAPHIC_CHILD_ID_BASE + I;
    LElement.Role := LAcc.UIARole;
    LElement.Name := LAcc.UIAName;
    LElement.Value := LAcc.UIAValue;
    LElement.Enabled := LAcc.UIAEnabled;   // 제로필 False 가 "비활성 오보고"가 되므로 반드시 명시.
    LElement.Patterns := [];               // 위 remarks 참조 — 위임 경로가 없어 패턴을 광고하지 않는다.
    LElement.Level := -1;
    LElement.ParentId := -1;               // 컨트롤의 직계 자식(최상위 프래그먼트).

    LElement.AutomationId := '';
    if Supports(LChild, IUIAAutomationId, LAid) then
    begin
      LElement.AutomationId := LAid.UIAAutomationId;
    end;

    if LElement.AutomationId = '' then
    begin
      LElement.AutomationId := LChild.Name;   // 컴포넌트 Name 폴백(루트 프로바이더와 동일 규칙).
    end;

    // 프래그먼트 Bounds 는 스크린 좌표 규약(get_BoundingRectangle 참조).
    var LTopLeft := FControl.ClientToScreen(LChild.BoundsRect.TopLeft);
    var LBotRight := FControl.ClientToScreen(LChild.BoundsRect.BottomRight);
    LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);

    AElements := AElements + [LElement];
  end;
end;

procedure TUIAProvider.SelectElement(const AId: Integer);
begin
  if FControl = nil then
  begin
    Exit;
  end;

  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIAElementSelect(AId);
      end;
    end);
end;

procedure TUIAProvider.InvokeElement(const AId: Integer);
begin
  if FControl = nil then
  begin
    Exit;
  end;

  RunLater(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIAElementInvoke(AId);
      end;
    end);
end;

procedure TUIAProvider.ExpandElement(const AId: Integer; AExpand: Boolean);
begin
  if FControl = nil then
  begin
    Exit;
  end;

  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIAElementExpand(AId, AExpand);
      end;
    end);
end;

procedure TUIAProvider.ToggleElement(const AId: Integer);
begin
  if FControl = nil then
  begin
    Exit;
  end;

  RunLater(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIAElementToggle(AId);
      end;
    end);
end;

function TUIAProvider.SetElementValue(const AId: Integer; const AValue: string): Boolean;
var
  LSupported: Boolean;
begin
  if FControl = nil then
  begin
    Exit(False);
  end;

  LSupported := False;
  if not RunMain(
    procedure
    var
      LEdit: IAccessibleEditable;
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleEditable, LEdit) then
      begin
        LSupported := True;
        MarkSnapshotStale;
        LEdit.UIAElementSetValue(AId, AValue);
      end;
    end) then
  begin
    // 커밋 경로(OnSetCellText 등 사용자 코드)에서 예외 → RunMain 이 흡수. 호출측에는 실패로 보고.
    Exit(False);
  end;

  Result := LSupported;
end;

function TUIAProvider.ScrollElementIntoView(const AId: Integer): Boolean;
var
  LSupported: Boolean;
begin
  if FControl = nil then
  begin
    Exit(False);
  end;

  LSupported := False;
  if not RunMain(
    procedure
    var
      LScroll: IAccessibleScroll;
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleScroll, LScroll) then
      begin
        LSupported := True;
        MarkSnapshotStale;
        LScroll.UIAElementScrollIntoView(AId);
      end;
    end) then
  begin
    Exit(False);
  end;

  Result := LSupported;
end;

function TUIAProvider.SupportsFocus: Boolean;
var
  LSupported: Boolean;
begin
  if FControl = nil then
  begin
    Exit(False);
  end;

  LSupported := False;
  RunMain(
    procedure
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      LSupported := Supports(FControl, IAccessibleFocus);
    end);

  Result := LSupported;
end;

function TUIAProvider.SupportsScroll: Boolean;
var
  LSupported: Boolean;
begin
  if FControl = nil then
  begin
    Exit(False);
  end;

  LSupported := False;
  RunMain(
    procedure
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      LSupported := Supports(FControl, IAccessibleScroll);
    end);

  Result := LSupported;
end;

function TUIAProvider.FocusElement(const AId: Integer): Boolean;
var
  LSupported: Boolean;
begin
  if FControl = nil then
  begin
    Exit(False);
  end;

  LSupported := False;
  if not RunMain(
    procedure
    var
      LFocus: IAccessibleFocus;
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleFocus, LFocus) then
      begin
        LSupported := True;
        MarkSnapshotStale;
        LFocus.UIAElementSetFocus(AId);
      end;
    end) then
  begin
    Exit(False);
  end;

  Result := LSupported;
end;

function TUIAProvider.AddElementToSelection(const AId: Integer): TUIASelectResult;
var
  LResult: TUIASelectResult;
begin
  if FControl = nil then
  begin
    Exit(usrNotSupported);
  end;

  LResult := usrNotSupported;
  if not RunMain(
    procedure
    var
      LSel: IAccessibleSelectionEdit;
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleSelectionEdit, LSel) then
      begin
        MarkSnapshotStale;
        if LSel.UIAElementAddToSelection(AId) then
        begin
          LResult := usrOk;
        end
        else
        begin
          LResult := usrFailed;
        end;
      end;
    end) then
  begin
    Exit(usrFailed);
  end;

  Result := LResult;
end;

function TUIAProvider.RemoveElementFromSelection(const AId: Integer): TUIASelectResult;
var
  LResult: TUIASelectResult;
begin
  if FControl = nil then
  begin
    Exit(usrNotSupported);
  end;

  LResult := usrNotSupported;
  if not RunMain(
    procedure
    var
      LSel: IAccessibleSelectionEdit;
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleSelectionEdit, LSel) then
      begin
        MarkSnapshotStale;
        if LSel.UIAElementRemoveFromSelection(AId) then
        begin
          LResult := usrOk;
        end
        else
        begin
          LResult := usrFailed;
        end;
      end;
    end) then
  begin
    Exit(usrFailed);
  end;

  Result := LResult;
end;

function TUIAProvider.Scroll(horizontalAmount: ScrollAmount; verticalAmount: ScrollAmount): HRESULT; stdcall;
var
  LHorz: TUIAScrollAmount;
  LVert: TUIAScrollAmount;

  function MapAmount(AAmount: ScrollAmount): TUIAScrollAmount;
  begin
    case AAmount of
      ScrollAmount_LargeDecrement:
        Result := saLargeDecrement;
      ScrollAmount_SmallDecrement:
        Result := saSmallDecrement;
      ScrollAmount_LargeIncrement:
        Result := saLargeIncrement;
      ScrollAmount_SmallIncrement:
        Result := saSmallIncrement;
    else
      Result := saNoAmount;
    end;
  end;

begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LHorz := MapAmount(horizontalAmount);
  LVert := MapAmount(verticalAmount);
  if not RunMain(
    procedure
    var
      LScroll: IAccessibleScroll;
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleScroll, LScroll) then
      begin
        LScroll.UIAScroll(LHorz, LVert);
      end;
    end) then
  begin
    Exit(E_FAIL);
  end;

  Result := S_OK;
end;

function TUIAProvider.SetScrollPercent(horizontalPercent: Double; verticalPercent: Double): HRESULT; stdcall;
var
  LHorz: Double;
  LVert: Double;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 음수(UIA_ScrollPatternNoScroll)는 "해당 축 변경 없음" — 컨트롤 구현이 그대로 판별한다.
  LHorz := horizontalPercent;
  LVert := verticalPercent;
  if not RunMain(
    procedure
    var
      LScroll: IAccessibleScroll;
    begin
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleScroll, LScroll) then
      begin
        LScroll.UIAScrollToPercent(LHorz, LVert);
      end;
    end) then
  begin
    Exit(E_FAIL);
  end;

  Result := S_OK;
end;

function TUIAProvider.ScrollInfo: TUIAScrollInfo;
var
  LInfo: TUIAScrollInfo;
begin
  LInfo := Default(TUIAScrollInfo);
  LInfo.HorizontalScrollPercent := UIA_ScrollPatternNoScroll;
  LInfo.VerticalScrollPercent := UIA_ScrollPatternNoScroll;
  LInfo.HorizontalViewSize := 100;
  LInfo.VerticalViewSize := 100;

  if FControl = nil then
  begin
    Exit(LInfo);
  end;

  RunMain(
    procedure
    var
      LScroll: IAccessibleScroll;
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleScroll, LScroll) then
      begin
        LInfo := LScroll.UIAScrollInfo;
      end;
    end);

  Result := LInfo;
end;

function TUIAProvider.get_HorizontalScrollPercent(out pRetVal: Double): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := ScrollInfo.HorizontalScrollPercent;
  Result := S_OK;
end;

function TUIAProvider.get_VerticalScrollPercent(out pRetVal: Double): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := ScrollInfo.VerticalScrollPercent;
  Result := S_OK;
end;

function TUIAProvider.get_HorizontalViewSize(out pRetVal: Double): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := ScrollInfo.HorizontalViewSize;
  Result := S_OK;
end;

function TUIAProvider.get_VerticalViewSize(out pRetVal: Double): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := ScrollInfo.VerticalViewSize;
  Result := S_OK;
end;

function TUIAProvider.get_HorizontallyScrollable(out pRetVal: BOOL): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := ScrollInfo.HorizontallyScrollable;
  Result := S_OK;
end;

function TUIAProvider.get_VerticallyScrollable(out pRetVal: BOOL): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := ScrollInfo.VerticallyScrollable;
  Result := S_OK;
end;

function TUIAProvider.GridCounts(out ARowCount, AColCount: Integer): Boolean;
var
  LRows: Integer;
  LCols: Integer;
  LOk: Boolean;
begin
  ARowCount := 0;
  AColCount := 0;
  if FControl = nil then
  begin
    Exit(False);
  end;

  LRows := 0;
  LCols := 0;
  LOk := False;
  RunMain(
    procedure
    var
      LGrid: IAccessibleGrid;
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleGrid, LGrid) then
      begin
        LRows := LGrid.UIAGridRowCount;
        LCols := LGrid.UIAGridColumnCount;
        LOk := True;
      end;
    end);

  ARowCount := LRows;
  AColCount := LCols;
  Result := LOk;
end;

function TUIAProvider.GetItem(row: Integer; column: Integer; out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
var
  LElements: TUIAElements;

  function FindFragment: Boolean;
  begin
    Result := False;
    LElements := SnapshotElements;
    for var I := 0 to High(LElements) do
    begin
      if (LElements[I].Row = row) and (LElements[I].Col = column) then
      begin
        pRetVal := TUIAFragment.Create(Self, LElements[I]) as IRawElementProviderSimple;
        Exit(True);
      end;
    end;
  end;

var
  LRowCount: Integer;
  LColCount: Integer;
  LTargetRow: Integer;
  LTargetCol: Integer;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := nil;
  if FindFragment then
  begin
    Exit(S_OK);
  end;

  // 스냅샷은 가시 요소만 담으므로 화면 밖 셀은 여기서 발견되지 않는다. 그리드가
  // IAccessibleGrid 를 구현하면 대상 셀을 화면으로 스크롤(실체화)한 뒤 재조회한다 —
  // 이것이 없으면 스크립트가 화면 밖 행에 영영 접근할 수 없다(가상화 그리드의 표준 동작).
  if not GridCounts(LRowCount, LColCount) then
  begin
    Exit(S_OK);
  end;

  if (row < 0) or (row >= LRowCount) or (column < 0) or (column >= LColCount) then
  begin
    Exit(S_OK);
  end;

  LTargetRow := row;
  LTargetCol := column;
  RunMain(
    procedure
    var
      LGrid: IAccessibleGrid;
    begin
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleGrid, LGrid) then
      begin
        LGrid.UIAGridScrollCellIntoView(LTargetRow, LTargetCol);
      end;
    end);

  FindFragment;
  Result := S_OK;
end;

function TUIAProvider.get_RowCount(out pRetVal: Integer): HRESULT; stdcall;
var
  LElements: TUIAElements;
  LMax: Integer;
  LRowCount: Integer;
  LColCount: Integer;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 컨트롤이 총 행수를 보고하면 그 값을 쓴다(스냅샷 max 는 가시 범위라 스크롤 위치에 따라 변한다).
  if GridCounts(LRowCount, LColCount) then
  begin
    pRetVal := LRowCount;
    Exit(S_OK);
  end;

  LElements := SnapshotElements;
  LMax := -1;
  for var I := 0 to High(LElements) do
  begin
    if LElements[I].Row > LMax then
    begin
      LMax := LElements[I].Row;
    end;
  end;

  pRetVal := LMax + 1;
  Result := S_OK;
end;

function TUIAProvider.get_ColumnCount(out pRetVal: Integer): HRESULT; stdcall;
var
  LElements: TUIAElements;
  LMax: Integer;
  LRowCount: Integer;
  LColCount: Integer;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  if GridCounts(LRowCount, LColCount) then
  begin
    pRetVal := LColCount;
    Exit(S_OK);
  end;

  LElements := SnapshotElements;
  LMax := -1;
  for var I := 0 to High(LElements) do
  begin
    if LElements[I].Col > LMax then
    begin
      LMax := LElements[I].Col;
    end;
  end;

  pRetVal := LMax + 1;
  Result := S_OK;
end;

function TUIAProvider.GetSelection(out pRetVal: SAFEARRAY): HRESULT; stdcall;
var
  LElements: TUIAElements;
  LArray: PSafeArray;
  LIndex: Longint;
  LCount: Integer;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 기본값(빈 선택)으로 out 슬롯 초기화.
  PPointer(@pRetVal)^ := nil;

  { 주의: 스냅샷은 화면에 걸친 요소만 담는다(관례) — 그것만 훑으면 스크롤 밖의 선택이 빠진다.
    컨트롤이 IAccessibleSelectionState 를 구현하면 뷰포트와 무관한 목록을 받아 쓴다.
    미구현이면 종전대로 스냅샷을 훑는다(무회귀). }
  var LSelState: IAccessibleSelectionState;
  if Supports(FControl, IAccessibleSelectionState, LSelState) then
  begin
    LElements := LSelState.UIASelectedElements;
    for var I := 0 to High(LElements) do
    begin
      { 컨트롤이 Selected 를 안 채웠어도 "선택된 것들"로 받았으므로 그렇게 다룬다. }
      LElements[I].Selected := True;
    end;
  end
  else
  begin
    LElements := SnapshotElements;
  end;

  LCount := 0;
  for var I := 0 to High(LElements) do
  begin
    if LElements[I].Selected then
    begin
      Inc(LCount);
    end;
  end;

  // VT_UNKNOWN 벡터(선택된 요소의 프래그먼트). 빈 선택도 0-길이 배열로 반환.
  LArray := SafeArrayCreateVector(VT_UNKNOWN, 0, LCount);
  if LArray = nil then
  begin
    Exit(E_OUTOFMEMORY);
  end;

  LIndex := 0;
  for var I := 0 to High(LElements) do
  begin
    if not LElements[I].Selected then
    begin
      Continue;
    end;

    // 프래그먼트 인터페이스를 SAFEARRAY 에 저장한다. VT_UNKNOWN 요소는 **인터페이스 포인터 값 자체**를
    // pv 로 넘겨야 한다(SafeArrayPutIntfElement 주석의 함정 참조). 배열이 AddRef 로 소유권을 잡고, 지역
    // 인터페이스 변수는 스코프를 벗어나며 Release 되어 참조는 정확히 1(배열 소유)로 남는다.
    var LFrag: IRawElementProviderSimple := TUIAFragment.Create(Self, LElements[I]) as IRawElementProviderSimple;
    SafeArrayPutIntfElement(LArray, LIndex, Pointer(LFrag));
    Inc(LIndex);
  end;

  PPointer(@pRetVal)^ := LArray;
  Result := S_OK;
end;

function TUIAProvider.FragmentArray(const AElements: TUIAElements; const AWhere: TFunc<TUIAElement, Boolean>;
  out pRetVal: SAFEARRAY): HRESULT;
var
  LArray: PSafeArray;
  LIndex: Longint;
begin
  PPointer(@pRetVal)^ := nil;
  var LCount := 0;
  for var I := 0 to High(AElements) do
    if AWhere(AElements[I]) then
      Inc(LCount);
  LArray := SafeArrayCreateVector(VT_UNKNOWN, 0, LCount);
  if LArray = nil then
    Exit(E_OUTOFMEMORY);
  LIndex := 0;
  for var I := 0 to High(AElements) do
    if AWhere(AElements[I]) then
    begin
      { VT_UNKNOWN 은 인터페이스 포인터 값 자체를 넘긴다 — GetSelection 의 주석과 같다. }
      var LFrag: IRawElementProviderSimple := TUIAFragment.Create(Self, AElements[I]) as IRawElementProviderSimple;
      SafeArrayPutIntfElement(LArray, LIndex, Pointer(LFrag));
      Inc(LIndex);
    end;
  PPointer(@pRetVal)^ := LArray;
  Result := S_OK;
end;

function TUIAProvider.FindItemByProperty(pStartAfter: IRawElementProviderSimple; propertyId: UIA_PROPERTY_ID;
  value: OleVariant; out pFound: IRawElementProviderSimple): HRESULT; stdcall;
var
  LAfterId: OleVariant;
begin
  pFound := nil;
  if FControl = nil then
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  var LElements := SnapshotElements;

  { 1) 그리드 셀 AutomationId(<그리드>.r<행>.<열 키>) — 열 키는 머리글 AutomationId 에서 열 번호로 바꾸고 GetItem 이
       화면 밖 행을 실체화한다. }
  if (propertyId = UIA_AutomationIdPropertyId) and (pStartAfter = nil) then
  begin
    var LWant := VarToStr(value);
    var R := LWant.IndexOf('.r');
    if R > 0 then
    begin
      var LRest := LWant.Substring(R + 2);
      var D := LRest.IndexOf('.');
      var LRow := StrToIntDef(LRest.Substring(0, D), -1);
      var LKey := LRest.Substring(D + 1);
      if (D > 0) and (LRow >= 0) then
        for var E in LElements do
          if (E.Role = urHeaderItem) and E.AutomationId.EndsWith('.header.' + LKey) then
          begin
            Result := GetItem(LRow, E.Col, pFound);
            Exit;
          end;
    end;
  end;

  { 2) 지금 요소에서 — pStartAfter 다음부터. }
  var LStart := 0;
  if pStartAfter <> nil then
  begin
    pStartAfter.GetPropertyValue(UIA_AutomationIdPropertyId, LAfterId);
    var LAfterName: OleVariant;
    pStartAfter.GetPropertyValue(UIA_NamePropertyId, LAfterName);
    for var I := 0 to High(LElements) do
      if (LElements[I].AutomationId = VarToStr(LAfterId)) and (PlainText(LElements[I].Name) = VarToStr(LAfterName)) then
      begin
        LStart := I + 1;
        Break;
      end;
  end;
  for var I := LStart to High(LElements) do
  begin
    var E := LElements[I];
    var LHit := False;
    if propertyId = 0 then
      LHit := True
    else
    if propertyId = UIA_AutomationIdPropertyId then
      LHit := E.AutomationId = VarToStr(value)
    else
    if propertyId = UIA_NamePropertyId then
      LHit := PlainText(E.Name) = VarToStr(value)
    else
    if propertyId = UIA_ValueValuePropertyId then
      LHit := E.Value = VarToStr(value)
    else
      Exit(E_INVALIDARG);
    if LHit then
    begin
      pFound := TUIAFragment.Create(Self, E) as IRawElementProviderSimple;
      Exit(S_OK);
    end;
  end;
  Result := S_OK;   // 못 찾으면 pFound=nil(UIA 규약)
end;

function TUIAProvider.GetRowHeaders(out pRetVal: SAFEARRAY): HRESULT; stdcall;
begin
  if FControl = nil then
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  Result := FragmentArray(nil, function(E: TUIAElement): Boolean begin Result := False; end, pRetVal);
end;

function TUIAProvider.GetColumnHeaders(out pRetVal: SAFEARRAY): HRESULT; stdcall;
begin
  if FControl = nil then
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  Result := FragmentArray(SnapshotElements,
    function(E: TUIAElement): Boolean begin Result := E.Role = urHeaderItem; end, pRetVal);
end;

function TUIAProvider.get_RowOrColumnMajor(out pRetVal: RowOrColumnMajor): HRESULT; stdcall;
begin
  if FControl = nil then
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  pRetVal := RowOrColumnMajor_RowMajor;
  Result := S_OK;
end;

function TUIAProvider.get_CanSelectMultiple(out pRetVal: BOOL): HRESULT; stdcall;
var
  LCanMulti: Boolean;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // IAccessibleMultiSelect 를 함께 구현한 컨트롤(예: TThumbView)은 실제 다중선택
  // 여부를 반영하고, 미구현 컨트롤(단일 선택)은 기존처럼 False.
  LCanMulti := False;
  RunMain(
    procedure
    var
      LMulti: IAccessibleMultiSelect;
    begin
      // FControl 역참조(Supports)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Supports(FControl, IAccessibleMultiSelect, LMulti) then
      begin
        LCanMulti := LMulti.UIACanSelectMultiple;
      end;
    end);

  pRetVal := LCanMulti;
  Result := S_OK;
end;

function TUIAProvider.get_IsSelectionRequired(out pRetVal: BOOL): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := False;
  Result := S_OK;
end;

function TUIAProvider.Select: HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  if not RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIASelectSelf;
      end;
    end) then
  begin
    // UIASelectSelf 콜백 예외 → RunMain 이 흡수하고 실패를 알림. 호출측에는 실패로 보고.
    Exit(E_FAIL);
  end;

  Result := S_OK;
end;

function TUIAProvider.AddToSelection: HRESULT; stdcall;
begin
  // 단일 선택 항목(라디오) — AddToSelection 은 Select 와 동일하게 처리.
  Result := Select;
end;

function TUIAProvider.RemoveFromSelection: HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 라디오 항목은 개별 선택 해제 불가 → 무시(S_OK).
  Result := S_OK;
end;

function TUIAProvider.get_IsSelected(out pRetVal: BOOL): HRESULT; stdcall;
var
  LSelected: Boolean;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LSelected := False;
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LSelected := LAcc.UIASelected;
      end;
    end);

  pRetVal := LSelected;
  Result := S_OK;
end;

function TUIAProvider.get_SelectionContainer(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 라디오 항목 자체 컨트롤은 명시적 선택 컨테이너 프로바이더가 없다(호스트 트리가 그룹 노출).
  pRetVal := nil;
  Result := S_OK;
end;

function TUIAProvider.Expand: HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  if not RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIAExpandSelf(True);
      end;
    end) then
  begin
    // UIAExpandSelf 콜백 예외 → RunMain 이 흡수하고 실패를 알림. 호출측에는 실패로 보고.
    Exit(E_FAIL);
  end;

  Result := S_OK;
end;

function TUIAProvider.Collapse: HRESULT; stdcall;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  if not RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        MarkSnapshotStale;
        LAcc.UIAExpandSelf(False);
      end;
    end) then
  begin
    // UIAExpandSelf 콜백 예외 → RunMain 이 흡수하고 실패를 알림. 호출측에는 실패로 보고.
    Exit(E_FAIL);
  end;

  Result := S_OK;
end;

function TUIAProvider.get_ExpandCollapseState(out pRetVal: ExpandCollapseState): HRESULT; stdcall;
var
  LExpanded: Boolean;
begin
  if FControl = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LExpanded := False;
  RunMain(
    procedure
    var
      LAcc: IAccessibleControl;
    begin
      // FControl 역참조(Acc)는 반드시 메인 스레드 클로저 안에서, 재확인 후 수행(UAF 방지).
      if FControl = nil then
      begin
        Exit;
      end;

      if Acc(LAcc) then
      begin
        LExpanded := LAcc.UIAExpanded;
      end;
    end);

  // 루트는 패턴 광고 자체가 upExpandCollapse 여부로 게이팅되므로(GetPatternProvider),
  // 여기까지 도달했다면 항상 Expandable — LeafNode 는 보고하지 않는다.
  if LExpanded then
  begin
    pRetVal := ExpandCollapseState_Expanded;
  end
  else
  begin
    pRetVal := ExpandCollapseState_Collapsed;
  end;

  Result := S_OK;
end;
{$ENDREGION}

{$REGION 'TUIAFormProvider'}

/// <summary>패턴은 하나도 제공하지 않는다 — 창의 Window/Transform 패턴은 호스트(OS)가 담당한다.</summary>
function TUIAFormProvider.GetPatternProvider(patternId: UIA_PATTERN_ID;
  out pRetVal: IUnknown): HRESULT; stdcall;
begin
  pRetVal := nil;
  Result := S_OK;
end;

/// <summary>
///   AutomationId 만 채운다. 그 외 속성은 <c>Unassigned</c> 를 반환해 UIA 가 호스트(기본 창)
///   프로바이더의 값을 쓰게 한다 — 그래야 ControlType 이 <c>Window</c> 로, Name 이 캡션으로
///   정상 보고된다. 폼이 <see cref="IUIAAutomationId"/> 로 지정한 값을 우선하고, 비었으면
///   컴포넌트 <c>Name</c>(예: <c>frmLogin</c>)으로 폴백한다(컨트롤과 동일한 규약).
/// </summary>
/// <remarks>
///   주의: <b>조상 것을 부르지 않는다.</b> <see cref="TUIAProvider"/> 는 Name·ControlType·
///   IsEnabled 를 자기 값으로 내는데, 창에서는 그것이 곧 트리를 망가뜨린다(클래스 주석 참조).
/// </remarks>
function TUIAFormProvider.GetPropertyValue(propertyId: UIA_PROPERTY_ID;
  out pRetVal: OleVariant): HRESULT; stdcall;
var
  LValue: OleVariant;
begin
  if Control = nil then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  LValue := Unassigned;

  if propertyId = UIA_AutomationIdPropertyId then
  begin
    RunMain(
      procedure
      var
        LAid: IUIAAutomationId;
        LText: string;
      begin
        if Control = nil then
        begin
          Exit;
        end;

        LText := '';
        if Supports(Control, IUIAAutomationId, LAid) then
        begin
          LText := LAid.UIAAutomationId;
        end;

        if LText = '' then
        begin
          LText := Control.Name;
        end;

        if LText <> '' then
        begin
          LValue := LText;
        end;
      end);
  end;

  pRetVal := LValue;
  Result := S_OK;
end;
{$ENDREGION}

{$REGION 'TUIAFragment'}
constructor TUIAFragment.Create(ARoot: TUIAProvider; const AElement: TUIAElement);
begin
  inherited Create;
  FRoot := ARoot;
  // 루트를 인터페이스로 보유 → 루트 수명 유지(FRoot 포인터가 유효함을 보장).
  FRootIntf := ARoot as IRawElementProviderFragmentRoot;
  FElement := AElement;
end;

function TUIAFragment.SiblingAt(const AElements: TUIAElements; ADelta: Integer): IRawElementProviderFragment;
var
  LOrder: TList<Integer>;
begin
  Result := nil;
  // 같은 ParentId 를 가진 형제 요소들을 문서(배열) 순서대로 수집한다. 플랫 컨트롤은 모든 요소가
  // 동일 ParentId(-1)라 배열 전체가 형제가 되어 기존 인접-인덱스 탐색과 동일하게 동작한다(무회귀).
  LOrder := TList<Integer>.Create;
  try
    for var I := 0 to High(AElements) do
    begin
      if AElements[I].ParentId = FElement.ParentId then
      begin
        LOrder.Add(I);
      end;
    end;

    var LPos := -1;
    for var K := 0 to LOrder.Count - 1 do
    begin
      if AElements[LOrder[K]].Id = FElement.Id then
      begin
        LPos := K;
        Break;
      end;
    end;

    if LPos < 0 then
    begin
      Exit;
    end;

    var LTarget := LPos + ADelta;
    if (LTarget >= 0) and (LTarget < LOrder.Count) then
    begin
      Result := TUIAFragment.Create(FRoot, AElements[LOrder[LTarget]]) as IRawElementProviderFragment;
    end;
  finally
    LOrder.Free;
  end;
end;

function TUIAFragment.ChildEdge(const AElements: TUIAElements; AFirst: Boolean): IRawElementProviderFragment;
var
  LFound: Integer;
begin
  Result := nil;
  // ParentId 가 현재 요소 Id 인 자식을 찾는다. 플랫 컨트롤은 자식이 없어(모두 ParentId=-1) nil 을
  // 반환하므로 잎 요소로 동작한다(무회귀).
  LFound := -1;
  for var I := 0 to High(AElements) do
  begin
    if AElements[I].ParentId = FElement.Id then
    begin
      LFound := I;
      if AFirst then
      begin
        Break;
      end;
    end;
  end;

  if LFound >= 0 then
  begin
    Result := TUIAFragment.Create(FRoot, AElements[LFound]) as IRawElementProviderFragment;
  end;
end;

function TUIAFragment.get_ProviderOptions(out pRetVal: ProviderOptions): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 주의: UseComThreading 를 빼지 마라 — 까닭은 TUIAProvider.get_ProviderOptions 의 주석에 있다.
  pRetVal := ProviderOptions_ServerSideProvider or ProviderOptions_UseComThreading;
  Result := S_OK;
end;

function TUIAFragment.GetPatternProvider(patternId: UIA_PATTERN_ID; out pRetVal: IUnknown): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 패턴 광고는 전적으로 FElement.Patterns 에 근거(역할별 요소 공용). 미해당 패턴은 nil.
  pRetVal := nil;
  case patternId of
    UIA_GridItemPatternId:
      if upGridItem in FElement.Patterns then
      begin
        pRetVal := Self as IGridItemProvider;
      end;
    UIA_TableItemPatternId:
      if upGridItem in FElement.Patterns then
      begin
        pRetVal := Self as ITableItemProvider;
      end;
    UIA_SelectionItemPatternId:
      if upSelectionItem in FElement.Patterns then
      begin
        pRetVal := Self as ISelectionItemProvider;
      end;
    UIA_ValuePatternId:
      if upValue in FElement.Patterns then
      begin
        // 값을 정식 ValuePattern 으로 노출(GetPropertyValue 의 UIA_ValueValuePropertyId 와 연동).
        pRetVal := Self as IValueProvider;
      end;
    UIA_InvokePatternId:
      if upInvoke in FElement.Patterns then
      begin
        pRetVal := Self as IInvokeProvider;
      end;
    UIA_ExpandCollapsePatternId:
      if upExpandCollapse in FElement.Patterns then
      begin
        pRetVal := Self as IExpandCollapseProvider;
      end;
    UIA_TogglePatternId:
      if upToggle in FElement.Patterns then
      begin
        pRetVal := Self as IToggleProvider;
      end;
    UIA_ScrollItemPatternId:
      // 컨트롤이 스크롤 경로(IAccessibleScroll)를 제공할 때만 광고 — no-op 패턴 방지.
      if FRoot.SupportsScroll then
      begin
        pRetVal := Self as IScrollItemProvider;
      end;
    UIA_VirtualizedItemPatternId:
      // 격자 셀이고 스크롤할 수 있을 때만(ItemContainer 짝).
      if (upGridItem in FElement.Patterns) and FRoot.SupportsScroll then
      begin
        pRetVal := Self as IVirtualizedItemProvider;
      end;
  end;

  Result := S_OK;
end;

function TUIAFragment.GetRowHeaderItems(out pRetVal: SAFEARRAY): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  Result := FRoot.FragmentArray(nil, function(E: TUIAElement): Boolean begin Result := False; end, pRetVal);
end;

function TUIAFragment.GetColumnHeaderItems(out pRetVal: SAFEARRAY): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  var LCol := FElement.Col;
  Result := FRoot.FragmentArray(FRoot.SnapshotElements,
    function(E: TUIAElement): Boolean begin Result := (E.Role = urHeaderItem) and (E.Col = LCol); end, pRetVal);
end;

function TUIAFragment.Realize: HRESULT; stdcall;
begin
  Result := ScrollIntoView;
end;

function TUIAFragment.ScrollIntoView: HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  if not FRoot.ScrollElementIntoView(FElement.Id) then
  begin
    Exit(HRESULT(UIA_E_NOTSUPPORTED));
  end;

  Result := S_OK;
end;

function TUIAFragment.GetPropertyValue(propertyId: UIA_PROPERTY_ID; out pRetVal: OleVariant): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // FElement 는 값복사 스냅샷 → VCL 접근 없이 안전(RunMain 불요).
  case propertyId of
    UIA_NamePropertyId:
      { RootName 과 같은 이유로 태그를 걷는다 — 내부 요소 이름도 힌트에서 오는 일이 많다. }
      pRetVal := PlainText(FElement.Name);
    UIA_HelpTextPropertyId:
      { 요소가 자기 툴팁을 제공할 때만 보고한다. 빈 값이면 VT_EMPTY —
        이 필드를 채우지 않는 기존 producer 는 종전대로 미보고된다(무회귀). }
      if FElement.HelpText <> '' then
      begin
        pRetVal := PlainText(FElement.HelpText);
      end;
    UIA_ControlTypePropertyId:
      pRetVal := UIARoleToControlTypeId(FElement.Role);
    UIA_ValueValuePropertyId:
      pRetVal := FElement.Value;
    UIA_AutomationIdPropertyId:
      // 요소가 자기 AutomationId 를 제공하면 그것을, 아니면 컨트롤 안의 자리(Item_3)를 쓴다 — 클라이언트가
      // 이름 없는 항목도 찾을 수 있게. 자리는 항목이 바뀌지 않는 동안 안정이다.
      if FElement.AutomationId <> '' then
      begin
        pRetVal := FElement.AutomationId;
      end
      else
      begin
        pRetVal := 'Item_' + IntToStr(FElement.Id + 1);
      end;
    UIA_IsEnabledPropertyId:
      // 항목 실제 활성화 상태 반영(모든 producer 가 Enabled 를 명시 설정).
      pRetVal := FElement.Enabled;
    UIA_HasKeyboardFocusPropertyId:
      // 항목 단위 키보드 포커스(그리드의 현재 셀 + 컨트롤 포커스). Focused 를 채우지 않는 producer 는
      // 제로필 False 라 종전과 동일하게 보고된다.
      pRetVal := FElement.Focused;
    UIA_IsKeyboardFocusablePropertyId:
      // 주의: UIA 는 IsKeyboardFocusable=True 인 요소에만 SetFocus 를 허용한다(False 면 클라이언트에
      // "대상 요소가 포커스를 받을 수 없습니다" 예외). 컨트롤이 IAccessibleFocus 를 구현해 실제로
      // 항목 포커스를 옮길 수 있을 때만 True — 미구현 컨트롤은 종전대로 미보고(무회귀).
      pRetVal := FElement.Enabled and FRoot.SupportsFocus;
    UIA_LevelPropertyId:
      // 트리 계층 깊이(1-based, 루트=1). FElement.Level 은 0-based → +1. 미해당(-1)이면 미반환(VT_EMPTY).
      if FElement.Level >= 0 then
      begin
        pRetVal := FElement.Level + 1;
      end
      else
      begin
        pRetVal := Unassigned;
      end;
    { 주의: 요소 단위 장식도 뺀다 — 메뉴 구분선처럼 <b>훑기에 걸리면 안 되는 항목</b>이
      컬렉션 안에 섞여 있다. 판정은 루트와 같은 함수를 쓴다. }
    UIA_IsControlElementPropertyId:
      pRetVal := not UIARoleIsDecorative(FElement.Role);
    UIA_IsContentElementPropertyId:
      pRetVal := not UIARoleIsDecorative(FElement.Role);
  else
    pRetVal := Unassigned;
  end;

  Result := S_OK;
end;

function TUIAFragment.get_HostRawElementProvider(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 셀은 자체 HWND 가 없음 → 호스트 프로바이더 없음.
  pRetVal := nil;
  Result := S_OK;
end;

function TUIAFragment.Navigate(direction: NavigateDirection; out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
var
  LElements: TUIAElements;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 계층(Level/ParentId 기반) Navigate. 스냅샷을 재취득해 부모/자식/형제를 ParentId·Id 로 탐색한다.
  // 플랫 컨트롤(그리드·리스트·탭 등, 모든 요소 ParentId=-1)은 Parent→루트, 형제→배열 인접, 자식→없음
  // 으로 자연히 귀결되어 기존 동작과 동일하다(무회귀).
  pRetVal := nil;
  case direction of
    NavigateDirection_Parent:
      begin
        if FElement.ParentId < 0 then
        begin
          // 루트 노드(부모 없음) → 컨트롤의 UIA 요소(없으면 FragmentRoot)가 부모.
          pRetVal := FRoot.ParentFragment;
        end
        else
        begin
          LElements := FRoot.SnapshotElements;
          var LParent: IRawElementProviderFragment := nil;
          for var I := 0 to High(LElements) do
          begin
            if LElements[I].Id = FElement.ParentId then
            begin
              LParent := TUIAFragment.Create(FRoot, LElements[I]) as IRawElementProviderFragment;
              Break;
            end;
          end;

          // 부모 요소가 스냅샷에 없으면(방어) 루트로 폴백.
          if LParent = nil then
          begin
            LParent := FRoot.ParentFragment;
          end;

          pRetVal := LParent;
        end;
      end;
    NavigateDirection_FirstChild:
      begin
        LElements := FRoot.SnapshotElements;
        pRetVal := ChildEdge(LElements, True);
      end;
    NavigateDirection_LastChild:
      begin
        LElements := FRoot.SnapshotElements;
        pRetVal := ChildEdge(LElements, False);
      end;
    NavigateDirection_NextSibling:
      begin
        LElements := FRoot.SnapshotElements;
        pRetVal := SiblingAt(LElements, 1);
        // 마지막 최상위 요소 다음은 컨트롤이 담은 컨트롤이다(탭 다음의 페이지).
        if (pRetVal = nil) and (FElement.ParentId < 0) then
        begin
          pRetVal := FRoot.FirstChildControl;
        end;
      end;
    NavigateDirection_PreviousSibling:
      begin
        LElements := FRoot.SnapshotElements;
        pRetVal := SiblingAt(LElements, -1);
      end;
  end;

  Result := S_OK;
end;

function TUIAFragment.GetRuntimeId(out pRetVal: SAFEARRAY): HRESULT; stdcall;
var
  LArray: PSafeArray;
  LIndex: Longint;
  LValue: Integer;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 안정 런타임 Id: [UiaAppendRuntimeId, FElement.Id] — UIA 가 동일 셀을 동일 요소로 인식.
  LArray := SafeArrayCreateVector(VT_I4, 0, 2);
  if LArray = nil then
  begin
    Exit(E_OUTOFMEMORY);
  end;

  LIndex := 0;
  LValue := UiaAppendRuntimeId;
  SafeArrayPutElement(LArray, LIndex, LValue);
  LIndex := 1;
  LValue := FElement.Id;
  SafeArrayPutElement(LArray, LIndex, LValue);

  // UIA 규약상 out 슬롯에 SAFEARRAY 포인터를 기록한다(Task1 의 null 슬롯 처리와 동형).
  PPointer(@pRetVal)^ := LArray;
  Result := S_OK;
end;

function TUIAFragment.get_BoundingRectangle(out pRetVal: UiaRect): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // FElement.Bounds 는 이미 스크린 좌표(UIAElements 에서 ClientToScreen 완료).
  pRetVal.left := FElement.Bounds.Left;
  pRetVal.top := FElement.Bounds.Top;
  pRetVal.width := FElement.Bounds.Width;
  pRetVal.height := FElement.Bounds.Height;
  Result := S_OK;
end;

function TUIAFragment.GetEmbeddedFragmentRoots(out pRetVal: SAFEARRAY): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 임베디드 프래그먼트 루트 없음 → null SAFEARRAY 포인터 슬롯.
  PPointer(@pRetVal)^ := nil;
  Result := S_OK;
end;

function TUIAFragment.SetFocus: HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 컨트롤이 IAccessibleFocus 를 구현하면 실제로 포커스를 옮긴다(그리드=현재 셀 이동).
  // 미구현 컨트롤은 종전대로 no-op(S_OK) — 자동화가 SetFocus 실패로 중단되지 않게 한다(무회귀).
  FRoot.FocusElement(FElement.Id);
  Result := S_OK;
end;

function TUIAFragment.get_FragmentRoot(out pRetVal: IRawElementProviderFragmentRoot): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := FRootIntf;
  Result := S_OK;
end;

function TUIAFragment.get_Row(out pRetVal: Integer): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := FElement.Row;
  Result := S_OK;
end;

function TUIAFragment.get_Column(out pRetVal: Integer): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := FElement.Col;
  Result := S_OK;
end;

function TUIAFragment.get_RowSpan(out pRetVal: Integer): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := 1;
  Result := S_OK;
end;

function TUIAFragment.get_ColumnSpan(out pRetVal: Integer): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := 1;
  Result := S_OK;
end;

function TUIAFragment.get_ContainingGrid(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := FRoot as IRawElementProviderSimple;
  Result := S_OK;
end;

function TUIAFragment.Select: HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  RefreshElement;  // the id is the place now, not the one the element was handed out with

  FRoot.SelectElement(FElement.Id);
  Result := S_OK;
end;

function TUIAFragment.AddToSelection: HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  case FRoot.AddElementToSelection(FElement.Id) of
    usrOk:
      Result := S_OK;
    usrFailed:
      // 컨트롤이 다중 선택 경로를 갖되 거부(예: goMultiSelect 미설정) → 정직한 실패.
      Result := HRESULT(UIA_E_INVALIDOPERATION);
  else
    // IAccessibleSelectionEdit 미구현 컨트롤 → 종전대로 단일 선택으로 격하(무회귀).
    FRoot.SelectElement(FElement.Id);
    Result := S_OK;
  end;
end;

function TUIAFragment.RemoveFromSelection: HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 주의: 거짓 성공 제거: 실제로 선택을 해제하지 못하면(미구현 컨트롤 포함) 실패를 반환한다.
  // 종전에는 아무 일도 하지 않고 S_OK 를 돌려줘 자동화가 해제된 줄로 오인했다.
  if FRoot.RemoveElementFromSelection(FElement.Id) = usrOk then
  begin
    Exit(S_OK);
  end;

  Result := HRESULT(UIA_E_INVALIDOPERATION);
end;

procedure TUIAFragment.RefreshElement;
var
  LElements: TUIAElements;
  I: Integer;
begin
  LElements := FRoot.SnapshotElements;
  // by its own id when it has one (a tree's node: the display index moves when another opens above it), else by place
  for I := 0 to High(LElements) do
    if ((FElement.AutomationId <> '') and (LElements[I].AutomationId = FElement.AutomationId)) or
       ((FElement.AutomationId = '') and (LElements[I].Id = FElement.Id)) then
    begin
      FElement := LElements[I];
      Break;
    end;
end;

function TUIAFragment.get_IsSelected(out pRetVal: BOOL): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  RefreshElement;

  pRetVal := FElement.Selected;
  Result := S_OK;
end;

function TUIAFragment.get_SelectionContainer(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  pRetVal := FRoot as IRawElementProviderSimple;
  Result := S_OK;
end;

function TUIAFragment.SetValue(val: PChar): HRESULT; stdcall;
var
  LValue: string;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 요소가 편집 가능(Editable)하다고 명시한 경우에만 쓰기를 허용한다. Editable 을 채우지 않는
  // 기존 producer 는 제로필(False)로 종전과 동일하게 미지원을 반환한다(무회귀).
  if not FElement.Editable then
  begin
    Exit(HRESULT(UIA_E_NOTSUPPORTED));
  end;

  LValue := val;
  if not FRoot.SetElementValue(FElement.Id, LValue) then
  begin
    // 컨트롤이 IAccessibleEditable 미구현이거나 커밋 중 예외 발생.
    Exit(E_FAIL);
  end;

  Result := S_OK;
end;

function TUIAFragment.get_Value(out pRetVal: PChar): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // FElement 는 값복사 스냅샷 → VCL 접근 없이 안전(루트 get_Value 패턴과 동일하게 SysAllocString 소유권 이전).
  pRetVal := SysAllocString(PWideChar(FElement.Value));
  Result := S_OK;
end;

function TUIAFragment.get_IsReadOnly(out pRetVal: BOOL): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  // 요소 스냅샷의 실제 편집 가능 여부(컬럼 ReadOnly·goReadOnly 등)를 반영한다.
  pRetVal := not FElement.Editable;
  Result := S_OK;
end;

function TUIAFragment.Invoke: HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  RefreshElement;  // the id is the place now, not the one the element was handed out with

  // 항목 활성화를 루트 경유로 위임(메인 스레드 마샬링).
  FRoot.InvokeElement(FElement.Id);
  Result := S_OK;
end;

function TUIAFragment.Expand: HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  RefreshElement;  // the id is the place now, not the one the element was handed out with

  FRoot.ExpandElement(FElement.Id, True);
  Result := S_OK;
end;

function TUIAFragment.Collapse: HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  RefreshElement;  // the id is the place now, not the one the element was handed out with

  FRoot.ExpandElement(FElement.Id, False);
  Result := S_OK;
end;

function TUIAFragment.get_ExpandCollapseState(out pRetVal: ExpandCollapseState): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  RefreshElement;

  // FElement 는 값복사 스냅샷 → VCL 접근 없이 안전.
  if not FElement.Expandable then
  begin
    pRetVal := ExpandCollapseState_LeafNode;
  end
  else
  if FElement.Expanded then
  begin
    pRetVal := ExpandCollapseState_Expanded;
  end
  else
  begin
    pRetVal := ExpandCollapseState_Collapsed;
  end;

  Result := S_OK;
end;

function TUIAFragment.Toggle: HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  RefreshElement;  // the id is the place now, not the one the element was handed out with

  // 항목 체크 전환을 루트 경유로 위임(메인 스레드 마샬링).
  FRoot.ToggleElement(FElement.Id);
  Result := S_OK;
end;

function TUIAFragment.get_ToggleState(out pRetVal: ToggleState): HRESULT; stdcall;
begin
  if not FRoot.IsControlValid then
  begin
    Exit(HRESULT(UIA_E_ELEMENTNOTAVAILABLE));
  end;

  RefreshElement;

  // FElement 는 값복사 스냅샷 → VCL 접근 없이 안전.
  if FElement.Checked then
  begin
    pRetVal := ToggleState_On;
  end
  else
  begin
    pRetVal := ToggleState_Off;
  end;

  Result := S_OK;
end;
{$ENDREGION}

{$REGION 'TUIAHost'}
function TUIAHost.HandleGetObject(AControl: TWinControl; var AMessage: TMessage;
  AProviderClass: TUIARootProviderClass): Boolean;
begin
  Result := False;

  { 소멸 중에는 새 프로바이더를 만들지 않는다 — 소멸 중 컨트롤로 만들면 이후 UIA 클라이언트가
    이미 해제된 FControl 을 통해 들어와 UAF 가 된다. 기본 처리로 넘긴다. }
  if (AControl = nil) or (csDestroying in AControl.ComponentState) then
  begin
    Exit;
  end;

  { UiaRootObjectId($FFFFFFE7)는 음수 리터럴이므로 DWORD 캐스트로 비교한다. }
  if DWORD(AMessage.LParam) <> DWORD(UiaRootObjectId) then
  begin
    Exit;
  end;

  EnsureProvider(AControl, AProviderClass);
  if not Assigned(FProvider) then
  begin
    Exit;
  end;

  AMessage.Result := UiaReturnRawElementProvider(AControl.Handle, AMessage.WParam,
    AMessage.LParam, FProvider);
  Result := True;
end;

function TUIAHost.HasProvider: Boolean;
begin
  Result := Assigned(FProvider);
end;

procedure TUIAHost.EnsureProvider(AControl: TWinControl;
  AProviderClass: TUIARootProviderClass);
begin
  if Assigned(FProviderObj) then
  begin
    Exit;
  end;

  { 소멸 중에는 새 프로바이더를 만들지 않는다 — 소멸 중 컨트롤로 만들면 이후 UIA 클라이언트가
    이미 해제된 FControl 을 통해 들어와 UAF 가 된다. }
  if (AControl = nil) or (csDestroying in AControl.ComponentState) then
  begin
    Exit;
  end;

  { 핸들이 없으면 아직 화면에 없다. 여기서 핸들을 만들지는 않는다 — 생성 순서를 흔든다. }
  if not AControl.HandleAllocated then
  begin
    Exit;
  end;

  { 주의: 듣는 이가 있을 때만 만든다. WM_GETOBJECT 경로에서는 이미 물어본 뒤라 늘 참이고,
    통지 경로에서는 이 검사가 "UIA 를 쓰지 않는 앱에 COM 을 심지 않는다"를 지켜 준다. }
  if not UiaClientsAreListening then
  begin
    Exit;
  end;

  if AProviderClass = nil then
  begin
    AProviderClass := TUIAProvider;
  end;

  var LObj := AProviderClass.Create(AControl);

  { 인터페이스로 받아 RC=1 을 만든다 — 컨트롤이 수명을 쥔다(조기 해제 방지).
    공통 조상은 IRawElementProviderSimple 을 선언하지 않으므로 Supports 로 질의한다.
    실패하면 RC 가 0 인 채 새는 객체가 되므로 그 자리에서 해제한다(실제로는 두 파생
    모두 구현하므로 일어나지 않는다 — 새 루트 종류를 추가할 때의 안전망이다). }
  if not Supports(LObj, IRawElementProviderSimple, FProvider) then
  begin
    LObj.Free;
    Exit;
  end;

  FProviderObj := LObj;
end;

procedure TUIAHost.Release;
begin
  if Assigned(FProviderObj) then
  begin
    FProviderObj.Invalidate;
  end;

  { UiaDisconnectProvider 는 SendMessage 컨텍스트에서 RPC_E_CANTCALLOUT 를 낸다 —
    그 경우는 건너뛴다. 안전은 위의 Invalidate(FControl=nil 가드)가 이미 확보한다. }
  if Assigned(FProvider) and (InSendMessageEx(nil) = ISMEX_NOSEND) then
  begin
    UiaDisconnectProvider(FProvider);
  end;

  FProvider := nil;
  FProviderObj := nil;
end;

procedure TUIAHost.NotifyEvent(AEventId: Integer);
begin
  { 컨트롤이 「바뀌었다」고 알리는 자리다 — 듣는 쪽이 있든 없든 캐시해 둔 요소 스냅숏은 더 쓸 수 없다. }
  if Assigned(FProvider) then
  begin
    (FProvider as TUIAProvider).MarkSnapshotStale;
  end;

  { 주의: 듣는 쪽이 없으면 아무것도 하지 않는다 — 값 변경처럼 자주 일어나는 자리에서
    이 한 줄이 낭비를 다 걷어낸다.
    주의: 프로바이더가 아직 없어도 <b>만들지 않는다</b>. 만드는 것 자체가 비용이고,
    UIA 를 쓰지 않는 앱에 COM 객체를 심게 된다. }
  if (not Assigned(FProvider)) or (not UiaClientsAreListening) then
  begin
    Exit;
  end;

  UiaRaiseAutomationEvent(FProvider, AEventId);
end;

procedure TUIAHost.NotifyFocus;
begin
  NotifyEvent(UIA_AutomationFocusChangedEventId);
end;

procedure TUIAHost.NotifyStructureChanged;
begin
  if Assigned(FProvider) then
  begin
    (FProvider as TUIAProvider).MarkSnapshotStale;
  end;

  if (not Assigned(FProvider)) or (not UiaClientsAreListening) then
  begin
    Exit;
  end;

  { ChildrenInvalidated 는 RuntimeId 를 쓰지 않지만 API 가 var 인자를 요구한다 —
    길이 0 을 함께 넘겨 "없음"을 뜻하게 한다. }
  var LDummy := 0;
  UiaRaiseStructureChangedEvent(FProvider, StructureChangeType_ChildrenInvalidated,
    LDummy, 0);
end;

procedure TUIAHost.NotifyPropertyChanged(APropertyId: Cardinal; const AOld, ANew: OleVariant);
begin
  if Assigned(FProvider) then
  begin
    (FProvider as TUIAProvider).MarkSnapshotStale;
  end;

  if (not Assigned(FProvider)) or (not UiaClientsAreListening) then
  begin
    Exit;
  end;

  { 주의: 같은 값이면 보내지 않는다 — 스크린리더가 같은 말을 되풀이한다.
    OleVariant 비교는 타입이 다르면 예외를 낼 수 있어 감싼다(비교에 실패하면 보낸다). }
  try
    if AOld = ANew then
    begin
      Exit;
    end;
  except
    { 비교할 수 없는 짝이면 그냥 보낸다 — 안 보내는 쪽이 더 나쁘다. }
  end;

  UiaRaiseAutomationPropertyChangedEvent(FProvider, APropertyId, AOld, ANew);
end;
{$ENDREGION}

{$REGION 'the bridge of Vcl.Automation'}
// The controls of the SC layer describe themselves by IAccessibleControl; Vcl.Automation, which serves the UIA tree
//   of the windowless controls, asks them through this bridge (it sits below this unit).
type
  TAccessibleBridge = class(TAutomationBridge)
  private
    function Accessible(AControl: TControl; out AAccessible: IAccessibleControl): Boolean;
  public
    function Applies(AControl: TControl): Boolean; override;
    function ControlType(AControl: TControl): Integer; override;
    function Name(AControl: TControl): string; override;
    function Enabled(AControl: TControl): Boolean; override;
    function CanInvoke(AControl: TControl): Boolean; override;
    procedure Invoke(AControl: TControl); override;
    function HasValue(AControl: TControl; out AValue: string): Boolean; override;
    function ReadOnly(AControl: TControl): Boolean; override;
    procedure SetValue(AControl: TControl; const AValue: string); override;
    function CanToggle(AControl: TControl): Boolean; override;
    function ToggleState(AControl: TControl): Integer; override;
    procedure Toggle(AControl: TControl); override;
    function WantsHosted(AControl: TControl): Boolean; override;
    function CreateHosted(AControl: TControl): IInterface; override;
    procedure ReleaseHosted(const AHosted: IInterface); override;
    function HostedPattern(const AHosted: IInterface; APatternId: Integer; out APattern: IUnknown): Boolean; override;
    function HostedChild(const AHosted: IInterface; AFirst: Boolean): TAutomationFragment; override;
  end;

function TAccessibleBridge.Accessible(AControl: TControl; out AAccessible: IAccessibleControl): Boolean;
begin
  Result := Supports(AControl, IAccessibleControl, AAccessible);
end;

function TAccessibleBridge.Applies(AControl: TControl): Boolean;
var
  Found: IAccessibleControl;
begin
  Result := Accessible(AControl, Found);
end;

function TAccessibleBridge.ControlType(AControl: TControl): Integer;
var
  Found: IAccessibleControl;
begin
  Result := UIA_CustomControlTypeId;
  if Accessible(AControl, Found) then
    Result := UIARoleToControlTypeId(Found.UIARole);
end;

function TAccessibleBridge.Name(AControl: TControl): string;
var
  Found: IAccessibleControl;
begin
  Result := '';
  if Accessible(AControl, Found) then
    Result := Found.UIAName;
end;

function TAccessibleBridge.Enabled(AControl: TControl): Boolean;
var
  Found: IAccessibleControl;
begin
  Result := not Accessible(AControl, Found) or Found.UIAEnabled;
end;

function TAccessibleBridge.CanInvoke(AControl: TControl): Boolean;
var
  Found: IAccessibleControl;
begin
  Result := Accessible(AControl, Found) and (upInvoke in Found.UIAPatterns);
end;

procedure TAccessibleBridge.Invoke(AControl: TControl);
var
  Found: IAccessibleControl;
begin
  if Accessible(AControl, Found) then
    Found.UIAInvoke;
end;

function TAccessibleBridge.HasValue(AControl: TControl; out AValue: string): Boolean;
var
  Found: IAccessibleControl;
begin
  AValue := '';
  Result := Accessible(AControl, Found) and (upValue in Found.UIAPatterns);
  if Result then
    AValue := Found.UIAValue;
end;

function TAccessibleBridge.ReadOnly(AControl: TControl): Boolean;
var
  Found: IAccessibleControl;
begin
  Result := not Accessible(AControl, Found) or Found.UIAReadOnly;
end;

procedure TAccessibleBridge.SetValue(AControl: TControl; const AValue: string);
var
  Found: IAccessibleControl;
begin
  if Accessible(AControl, Found) then
    Found.UIASetValue(AValue);
end;

function TAccessibleBridge.CanToggle(AControl: TControl): Boolean;
var
  Found: IAccessibleControl;
begin
  Result := Accessible(AControl, Found) and (upToggle in Found.UIAPatterns);
end;

function TAccessibleBridge.ToggleState(AControl: TControl): Integer;
var
  Found: IAccessibleControl;
begin
  Result := 0;
  if Accessible(AControl, Found) then
    case Found.UIAToggleState of
      utOn: Result := 1;
      utIndeterminate: Result := 2;
    end;
end;

procedure TAccessibleBridge.Toggle(AControl: TControl);
var
  Found: IAccessibleControl;
begin
  if Accessible(AControl, Found) then
    Found.UIAToggle;
end;
// What TUIAProvider serves for a control: the inner elements and the patterns of a container. A control that
//   advertises none of these needs no provider.
function TAccessibleBridge.WantsHosted(AControl: TControl): Boolean;
var
  Found: IAccessibleControl;
begin
  { the container patterns, or elements inside it (a box's own buttons: TButtonEdit) - the platform's own element
    knows neither }
  Result := Accessible(AControl, Found) and
    ((Found.UIAPatterns * [upSelection, upSelectionItem, upGrid, upExpandCollapse, upRangeValue, upScroll] <> []) or
     (Length(Found.UIAElements) > 0));
end;

function TAccessibleBridge.CreateHosted(AControl: TControl): IInterface;
begin
  Result := TUIAProvider.Create(AControl) as IRawElementProviderSimple;
end;

procedure TAccessibleBridge.ReleaseHosted(const AHosted: IInterface);
begin
  if AHosted <> nil then
    TUIAProvider((AHosted as IRawElementProviderSimple) as TObject).Invalidate;
end;

function TAccessibleBridge.HostedPattern(const AHosted: IInterface; APatternId: Integer;
  out APattern: IUnknown): Boolean;
begin
  APattern := nil;
  Result := ((AHosted as IRawElementProviderSimple).GetPatternProvider(APatternId, APattern) = S_OK) and
    (APattern <> nil);
end;

function TAccessibleBridge.HostedChild(const AHosted: IInterface; AFirst: Boolean): TAutomationFragment;
begin
  Result := nil;
  var Direction := NavigateDirection_LastChild;
  if AFirst then
    Direction := NavigateDirection_FirstChild;
  var Child: IRawElementProviderFragment := nil;
  if ((AHosted as IRawElementProviderFragment).Navigate(Direction, Child) = S_OK) and Assigned(Child) then
    Supports(Child, TAutomationFragment, Result);
end;
{$ENDREGION}

initialization
  AutomationBridge := TAccessibleBridge.Create;

finalization
  FreeAndNil(AutomationBridge);

end.
