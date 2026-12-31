/// <summary>COM declarations of the UI Automation server side provider — only the surface the platform library uses.
///   The RTL's <c>Winapi.UIAutomation</c> was introduced in Delphi 13 and 12 Athens does not have it. Depending on
///   that unit would stop the library compiling on 12, so only the needed declarations are kept here.</summary>
/// <remarks>
///   <para>What is here is the COM ABI Microsoft published (MSDN, <c>uiautomationcore.h</c> of the Windows SDK).
///   IIDs, method order and constant values are facts and must be the same whatever the implementation.</para>
///
///   <para>Warning: errors in this unit are silent. Even if an IID differs by one byte it compiles, and only that
///   pattern disappears from the accessibility tree without exception or log. If the method order is off, the
///   vtable shifts and the wrong function is called. So this file is not checked by eye —
///   <c>uia/tools/verify_uia_subset.py</c> mechanically compares GUIDs, method order, signatures and constant
///   values with the RTL original. Always rerun it after touching the file.</para>
///
///   <para>Warning: all members of enumerations are declared, even unused ones. The ordinal crosses the ABI as is,
///   so removing a middle member shifts the later values. For example, removing <c>PartiallyExpanded</c> from
///   <c>ExpandCollapseState</c> passes <c>LeafNode</c> as 2 instead of 3.</para>
///
///   <para>Identifier spelling, casing and parameter names follow the ABI documentation, and this repository's
///   naming rules (the <c>A</c> prefix and so on) are not applied — mechanical comparison with the original must be
///   possible.</para>
/// </remarks>
unit Vcl.UIAutomation;

{ Warning: enumerations of the COM ABI are 4 bytes. The Delphi default is the minimum size (1 byte), so without
  this, in places such as <c>out pRetVal: ToggleState</c> only 1 byte is written and the client reads the other 3
  bytes as garbage. It usually works by chance thanks to zero initialization and does not show — a typical case of
  the "silent error" the unit header talks about.
  The RTL's Winapi.UIAutomation applies the same directive to the whole unit too. }
{$MINENUMSIZE 4}

interface

{$REGION 'uses'}
uses
  System.Variants,
  Winapi.Windows,
  Winapi.ActiveX;   { SAFEARRAY — used as is without redeclaring }
{$ENDREGION}

type
  /// <summary>Pattern identifiers (UIA_*PatternId).</summary>
  UIA_PATTERN_ID = Cardinal;
  /// <summary>Property identifiers (UIA_*PropertyId).</summary>
  UIA_PROPERTY_ID = Cardinal;
  /// <summary>
  ///   Event identifiers (UIA_*EventId).
  /// </summary>
  /// <remarks>
  ///   Warning: a signed integer as in the RTL (<c>UIA_PROPERTY_ID</c> is <c>Cardinal</c>, so mixing the two gives
  ///   W1024 — they are rightly different types).
  /// </remarks>
  UIA_EVENT_ID = Integer;

  /// <summary>Provider kind flags. A bit mask rather than an enumeration, so an integer.</summary>
  ProviderOptions = Integer;

  /// <summary>Fragment navigation direction. All members are declared (the ordinal crosses the ABI).</summary>
  NavigateDirection = (
    NavigateDirection_Parent,
    NavigateDirection_NextSibling,
    NavigateDirection_PreviousSibling,
    NavigateDirection_FirstChild,
    NavigateDirection_LastChild
  );

  /// <summary>Toggle state. All members are declared.</summary>
  ToggleState = (
    ToggleState_Off,
    ToggleState_On,
    ToggleState_Indeterminate
  );

  /// <summary>Expanded/collapsed state. Warning: even if PartiallyExpanded is unused, removing it shifts the ordinal
/// of LeafNode.</summary>
  ExpandCollapseState = (
    ExpandCollapseState_Collapsed,
    ExpandCollapseState_Expanded,
    ExpandCollapseState_PartiallyExpanded,
    ExpandCollapseState_LeafNode
  );

  /// <summary>Kind of structure change. Warning: all members are declared, even unused ones (the ordinal crosses the
/// ABI).</summary>
  StructureChangeType = (
    StructureChangeType_ChildAdded,
    StructureChangeType_ChildRemoved,
    StructureChangeType_ChildrenInvalidated,
    StructureChangeType_ChildrenBulkAdded,
    StructureChangeType_ChildrenBulkRemoved,
    StructureChangeType_ChildrenReordered
  );

  /// <summary>Scroll amount. Warning: even if NoAmount is unused, removing it shifts the Increment values.</summary>
  ScrollAmount = (
    ScrollAmount_LargeDecrement,
    ScrollAmount_SmallDecrement,
    ScrollAmount_NoAmount,
    ScrollAmount_LargeIncrement,
    ScrollAmount_SmallIncrement
  );

  /// <summary>Element bounding rectangle. Warning: width/height, not right/bottom.</summary>
  UiaRect = record
    left: Double;
    top: Double;
    width: Double;
    height: Double;
  end;
  PUiaRect = ^UiaRect;

type
  IRawElementProviderSimple = interface;
  IRawElementProviderFragment = interface;
  IRawElementProviderFragmentRoot = interface;

  /// <summary>Base of all providers. Entry point for querying patterns and properties.</summary>
  IRawElementProviderSimple = interface(IUnknown)
  ['{D6DD68D1-86FD-4332-8666-9ABEDEA2D24C}']
    /// <summary>Returns the kind flags of this provider (a combination of ProviderOptions_* bits).</summary>
    function get_ProviderOptions(out pRetVal: ProviderOptions): HRESULT; stdcall;
    /// <summary>Returns the pattern provider for patternId in pRetVal.</summary>
    function GetPatternProvider(patternId: UIA_PATTERN_ID; out pRetVal: IUnknown): HRESULT; stdcall;
    /// <summary>Returns the current value of the propertyId property.</summary>
    function GetPropertyValue(propertyId: UIA_PROPERTY_ID; out pRetVal: OleVariant): HRESULT; stdcall;
    /// <summary>Returns the parent provider that hosts this provider.</summary>
    function get_HostRawElementProvider(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
  end;

  /// <summary>Element with a position in the tree. Provides navigation, bounds and focus.</summary>
  IRawElementProviderFragment = interface(IUnknown)
  ['{F7063DA8-8359-439C-9297-BBC5299A7D87}']
    /// <summary>Returns the neighbor fragment in the direction in pRetVal.</summary>
    function Navigate(direction: NavigateDirection; out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
    /// <summary>Returns the runtime ID array.</summary>
    function GetRuntimeId(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>Returns the bounding rectangle in screen coordinates.</summary>
    function get_BoundingRectangle(out pRetVal: UiaRect): HRESULT; stdcall;
    /// <summary>Returns the list of roots of other fragment trees embedded in this fragment.</summary>
    function GetEmbeddedFragmentRoots(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>Gives this element keyboard focus.</summary>
    function SetFocus: HRESULT; stdcall;
    /// <summary>Returns the root of the tree this fragment belongs to.</summary>
    function get_FragmentRoot(out pRetVal: IRawElementProviderFragmentRoot): HRESULT; stdcall;
  end;

  /// <summary>Root of a fragment tree (usually a window). Warning: it does not inherit
  ///   IRawElementProviderFragment — despite the name it is directly under IUnknown and is implemented
  ///   separately.</summary>
  IRawElementProviderFragmentRoot = interface(IUnknown)
  ['{620CE2A5-AB8F-40A9-86CB-DE3C75599B58}']
    /// <summary>Returns the fragment at screen coordinates (x, y).</summary>
    function ElementProviderFromPoint(x: Double; y: Double; out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
    /// <summary>Returns the fragment that currently has focus.</summary>
    function GetFocus(out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
  end;

  /// <summary>Invoke pattern — an action executed once, like a button.</summary>
  IInvokeProvider = interface(IUnknown)
  ['{54FCB24B-E18E-47A2-B4D3-ECCBE77599A2}']
    /// <summary>Executes the action once.</summary>
    function Invoke: HRESULT; stdcall;
  end;

  /// <summary>Value pattern — reads and writes a string value.</summary>
  IValueProvider = interface(IUnknown)
  ['{C7935180-6FB3-4201-B174-7DF73ADBF64A}']
    /// <summary>Sets the string value.</summary>
    function SetValue(val: PChar): HRESULT; stdcall;
    /// <summary>Returns the current string value.</summary>
    function get_Value(out pRetVal: PChar): HRESULT; stdcall;
    /// <summary>Returns true if read-only.</summary>
    function get_IsReadOnly(out pRetVal: BOOL): HRESULT; stdcall;
  end;

  /// <summary>Toggle pattern — check box, switch.</summary>
  IToggleProvider = interface(IUnknown)
  ['{56D00BD0-C4F4-433C-A836-1A52A57E0892}']
    /// <summary>Advances the toggle state by one step.</summary>
    function Toggle: HRESULT; stdcall;
    /// <summary>Returns the current toggle state.</summary>
    function get_ToggleState(out pRetVal: ToggleState): HRESULT; stdcall;
  end;

  /// <summary>Selection pattern — selection container (list, tabs).</summary>
  ISelectionProvider = interface(IUnknown)
  ['{FB8B03AF-3BDF-48D4-BD36-1A65793BE168}']
    /// <summary>Returns the array of selected items.</summary>
    function GetSelection(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>Returns true if several items can be selected at once.</summary>
    function get_CanSelectMultiple(out pRetVal: BOOL): HRESULT; stdcall;
    /// <summary>Returns true if at least one must always be selected.</summary>
    function get_IsSelectionRequired(out pRetVal: BOOL): HRESULT; stdcall;
  end;

  /// <summary>SelectionItem pattern — an individual item of a selection container.</summary>
  ISelectionItemProvider = interface(IUnknown)
  ['{2ACAD808-B2D4-452D-A407-91FF1AD167B2}']
    /// <summary>Selects only this item and clears the other selections.</summary>
    function Select: HRESULT; stdcall;
    /// <summary>Adds this item to the existing selection.</summary>
    function AddToSelection: HRESULT; stdcall;
    /// <summary>Removes the selection of this item.</summary>
    function RemoveFromSelection: HRESULT; stdcall;
    /// <summary>Returns true if this item is selected.</summary>
    function get_IsSelected(out pRetVal: BOOL): HRESULT; stdcall;
    /// <summary>Returns the selection container that holds this item.</summary>
    function get_SelectionContainer(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
  end;

  /// <summary>RangeValue pattern — a value with a range, like a slider or progress.</summary>
  IRangeValueProvider = interface(IUnknown)
  ['{36DC7AEF-33E6-4691-AFE1-2BE7274B3D33}']
    /// <summary>Sets the range value.</summary>
    function SetValue(val: Double): HRESULT; stdcall;
    /// <summary>Returns the current range value.</summary>
    function get_Value(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>Returns true if read-only.</summary>
    function get_IsReadOnly(out pRetVal: BOOL): HRESULT; stdcall;
    /// <summary>Returns the maximum.</summary>
    function get_Maximum(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>Returns the minimum.</summary>
    function get_Minimum(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>Returns the large step (for example PageUp and PageDown).</summary>
    function get_LargeChange(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>Returns the small step (for example arrow keys).</summary>
    function get_SmallChange(out pRetVal: Double): HRESULT; stdcall;
  end;

  /// <summary>ExpandCollapse pattern — expanding and collapsing (menu, tree node, combo).</summary>
  IExpandCollapseProvider = interface(IUnknown)
  ['{D847D3A5-CAB0-4A98-8C32-ECB45C59AD24}']
    /// <summary>Expands.</summary>
    function Expand: HRESULT; stdcall;
    /// <summary>Collapses.</summary>
    function Collapse: HRESULT; stdcall;
    /// <summary>Returns the current expanded or collapsed state.</summary>
    function get_ExpandCollapseState(out pRetVal: ExpandCollapseState): HRESULT; stdcall;
  end;

  /// <summary>Scroll pattern — a scrollable container.</summary>
  IScrollProvider = interface(IUnknown)
  ['{B38B8077-1FC3-42A5-8CAE-D40C2215055A}']
    /// <summary>Scrolls horizontally and vertically by the given units.</summary>
    function Scroll(horizontalAmount: ScrollAmount; verticalAmount: ScrollAmount): HRESULT; stdcall;
    /// <summary>Sets the horizontal and vertical scroll position in percent. Give -1 for a direction not to
/// scroll.</summary>
    function SetScrollPercent(horizontalPercent: Double; verticalPercent: Double): HRESULT; stdcall;
    /// <summary>Returns the horizontal scroll position in percent.</summary>
    function get_HorizontalScrollPercent(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>Returns the vertical scroll position in percent.</summary>
    function get_VerticalScrollPercent(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>Returns the size of the horizontally visible area in percent.</summary>
    function get_HorizontalViewSize(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>Returns the size of the vertically visible area in percent.</summary>
    function get_VerticalViewSize(out pRetVal: Double): HRESULT; stdcall;
    /// <summary>Returns true if horizontal scrolling is possible.</summary>
    function get_HorizontallyScrollable(out pRetVal: BOOL): HRESULT; stdcall;
    /// <summary>Returns true if vertical scrolling is possible.</summary>
    function get_VerticallyScrollable(out pRetVal: BOOL): HRESULT; stdcall;
  end;

  /// <summary>ScrollItem pattern — an item that can have itself scrolled into view.</summary>
  IScrollItemProvider = interface(IUnknown)
  ['{2360C714-4BF1-4B26-BA65-9B21316127EB}']
    /// <summary>Scrolls the parent scroll area so that this item is visible.</summary>
    function ScrollIntoView: HRESULT; stdcall;
  end;

  /// <summary>Grid pattern — a container with a row/column structure.</summary>
  IGridProvider = interface(IUnknown)
  ['{B17D6187-0907-464B-A168-0EF17A1572B1}']
    /// <summary>Returns the cell at row, column.</summary>
    function GetItem(row: Integer; column: Integer; out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
    /// <summary>Returns the number of rows.</summary>
    function get_RowCount(out pRetVal: Integer): HRESULT; stdcall;
    /// <summary>Returns the number of columns.</summary>
    function get_ColumnCount(out pRetVal: Integer): HRESULT; stdcall;
  end;

  /// <summary>Row or column major order of Table/TableItem.</summary>
  RowOrColumnMajor = (RowOrColumnMajor_RowMajor, RowOrColumnMajor_ColumnMajor, RowOrColumnMajor_Indeterminate);

  /// <summary>Table pattern — a grid with headers. Screen reading and UI automation find cells by "column
/// name".</summary>
  ITableProvider = interface(IUnknown)
  ['{9C860395-97B3-490A-B52A-858CC22AF166}']
    /// <summary>Returns the array of row header elements.</summary>
    function GetRowHeaders(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>Returns the array of column header elements.</summary>
    function GetColumnHeaders(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>Returns whether it is row major or column major.</summary>
    function get_RowOrColumnMajor(out pRetVal: RowOrColumnMajor): HRESULT; stdcall;
  end;

  /// <summary>ItemContainer pattern — finds items by property, including off-screen (virtualized) ones.</summary>
  IItemContainerProvider = interface(IUnknown)
  ['{E747770B-39CE-4382-AB30-D8FB3F336F24}']
    /// <summary>Finds, starting after pStartAfter, an item whose propertyId property equals value and returns it in
/// pFound. If pStartAfter is nil, searches from the start.</summary>
    function FindItemByProperty(pStartAfter: IRawElementProviderSimple; propertyId: UIA_PROPERTY_ID;
      value: OleVariant; out pFound: IRawElementProviderSimple): HRESULT; stdcall;
  end;

  /// <summary>VirtualizedItem pattern — realizes (scrolls into view) an off-screen item.</summary>
  IVirtualizedItemProvider = interface(IUnknown)
  ['{CB98B665-2D35-4FAC-AD35-F3C60D0C0B8B}']
    /// <summary>Realizes an off-screen item.</summary>
    function Realize: HRESULT; stdcall;
  end;

  /// <summary>TableItem pattern — the headers of a cell.</summary>
  ITableItemProvider = interface(IUnknown)
  ['{B9734FA6-771F-4D78-9C90-2517999349CD}']
    /// <summary>Returns the array of row header items of this cell.</summary>
    function GetRowHeaderItems(out pRetVal: SAFEARRAY): HRESULT; stdcall;
    /// <summary>Returns the array of column header items of this cell.</summary>
    function GetColumnHeaderItems(out pRetVal: SAFEARRAY): HRESULT; stdcall;
  end;

  /// <summary>GridItem pattern — a cell in a grid.</summary>
  IGridItemProvider = interface(IUnknown)
  ['{D02541F1-FB81-4D64-AE32-F520F8A6DBD1}']
    /// <summary>Returns the row number.</summary>
    function get_Row(out pRetVal: Integer): HRESULT; stdcall;
    /// <summary>Returns the column number.</summary>
    function get_Column(out pRetVal: Integer): HRESULT; stdcall;
    /// <summary>Returns the number of rows it occupies.</summary>
    function get_RowSpan(out pRetVal: Integer): HRESULT; stdcall;
    /// <summary>Returns the number of columns it occupies.</summary>
    function get_ColumnSpan(out pRetVal: Integer): HRESULT; stdcall;
    /// <summary>Returns the grid element that holds this cell.</summary>
    function get_ContainingGrid(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
  end;

const
  { ── Provider kind flags (ProviderOptions) ── }
  ProviderOptions_ClientSideProvider     = $1;
  ProviderOptions_ServerSideProvider     = $2;
  ProviderOptions_NonClientAreaProvider  = $4;
  ProviderOptions_OverrideProvider       = $8;
  ProviderOptions_ProviderOwnsSetFocus   = $10;
  ProviderOptions_UseComThreading        = $20;
  ProviderOptions_RefuseNonClientSupport = $40;
  ProviderOptions_HasNativeIAccessible   = $80;
  ProviderOptions_UseClientCoordinates   = $100;

  { ── WM_GETOBJECT identifier ── }

  /// <summary>If the lParam of WM_GETOBJECT is this value, UIA is asking for the root provider.</summary>
  /// <remarks>
  ///   Warning: a Win64 trap — do not "fix" the value. This constant is kept at <c>$FFFFFFE7</c> like the RTL, and
  ///   Delphi infers it as the positive 4294967271. <c>LPARAM</c> on Win64 is Int64, so the comparison
  ///   <c>Message.LParam = LPARAM(UiaRootObjectId)</c> that VCL's <c>TWinControl.WMGetObject</c> does has −25 on the
  ///   left against 4294967271 on the right and never matches (on Win32 LPARAM is 32 bits, so the cast wraps to −25
  ///   and it works by chance).
  ///
  ///   This unit's contract is behavioral identity with the RTL, so the value is not changed to −25. Changing it
  ///   would split code that used the RTL from code using this unit, destroying the reason this unit exists (the
  ///   same path across versions). The right way is for the comparing side to narrow to <c>DWORD</c> —
  ///   <c>automation/demos/LoginDemo/UIAInterposer.pas</c> does that.
  /// </remarks>
  UiaRootObjectId    = $FFFFFFE7;   { positive 4294967271 — see the remarks above }
  UiaAppendRuntimeId = $3;

  { ── Error codes ── }
  UIA_E_ELEMENTNOTAVAILABLE = HRESULT($80040201);
  UIA_E_INVALIDOPERATION    = HRESULT($80131509);
  UIA_E_NOTSUPPORTED        = HRESULT($80040204);

  { ── Pattern IDs ── }
  UIA_InvokePatternId         = $2710;   { 10000 }
  UIA_SelectionPatternId      = $2711;   { 10001 }
  UIA_ValuePatternId          = $2712;   { 10002 }
  UIA_RangeValuePatternId     = $2713;   { 10003 }
  UIA_ScrollPatternId         = $2714;   { 10004 }
  UIA_ExpandCollapsePatternId = $2715;   { 10005 }
  UIA_GridPatternId           = $2716;   { 10006 }
  UIA_GridItemPatternId       = $2717;   { 10007 }
  UIA_SelectionItemPatternId  = $271A;   { 10010 }
  UIA_TablePatternId          = $271C;   { 10012 }
  UIA_TableItemPatternId      = $271D;   { 10013 }
  UIA_ItemContainerPatternId  = $2723;   { 10019 }
  UIA_VirtualizedItemPatternId = $2724;  { 10020 }
  UIA_TogglePatternId         = $271F;   { 10015 }
  UIA_ScrollItemPatternId     = $2721;   { 10017 }

  /// <summary>Percent value meaning cannot scroll.</summary>
  UIA_ScrollPatternNoScroll = -1;

  { ── Property IDs ── }
  UIA_ControlTypePropertyId         = $7533;   { 30003 }
  UIA_NamePropertyId                = $7535;   { 30005 }
  UIA_AccessKeyPropertyId           = $7537;   { 30007 }
  UIA_HasKeyboardFocusPropertyId    = $7538;   { 30008 }
  UIA_IsKeyboardFocusablePropertyId = $7539;   { 30009 }
  UIA_IsRequiredForFormPropertyId   = $7549;   { 30025 }
  UIA_IsEnabledPropertyId           = $753A;   { 30010 }
  UIA_AutomationIdPropertyId        = $753B;   { 30011 }
  UIA_HelpTextPropertyId            = $753D;   { 30013 }
  UIA_IsControlElementPropertyId    = $7540;   { 30016 }
  UIA_IsContentElementPropertyId    = $7541;   { 30017 }
  UIA_ValueValuePropertyId          = $755D;   { 30045 }
  UIA_LevelPropertyId               = $75CA;   { 30154 }

  { ── Control type IDs ── }
  UIA_ButtonControlTypeId      = $C350;   { 50000 }
  UIA_CalendarControlTypeId    = $C351;   { 50001 }
  UIA_CheckBoxControlTypeId    = $C352;   { 50002 }
  UIA_ComboBoxControlTypeId    = $C353;   { 50003 }
  UIA_EditControlTypeId        = $C354;   { 50004 }
  UIA_ImageControlTypeId       = $C356;   { 50006 }
  UIA_ListItemControlTypeId    = $C357;   { 50007 }
  UIA_ListControlTypeId        = $C358;   { 50008 }
  UIA_MenuControlTypeId        = $C359;   { 50009 }
  UIA_MenuBarControlTypeId     = $C35A;   { 50010 }
  UIA_MenuItemControlTypeId    = $C35B;   { 50011 }
  UIA_ProgressBarControlTypeId = $C35C;   { 50012 }
  UIA_RadioButtonControlTypeId = $C35D;   { 50013 }
  UIA_ScrollBarControlTypeId   = $C35E;   { 50014 }
  UIA_SliderControlTypeId      = $C35F;   { 50015 }
  UIA_StatusBarControlTypeId   = $C361;   { 50017 }
  UIA_TabControlTypeId         = $C362;   { 50018 }
  UIA_TabItemControlTypeId     = $C363;   { 50019 }
  UIA_TextControlTypeId        = $C364;   { 50020 }
  UIA_ToolBarControlTypeId     = $C365;   { 50021 }
  UIA_TreeControlTypeId        = $C367;   { 50023 }
  UIA_TreeItemControlTypeId    = $C368;   { 50024 }
  UIA_CustomControlTypeId      = $C369;   { 50025 }
  UIA_GroupControlTypeId       = $C36A;   { 50026 }
  UIA_DataGridControlTypeId    = $C36C;   { 50028 }
  UIA_DataItemControlTypeId    = $C36D;   { 50029 }
  UIA_DocumentControlTypeId    = $C36E;   { 50030 }
  UIA_PaneControlTypeId        = $C371;   { 50033 }
  UIA_HeaderControlTypeId      = $C372;   { 50034 }
  UIA_HeaderItemControlTypeId  = $C373;   { 50035 }
  UIA_TableControlTypeId       = $C374;   { 50036 }
  UIA_TitleBarControlTypeId    = $C375;   { 50037 }
  /// <summary>Separator, decoration. Warning: assistive technology leaves this kind out of the list of things to
/// read.</summary>
  UIA_SeparatorControlTypeId   = $C376;   { 50038 }

{ ── Event IDs ──
  Warning: the values are those Microsoft published and must equal those of the RTL (Winapi.UIAutomation) —
  verify_uia_subset.py compares them. }

  /// <summary>Focus moved. What a screen reader waits for first of all.</summary>
  UIA_AutomationFocusChangedEventId        = $4E25;   { 20005 }
  /// <summary>One selection item was selected (list, tree, radio).</summary>
  UIA_SelectionItem_ElementSelectedEventId = $4E2C;   { 20012 }

{ ── Property IDs (for sending changes) ──
  Warning: <c>UIA_ValueValuePropertyId</c> and <c>UIA_NamePropertyId</c> already exist above — writing them again
  here is E2004. Only add the ones needed for sending that were missing. }

  /// <summary>Value of the RangeValue pattern (slider, progress).</summary>
  UIA_RangeValueValuePropertyId            = $755F;   { 30047 }
  /// <summary>State of the Toggle pattern (check box).</summary>
  UIA_ToggleToggleStatePropertyId          = $7586;   { 30086 }
  /// <summary>State of the ExpandCollapse pattern (combo, tree node).</summary>
  UIA_ExpandCollapseExpandCollapseStatePropertyId = $7576;   { 30070 }
  /// <summary>Selected state of the SelectionItem pattern (radio button, list item).</summary>
  UIA_SelectionItemIsSelectedPropertyId    = $757F;   { 30079 }

{ ── UIAutomationCore.dll entry points ── }

/// <summary>Returns the provider as the response to WM_GETOBJECT. Use the return value as the message result as
/// is.</summary>
function UiaReturnRawElementProvider(hwnd: HWND; wParam: WPARAM; lParam: LPARAM;
  el: IRawElementProviderSimple): LRESULT; stdcall;
  external 'UIAutomationCore.dll' name 'UiaReturnRawElementProvider';

/// <summary>Gets the default (host) provider of a window. Used to implement
/// get_HostRawElementProvider.</summary>
function UiaHostProviderFromHwnd(hwnd: HWND; out ppProvider: IRawElementProviderSimple): HRESULT; stdcall;
  external 'UIAutomationCore.dll' name 'UiaHostProviderFromHwnd';

/// <summary>Disconnects the provider from UIA. Call when the element disappears, to cut dangling
/// references.</summary>
function UiaDisconnectProvider(pProvider: IRawElementProviderSimple): HRESULT; stdcall;
  external 'UIAutomationCore.dll' name 'UiaDisconnectProvider';

{ ── Sending events ──

  Warning: without what is up to here, a screen reader can read nothing. The things above are the way to answer
  when UIA asks, which is enough for automation and tests. But NVDA, Narrator and SenseReader wait to be told
  first — if the app does not fire the fact that focus moved, they think the screen is unchanged.

  Warning: ask <c>UiaClientsAreListening</c> first. With nobody listening, sending is pure waste, and in places
  that happen often, such as value changes, the waste shows. }

/// <summary>
///   Whether assistive technology is listening to UIA. Ask before sending to cut useless work.
/// </summary>
/// <returns>True if there is a listening client.</returns>
function UiaClientsAreListening: BOOL; stdcall;
  external 'UIAutomationCore.dll' name 'UiaClientsAreListening';

/// <summary>Sends an event (focus change, selection and so on).</summary>
/// <param name="pProvider">Provider of the element that raised the event.</param>
/// <param name="id">UIA_*EventId.</param>
function UiaRaiseAutomationEvent(pProvider: IRawElementProviderSimple;
  id: UIA_EVENT_ID): HRESULT; stdcall;
  external 'UIAutomationCore.dll' name 'UiaRaiseAutomationEvent';

/// <summary>Sends that a property changed (value, toggle state and so on).</summary>
/// <param name="pProvider">Provider of the changed element.</param>
/// <param name="id">UIA_*PropertyId.</param>
/// <param name="oldValue">Previous value.</param>
/// <param name="newValue">New value.</param>
/// <remarks>
///   Warning: do not send if the previous and new values are the same — a screen reader repeats the same words.
///   The caller must filter (this function just passes it on).
/// </remarks>
function UiaRaiseAutomationPropertyChangedEvent(pProvider: IRawElementProviderSimple;
  id: UIA_PROPERTY_ID; oldValue: OleVariant; newValue: OleVariant): HRESULT; stdcall;
  external 'UIAutomationCore.dll' name 'UiaRaiseAutomationPropertyChangedEvent';

/// <summary>Sends that the child structure changed (items added, deleted, reordered).</summary>
/// <param name="pProvider">Provider of the parent whose structure changed.</param>
/// <param name="structureChangeType">What happened.</param>
/// <param name="pRuntimeId">RuntimeId of the changed child. <c>ChildrenInvalidated</c> does not need it.</param>
/// <param name="cRuntimeIdLen">Length of that array. 0 if no RuntimeId is given.</param>
/// <remarks>
///   Warning: UIA clients cache the child list. If the structure changes and they are not told, they keep the old
///   list, so a screen reader reads items that do not exist and an agent tries to operate vanished elements.
/// </remarks>
function UiaRaiseStructureChangedEvent(pProvider: IRawElementProviderSimple;
  structureChangeType: StructureChangeType; var pRuntimeId: Integer;
  cRuntimeIdLen: Integer): HRESULT; stdcall;
  external 'UIAutomationCore.dll' name 'UiaRaiseStructureChangedEvent';

implementation

end.
