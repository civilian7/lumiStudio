/// <summary>
///   Themed combo box. Choose from a list (default) or type directly.
/// </summary>
/// <remarks>
///   Based on TDropdownEdit: it hosts a built-in TListBox as the drop-down. The display name and the stored value
///   can be kept separately (<c>AddItem(Name, Value)</c>) and icons can be attached, and <c>Style</c> decides
///   whether direct input is allowed. Alt+Down / F4 open the list too.
///
///   Warning: list-only and editable are told apart by the <c>Style</c> property, not by class: the only difference
///   is whether input is accepted.
/// </remarks>
unit Vcl.ComboBox;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Internal.SortBase,   { PSortingAlgorithm }
  System.Json,
  System.ObjectJson,   { IJsonLines }
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.ButtonEdit,
  Vcl.Direct2D,
  Vcl.ImgList,
  Vcl.ItemMessages,   { Messages of the Win32 combo (CB_GETCURSEL …) }
  Vcl.ItemSearch,
  Vcl.ItemsJson,
  Vcl.ListBox,
  Vcl.Svg,          { TSvgIcon: item icons }
  Vcl.UIAProvider;
{$ENDREGION}

type
  /// <summary>
  ///   Event that fills the list (<see cref="TCustomComboBox.OnFillItems"/>): <c>AItems</c> can be changed there.
  /// </summary>
  TComboDropDownEvent = procedure(Sender: TObject; AItems: TStrings) of object;

  /// <summary>Anonymous method with the same arguments as <see cref="TComboDropDownEvent"/>: attach with
/// <see cref="MapEvent"/>.</summary>
  TComboDropDownProc = reference to procedure(Sender: TObject; AItems: TStrings);

  /// <summary>Handler for when the selection changes. Receives the same argument as <c>TNotifyEvent</c>.</summary>
  TComboChangeEvent = TNotifyEvent;

  /// <summary>Handler for drawing one item directly.</summary>
  /// <remarks>
  ///   The same handler is used for the drop-down list and the closed field: if a color sample showed only in the
  ///   list and as text in the field, they would not look like the same control. For the closed field
  ///   <c>ASelected</c> and <c>AHover</c> both come as False.
  /// </remarks>
  /// <param name="AD2D">Drawing canvas. A session where BeginDraw has already been called.</param>
  /// <param name="AIndex">Item index. In the closed field it is the current selection index.</param>
  /// <param name="ARect">Area to draw (control coordinates).</param>
  /// <param name="AHandled">If set to True, the default rendering is not done.</param>
  TComboDrawItemEvent = procedure(ASender: TObject; AD2D: TD2DCanvas;
    AIndex: Integer; const ARect: TRect; ASelected, AHover: Boolean;
    var AHandled: Boolean) of object;

  /// <summary>One item seen as a unit: display name, stored value, icon.</summary>
  TComboItemInfo = record
    /// <summary>Name shown on screen.</summary>
    Name: string;
    /// <summary>Stored value hidden behind the name (a code and so on). The same as the name if not specified.
/// </summary>
    Value: string;
    /// <summary>Icon index in <see cref="TComboBox.Images"/>. -1 means no icon.</summary>
    ImageIndex: Integer;
    /// <summary>
    ///   Icon name in the global SVG registry. A valid <see cref="ImageIndex"/> takes priority.
    /// </summary>
    /// <remarks>
    ///   Warning: an icon can be attached to each item without making an <c>Images</c> list: in the VCL days such a
    ///   list had to be drawn by hand with <c>OnDrawItem</c>.
    /// </remarks>
    IconName: string;
  end;

  /// <summary>One item (display name, stored value, icon). The former name of <see cref="TComboItemInfo"/>.
/// </summary>
  TComboItem = TComboItemInfo;

  { Forward declaration: TComboStrings takes this type as a parameter (the declaration order is reversed). }
  TComboItemData = class;

  /// <summary>
  ///   Item list of the combo. Frees only its own extra information from <c>Objects[]</c>.
  /// </summary>
  /// <remarks>
  ///   Warning: with <c>OwnsObjects := True</c>, objects that belong to others, put in with
  ///   <c>Items.AddObject(s, MyObj)</c>, would be freed too. Nearly all code moved from the VCL <c>TComboBox</c> uses
  ///   that idiom, so the moment the list is cleared the app's objects disappear, and an access violation occurs much
  ///   later in an unrelated place.
  ///   <para>So ownership is turned off and only what we made is picked out and freed. Objects put in by the app stay
  ///   owned by the app.</para>
  ///
  ///   Warning: do not use <c>is</c> to pick them out. Carrying non-object values in <c>Objects[]</c> is a common VCL
  ///   idiom: the Object Inspector carries enumeration ordinals as <c>AddObject(name, TObject(I))</c>, and the color
  ///   editor carries <c>TColor</c> as it is. <c>is</c> only filters out <c>nil</c> and dereferences values such as
  ///   1, 2, 3 as they are, dying with <c>Read of address 0000000000000003</c> (a gender combo = 4 values, last
  ///   ordinal 3).
  ///   Warning: this is not only a problem of the freeing path: <c>GetItem</c>, which reads an item, uses the same
  ///   test. So it is no better however <c>OwnsObjects</c> is set. The test is made by pointer identity.
  ///
  ///   Warning: why the extra information is not taken out of <c>Objects[]</c>: <c>TStringList.QuickSort</c> calls
  ///   the non-virtual <c>ExchangeItems</c>, so even if <c>Exchange</c> is overridden a parallel array silently goes
  ///   out of step. <c>Objects[]</c> moves together with the strings.
  ///
  ///   <para><c>TObjectJson</c> writes this list as a string array, but as
  ///   <c>[{"Caption":"가","Value":"1"}]</c> when there is a value different from the name or an icon. Both shapes
  ///   are accepted when reading.</para>
  /// </remarks>
  TComboPickedDeleted = procedure(const AText: string) of object;

  TComboStrings = class(TStringList, IJsonLines)
  private
    /// <summary>
    ///   Address values of the extra information this list created and owns. The only basis for the test.
    /// </summary>
    /// <remarks>
    ///   Warning: the key point is that the key is <c>NativeUInt</c>, not <c>TObject</c>.
    ///   The default comparer of <c>TDictionary</c> for object keys calls the key's virtual <c>GetHashCode</c>
    ///   (<c>System.Generics.Defaults.GetHashCode_Class</c>), which dereferences the pointer. With object keys the
    ///   dictionary would die the same way even without <c>is</c>. An integer key hashes only the bits, so whatever
    ///   comes in is not dereferenced.
    /// </remarks>
    FOwnData: TDictionary<NativeUInt, Boolean>;
    { Number of the chosen item. If the selection were remembered only as text, among items with the same name (same
      name, different values) the first would always be the answer. If it is -1 or the text of that item differs from
      the current text (the user typed it), it is looked up by text.
      Why it is kept here: inserting, deleting and moving items all pass through this list. }
    FPicked: Integer;
    { The chosen item was deleted. The argument is the text of that item }
    FOnPickedDeleted: TComboPickedDeleted;
    FPlaceSorted: Boolean;
    { IJsonLines, without reference counting: the combo box owns the list }
    function QueryInterface(constref AIid: TGUID; out AObject): HResult; stdcall;
    function _AddRef: Integer; stdcall;
    function _Release: Integer; stdcall;
    function SaveJsonLines(ALines: TJsonArray): Boolean;
    function CreateJsonLines: TCollection;
    procedure AssignJsonLines(ALines: TCollection);
  protected
    /// <summary>Frees only the extra information of this index (others' objects are not touched).</summary>
    procedure FreeOwnData(AIndex: Integer);
    procedure InsertItem(AIndex: Integer; const AName: string; AObject: TObject); override;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Adds an item. If the combo's <c>Sorted</c> is on, it is put at its sorted place, not at the end.
/// </summary>
    /// <returns>The index where it actually went.</returns>
    function  AddObject(const AName: string; AObject: TObject): Integer; override;
    /// <summary>Like <see cref="AddObject"/> but with no attached object.</summary>
    function  Add(const AName: string): Integer; override;
    /// <summary>Adds an item with extra information this list will own.</summary>
    /// <param name="AName">Display string.</param>
    /// <param name="AData">Extra information this list will own. If <c>nil</c>, no ownership is registered.</param>
    /// <returns>Index of the added item.</returns>
    function  AddOwnData(const AName: string; AData: TComboItemData): Integer;
    /// <summary>Deletes all items. Objects the app put in <c>Objects[]</c> are not freed.</summary>
    procedure Clear; override;
    /// <summary>Deletes one item. Objects the app put in are not freed.</summary>
    procedure Delete(AIndex: Integer); override;
    procedure Exchange(AFirst, ASecond: Integer); override;
    /// <summary>Moves an item; its attached extra information (value, icon) goes with it.</summary>
    procedure Move(AFrom, ATo: Integer); override;
    procedure CustomSort(ACompare: TStringListSortCompare; ASortingAlgorithm: PSortingAlgorithm); override;
    /// <summary>Whether what is in that slot is extra information created by this list.</summary>
    /// <param name="AObject">Value read from <c>Objects[]</c>. It may not be an object.</param>
    /// <returns>True if it is extra information owned by this list.</returns>
    /// <remarks>
    ///   Warning: <c>is</c> is not used: it looks up only by pointer value, so ordinals and color values coming in are
    ///   safe.
    /// </remarks>
    function  IsOwnData(AObject: TObject): Boolean;
  end;

  /// <summary>Extra information of an item (value, icon). Carried in <c>Items.Objects[]</c>.</summary>
  /// <remarks>
  ///   Warning: why the extra information is attached to the strings instead of a separate array: TStringList moves
  ///   Objects together with the strings on sort, insert and delete. Kept apart, one Sort puts values and names out
  ///   of step, and that shows only much later.
  ///   So <c>Items.Objects[]</c> is a place this control uses: if the app puts another object there, the extra
  ///   information disappears.
  /// </remarks>
  TComboItemData = class
  public
    Value: string;
    ImageIndex: Integer;
    IconName: string;
    /// <summary>Whether it can be chosen (default <c>True</c>). See <see cref="TComboBox.ItemEnabled"/>.</summary>
    Enabled: Boolean;
    /// <summary>Value of CB_SETITEMDATA. The combo uses this item's <c>Objects[]</c>, so it is kept here
/// separately.</summary>
    AppData: NativeInt;
    constructor Create(const AValue: string; AImageIndex: Integer;
      const AIconName: string = '');
  end;

  /// <summary>Input mode of the combo.</summary>
  /// <remarks>
  ///   Warning: editable is a superset, so the "choose only" mode is put on this control (edit family).
  ///   The reverse, adding input to a control without editing, would mean making caret, selection and IME again from
  ///   scratch.
  /// </remarks>
  TComboStyle = (
    /// <summary>Direct input + list selection (default). Corresponds to VCL <c>csDropDown</c>.</summary>
    cbsDropDown,
    /// <summary>Only choose from the list. Corresponds to VCL <c>csDropDownList</c>.</summary>
    cbsDropDownList,
    /// <summary>
    ///   Only choose from the list, and the app draws the items (<see cref="TCustomComboBox.DrawItem"/>). VCL
    ///   <c>csOwnerDrawFixed</c>.
    /// </summary>
    cbsOwnerDrawFixed,
    /// <summary>
    ///   Like <c>cbsOwnerDrawFixed</c> but asks the height of each row (<see cref="TCustomComboBox.MeasureItem"/>).
    ///   VCL <c>csOwnerDrawVariable</c>.
    /// </summary>
    cbsOwnerDrawVariable
  );

  /// <summary>Delphi <c>Vcl.StdCtrls.TComboBoxStyle</c>: the same type as <see cref="TComboStyle"/>.</summary>
  /// <remarks>
  ///   The names below are provided so that <c>Combo.Style := csDropDownList</c> of ported code works as it is.
  ///   Warning: <c>csSimple</c> is deliberately absent: this combo has no always-open list.
  /// </remarks>
  TComboBoxStyle = TComboStyle;

const
  /// <summary>Delphi name of <c>cbsDropDown</c>.</summary>
  csDropDown = cbsDropDown;
  /// <summary>Delphi name of <c>cbsDropDownList</c>.</summary>
  csDropDownList = cbsDropDownList;
  /// <summary>Delphi name of <c>cbsOwnerDrawFixed</c>.</summary>
  csOwnerDrawFixed = cbsOwnerDrawFixed;
  /// <summary>Delphi name of <c>cbsOwnerDrawVariable</c>.</summary>
  csOwnerDrawVariable = cbsOwnerDrawVariable;

type

  /// <summary>
  ///   Edit + drop-down combo control.
  ///   Based on TDropdownEdit, hosting a built-in TListBox as the DropdownControl.
  /// </summary>
  TCustomComboBox = class(TDropdownEdit, IItemMessageTarget, IComboMessageTarget)
  private
    FAutoFilter: Boolean;
    FFindByValue: Boolean;
    { cbsDropDownList type-ahead: buffer that collects typed characters and the time of the last input.
      After a certain time the buffer is discarded so that the next typing starts a new search. }
    FTypeAhead: string;
    { Row number of the open list → original item number. The two differ in a list filtered by the automatic filter. }
    FDropSource: TArray<Integer>;
    FTypeAheadTick: Cardinal;
    { Multi-column drop-down: holds the width of each column (96 DPI logical px) as strings. One column if empty. }
    FDropDownColumns: TStringList;
    FColumnSeparator: Char;
    FDropDownCount: Integer;
    FDropDownItemHeight: Integer;   // 96 DPI logical px, 0 = the list's default
    FFillingList: Boolean;    // While OnDropDown/OnFillItems is running, or while only the open list is refilled without calling them
    FFilterOnShow: Boolean;   // Only while True (typing open) does ShowDropdown filter by Text
    FImagesLink: TImageListLink;
    FItems: TComboStrings;
    FListBox: TListBox;
    FStyle: TComboStyle;

    FOwnerDraw: Boolean;
    { Whether the row was moved with arrows in the open list: that row was chosen by a person }
    FLineMoved: Boolean;
    { Item chosen before editing }
    FBeforeIndex: Integer;

    FOnDrawItem: TDrawItemEvent;
    FOnMeasureItem: TMeasureItemEvent;
    FOnFillItems: TComboDropDownEvent;

    /// <summary>Writes the item chosen in the built-in list into the edit and closes the popup.</summary>
    procedure ListSelect(ASender: TObject; AIndex: Integer);
    /// <summary>
    ///   Finishes the list with a key such as Enter or Tab. In a combo you can type in, only a row chosen with the
    ///   arrows or a row equal to the typed text is put in; otherwise the typed text is left as it is.
    /// </summary>
    procedure TakeListByKey;
    /// <summary>Finds an item by the typed characters in choose-only mode. If <paramref name="ADone"/> is False the
/// character is still being composed by the IME.</summary>
    procedure TypeAhead(const ATyped: string; ADone: Boolean);
    /// <summary>Whether the item's name (also by initial consonants), or the stored value with
/// <see cref="FindByValue"/>, starts this way.</summary>
    function  ItemStartsWith(AIndex: Integer; const APrefix: string): Boolean;
    /// <summary>Item whose stored value is the text typed directly. -1 if none or not exactly one.</summary>
    function  IndexOfTyped: Integer;
    /// <summary>Replaces the typed code with its item.</summary>
    procedure TakeTypedCode;
    /// <summary>ESC in the built-in list: closes the popup and returns focus.</summary>
    procedure ListCancel(ASender: TObject);
    /// <summary>Passes the drawing request of the built-in list to <see cref="DrawComboItem"/>.</summary>
    procedure ListDrawItem(ASender: TObject; AD2D: TD2DCanvas; AIndex: Integer;
      const ARect: TRect; ASelected, AHover: Boolean; var AHandled: Boolean);
    procedure SetOwnerDraw(AValue: Boolean);
    function  GetItems: TStrings;
    procedure SetItems(AValue: TStrings);
    function  GetSorted: Boolean;
    procedure SetSorted(AValue: Boolean);
    procedure SetDropDownColumns(AValue: TStringList);
    procedure PickedDeleted(const AText: string);
    /// <summary>Whether items are drawn by <see cref="DrawItem"/>.</summary>
    function  OwnerDrawStyle: Boolean;
    /// <summary>Draws the field or one row of the list with GDI (<see cref="DrawItem"/>) and puts it on the D2D
/// surface.</summary>
    procedure PaintOwnerItem(AD2D: TD2DCanvas; AIndex: Integer; const ARect: TRect; AState: TOwnerDrawState);
    procedure SetDropDownItemHeight(AValue: Integer);
    function  GetCount: Integer;
    function  GetItem(AIndex: Integer): TComboItemInfo;
    { IItemMessageTarget, IComboMessageTarget: the messages of Win32's combo box (Vcl.ItemMessages) }
    function  MessageItemCount: Integer;
    function  MessageItemText(AIndex: Integer): string;
    function  MessageItemsOwned: Boolean;
    function  AddMessageItem(const AText: string): Integer;
    procedure InsertMessageItem(AIndex: Integer; const AText: string);
    procedure DeleteMessageItem(AIndex: Integer);
    procedure ClearMessageItems;
    function  GetMessageItemData(AIndex: Integer): NativeInt;
    procedure SetMessageItemData(AIndex: Integer; AValue: NativeInt);
    function  GetMessageItemIndex: Integer;
    procedure SetMessageItemIndex(AValue: Integer);
    function  HasEditField: Boolean;
    function  GetFieldHeight: Integer;
    procedure SetFieldHeight(AValue: Integer);
    function  GetLineHeight(AIndex: Integer): Integer;
    procedure SetLineHeight(AValue: Integer);
    function  LinesVary: Boolean;
    function  GetListWidth: Integer;
    procedure SetListWidth(AValue: Integer);
    function  DroppedRect: TRect;
    function  IsDropped: Boolean;
    procedure DropList(AOpen: Boolean);
    function  GetLinesShown: Integer;
    procedure SetLinesShown(AValue: Integer);
    /// <summary>Matches the chosen row of the open list to the current item: left as it was, Enter would revert to the
/// earlier row.</summary>
    procedure ShowPickedLine;
    function  GetItemEnabled(AIndex: Integer): Boolean;
    procedure SetItemEnabled(AIndex: Integer; AValue: Boolean);
    function  GetItemIndex: Integer;
    procedure SetItemIndex(AValue: Integer);
    function  GetSelectedName: string;
    function  GetSelectedValue: string;
    function  GetImages: TImageList;
    procedure SetImages(AValue: TImageList);
    /// <summary>Index of the item equal to the current Text. -1 if none.</summary>
    function  CurrentItemIndex: Integer;
    /// <summary>Moves to the item ADelta away in the list (up/down keys in choose-only mode).</summary>
    procedure StepItem(ADelta: Integer);
    /// <summary>
    ///   Fills FListBox from FItems (with the filter applied) and calculates the popup height.
    ///   If the popup is already open, the height is applied at once.
    /// </summary>
    /// <param name="AOpening">The path that opens the list: <see cref="DropDown"/> is called. Otherwise only the
    ///   event is raised.</param>
    /// <returns>True if there is at least one item to show.</returns>
    function  PopulateList(AOpening: Boolean = False): Boolean;
    procedure SetSelectedValue(const AValue: string);
    procedure ReplaceItems(const AItems: TJsonListItems);
  protected
    /// <summary>Whether it is choose-only: every mode other than <c>cbsDropDown</c>.</summary>
    function  PicksOnly: Boolean;
  protected
    FOnPaintItem: TComboDrawItemEvent;
    { ---- Names of the Delphi TComboBox: ported code re-publishes them with <c>property X;</c> ---- }
    /// <summary>Height of one list row: the Delphi name of <see cref="DropDownItemHeight"/> (96 DPI logical px,
/// 0 = default).</summary>
    property ItemHeight: Integer read FDropDownItemHeight write SetDropDownItemHeight stored False;
    /// <summary>
    ///   Decides the row height: occurs for every item each time the list opens when <c>Style</c> is
    ///   <c>csOwnerDrawVariable</c>. <c>Height</c> comes in as <c>ItemHeight</c> (the list default if not set).
    /// </summary>
    property OnMeasureItem: TMeasureItemEvent read FOnMeasureItem write FOnMeasureItem;
    /// <summary>
    ///   Draws an item directly on <c>Canvas</c>: for every row of the open list and for the closed field when
    ///   <c>Style</c> is <c>csOwnerDrawFixed</c> or <c>csOwnerDrawVariable</c>. Called by <see cref="DrawItem"/>.
    ///   It does not occur if <see cref="OnPaintItem"/> drew that item (<c>AHandled</c>).
    ///   <para>Warning: up to 0.4 this name was <see cref="OnPaintItem"/>, and this one was
    ///   <c>OnOwnerDrawItem</c>.</para>
    /// </summary>
    property OnDrawItem: TDrawItemEvent read FOnDrawItem write FOnDrawItem;
    /// <summary>Draws the items of the open list and closed field directly with Direct2D. It occurs regardless of
/// <c>Style</c>.</summary>
    property OnPaintItem: TComboDrawItemEvent read FOnPaintItem write FOnPaintItem;
    { the messages no one took: a derived class's message method (CB_ADDSTRING ...) comes before the combo's answer,
      its inherited leads here }
    procedure DefaultHandler(var AMessage); override;
    procedure SetStyle(AValue: TComboStyle); virtual;
    /// <summary>Just before the list opens, once per opening: by default raises <see cref="OnDropDown"/> and
/// <see cref="OnFillItems"/>.</summary>
    /// <remarks>
    ///   Filling <c>Items</c> here is what gets opened. When the list is filtered again by typing while open, only
    ///   <c>OnFillItems</c> occurs.
    /// </remarks>
    procedure DropDown; virtual;
    { When the base opens it, the list is already filled: DropDown raised it first }
    procedure DoDropDown; override;
    { OnSelect of a combo is when an item is chosen, as in Delphi: a change of the text selection in the field is not
  reported }
    procedure DoSelect; override;
    /// <summary>Decides the height to open: the height at which the first <see cref="DropDownCount"/> rows show. Called
/// after filling the list.</summary>
    procedure AdjustDropDown; virtual;
    /// <summary>
    ///   Draws one item of <c>csOwnerDrawFixed</c>/<c>csOwnerDrawVariable</c> on <c>Canvas</c> (GDI), as in Delphi.
    ///   By default raises <see cref="OnDrawItem"/>, and with no handler paints the background and writes the text.
    /// </summary>
    /// <param name="ARect">Where to draw. 96 DPI logical px, and the canvas multiplies by the display scale, so text
    ///   is sharp at any scale.</param>
    /// <param name="AState">
    ///   In the open list, the current row is <c>odSelected</c>/<c>odFocused</c>. The closed field is always
    ///   <c>odComboBoxEdit</c>, and when it has focus and the list is closed <c>odSelected</c>/<c>odFocused</c> are
    ///   added. <c>odDisabled</c> if it cannot be used.
    /// </param>
    /// <remarks>
    ///   Before the call, the canvas font and brush are set to the combo's, and to
    ///   <c>clHighlight</c>/<c>clHighlightText</c> when <c>odSelected</c>. When <c>odFocused</c> a focus dotted line
    ///   is laid over after drawing. A field with no chosen item only paints the background and does not call it.
    /// </remarks>
    procedure DrawItem(AIndex: Integer; ARect: TRect; AState: TOwnerDrawState); virtual;
    /// <summary>Asks the height of one item in <c>csOwnerDrawVariable</c>. By default raises
/// <see cref="OnMeasureItem"/>.</summary>
    procedure MeasureItem(AIndex: Integer; var AHeight: Integer); virtual;
    /// <summary>
    ///   Called every time an item is added to the drop-down list (during ShowDropdown filling).
    ///   Subclasses override it to set per-item display (for example FontName). No-op by default.
    /// </summary>
    /// <param name="AItem">List item just added</param>
    /// <param name="AIndex">Index in the original FItems</param>
    procedure InitDropItem(AItem: TListItem; AIndex: Integer); virtual;
    /// <summary>
    ///   Draws one item directly. The default implementation raises <see cref="OnDrawItem"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: descendant classes (color, line style combos and so on) override this one: intercepting the event
    ///   would take away the place the app uses. Then calling <c>inherited</c> lets the app add more.
    /// </remarks>
    procedure DrawComboItem(AD2D: TD2DCanvas; AIndex: Integer; const ARect: TRect;
      ASelected, AHover: Boolean; var AHandled: Boolean); virtual;
    /// <summary>
    ///   Inner area of the field. If the chosen item has an icon, that much is left empty on the left.
    /// </summary>
    /// <remarks>
    ///   Warning: it is obtained once here so that text layout and icon drawing see the same value.
    ///   Calculated separately, only one would follow when density or DPI changes and the text would collide with the
    ///   icon.
    /// </remarks>
    function  GetEditContentRect: TRect; override;
    function  PaintsText: Boolean; override;
    /// <summary>Icon of the chosen item. nil if none.</summary>
    function  SelectedIcon: TSvgIcon;
    /// <summary>Whether to write <see cref="Items"/> to the <c>.dfm</c>. True by default (the VCL skips it when
/// empty).</summary>
    /// <returns>True if it is to be written.</returns>
    /// <remarks>
    ///   Warning: descendants whose constructor fills the list (font, line style and pattern combos) override it:
    ///   the list differs per computer and language, so fixed in the <c>.dfm</c> it would show the wrong list
    ///   elsewhere.
    /// </remarks>
    function  IsItemsStored: Boolean; virtual;
    /// <summary>Whether to write <see cref="ItemIndex"/> to the <c>.dfm</c>. True by default.</summary>
    /// <returns>True if it is to be written.</returns>
    /// <remarks>Descendants whose chosen value is saved in another property (<c>BrushStyle</c>, <c>Kind</c>,
    ///   <c>LineWidth</c>) override it to False.</remarks>
    function  IsItemIndexStored: Boolean; virtual;
    /// <summary>Draws the content of the closed field with <see cref="DrawComboItem"/>.</summary>
    procedure PaintOverlay(AD2D: TD2DCanvas); override;
    /// <summary>
    ///   Updates the filter during IME composition too. The composing characters are not yet in <c>Text</c>, so
    ///   without this the list would not follow until a Hangul syllable is committed.
    /// </summary>
    procedure DoCompositionChange; override;
    procedure DoExit; override;
    /// <summary>Blocks editing in choose-only mode (<c>cbsDropDownList</c>).</summary>
    /// <remarks>
    ///   Warning: <c>ReadOnly</c> is not turned on instead: then the <c>ReadOnly</c> the app set and the style would
    ///   fight over the same field, and the app's intent would be erased when the style is changed back.
    /// </remarks>
    function  IsReadOnly: Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { the list open: Enter picks its line, Esc closes it (not the dialog's default or cancel button) }
    procedure CMWantSpecialKey(var AMsg: TWMKey); message CM_WANTSPECIALKEY;
    function EnterIsForOpenList: Boolean; override;
    { the list shown (its popup open) }
    function ListOpen: Boolean;
    /// <summary>
    ///   Typing a character in <c>cbsDropDownList</c> jumps to the item starting with it (the type-ahead of Windows
    ///   combos). In editable styles typing is input, so it is not intercepted: there <see cref="AutoFilter"/>
    ///   filters the list.
    /// </summary>
    procedure KeyPress(var Key: Char); override;
    /// <summary>
    ///   In list-only mode (<c>cbsDropDownList</c>), inverts the whole field.
    /// </summary>
    /// <remarks>
    ///   Warning: that style has no typing, so the selection means "this field is now the target", not "part of the
    ///   text is selected": inverting only the text width looks like an editable field. The default Windows combo
    ///   inverts the whole field too.
    /// </remarks>
    function  SelectionFillsField: Boolean; override;
    function  ShowsSelectionBg: Boolean; override;
    /// <summary>
    ///   Moves items with the wheel (rolling up goes to the previous one, down to the next).
    /// </summary>
    /// <remarks>
    ///   Warning: the value is changed only when it has focus. If it accepted without focus, merely passing over it
    ///   while scrolling a scroll box would change the value silently, the more so with several combos on a form.
    ///   The default Windows combo follows the same rule.
    ///   <para>If the list is open, it is passed on so the list scrolls.</para>
    /// </remarks>
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;
      AMousePos: TPoint): Boolean; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>
    ///   Called when an item is chosen in the drop-down and the value is committed (not called while typing).
    ///   Subclasses override it to report the committed selection. No-op by default.
    /// </summary>
    procedure DoConfirm; virtual;
    /// <summary>
    ///   Called when a row is chosen in the open list (mouse press or Enter): the list is already closed and the
    ///   value is in. No-op by default.
    /// </summary>
    /// <remarks>
    ///   Warning: <see cref="DoConfirm"/> is also called when the value is passed with arrows or characters while the
    ///   list is closed: a descendant that must tell only "chosen from the list" (a cell editor that ends editing on
    ///   choosing) uses this one.
    /// </remarks>
    procedure DoListPicked; virtual;
    /// <summary>Updates the list filter when the content changes.</summary>
    /// <remarks>
    ///   Warning: wiring <c>OnChange := DoEditChanged</c> in the constructor would take away the app's event so that
    ///   the app could not use <c>OnChange</c> at all. The rule is to override the virtual dispatcher.
    /// </remarks>
    procedure DoChange; override;
    { As with Delphi's combo, Text or ItemIndex changed by code does not raise OnChange }
    procedure TextAssigned; override;
    procedure RememberBefore; override;
    /// <summary>Reports the commit of a value chosen from the list to the app.</summary>
    /// <remarks>
    ///   Warning: it does not go through the filter. Our DoChange reopens the list to follow typing, and opening the
    ///   popup just closed again right there would stack modal frames (the same trap that froze during Hangul
    ///   composition). So only the base notification is called.
    /// </remarks>
    procedure NotifyPicked;
    { A person chose an item: OnSelect after OnChange }
    procedure NotifyItemPicked;
    /// <summary>WM_SETTEXT: a combo that only chooses from the list picks the item with the same name.</summary>
    procedure SetMessageText(const AValue: string); override;
    /// <summary>Whether to keep the field text when <see cref="LoadFromJson"/> changes the list. <c>AItemIndex</c> is
/// the item chosen before the change.</summary>
    /// <remarks>By default only text typed directly into a <c>cbsDropDown</c> is kept. A descendant whose text is the
    ///   value (<c>TDBComboEdit</c>) overrides it.</remarks>
    function  KeepsTextOnReload(AItemIndex: Integer): Boolean; virtual;
    /// <summary>Called after <see cref="LoadFromJson"/> changed the list and selection. No-op by default.</summary>
    procedure ItemsReloaded; virtual;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Adds an item whose display name differs from its stored value.</summary>
    /// <param name="AName">Name shown on screen.</param>
    /// <param name="AValue">Value hidden behind the name (a code and so on).</param>
    /// <returns>Index of the added item.</returns>
    function AddItem(const AName, AValue: string): Integer; overload;
    /// <summary>Adds an item with an icon too.</summary>
    /// <param name="AImageIndex">Index in <see cref="Images"/>. -1 means no icon.</param>
    function AddItem(const AName, AValue: string; AImageIndex: Integer): Integer; overload;
    /// <summary>Adds an item by name, value and registry icon name.</summary>
    /// <param name="AName">Name shown on screen.</param>
    /// <param name="AValue">Hidden stored value. Given an empty string, <c>SelectedValue</c> is an empty string too.
    ///   </param>
    /// <param name="AIconName">Icon name in the global SVG registry.</param>
    /// <returns>Index of the added item.</returns>
    /// <remarks>
    ///   Warning: no <see cref="Images"/> list needs to be made separately: attaching an image list for a single icon
    ///   is no longer necessary.
    /// </remarks>
    function AddItem(const AName, AValue, AIconName: string): Integer; overload;
    /// <summary>Replaces all items from a JSON array: <c>["가","나"]</c> or
/// <c>[{"name":"가","value":"1","icon":"star"}]</c>.</summary>
    /// <param name="AJson">JSON text.</param>
    /// <param name="ANameKey">Key of the name shown on screen.</param>
    /// <param name="AValueKey">Key of the stored value. If something other than <c>value</c> is given, every item
    ///   must have it.</param>
    /// <param name="AIconKey">Key of the icon name.</param>
    /// <remarks>
    ///   <para>It changes after reading everything. If the text is wrong or the shape differs, <c>EJsonException</c>
    ///   is raised and the list and selection stay as they are.
    ///   The rules for reading names, values and <c>null</c> are in <see cref="Vcl.ItemsJson"/>.</para>
    ///   <para>If the value of the chosen item is in the new list too, that item stays chosen (the name is the new
    ///   one); otherwise the selection is cleared. If nothing was chosen or the text was typed directly into a
    ///   <c>cbsDropDown</c>, the text is left as it is. <c>OnChange</c> does not occur.</para>
    /// </remarks>
    procedure LoadFromJson(const AJson: string; const ANameKey: string = DefaultNameKey;
      const AValueKey: string = DefaultValueKey; const AIconKey: string = DefaultIconKey); overload;
    /// <summary>Replaces all items from an already read array. The caller frees the array.</summary>
    procedure LoadFromJson(AItems: TJsonArray; const ANameKey: string = DefaultNameKey;
      const AValueKey: string = DefaultValueKey; const AIconKey: string = DefaultIconKey); overload;
    /// <summary>
    ///   Finds an item by stored value and selects it. An exact match comes first, then one ignoring trailing spaces,
    ///   then one differing only in case.
    /// </summary>
    /// <returns>True if found and selected. Otherwise False and the choice stays.</returns>
    function SelectByValue(const AValue: string): Boolean;
    /// <summary>Item to show as chosen when the field is NULL: an item given an empty string as stored value ("없음",
/// none). -1 if none.</summary>
    /// <remarks>An item with only text (<c>Items.Add</c>) was not given a stored value, so it does not count even if
    ///   its text is empty.</remarks>
    function IndexOfNullValue: Integer;
    /// <summary>Item starting with <c>AText</c>. Case-insensitive, going round once from after <c>AStart</c>. -1 if
/// none (CB_FINDSTRING).</summary>
    function  FindItem(const AText: string; AStart: Integer = -1): Integer;
    /// <summary>Item whose text equals <c>AText</c>. Case-insensitive, going round once from after <c>AStart</c>. -1 if
/// none (CB_FINDSTRINGEXACT).</summary>
    function  FindExact(const AText: string; AStart: Integer = -1): Integer;
    /// <summary>Finds and chooses the item starting with <c>AText</c>. If none, the choice stays and it returns False
/// (CB_SELECTSTRING).</summary>
    function  SelectString(const AText: string): Boolean;
    /// <summary>Deletes the chosen item from the list. Does nothing if nothing is chosen (CB_DELETESTRING).</summary>
    procedure DeleteSelected;
    /// <summary>Clears both the list and the selection.</summary>
    /// <remarks>
    ///   Warning: it differs from <c>Clear</c>. <c>Clear</c> is inherited from the edit and only erases the text, and
    ///   it is what the clear (X) button presses. If clearing the list had been put into <c>Clear</c>, one press of
    ///   the X button would wipe the whole list; hence the separate name.
    /// </remarks>
    procedure ClearItems;

    /// <summary>Number of items.</summary>
    property Count: Integer read GetCount;
    /// <summary>Views one item as a bundle of name, value and icon.</summary>
    /// <remarks>
    ///   <c>Items[I]</c> returns only the name string. Use this if the value and icon are needed too.
    /// </remarks>
    property Item[AIndex: Integer]: TComboItemInfo read GetItem;

    /// <summary>Whether the item can be chosen (default <c>True</c>).</summary>
    /// <remarks>
    ///   Warning: it differs from removing it from the list. Removing it hides even that such a thing exists, which is
    ///   a loss where features not yet purchasable are being announced. Leaving it dimmed reads at a glance as "it
    ///   exists but cannot be used now".
    ///   Warning: blocking the choice is already done by <c>TListBox</c>: it skips disabled items with both mouse and
    ///   keyboard. Here the value is only passed on.
    ///   Warning: disabling the currently chosen item leaves the selection as it is, because a saved setting must not
    ///   change silently. The caller informs that it cannot be used.
    /// </remarks>
    property ItemEnabled[AIndex: Integer]: Boolean read GetItemEnabled write SetItemEnabled;
    /// <summary>Display name of the selected item. An empty string if there is no selection.</summary>
    property SelectedName: string read GetSelectedName;
    /// <summary>Stored value of the selected item. An empty string if there is no selection. Assigning chooses the item
/// with that value.</summary>
    /// <remarks>
    ///   Assigning a value that does not exist clears the selection and the field text (the same as
    ///   <c>ItemIndex := -1</c>; text typed directly into a <c>cbsDropDown</c> is erased too). To keep the previous
    ///   selection use <see cref="SelectByValue"/>. The search rules are the same as that.
    ///   <c>OnChange</c> does not occur.
    /// </remarks>
    property SelectedValue: string read GetSelectedValue write SetSelectedValue;

    /// <summary>
    ///   IAccessibleControl: reports the role as combo box (the base is urEdit). ExpandCollapse is inherited from
    ///   TDropdownEdit.
    /// </summary>
    /// <remarks>
    ///   The Selection pattern is deliberately not advertised. When the drop-down opens, the list is handled by the
    ///   popup window's TListBox (its own HWND + its own SelectionProvider), so implementing it again here would
    ///   expose the same items twice and split the selection state. The standard UIA interaction
    ///   (Expand → Select on the list item) holds as it is.
    /// </remarks>
    function  UIARole: TUIARole; override;

    /// <summary>
    ///   With <c>cbsDropDownList</c>, chooses the item with the same name (ignoring case). If there is none, nothing
    ///   changes: text not in the list does not go into the field.
    /// </summary>
    procedure UIASetValue(const AValue: string); override;

    /// <summary>Values that can be chosen: gives <see cref="Items"/> as they are.</summary>
    /// <remarks>
    ///   Warning: as the <c>UIARole</c> comment above says, items are not exposed through UIA. So the choices of a
    ///   tool schema can be obtained only this way; without it a model invents items.
    /// </remarks>
    function  AgentOptions: TArray<string>; override;

    /// <summary>Opens the drop-down list.</summary>
    procedure ShowDropdown; override;
    /// <summary>List width at which the longest item is not cut: text, icon, left and right margins and vertical
/// scroll bar.</summary>
    /// <remarks>Warning: a list using several columns (<c>DropDownColumns</c>) has column widths decided by the app,
    ///   so it returns 0.</remarks>
    function DropdownContentWidth: Integer; override;

    /// <summary>
    ///   Closes the drop-down.
    ///   Sets the callback to nil first so that a closure does not refer to a freed Self during destruction.
    /// </summary>
    procedure CloseDropdown; override;
    function LeaveByKey: Boolean; override;
    /// <summary>Reverts to the text and item from before editing. See <see cref="TControl.UndoEdit"/>.</summary>
    function UndoEdit: Boolean; override;
    /// <summary>If the list is open, finishes it like Enter (button pressed with Alt+letter). See
/// <see cref="TControl.FinishEdit"/>.</summary>
    function FinishEdit: Boolean; override;
    procedure InsertText(const AStr: string); override;

    /// <summary>
    ///   Automatic list filtering while typing
    /// </summary>
  published
    { Items (TStringList) needs a setter to be streamed: so that the list can be entered in the designer. }
    /// <summary>Item list. Holding app objects with <c>AddObject</c> is safe. Assigning copies rows and objects.
/// </summary>
    /// <remarks>
    ///   It is <c>TStrings</c> as in Delphi: <c>Combo.Items := Screen.Fonts</c> works. The actual object is
    ///   <see cref="TComboStrings"/>. Sorting is turned on with the combo's <see cref="Sorted"/>, not on the list.
    /// </remarks>
    property Items: TStrings read GetItems write SetItems stored IsItemsStored;
    /// <summary>Whether to keep the items in text order (default <c>False</c>). When turned on, existing items are
/// sorted and items added later go to their place.</summary>
    /// <remarks>
    ///   A chosen item stays chosen even if its place changes. Case is ignored.
    ///   Warning: <c>Items.Insert</c> and <c>Items[I] := …</c> keep the given place (the same as Delphi).
    /// </remarks>
    property Sorted: Boolean read GetSorted write SetSorted default False;
    /// <summary>Index of the selected item. -1 if a value not in the list is in.</summary>
    /// <remarks>
    ///   Assigning makes the item's name the Text. -1 empties the Text.
    ///   Warning: it must be declared after <c>Items</c>. A <c>.dfm</c> writes in published declaration order and
    ///   reads in that order, so placed before, the index goes in before the list is filled and silently returns to
    ///   -1.
    ///   Warning: it must be <c>published</c>: if <c>public</c>, not only is the value chosen in the designer not
    ///   saved, but writing it in the <c>.dfm</c> by hand dies the moment the form is shown with
    ///   <c>EReadError: Property ItemIndex does not exist</c>.
    /// </remarks>
    property ItemIndex: Integer read GetItemIndex write SetItemIndex stored IsItemIndexStored default -1;
    /// <summary>Input mode. Unlike Delphi: the default is <c>cbsDropDownList</c> (choose from the list only).</summary>
    /// <remarks>
    ///   With <c>cbsDropDownList</c>, typing, pasting and deleting are blocked, the caret disappears, and clicking
    ///   anywhere on the control opens the list. Up/down keys move between items.
    ///   Use it for fields with no reason to accept values not in the list (status, category and so on).
    /// </remarks>
    property Style: TComboStyle read FStyle write SetStyle default cbsDropDownList;
    /// <summary>Image list holding the item icons.</summary>
    /// <remarks><c>AImageIndex</c> of <see cref="AddItem"/> points into this list.</remarks>
    property Images: TImageList read GetImages write SetImages;
    /// <summary>Filters the list as you type. Meaningless with <c>cbsDropDownList</c>, which has no typing.</summary>
    property AutoFilter: Boolean read FAutoFilter write FAutoFilter default True;
    /// <summary>
    ///   Delphi name: the same value as <see cref="AutoFilter"/>: finds items by the typed characters. Unlike Delphi
    ///   it does not fill the rest of the characters into the field but only leaves the matching items in the list.
    ///   If False, what is typed stays as it is.
    /// </summary>
    property AutoComplete: Boolean read FAutoFilter write FAutoFilter stored False;
    /// <summary>Finds items by stored value (code) too. False by default.</summary>
    /// <remarks>
    ///   Typing 101 leaves items whose stored value starts with 101 in the list, and leaving after typing all of 101
    ///   chooses that item. Do not turn it on in a combo whose stored values are internal numbers people do not know.
    /// </remarks>
    property FindByValue: Boolean read FFindByValue write FFindByValue default False;
    /// <summary>
    ///   Draws the drop-down split into several columns: write one column width (96 DPI logical px) per line. Left
    ///   empty (default), it is drawn as one column.
    /// </summary>
    /// <remarks>
    ///   The item name is cut by <see cref="ColumnSeparator"/> into the columns. The last piece without a written
    ///   width takes all the remaining space.
    ///   <para>Warning: if <see cref="OnDrawItem"/> is set, it wins: we do not overwrite what was taken for direct
    ///   drawing.</para>
    ///   <example>
    ///   <code>
    ///   Combo.DropDownColumns.Add('60');    // code column 60px
    ///   Combo.DropDownColumns.Add('');      // name column: all the remaining space
    ///   Combo.Items.Add('U1'#9'John Kim');
    ///   </code>
    ///   </example>
    /// </remarks>
    property DropDownColumns: TStringList read FDropDownColumns write SetDropDownColumns;
    /// <summary>Character that cuts item names into multiple columns. Tab (<c>#9</c>) by default.</summary>
    property ColumnSeparator: Char read FColumnSeparator write FColumnSeparator default #9;
    /// <summary>
    ///   Maximum number of items shown in the drop-down
    /// </summary>
    property DropDownCount: Integer read FDropDownCount write FDropDownCount default 8;
    /// <summary>
    ///   Height of one drop-down list row (96 DPI logical px). 0 (default) is the list's default height.
    /// </summary>
    property DropDownItemHeight: Integer read FDropDownItemHeight write SetDropDownItemHeight default 0;
    /// <summary>
    ///   Shows items as pictures, not text (color samples, line shapes and so on).
    /// </summary>
    /// <remarks>
    ///   When on, the default text of the closed field is not drawn and <see cref="OnDrawItem"/> (or a descendant's
    ///   <c>DrawComboItem</c>) fills that place. The drop-down list gets the same handler regardless of this value,
    ///   so as not to create a state where the list is pictures and the field text.
    /// </remarks>
    property OwnerDraw: Boolean read FOwnerDraw write SetOwnerDraw default False;
    /// <summary>
    ///   The place to fill <c>AItems</c> (= <see cref="Items"/>). Occurs just before the list opens, after
    ///   <see cref="OnDropDown"/>, and every time the list is filtered again by typing while open.
    /// </summary>
    /// <remarks>
    ///   If only the opening matters, use <see cref="OnDropDown"/> as in Delphi. Warning: up to 0.4 this event was
    ///   named <c>OnDropDown</c>.
    /// </remarks>
    property OnFillItems: TComboDropDownEvent read FOnFillItems write FOnFillItems;
    /// <summary>
    ///   When the user chose an item: list, arrows, wheel, character keys. Occurs after <see cref="OnChange"/>. It
    ///   does not occur for <see cref="ItemIndex"/> changed by code or for text typed directly.
    /// </summary>
    property OnSelect;
    property OnClick;
  end;

  /// <summary>A drop-down list: <c>Items</c>, <c>ItemIndex</c>, <c>Text</c>. Unlike Delphi: it only picks from the list unless <c>Style = cbsDropDown</c>.</summary>
  [ComponentPlatforms(pfidWindows)]
  TComboBox = class(TCustomComboBox)
  published
    property OnPaintItem;
    property OnDrawItem;
    property OnMeasureItem;
  end;

/// <summary>Turns a lambda into a <see cref="TComboDropDownEvent"/> (<c>OnFillItems</c>).</summary>
/// <param name="AOwner">Owner of the adapter holding the lambda, usually the combo itself. The lambda is released
///   when the owner is freed.</param>
/// <param name="AProc">Lambda to call.</param>
/// <returns>Method pointer to assign to the event property.</returns>
function MapEvent(AOwner: TComponent; const AProc: TComboDropDownProc): TComboDropDownEvent; overload;

implementation

{$REGION 'uses'}
uses
  System.Hangul,
  System.Math,
  System.TypInfo,
  Vcl.InputStyle,
  Vcl.OwnerDraw,
  Vcl.Style,
  Vcl.ControlEvents;   { MapEventCheckOwner }
{$ENDREGION}

const
  { 이름으로 읽을 때(JSON, SetProperty)도 델파이 이름을 알아듣도록 등록한다 }
  ComboStyleAliases: array[0..3] of TEnumAlias = (
    (Name: 'csDropDown'; Value: Ord(csDropDown)),
    (Name: 'csDropDownList'; Value: Ord(csDropDownList)),
    (Name: 'csOwnerDrawFixed'; Value: Ord(csOwnerDrawFixed)),
    (Name: 'csOwnerDrawVariable'; Value: Ord(csOwnerDrawVariable))
  );

  CB_ICON_SIZE = 16;   { 항목 아이콘 한 변(96DPI 논리값) — 목록의 것과 같은 크기 }
  CB_ICON_GAP  = 4;    { 아이콘과 글자 사이(96DPI 논리값) }
  { CB_SETITEMHEIGHT(-1): 칸의 높이는 글자 자리만이고 테두리와 여백은 Win32 가 더한다(위아래 셋씩) }
  FIELD_FRAME  = 6;

type
  { 람다 하나를 쥐고 TComboDropDownEvent 로 내놓는 어댑터 — Vcl.ControlEvents.MapEvent 와 같은 짜임(주인과 함께 해제). }
  TComboDropDownAdapter = class(TComponent)
  public
    Proc: TComboDropDownProc;
    procedure Invoke(Sender: TObject; AItems: TStrings);
  end;

  { one line of a combo box as TObjectJson.Apply reads it: the keys are those of a list box's TListItem }
  TComboLine = class(TCollectionItem)
  private
    FCaption: string;
    FEnabled: Boolean;
    FHasValue: Boolean;
    FIconName: string;
    FImageIndex: Integer;
    FValue: string;
    procedure SetValue(const AValue: string);
  public
    constructor Create(ACollection: TCollection); override;
    { the JSON had the key: without it the caption is the value }
    property HasValue: Boolean read FHasValue;
  published
    property Caption: string read FCaption write FCaption;
    property Value: string read FValue write SetValue;
    property IconName: string read FIconName write FIconName;
    property ImageIndex: Integer read FImageIndex write FImageIndex default -1;
    property Enabled: Boolean read FEnabled write FEnabled default True;
  end;

constructor TComboLine.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FEnabled := True;
  FImageIndex := -1;
end;

procedure TComboLine.SetValue(const AValue: string);
begin
  FValue := AValue;
  FHasValue := True;
end;

procedure TComboDropDownAdapter.Invoke(Sender: TObject; AItems: TStrings);
begin
  // 주의: 지역 변수로 붙잡고 부른다 — 람다가 주인을 해제해도 도는 클로저는 산다.
  var LProc := Proc;
  LProc(Sender, AItems);
end;

function MapEvent(AOwner: TComponent; const AProc: TComboDropDownProc): TComboDropDownEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    MapEventCheckOwner(AOwner);
    var LAdapter := TComboDropDownAdapter.Create(AOwner);
    LAdapter.Proc := AProc;
    Result := LAdapter.Invoke;
  end;
end;

{$REGION 'TComboItemData'}
{$REGION 'TComboStrings'}
constructor TComboStrings.Create;
begin
  inherited Create;

  FPicked := -1;
  FOwnData := TDictionary<NativeUInt, Boolean>.Create;
end;

destructor TComboStrings.Destroy;
begin
  Clear;
  FOwnData.Free;

  inherited;
end;

function TComboStrings.Add(const AName: string): Integer;
begin
  Result := AddObject(AName, nil);
end;

function TComboStrings.AddObject(const AName: string; AObject: TObject): Integer;
begin
  if not FPlaceSorted then
    Exit(inherited AddObject(AName, AObject));

  { 같은 글자 뒤에 — 넣은 순서가 남는다 }
  Result := 0;
  var After := Count;
  while Result < After do
  begin
    var Middle := (Result + After) div 2;
    if DoCompareText(Strings[Middle], AName) <= 0 then
      Result := Middle + 1
    else
      After := Middle;
  end;
  InsertItem(Result, AName, AObject);
end;

function TComboStrings.AddOwnData(const AName: string; AData: TComboItemData): Integer;
begin
  Result := AddObject(AName, AData);

  if Assigned(AData) then
  begin
    FOwnData.AddOrSetValue(NativeUInt(AData), True);
  end;
end;

function TComboStrings.QueryInterface(constref AIid: TGUID; out AObject): HResult;
begin
  Result := if GetInterface(AIid, AObject) then S_OK else E_NOINTERFACE;
end;

function TComboStrings._AddRef: Integer;
begin
  Result := -1;
end;

function TComboStrings._Release: Integer;
begin
  Result := -1;
end;

function TComboStrings.SaveJsonLines(ALines: TJsonArray): Boolean;
begin
  Result := False;
  for var I := 0 to Count - 1 do
    if IsOwnData(Objects[I]) then
    begin
      var Data := TComboItemData(Objects[I]);
      if (Data.Value <> Strings[I]) or (Data.IconName <> '') or (Data.ImageIndex >= 0) or not Data.Enabled then
        Result := True;
    end;
  if not Result then
    Exit;

  for var I := 0 to Count - 1 do
  begin
    var Line := ALines.AddObject;
    Line.S['Caption'] := Strings[I];
    if not IsOwnData(Objects[I]) then
      Continue;
    var Data := TComboItemData(Objects[I]);
    Line.S['Value'] := Data.Value;
    if Data.IconName <> '' then
      Line.S['IconName'] := Data.IconName;
    if Data.ImageIndex >= 0 then
      Line.I['ImageIndex'] := Data.ImageIndex;
    if not Data.Enabled then
      Line.B['Enabled'] := False;
  end;
end;

function TComboStrings.CreateJsonLines: TCollection;
begin
  Result := TCollection.Create(TComboLine);
end;

procedure TComboStrings.AssignJsonLines(ALines: TCollection);
begin
  BeginUpdate;
  try
    Clear;
    for var I := 0 to ALines.Count - 1 do
    begin
      var Line := TComboLine(ALines.Items[I]);
      var Data := TComboItemData.Create(if Line.HasValue then Line.Value else Line.Caption, Line.ImageIndex, Line.IconName);
      Data.Enabled := Line.Enabled;
      AddOwnData(Line.Caption, Data);
    end;
  finally
    EndUpdate;
  end;
end;

function TComboStrings.IsOwnData(AObject: TObject): Boolean;
begin
  { 주의: is 를 쓰지 않는다 — Objects[] 에는 객체가 아닌 값(열거형 서수·TColor)이 실려 올 수
    있고, is 는 그것을 역참조해 죽는다. 포인터 값 조회는 무엇이 들어와도 안전하다. }
  Result := Assigned(AObject) and Assigned(FOwnData) and FOwnData.ContainsKey(NativeUInt(AObject));
end;

procedure TComboStrings.FreeOwnData(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= Count) then
  begin
    Exit;
  end;

  { 주의: 우리가 만든 부가 정보만 해제한다 — 앱이 넣은 객체는 앱 것이다. }
  var LObj := Objects[AIndex];
  if IsOwnData(LObj) then
  begin
    Objects[AIndex] := nil;
    FOwnData.Remove(NativeUInt(LObj));
    LObj.Free;
  end;
end;

procedure TComboStrings.Clear;
begin
  for var I := Count - 1 downto 0 do
  begin
    FreeOwnData(I);
  end;

  inherited;
end;

procedure TComboStrings.Delete(AIndex: Integer);
begin
  var Picked := (AIndex >= 0) and (AIndex = FPicked) and (AIndex < Count);
  var Text := if Picked then Strings[AIndex] else '';
  FreeOwnData(AIndex);

  inherited;

  if Picked then
  begin
    FPicked := -1;
    if Assigned(FOnPickedDeleted) then
      FOnPickedDeleted(Text);
  end
  else
  if FPicked > AIndex then
    Dec(FPicked);
end;

procedure TComboStrings.InsertItem(AIndex: Integer; const AName: string; AObject: TObject);
begin
  inherited InsertItem(AIndex, AName, AObject);
  if FPicked >= AIndex then
    Inc(FPicked);
end;

procedure TComboStrings.Exchange(AFirst, ASecond: Integer);
begin
  inherited Exchange(AFirst, ASecond);
  if FPicked = AFirst then
    FPicked := ASecond
  else
  if FPicked = ASecond then
    FPicked := AFirst;
end;

{ 주의: 조상은 Delete 하고 InsertObject 한다 — Delete 가 부가 정보를 해제하므로 해제한 객체를 다시 넣게 된다 }
procedure TComboStrings.Move(AFrom, ATo: Integer);
begin
  if AFrom = ATo then
    Exit;

  var Name := Strings[AFrom];
  var Data := Objects[AFrom];
  CheckIndex(ATo);

  var Picked := FPicked;
  BeginUpdate;
  try
    inherited Delete(AFrom);
    inherited InsertItem(ATo, Name, Data);
  finally
    EndUpdate;
  end;
  if Picked = AFrom then
    FPicked := ATo
  else
  begin
    if Picked > AFrom then
      Dec(Picked);
    if Picked >= ATo then
      Inc(Picked);
    FPicked := Picked;
  end;
end;

{ 고른 항목을 정렬한 뒤 다시 찾는다. 글과 딸린 객체가 모두 같은 항목끼리는 어느 것이든 같다 }
procedure TComboStrings.CustomSort(ACompare: TStringListSortCompare; ASortingAlgorithm: PSortingAlgorithm);
begin
  if (FPicked < 0) or (FPicked >= Count) then
  begin
    inherited CustomSort(ACompare, ASortingAlgorithm);
    Exit;
  end;

  var Name := Strings[FPicked];
  var Data := Objects[FPicked];
  inherited CustomSort(ACompare, ASortingAlgorithm);
  FPicked := -1;
  for var I := 0 to Count - 1 do
    if (Pointer(Objects[I]) = Pointer(Data)) and (Strings[I] = Name) then
    begin
      FPicked := I;
      Break;
    end;
end;
{$ENDREGION}

constructor TComboItemData.Create(const AValue: string; AImageIndex: Integer;
  const AIconName: string);
begin
  inherited Create;

  Value := AValue;
  ImageIndex := AImageIndex;
  IconName := AIconName;
  Enabled := True;
end;
{$ENDREGION}

{$REGION 'TComboBox'}
constructor TCustomComboBox.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: 소유권은 목록이 스스로 가린다 — OwnsObjects 를 켜면 앱이 Objects[] 에 넣은
    객체까지 해제한다(TComboStrings 주석 참조). }
  FItems := TComboStrings.Create;
  FItems.FOnPickedDeleted := PickedDeleted;

  FImagesLink := TImageListLink.Create(Self);
  FAutoFilter := True;
  FDropDownColumns := TStringList.Create;
  FColumnSeparator := #9;
  FDropDownCount := 8;

  { 주의: 기본은 고르기 전용이다 — 이 컨트롤을 쓰는 곳이 압도적으로 그쪽이고(36곳),
    기본을 편집 가능으로 두면 그 전부가 <b>조용히</b> 자유 입력을 받게 된다. 목록에 없는
    값이 들어오면 SelectedValue 가 빈 문자열이 되므로 증상도 늦게 드러난다.
    직접 입력이 필요한 곳은 Style 을 명시한다. }
  FStyle := cbsDropDownList;

  { FListBox 생성 — DropdownControl 로 베이스에 등록. 소유권은 TComboBox 가 유지 }
  FListBox := TListBox.Create(nil);
  DropdownControl := FListBox;

  { 목록 항목 그리기를 <b>언제나</b> 우리 쪽으로 돌린다 — OwnerDraw 와 무관하다.
    핸들러가 없으면 ListDrawItem 이 AHandled 를 False 로 두고 돌아가 기본 렌더가 그대로 돈다. }
  FListBox.OnPaintItem := ListDrawItem;
end;

destructor TCustomComboBox.Destroy;
begin
  { 소멸자 진입 시 클로저가 freed Self 를 참조하지 않도록 콜백 먼저 해제 }
  if Assigned(FListBox) then
  begin
    FListBox.OnSelect := nil;
    FListBox.OnCancel := nil;
    FListBox.OnPaintItem := nil;
  end;

  { 베이스가 FDropdownControl(= FListBox) 을 참조하기 전에 먼저 nil 로 제거.
    베이스는 FDropdownControl 을 해제하지 않으므로 이중 해제 위험 없음 }
  DropdownControl := nil;

  FreeAndNil(FListBox);
  FreeAndNil(FItems);
  FreeAndNil(FDropDownColumns);
  FreeAndNil(FImagesLink);
  inherited;
end;

procedure TCustomComboBox.SetDropDownItemHeight(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;
  if AValue = FDropDownItemHeight then
    Exit;

  FDropDownItemHeight := AValue;

  { 목록의 ItemHeight 는 물리 px 이고 목록이 제 DPI 변화에 맞춰 스스로 환산한다 — 목록의 PPI 로 넣는다. }
  var LHeight := if AValue > 0 then AValue else TCustomListBox.DefaultItemHeight;
  FListBox.ItemHeight := MulDiv(LHeight, FListBox.CurrentPPI, 96);
end;

procedure TCustomComboBox.SetDropDownColumns(AValue: TStringList);
begin
  FDropDownColumns.Assign(AValue);
end;

{ DFM 스트리밍용 Items 세터 — Assign 으로 문자열 목록을 복사한다. }

function TCustomComboBox.GetItems: TStrings;
begin
  Result := FItems;
end;

procedure TCustomComboBox.SetItems(AValue: TStrings);
begin
  FItems.Assign(AValue);
end;

function TCustomComboBox.GetSorted: Boolean;
begin
  Result := FItems.FPlaceSorted;
end;

procedure TCustomComboBox.SetSorted(AValue: Boolean);
begin
  if FItems.FPlaceSorted = AValue then
    Exit;

  FItems.FPlaceSorted := AValue;
  if AValue then
    FItems.Sort;
end;

function TCustomComboBox.IsItemsStored: Boolean;
begin
  Result := True;
end;

function TCustomComboBox.IsItemIndexStored: Boolean;
begin
  Result := True;
end;

function TCustomComboBox.PicksOnly: Boolean;
begin
  Result := FStyle <> cbsDropDown;
end;

function TCustomComboBox.OwnerDrawStyle: Boolean;
begin
  Result := FStyle in [cbsOwnerDrawFixed, cbsOwnerDrawVariable];
end;

procedure TCustomComboBox.SetStyle(AValue: TComboStyle);
begin
  if FStyle = AValue then
  begin
    Exit;
  end;

  FStyle := AValue;
  { Windows 의 콤보처럼 가리키는 줄이 곧 odSelected 인 줄이다 }
  FListBox.HoverSelects := OwnerDrawStyle;

  { 캐럿·지우기 버튼이 이 값에 달려 있으므로 다시 그린다. }
  Invalidate;
end;

function TCustomComboBox.IsReadOnly: Boolean;
begin
  Result := inherited IsReadOnly or PicksOnly;
end;

function TCustomComboBox.GetImages: TImageList;
begin
  Result := FImagesLink.Images;
end;

procedure TCustomComboBox.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
  Invalidate;
end;

procedure TCustomComboBox.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;

  { 이미지 목록이 먼저 사라졌을 때 매달린 참조를 끊는 일은 링크가 안다 — 여기서
    직접 비교하면 링크의 규칙(다중 참조·설계시)과 갈라진다. }
  if Assigned(FImagesLink) then
  begin
    FImagesLink.HandleNotification(AComponent, Operation);
  end;
end;

function TCustomComboBox.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TCustomComboBox.GetItem(AIndex: Integer): TComboItemInfo;
begin
  Result.Name := '';
  Result.Value := '';
  Result.ImageIndex := -1;
  Result.IconName := '';

  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  Result.Name := FItems[AIndex];

  { 주의: 부가 정보가 없을 수 있다 — .dfm 으로 들어온 항목이나 앱이 Items.Add 로 직접 넣은
    항목은 문자열뿐이다. 그때는 값이 곧 이름이다(별도 값을 준 적이 없으므로). }
  if FItems.IsOwnData(FItems.Objects[AIndex]) then
  begin
    var LData := TComboItemData(FItems.Objects[AIndex]);
    Result.Value := LData.Value;
    Result.ImageIndex := LData.ImageIndex;
    Result.IconName := LData.IconName;
  end
  else
  begin
    Result.Value := Result.Name;
  end;
end;

function TCustomComboBox.GetItemEnabled(AIndex: Integer): Boolean;
begin
  { 주의: <b>모르면 「고를 수 있다」</b> — <c>.dfm</c> 이나 <c>Items.Add</c> 로 들어온 항목은
    부가 정보가 없다. 그것을 「못 고른다」로 보면 <b>기존 목록이 통째로 잠긴다</b>. }
  Result := True;

  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  if FItems.IsOwnData(FItems.Objects[AIndex]) then
  begin
    Result := TComboItemData(FItems.Objects[AIndex]).Enabled;
  end;
end;

procedure TCustomComboBox.SetItemEnabled(AIndex: Integer; AValue: Boolean);
begin
  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  { 주의: 부가 정보가 없는 항목(문자열만)은 켜고 끌 자리가 없다. 조용히 지나간다 —
    여기서 예외를 내면 <c>.dfm</c> 으로 채운 콤보에 이 값을 쓰는 순간 죽는다. }
  if not FItems.IsOwnData(FItems.Objects[AIndex]) then
  begin
    Exit;
  end;

  var LData := TComboItemData(FItems.Objects[AIndex]);
  if LData.Enabled = AValue then
  begin
    Exit;
  end;

  LData.Enabled := AValue;

  { 목록은 열 때마다 다시 채우므로(<c>ShowDropdown</c>) 여기서 손댈 것이 없다. }
end;

function TCustomComboBox.AddItem(const AName, AValue: string): Integer;
begin
  Result := AddItem(AName, AValue, -1);
end;

function TCustomComboBox.AddItem(const AName, AValue: string; AImageIndex: Integer): Integer;
begin
  Result := FItems.AddOwnData(AName, TComboItemData.Create(AValue, AImageIndex));
end;

function TCustomComboBox.AddItem(const AName, AValue, AIconName: string): Integer;
begin
  Result := FItems.AddOwnData(AName, TComboItemData.Create(AValue, -1, AIconName));
end;

function TCustomComboBox.GetItemIndex: Integer;
begin
  Result := CurrentItemIndex;
end;

procedure TCustomComboBox.SetItemIndex(AValue: Integer);
begin
  if (AValue < 0) or (AValue >= FItems.Count) then
  begin
    FItems.FPicked := -1;
    Text := '';
    ShowPickedLine;

    Exit;
  end;

  FItems.FPicked := AValue;
  Text := FItems[AValue];
  ShowPickedLine;
end;

procedure TCustomComboBox.ShowPickedLine;
begin
  if not ListOpen or FFillingList then
  begin
    Exit;
  end;

  var LCurrent := CurrentItemIndex;
  var LShown := -1;
  for var LLine := 0 to High(FDropSource) do
  begin
    if (FDropSource[LLine] = LCurrent) and (LLine < FListBox.Items.Count) then
    begin
      LShown := LLine;
      Break;
    end;
  end;

  FListBox.SelectedIndex := LShown;
end;

{ ---- Win32 콤보의 메시지 ---- }

procedure TCustomComboBox.DefaultHandler(var AMessage);
begin
  if HandleComboMessage(Self, TMessage(AMessage)) then
    Exit;

  inherited DefaultHandler(AMessage);
  RefuseComboMessage(TMessage(AMessage));
end;

function TCustomComboBox.MessageItemCount: Integer;
begin
  Result := FItems.Count;
end;

function TCustomComboBox.MessageItemText(AIndex: Integer): string;
begin
  Result := FItems[AIndex];
end;

function TCustomComboBox.MessageItemsOwned: Boolean;
begin
  Result := True;
end;

function TCustomComboBox.AddMessageItem(const AText: string): Integer;
begin
  var LPicked := CurrentItemIndex;
  Result := FItems.Add(AText);
  { 정렬한 콤보는 고른 항목 앞에도 넣는다. 이름이 같은 항목이 둘이면 번호만이 답이다 }
  if (LPicked >= Result) and (LPicked >= 0) then
    FItems.FPicked := LPicked + 1;
end;

{ 고른 항목을 지우면 고른 것이 없다(CB_DELETESTRING) — 글이 남으면 없는 항목이 골라진 것처럼 보인다. 그 뒤에 다른 글을
  쳤으면 그 글은 사용자의 것이다 }
procedure TCustomComboBox.PickedDeleted(const AText: string);
begin
  if Text = AText then
    ItemIndex := -1;
end;

procedure TCustomComboBox.InsertMessageItem(AIndex: Integer; const AText: string);
begin
  var LPicked := CurrentItemIndex;
  FItems.Insert(AIndex, AText);
  if LPicked >= AIndex then
    FItems.FPicked := LPicked + 1;
end;

procedure TCustomComboBox.DeleteMessageItem(AIndex: Integer);
begin
  var LPicked := CurrentItemIndex;
  FItems.Delete(AIndex);
  if LPicked = AIndex then
    ItemIndex := -1
  else
  if LPicked > AIndex then
    FItems.FPicked := LPicked - 1;
end;

procedure TCustomComboBox.ClearMessageItems;
begin
  ClearItems;
end;

function TCustomComboBox.GetMessageItemData(AIndex: Integer): NativeInt;
begin
  var LObject := FItems.Objects[AIndex];
  Result := if FItems.IsOwnData(LObject) then TComboItemData(LObject).AppData else NativeInt(Pointer(LObject));
end;

procedure TCustomComboBox.SetMessageItemData(AIndex: Integer; AValue: NativeInt);
begin
  var LObject := FItems.Objects[AIndex];
  if FItems.IsOwnData(LObject) then
    TComboItemData(LObject).AppData := AValue
  else
    FItems.Objects[AIndex] := TObject(Pointer(AValue));
end;

function TCustomComboBox.GetMessageItemIndex: Integer;
begin
  Result := CurrentItemIndex;
end;

procedure TCustomComboBox.SetMessageItemIndex(AValue: Integer);
begin
  ItemIndex := AValue;
end;

function TCustomComboBox.HasEditField: Boolean;
begin
  Result := not PicksOnly;
end;

function TCustomComboBox.GetFieldHeight: Integer;
begin
  Result := Max(0, Height - FIELD_FRAME);
end;

procedure TCustomComboBox.SetFieldHeight(AValue: Integer);
begin
  Height := AValue + FIELD_FRAME;
end;

function TCustomComboBox.GetLineHeight(AIndex: Integer): Integer;
begin
  var LLogical := if FDropDownItemHeight > 0 then FDropDownItemHeight else TCustomListBox.DefaultItemHeight;
  if LinesVary and (AIndex >= 0) and (AIndex < FItems.Count) then
    MeasureItem(AIndex, LLogical);
  Result := MulDiv(LLogical, CurrentPPI, 96);
end;

procedure TCustomComboBox.SetLineHeight(AValue: Integer);
begin
  DropDownItemHeight := Max(1, MulDiv(AValue, 96, CurrentPPI));
end;

function TCustomComboBox.LinesVary: Boolean;
begin
  Result := FStyle = cbsOwnerDrawVariable;
end;

function TCustomComboBox.GetListWidth: Integer;
begin
  Result := if DropdownWidth > 0 then DropdownWidth else Width;
end;

procedure TCustomComboBox.SetListWidth(AValue: Integer);
begin
  { 콤보보다 좁은 목록은 없다 — 0(자동)이면 콤보의 폭부터다 }
  DropdownWidth := if AValue > Width then AValue else 0;
end;

function TCustomComboBox.DroppedRect: TRect;
begin
  var LPlace := ClientToScreen(Point(0, 0));
  var LHeight := Height + MulDiv(4, CurrentPPI, 96);
  for var I := 0 to Min(FItems.Count, FDropDownCount) - 1 do
    Inc(LHeight, GetLineHeight(I));
  Result := Rect(LPlace.X, LPlace.Y, LPlace.X + GetListWidth, LPlace.Y + LHeight);
end;

function TCustomComboBox.IsDropped: Boolean;
begin
  Result := IsDropdownOpen or IsDropdownOpening;
end;

procedure TCustomComboBox.DropList(AOpen: Boolean);
begin
  DroppedDown := AOpen;
end;

function TCustomComboBox.GetLinesShown: Integer;
begin
  Result := FDropDownCount;
end;

procedure TCustomComboBox.SetLinesShown(AValue: Integer);
begin
  FDropDownCount := AValue;
end;

function TCustomComboBox.GetSelectedName: string;
begin
  Result := Item[CurrentItemIndex].Name;
end;

function TCustomComboBox.GetSelectedValue: string;
begin
  Result := Item[CurrentItemIndex].Value;
end;

procedure TCustomComboBox.SetSelectedValue(const AValue: string);
begin
  { of items with the same value, the chosen one stays }
  if (CurrentItemIndex >= 0) and (GetSelectedValue = AValue) then
    Exit;

  if not SelectByValue(AValue) then
    ItemIndex := -1;
end;

procedure TCustomComboBox.ClearItems;
begin
  FItems.Clear;
  FItems.FPicked := -1;
  Text := '';
end;

function TCustomComboBox.SelectByValue(const AValue: string): Boolean;
begin
  var LIndex := FindItemValue(FItems.Count, AValue,
    function(AIndex: Integer; out AItemValue: string): Boolean
    begin
      AItemValue := Item[AIndex].Value;
      Result := True;
    end);

  Result := LIndex >= 0;
  if Result then
    ItemIndex := LIndex;
end;

function TCustomComboBox.IndexOfNullValue: Integer;
begin
  Result := FindItemValue(FItems.Count, '',
    function(AIndex: Integer; out AItemValue: string): Boolean
    begin
      Result := FItems.IsOwnData(FItems.Objects[AIndex]);
      if Result then
        AItemValue := TComboItemData(FItems.Objects[AIndex]).Value;
    end);
end;

procedure TCustomComboBox.LoadFromJson(const AJson, ANameKey, AValueKey, AIconKey: string);
begin
  ReplaceItems(ParseListItems(AJson, ANameKey, AValueKey, AIconKey));
end;

procedure TCustomComboBox.LoadFromJson(AItems: TJsonArray; const ANameKey, AValueKey, AIconKey: string);
begin
  ReplaceItems(ParseListItems(AItems, ANameKey, AValueKey, AIconKey));
end;

procedure TCustomComboBox.ReplaceItems(const AItems: TJsonListItems);
begin
  var OldIndex := CurrentItemIndex;
  var Old := Item[OldIndex];
  var KeepsText := (OldIndex < 0) or KeepsTextOnReload(OldIndex);

  FItems.FPicked := -1;
  FItems.BeginUpdate;
  try
    FItems.Clear;
    for var I := 0 to High(AItems) do
      AddItem(AItems[I].Caption, AItems[I].Value, AItems[I].IconName);
  finally
    FItems.EndUpdate;
  end;

  if OldIndex >= 0 then
  begin
    { looked for in the list itself: Sorted may have put the items elsewhere }
    var Reloaded := autofree TReloadedItems.Create;
    for var I := 0 to FItems.Count - 1 do
      Reloaded.Add(FItems[I], Item[I].Value);
    var Found := Reloaded.Find(Old.Name, Old.Value);

    if KeepsText then
    begin
      { of items with the same text, the one chosen before }
      if (Found >= 0) and (FItems[Found] = Text) then
        FItems.FPicked := Found;
    end
    else if Found >= 0 then
    begin
      FItems.FPicked := Found;
      if Text <> FItems[Found] then
        Text := FItems[Found];
    end
    else
      ItemIndex := -1;
  end;

  ItemsReloaded;
  Invalidate;

  { an open list shows the new items; while OnFillItems runs it is about to be filled anyway. The event is not raised:
    one that asks a server and loads the answer would ask again for ever }
  if ListOpen and not FFillingList then
  begin
    FFillingList := True;
    try
      if not PopulateList then
        CloseDropdown;
    finally
      FFillingList := False;
    end;
  end;
end;

function TCustomComboBox.KeepsTextOnReload(AItemIndex: Integer): Boolean;
begin
  Result := (FStyle = cbsDropDown) and (FItems.FPicked <> AItemIndex);
end;

procedure TCustomComboBox.ItemsReloaded;
begin
end;

function TCustomComboBox.FindItem(const AText: string; AStart: Integer): Integer;
begin
  Result := FindItemText(FItems.Count, AStart, AText, False,
    function(AIndex: Integer): string
    begin
      Result := FItems[AIndex];
    end);
end;

function TCustomComboBox.FindExact(const AText: string; AStart: Integer): Integer;
begin
  Result := FindItemText(FItems.Count, AStart, AText, True,
    function(AIndex: Integer): string
    begin
      Result := FItems[AIndex];
    end);
end;

function TCustomComboBox.SelectString(const AText: string): Boolean;
begin
  var LIndex := FindItem(AText);
  Result := LIndex >= 0;
  if Result then
  begin
    ItemIndex := LIndex;
  end;
end;

procedure TCustomComboBox.DeleteSelected;
begin
  var LIndex := ItemIndex;
  if LIndex >= 0 then
  begin
    FItems.Delete(LIndex);
    ItemIndex := -1;
  end;
end;

function TCustomComboBox.CurrentItemIndex: Integer;
begin
  // 고른 번호가 아직 맞으면(그 항목의 글자가 지금 글자와 같으면) 그것이 답이다 — 이름이 같은 항목을 가른다.
  if (FItems.FPicked >= 0) and (FItems.FPicked < FItems.Count) and (FItems[FItems.FPicked] = Text) then
  begin
    Exit(FItems.FPicked);
  end;

  Result := FItems.IndexOf(Text);
end;

procedure TCustomComboBox.StepItem(ADelta: Integer);
begin
  if FItems.Count = 0 then
  begin
    Exit;
  end;

  { 주의: 목록에 없는 값이면(-1) 첫 항목부터 시작한다 — 아래 키를 눌렀는데 아무 일도
    일어나지 않는 상태를 만들지 않는다. }
  var LNew := CurrentItemIndex + ADelta;
  if (CurrentItemIndex < 0) and (Abs(ADelta) = 1) then
  begin
    LNew := 0;
  end;

  if (LNew < 0) or (LNew >= FItems.Count) then
  begin
    Exit;
  end;

  var LOld := Text;
  BeginUserChange;
  try
    FItems.FPicked := LNew;
    Text := FItems[LNew];
  finally
    EndUserChange;
  end;
  SelectAll;

  { 주의: 키보드(위/아래)·휠로 옮긴 것도 <b>값이 바뀐 것</b>이다 — 목록에서 고른 경로
    (ListSelect)와 같은 규칙으로 앱의 OnChange 를 낸다.
    콤보의 SetText 는 통지하지 않으므로(타이핑 경로만 DoChange 를 거친다) 이걸 빼면
    <b>칸에 보이는 값만 바뀌고 앱은 옛 값을 그대로 쓴다</b> — 예외도 로그도 없는
    조용한 불일치라 눈으로 보고도 지나친다(LumiCamera 소스 콤보에서 실측:
    휠 한 칸에 이름은 B 카메라로 바뀌는데 A 카메라가 계속 송출됐다). }
  if LOld <> Text then
  begin
    NotifyItemPicked;
  end;

  DoConfirm;
end;

{ 주의: <b>목록 전용에서는 선택 강조를 그리지 않는다.</b> 값을 바꿀 때마다 <c>SelectAll</c> 을
  하므로 그대로 두면 <b>고른 값이 늘 파랗게</b> 보인다 — 고칠 수 없는 칸에서 그것은
  「글자를 골라 놓았다」는 <b>거짓 신호</b>다. 편집 가능한 콤보는 그대로 둔다. }
function TCustomComboBox.ShowsSelectionBg: Boolean;
begin
  Result := not PicksOnly;
end;

function TCustomComboBox.SelectionFillsField: Boolean;
begin
  { 주의: <b>칸 전체를 칠하지 않는다</b>. 윈도우 목록 콤보처럼 「이 칸이 지금 대상이다」를
    <b>반전</b>으로 보이면 <b>너무 무겁다</b> — 포커스를 옮겼을 뿐인데 칸이 통째로 물들어 <b>고른 값보다
    칠이 먼저</b> 눈에 들어온다. 이 컨트롤은 이미 <b>테두리 강조</b>로 포커스를 알린다.

    주의: <b>베이스의 기능은 그대로 있다</b>(<c>TCustomEdit.SelectionFillsField</c>) — 켜면
      세로·오른쪽 끝·둥근 모서리까지 제대로 칠해진다. 다른 컨트롤이 필요해지면
      <c>True</c> 하나로 얻는다.
    주의: <b>「윈도우가 그렇게 한다」를 근거로 켜지 말 것.</b> 이 컨트롤의 색·둥근
      모서리·아이콘과 함께 놓으면 인상이 다르다 — <b>눈으로 보고</b> 정할 일이다. }
  Result := False;
end;

function TCustomComboBox.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;
  AMousePos: TPoint): Boolean;
begin
  { 목록이 열려 있으면 목록이 굴러야 한다 — 뒤에 있는 콤보가 값을 바꾸면 안 된다. }
  if IsDropdownOpen or (not Focused) or ReadOnly or (not Enabled) then
  begin
    Exit(inherited DoMouseWheel(AShift, AWheelDelta, AMousePos));
  end;

  if FItems.Count = 0 then
  begin
    Exit(inherited DoMouseWheel(AShift, AWheelDelta, AMousePos));
  end;

  { 위로 굴리면(양수) 이전 항목 — 키보드 위/아래와 같은 방향이다. }
  if AWheelDelta > 0 then
  begin
    StepItem(-1);
  end
  else
  begin
    StepItem(1);
  end;

  { True 를 돌려 부모(스크롤 상자 등)로 넘기지 않는다 — 값을 바꾸면서 화면도 함께
    구르면 어느 쪽을 의도했는지 알 수 없다. }
  Result := True;
end;

function TCustomComboBox.ListOpen: Boolean;
begin
  Result := Assigned(FListBox) and IsDropdownOpen;
end;

function TCustomComboBox.EnterIsForOpenList: Boolean;
begin
  Result := ListOpen;
end;

procedure TCustomComboBox.CMWantSpecialKey(var AMsg: TWMKey);
begin
  inherited;
  if ListOpen and ((AMsg.CharCode = VK_RETURN) or (AMsg.CharCode = VK_ESCAPE)) then
    AMsg.Result := 1;
end;

procedure TCustomComboBox.KeyDown(var Key: Word; Shift: TShiftState);

  { the line AFrom + AStep on, past the lines not to be chosen (a separator, a heading, one turned off); -1 when
    none is left that way }
  function LineFrom(AFrom, AStep: Integer): Integer;
  begin
    Result := AFrom + AStep;
    while (Result >= 0) and (Result < FListBox.Items.Count) and (FListBox.Items[Result].IsSeparator or
      FListBox.Items[Result].IsGroupHeader or not FListBox.Items[Result].Enabled) do
      Inc(Result, AStep);
    if (Result < 0) or (Result >= FListBox.Items.Count) then
      Result := -1;
  end;

begin
  { F4, Alt+Down, Alt+Up: close the open list, taking the chosen line (Windows' combo) }
  if ListOpen and ((Key = VK_F4) or ((Key in [VK_DOWN, VK_UP]) and (ssAlt in Shift))) then
  begin
    Key := 0;
    TakeListByKey;

    Exit;
  end;

  { a read-only combo takes no key that changes the value or opens the list to pick one }
  if ReadOnly and (not ListOpen) and ((Key in [VK_UP, VK_DOWN]) or ((Key = VK_F4) and not (ssAlt in Shift)) or
    ((Key = VK_SPACE) and PicksOnly)) then
  begin
    Key := 0;

    Exit;
  end;

  { the list open: the keys move its chosen line and Enter picks it (Windows' combo: the value changes on Enter,
    not on each line passed - the list's own keys pick at once), Esc closes it }
  if ListOpen and not (ssAlt in Shift) then
    case Key of
      VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT, VK_HOME, VK_END:
        begin
          var Page := Max(1, FDropDownCount - 1);
          var Line := -1;
          case Key of
            VK_UP: Line := LineFrom(FListBox.SelectedIndex, -1);
            VK_DOWN: Line := LineFrom(FListBox.SelectedIndex, 1);
            VK_PRIOR: Line := LineFrom(Max(FListBox.SelectedIndex - Page, 0) + 1, -1);
            VK_NEXT: Line := LineFrom(Min(FListBox.SelectedIndex + Page, FListBox.Items.Count - 1) - 1, 1);
            VK_HOME: Line := LineFrom(-1, 1);
            VK_END: Line := LineFrom(FListBox.Items.Count, -1);
          end;
          if Line >= 0 then
          begin
            FListBox.SelectedIndex := Line;
            FLineMoved := True;
          end;
          Key := 0;

          Exit;
        end;
      VK_RETURN:
        begin
          Key := 0;
          TakeListByKey;

          Exit;
        end;
      VK_ESCAPE:
        begin
          Key := 0;
          ListCancel(FListBox);

          Exit;
        end;
    end;

  { Alt+Down / F4 — 어느 스타일에서나 목록을 연다(윈도우 콤보의 관용). Alt+F4 는 폼을 닫는 키다. }
  if ((Key in [VK_DOWN, VK_UP]) and (ssAlt in Shift)) or ((Key = VK_F4) and not (ssAlt in Shift)) then
  begin
    Key := 0;
    ShowDropdown;

    Exit;
  end;

  { 편집 가능한 스타일도 위/아래로 항목을 옮긴다(윈도우 콤보와 같다) — 좌우·Home/End 는 칸의 캐럿 몫이다. }
  if (not PicksOnly) and (not (ssAlt in Shift)) and (Key in [VK_UP, VK_DOWN]) then
  begin
    if Key = VK_DOWN then
      StepItem(1)
    else
      StepItem(-1);

    Key := 0;

    Exit;
  end;

  if PicksOnly then
  begin
    { 타이핑이 없으므로 위/아래는 목록 이동에 쓴다(윈도우 콤보와 같다). }
    case Key of
      VK_DOWN:
        begin
          Key := 0;
          StepItem(1);

          Exit;
        end;
      VK_UP:
        begin
          Key := 0;
          StepItem(-1);

          Exit;
        end;
      VK_HOME, VK_END, VK_PRIOR, VK_NEXT:
        begin
          var LPage := Max(1, FDropDownCount - 1);
          var LFrom := Max(CurrentItemIndex, 0);
          var LTo := case Key of
            VK_HOME: 0;
            VK_END: Count - 1;
            VK_PRIOR: Max(LFrom - LPage, 0);
            else Min(LFrom + LPage, Count - 1);
          Key := 0;
          if not ReadOnly and (LTo <> CurrentItemIndex) then
          begin
            StepItem(LTo - CurrentItemIndex);
          end;

          Exit;
        end;
      VK_SPACE:
        begin
          Key := 0;
          ShowDropdown;

          Exit;
        end;
    end;
  end;

  inherited;
end;

procedure TCustomComboBox.KeyPress(var Key: Char);
begin
  { 편집 가능한 스타일은 타이핑이 곧 입력이다 — 건드리지 않는다. }
  if (not PicksOnly) or (Key < ' ') or (Count = 0) then
  begin
    inherited;

    Exit;
  end;

  TypeAhead(Key, True);

  { 우리가 소비했다 — 편집 칸으로 흘려보내지 않는다. }
  Key := #0;
end;

procedure TCustomComboBox.InsertText(const AStr: string);
begin
  { 입력기가 마친 한글 — 고르기 전용이면 글자 키와 같다 }
  if PicksOnly then
  begin
    if Focused then
    begin
      TypeAhead(AStr, True);
    end;

    Exit;
  end;

  inherited;
end;

function TCustomComboBox.ItemStartsWith(AIndex: Integer; const APrefix: string): Boolean;
begin
  var LName := Item[AIndex].Name;
  if SameText(Copy(LName, 1, Length(APrefix)), APrefix) then
  begin
    Exit(True);
  end;

  if FFindByValue and SameText(Copy(Item[AIndex].Value, 1, Length(APrefix)), APrefix) then
  begin
    Exit(True);
  end;

  { 초성 — ㅎㄱ 은 현금, 조합 중인 혀 도 현금 }
  Result := ContainsHangul(APrefix) and (Length(LName) >= Length(APrefix));
  for var I := 1 to Length(APrefix) do
  begin
    Result := Result and (HangulCharMatch(UpCase(LName[I]), UpCase(APrefix[I]), I = Length(APrefix)) <> hcmNone);
  end;
end;

procedure TCustomComboBox.TypeAhead(const ATyped: string; ADone: Boolean);
const
  { 이 시간(ms) 이 지나면 모아 둔 글자를 버린다 — 윈도우 탐색기·콤보의 관용값. }
  TYPEAHEAD_RESET_MS = 1000;
begin
  if ReadOnly or (Count = 0) or (ATyped = '') then
  begin
    Exit;
  end;

  var LNow := Winapi.Windows.GetTickCount;
  if (FTypeAhead <> '') and (LNow - FTypeAheadTick > TYPEAHEAD_RESET_MS) then
  begin
    FTypeAhead := '';
  end;

  FTypeAheadTick := LNow;

  var LPrefix := FTypeAhead + ATyped;
  var LStart := 0;

  { 주의: 같은 글자를 거듭 누르면 그 글자로 시작하는 항목을 <b>차례로 돈다</b> — 'ㅅ' 로 시작하는
    항목이 여럿일 때 첫 항목에만 머물면 나머지에 닿을 방법이 없다(윈도우 콤보와 같은 동작).
    코드로 찾는 콤보의 숫자는 돌지 않는다 — 11 은 1 이 둘이 아니라 코드 11 이다. }
  if ADone and (Length(FTypeAhead) = 1) and SameText(FTypeAhead, ATyped) and
    not (FFindByValue and CharInSet(ATyped[1], ['0'..'9'])) then
  begin
    LPrefix := ATyped;
    LStart := ItemIndex + 1;
  end;

  var LFound := -1;
  for var I := 0 to Count - 1 do
  begin
    var LIdx := (LStart + I) mod Count;
    if GetItemEnabled(LIdx) and ItemStartsWith(LIdx, LPrefix) then
    begin
      LFound := LIdx;

      Break;
    end;
  end;

  { 맞는 항목이 없으면 버퍼를 늘리지 않는다 — 오타 한 글자 때문에 이후 타이핑이 전부
    빗나가지 않게 한다. }
  if LFound < 0 then
  begin
    Exit;
  end;

  if ADone then
  begin
    FTypeAhead := LPrefix;
  end;

  { 글자 키로 옮긴 것도 값이 바뀐 것이다 — StepItem 과 같은 규칙으로 알린다(그 주의 참조).
    알리지 않으면 칸에 보이는 값만 바뀌고 앱은 옛 값을 쓴다. }
  var LOldText := Text;
  BeginUserChange;
  try
    ItemIndex := LFound;
  finally
    EndUserChange;
  end;

  if LOldText <> Text then
  begin
    NotifyItemPicked;
    DoConfirm;
  end;
end;

function TCustomComboBox.IndexOfTyped: Integer;
begin
  Result := -1;
  if not FFindByValue or PicksOnly or not Modified or (Text = '') then
  begin
    Exit;
  end;

  { 코드가 이름이기도 하거나 둘에 있으면 어느 것인지 모른다 — 친 대로 둔다 }
  for var I := 0 to Count - 1 do
  begin
    if SameText(Item[I].Name, Text) then
    begin
      Exit(-1);
    end;

    if SameText(Item[I].Value, Text) and GetItemEnabled(I) then
    begin
      if Result >= 0 then
      begin
        Exit(-1);
      end;

      Result := I;
    end;
  end;
end;

procedure TCustomComboBox.TakeTypedCode;
begin
  var LIndex := IndexOfTyped;
  if LIndex < 0 then
  begin
    Exit;
  end;

  BeginUserChange;
  try
    ItemIndex := LIndex;
  finally
    EndUserChange;
  end;

  NotifyItemPicked;
  DoConfirm;
end;

procedure TCustomComboBox.DoExit;
begin
  { OnExit 가 읽는 값에 들어 있도록 먼저 }
  if not (csDestroying in ComponentState) then
  begin
    TakeTypedCode;
  end;

  inherited;
end;

procedure TCustomComboBox.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  { 주의: 고르기 전용이면 <b>어디를 눌러도</b> 목록이 열린다 — 글자 위를 눌렀을 때 캐럿도
    안 서고 목록도 안 열리면 "죽은 칸"으로 보인다. 윈도우 콤보도 같다. }
  if (AButton = mbLeft) and PicksOnly and (not IsDropdownOpen) then
  begin
    if CanFocus and (not Focused) then
    begin
      SetFocus;
    end;

    ShowDropdown;

    Exit;
  end;

  inherited;
end;

procedure TCustomComboBox.SetMessageText(const AValue: string);
begin
  if PicksOnly then
  begin
    UIASetValue(AValue);

    Exit;
  end;

  if Text <> AValue then
  begin
    Text := AValue;
    NotifyPicked;
    Modified := False;
  end;
end;

procedure TCustomComboBox.NotifyPicked;
begin
  inherited DoChange;
end;

procedure TCustomComboBox.TextAssigned;
begin
end;

procedure TCustomComboBox.DoChange;
begin
  { 앱의 OnChange 를 먼저 살린다 — 우리 필터는 그 뒤의 부가 동작이다. }
  inherited;

  { 고르기 전용(cbsDropDownList)은 타이핑이 없으므로 필터가 성립하지 않는다. }
  if not (FAutoFilter and (FStyle = cbsDropDown) and Focused and (Text.Trim <> '')) then
  begin
    Exit;
  end;

  { 사용자 타이핑으로 여는 경우에만 필터 적용. 화살표/프로그램 오픈은 전체 목록을 유지한다 }
  FFilterOnShow := True;

  { 주의: 팝업이 이미 열려 있으면 <b>닫았다 다시 열지 않는다</b>.
    ShowDropdown 은 자체 모달 루프(TPopupControl.ShowAt → Application.HandleMessage)라
    글자마다 부르면 프레임이 중첩된다. 앞 프레임의 루프는 우리가 이 함수에서 반환해야
    비로소 풀리는데, 그 반환은 우리가 방금 연 루프가 끝나야 오므로 서로를 기다린다.
    한글 IME 조합처럼 한 글자 안에서 통지가 여러 번 오면 그대로 멈춘다
    ("맑으" 까지 입력하면 마비). 제자리 갱신이면 모달 프레임이 늘 하나뿐이다. }
  if IsDropdownOpen then
  begin
    try
      if not PopulateList then
      begin
        CloseDropdown;
      end;
    finally
      FFilterOnShow := False;
    end;

    Exit;
  end;

  { 닫혀 있을 때만 새로 연다 — 여기서만 모달 프레임이 하나 생긴다.
    ShowDropdown 도중 Self 가 파괴될 수 있으므로 finally 의 FFilterOnShow 쓰기를 가드한다. }
  var LNode: TAliveNode;
  BeginAliveGuard(LNode);
  try
    ShowDropdown;
  finally
    if EndAliveGuard(LNode) then
    begin
      FFilterOnShow := False;
    end;
  end;
end;

procedure TCustomComboBox.DoCompositionChange;
begin
  inherited;   { 앱이 지정한 OnCompositionChange 도 살린다 }

  if PicksOnly and Focused and (Composition <> '') then
  begin
    TypeAhead(Composition, False);

    Exit;
  end;

  { 조합 중에는 <b>열려 있을 때만</b> 제자리 갱신한다. 조합 도중 팝업을 새로 열면
    모달 루프가 IME 조합 위에 얹혀 조작이 막힌다(B7 과 같은 함정). }
  if FAutoFilter and Focused and IsDropdownOpen then
  begin
    FFilterOnShow := True;
    try
      if not PopulateList then
      begin
        CloseDropdown;
      end;
    finally
      FFilterOnShow := False;
    end;
  end;
end;

procedure TCustomComboBox.InitDropItem(AItem: TListItem; AIndex: Integer);
begin
  // 기본 no-op. 서브클래스가 override.
end;

procedure TCustomComboBox.DrawComboItem(AD2D: TD2DCanvas; AIndex: Integer;
  const ARect: TRect; ASelected, AHover: Boolean; var AHandled: Boolean);
begin
  { 다중 컬럼 — 항목 이름을 구분자로 잘라 컬럼 폭만큼 띄워 그린다.
    주의: 코드+명칭처럼 두 조각을 나란히 보여 주는 조회 UI 의 기본형이다. 앱이 OnDrawItem 을
    직접 달았으면 그쪽이 이긴다(아래에서 먼저 호출하지 않고, 여기서 그린 뒤 넘긴다). }
  if (FDropDownColumns.Count > 0) and not OwnerDrawStyle and not Assigned(FOnPaintItem) and
    (AIndex >= 0) and (AIndex < FItems.Count) then
  begin
    { 주의: <c>FItems</c> 는 <c>TStringList</c> 라 인덱싱하면 <b>문자열</b>이 나온다 — 이름·값·아이콘을
      묶어 보는 것은 <c>Item[]</c> 프로퍼티다. }
    var LParts := Item[AIndex].Name.Split([FColumnSeparator]);
    var LX := ARect.Left + MulDiv(CB_ICON_GAP, CurrentPPI, 96);

    { 색은 컨트롤 폰트를 따른다 — 이 유닛은 테마 토큰을 직접 읽지 않는다(목록 렌더가
      선택 배경을 이미 칠해 두므로 글자색만 있으면 된다). }
    var LColor := Font.Color;

    for var I := 0 to High(LParts) do
    begin
      if LX >= ARect.Right then
      begin
        Break;
      end;

      { 폭을 지정하지 않은 뒤쪽 조각은 남은 자리를 전부 쓴다. }
      var LRight := ARect.Right;
      if I < FDropDownColumns.Count then
      begin
        var LW := StrToIntDef(FDropDownColumns[I], 0);
        if LW > 0 then
        begin
          LRight := LX + MulDiv(LW, CurrentPPI, 96);
          if LRight > ARect.Right then
          begin
            LRight := ARect.Right;
          end;
        end;
      end;

      AD2D.DrawTextRect(Rect(LX, ARect.Top, LRight, ARect.Bottom), LParts[I],
        taLeftJustify, LColor, 1.0, 0, True);

      LX := LRight + MulDiv(CB_ICON_GAP, CurrentPPI, 96);
    end;

    AHandled := True;

    Exit;
  end;

  if Assigned(FOnPaintItem) then
  begin
    FOnPaintItem(Self, AD2D, AIndex, ARect, ASelected, AHover, AHandled);
  end;
end;

procedure TCustomComboBox.ListDrawItem(ASender: TObject; AD2D: TD2DCanvas;
  AIndex: Integer; const ARect: TRect; ASelected, AHover: Boolean;
  var AHandled: Boolean);
begin
  { 목록의 인덱스는 <b>필터가 걸린 목록</b> 기준이다. 원본 FItems 인덱스로 되돌려 넘긴다 —
    파생 클래스는 자기 값 배열을 원본 인덱스로 들고 있다. }
  var LSource := AIndex;
  if (FListBox <> nil) and (AIndex >= 0) and (AIndex < FListBox.Items.Count) then
  begin
    if AIndex < Length(FDropSource) then
    begin
      LSource := FDropSource[AIndex];
    end
    else
    begin
      var LFound := FItems.IndexOf(FListBox.Items[AIndex].Caption);
      if LFound >= 0 then
      begin
        LSource := LFound;
      end;
    end;
  end;

  DrawComboItem(AD2D, LSource, ARect, ASelected, AHover, AHandled);
  if AHandled or not OwnerDrawStyle then
  begin
    Exit;
  end;

  var LState: TOwnerDrawState := [];
  if ASelected then
  begin
    LState := [odSelected, odFocused];
  end;

  if not GetItemEnabled(LSource) then
  begin
    Include(LState, odDisabled);
  end;

  PaintOwnerItem(AD2D, LSource, ARect, LState);
  AHandled := True;
end;

procedure TCustomComboBox.PaintOwnerItem(AD2D: TD2DCanvas; AIndex: Integer; const ARect: TRect; AState: TOwnerDrawState);
begin
  var LStyle := ResolvedStyle(ssNormal);
  ApplyOwnColors(ssNormal, LStyle);
  var LVisual := ResolveInputVisual(InputStateOf(Enabled, False, False), False);
  var LLook: TOwnerItemLook;
  LLook.Font := Font;
  if not ResolveStyleColor(LStyle.Bg, LVisual.BgColor, LLook.BackColor) then
  begin
    LLook.BackColor := clWindow;
  end;

  if not ResolveStyleColor(LStyle.Fg, LVisual.TextColor, LLook.TextColor) then
  begin
    LLook.TextColor := clWindowText;
  end;

  var LDraw: TProc := nil;
  if (AIndex >= 0) and (AIndex < Count) then
  begin
    LDraw := procedure
      begin
        DrawItem(AIndex, ARect, AState);
      end;
  end;

  PaintOwnerDrawn(AD2D, Canvas, ARect, ARect, AState, LLook, LDraw);
end;

procedure TCustomComboBox.DrawItem(AIndex: Integer; ARect: TRect; AState: TOwnerDrawState);
begin
  if Assigned(FOnDrawItem) then
  begin
    FOnDrawItem(Self, AIndex, ARect, AState);
    Exit;
  end;

  Canvas.FillRect(ARect);
  if (AIndex >= 0) and (AIndex < Count) then
  begin
    Canvas.TextOut(ARect.Left + 2, ARect.Top, FItems[AIndex]);
  end;
end;

procedure TCustomComboBox.MeasureItem(AIndex: Integer; var AHeight: Integer);
begin
  if Assigned(FOnMeasureItem) then
  begin
    FOnMeasureItem(Self, AIndex, AHeight);
  end;
end;

procedure TCustomComboBox.DropDown;
begin
  inherited DoDropDown;
  if Assigned(FOnFillItems) then
  begin
    FOnFillItems(Self, FItems);
  end;
end;

procedure TCustomComboBox.DoDropDown;
begin
end;

procedure TCustomComboBox.DoSelect;
begin
end;

procedure TCustomComboBox.NotifyItemPicked;
begin
  NotifyPicked;
  inherited DoSelect;
  { Windows' combo: a line chosen, with the mouse or a key, is a click }
  if not FreedInEvent and Assigned(OnClick) then
  begin
    OnClick(Self);
  end;
end;

procedure TCustomComboBox.AdjustDropDown;
begin
  { 여백 4px. 줄마다 높이가 다를 수 있다 }
  var LHeight := 4;
  for var I := 0 to Min(FListBox.Items.Count, FDropDownCount) - 1 do
  begin
    var LItem := FListBox.Items[I];
    Inc(LHeight, if LItem.Height > 0 then LItem.Height else FListBox.ItemHeight);
  end;

  SetDropdownHeight(LHeight);
end;

function TCustomComboBox.SelectedIcon: TSvgIcon;
begin
  Result := nil;

  { 주의: FItems 는 inherited Create 가 끝난 뒤에 만들어진다 — 베이스 생성자가 레이아웃을
    건드리면 이 함수가 그보다 먼저 불린다(GetEditContentRect override 경유).
    그때 FItems 는 아직 nil 이다. }
  if FItems = nil then
  begin
    Exit;
  end;

  if (ItemIndex < 0) or (ItemIndex >= Count) then
  begin
    Exit;
  end;

  var LInfo := Item[ItemIndex];
  Result := ItemIcon(Images, LInfo.ImageIndex, LInfo.IconName);
end;

function TCustomComboBox.GetEditContentRect: TRect;
begin
  Result := inherited;

  { Assigned() 는 변수를 받는다 — 함수 결과는 지역에 받아 판정한다. }
  var LIcon := SelectedIcon;
  if LIcon <> nil then
  begin
    Inc(Result.Left, MulDiv(CB_ICON_SIZE + CB_ICON_GAP, CurrentPPI, 96));
  end;
end;

function TCustomComboBox.PaintsText: Boolean;
begin
  Result := not (FOwnerDraw or OwnerDrawStyle);
end;

procedure TCustomComboBox.PaintOverlay(AD2D: TD2DCanvas);
begin
  { 베이스가 드롭다운 버튼을 그린다 — 칸 <b>내용</b>만 우리가 대신 그린다. }
  inherited PaintOverlay(AD2D);

  { 고른 항목의 아이콘 — 닫힌 상태에서도 보여야 한다. VCL 시절에는 이것 하나 때문에
    OnDrawItem 을 붙이고 목록·칸 두 경우를 손수 갈라 그려야 했다. }
  var LIcon := SelectedIcon;
  if Assigned(LIcon) then
  begin
    var LSize := MulDiv(CB_ICON_SIZE, CurrentPPI, 96);
    var LRect := inherited GetEditContentRect;
    LIcon.Draw(AD2D, LRect.Left, LRect.Top + (LRect.Height - LSize) div 2, LSize, Font.Color);
  end;

  if not (FOwnerDraw or OwnerDrawStyle) then
  begin
    Exit;
  end;

  var LHandled := False;
  DrawComboItem(AD2D, ItemIndex, GetEditContentRect, False, False, LHandled);
  if LHandled or not OwnerDrawStyle then
  begin
    Exit;
  end;

  var LState: TOwnerDrawState := [odComboBoxEdit];
  if not Enabled then
  begin
    Include(LState, odDisabled);
  end
  else
  if Focused and not IsDropdownOpen then
  begin
    LState := LState + [odSelected, odFocused];
  end;

  { Windows 처럼 테두리에서 세 화소 안쪽부터 단추 앞까지. 다른 컨트롤 안에 든 칸은 테두리가 없다 }
  var LInset := if Standalone then 3 else 1;
  PaintOwnerItem(AD2D, ItemIndex, Rect(LInset, LInset, SelectionRightEdge - LInset, Height - LInset), LState);
end;

procedure TCustomComboBox.SetOwnerDraw(AValue: Boolean);
begin
  if FOwnerDraw = AValue then
  begin
    Exit;
  end;

  FOwnerDraw := AValue;
  Invalidate;
end;

procedure TCustomComboBox.DoConfirm;
begin
  // 기본 no-op. 서브클래스가 override.
end;

procedure TCustomComboBox.DoListPicked;
begin
  // 기본 no-op. 서브클래스가 override.
end;

function TCustomComboBox.UIARole: TUIARole;
begin
  Result := urComboBox;
end;

procedure TCustomComboBox.UIASetValue(const AValue: string);
begin
  if not PicksOnly then
  begin
    inherited;

    Exit;
  end;

  for var I := 0 to Count - 1 do
  begin
    if SameText(Item[I].Name, AValue) then
    begin
      { 글자 키로 고른 것과 같은 규칙으로 알린다(KeyPress 의 주의 참조). }
      if I <> ItemIndex then
      begin
        ItemIndex := I;
        NotifyItemPicked;
        DoConfirm;
      end;

      Exit;
    end;
  end;
end;

function TCustomComboBox.AgentOptions: TArray<string>;
begin
  Result := FItems.ToStringArray;
end;

function TCustomComboBox.PopulateList(AOpening: Boolean): Boolean;
begin
  Result := False;

  { 이벤트가 Items 를 갱신한다 }
  if (AOpening or Assigned(FOnFillItems)) and not FFillingList then
  begin
    FFillingList := True;
    try
      if AOpening then
        DropDown
      else
        FOnFillItems(Self, FItems);
    finally
      FFillingList := False;
    end;
  end;

  if FItems.Count = 0 then
  begin
    Exit;
  end;

  FListBox.Clear;
  FDropSource := nil;
  FListBox.Images := GetImages;

  { 필터링 — FFilterOnShow(타이핑으로 열 때)일 때만 적용. 화살표/프로그램 오픈은 전체 목록 표시 }
  { 주의: 조합 중 글자까지 포함해 거른다 — Text 만 보면 한글이 확정돼야 목록이 좁혀진다. }
  var LFilter := TextWithComposition.Trim.ToLower;
  for var I := 0 to FItems.Count - 1 do
  begin
    if FAutoFilter and FFilterOnShow and (LFilter <> '') then
    begin
      if not FItems[I].ToLower.Contains(LFilter) and not (ContainsHangul(LFilter) and HangulMatch(FItems[I], LFilter)) and
        not (FFindByValue and Item[I].Value.ToLower.StartsWith(LFilter)) then
      begin
        Continue;
      end;
    end;

    var LListItem := FListBox.Add(FItems[I]);
    FDropSource := FDropSource + [I];

    { 값·아이콘을 목록 항목에 실어 준다. InitDropItem 보다 <b>먼저</b> 해야 파생이
      필요하면 덮어쓸 수 있다. }
    var LInfo := Item[I];
    LListItem.Value := LInfo.Value;
    LListItem.ImageIndex := LInfo.ImageIndex;
    LListItem.IconName := LInfo.IconName;
    LListItem.Enabled := GetItemEnabled(I);

    if FStyle = cbsOwnerDrawVariable then
    begin
      var LHeight := FListBox.ItemHeight;
      MeasureItem(I, LHeight);
      LListItem.Height := Max(1, LHeight);
    end;

    InitDropItem(LListItem, I);
  end;

  if FListBox.Items.Count = 0 then
  begin
    Exit;
  end;

  AdjustDropDown;

  { the current value's line shown chosen (Windows' combo): the arrow keys go on from it }
  FListBox.SelectedIndex := -1;
  FLineMoved := False;
  var LCurrent := CurrentItemIndex;
  for var LLine := 0 to High(FDropSource) do
    if (FDropSource[LLine] = LCurrent) and (LLine < FListBox.Items.Count) then
    begin
      FListBox.SelectedIndex := LLine;
      Break;
    end;
  Result := True;
end;

procedure TCustomComboBox.ListSelect(ASender: TObject; AIndex: Integer);
begin
  if (FListBox = nil) or (AIndex < 0) or (AIndex >= FListBox.Items.Count) then
  begin
    Exit;
  end;

  var LOld := Text;
  var LOldIndex := CurrentItemIndex;

  BeginUserChange;
  try
    // 걸러진 목록의 줄 번호를 원본 항목 번호로 바꿔 적어 둔다(이름이 같은 항목을 가르는 열쇠).
    if AIndex < Length(FDropSource) then
    begin
      FItems.FPicked := FDropSource[AIndex];
    end
    else
    begin
      FItems.FPicked := -1;
    end;

    Text := FListBox.Items[AIndex].Caption;
  finally
    EndUserChange;
  end;
  CloseDropdown;
  if CanFocus then
  begin
    SetFocus;
  end;
  SelStart := Length(Text);

  { 주의: 목록에서 고른 것도 <b>값이 바뀐 것</b>이다 — 앱의 OnChange 를 여기서 낸다.
    콤보의 SetText 는 통지하지 않으므로(타이핑 경로만 DoChange 를 거친다), 이걸 빼면
    "콤보에서 골랐는데 아무 일도 일어나지 않는" 상태가 된다. }
  // 글자가 같아도 다른 항목을 골랐으면 값이 바뀐 것이다.
  if (LOld <> Text) or (LOldIndex <> CurrentItemIndex) then
  begin
    NotifyItemPicked;
  end;

  { 선택 확정 통지 — 타이핑 중에는 호출되지 않고, 목록에서 값을 고른 시점에만 호출된다 }
  DoConfirm;
  DoListPicked;
end;

procedure TCustomComboBox.TakeListByKey;
begin
  var LLine := FListBox.SelectedIndex;
  if (LLine >= 0) and (LLine < FListBox.Items.Count) and
    (PicksOnly or FLineMoved or (FListBox.Items[LLine].Caption = Text)) then
  begin
    ListSelect(FListBox, LLine);
  end
  else
  begin
    ListCancel(FListBox);
    TakeTypedCode;
  end;
end;

function TCustomComboBox.LeaveByKey: Boolean;
begin
  if ListOpen then
  begin
    TakeListByKey;
  end;

  Result := inherited LeaveByKey;
end;

procedure TCustomComboBox.RememberBefore;
begin
  if not BeforeKept then
  begin
    FBeforeIndex := CurrentItemIndex;
  end;

  inherited;
end;

function TCustomComboBox.UndoEdit: Boolean;
begin
  if not BeforeKept or ReadOnly or ((Text = BeforeText) and (CurrentItemIndex = FBeforeIndex)) then
  begin
    Exit(False);
  end;

  Result := True;
  BeginUserChange;
  try
    FItems.FPicked := FBeforeIndex;
    Text := BeforeText;
  finally
    EndUserChange;
  end;
  SelectAll;
  NotifyPicked;
  DoConfirm;
end;

function TCustomComboBox.FinishEdit: Boolean;
begin
  if ListOpen then
  begin
    LeaveByKey;
  end;

  TakeTypedCode;
  Result := inherited FinishEdit;
end;

procedure TCustomComboBox.ListCancel(ASender: TObject);
begin
  CloseDropdown;
  if CanFocus then
  begin
    SetFocus;
  end;
end;

procedure TCustomComboBox.ShowDropdown;
begin
  if not PopulateList(True) then
  begin
    CloseDropdown;
    Exit;
  end;

  { 고르면 에디트에 반영하고 닫는다. ESC 면 닫고 포커스를 돌려준다. 닫을 때(CloseDropdown) 다시 떼어 낸다. }
  FListBox.OnSelect := ListSelect;
  FListBox.OnCancel := ListCancel;

  { 베이스 ShowDropdown 호출 — FListBox 를 팝업에 호스팅하고 모달 루프 실행 }
  inherited ShowDropdown;
end;

function TCustomComboBox.DropdownContentWidth: Integer;
begin
  Result := 0;

  if (FItems.Count = 0) or (FDropDownColumns.Count > 0) then
  begin
    Exit;
  end;

  var LHasIcon := False;
  var LMax := 0;

  { 주의: 잰 값을 지역변수에 담고 나서 잠금을 놓는다 — MeasureBegin 의 계약. }
  var LMeasure := MeasureBegin(CurrentPPI);
  try
    LMeasure.SetFont(Font.Name, Font.Size, False, False);

    for var I := 0 to FItems.Count - 1 do
    begin
      var LW := LMeasure.TextWidth(FItems[I]);
      if LW > LMax then
      begin
        LMax := LW;
      end;

      if (Item[I].IconName <> '') or (Item[I].ImageIndex >= 0) then
      begin
        LHasIcon := True;
      end;
    end;
  finally
    MeasureEnd;
  end;

  { 좌우 여백(목록 항목의 글자 들여쓰기 + 오른쪽 여유)과 팝업 테두리. }
  Result := LMax + MulDiv(28, CurrentPPI, 96);

  if LHasIcon then
  begin
    Inc(Result, MulDiv(CB_ICON_SIZE + CB_ICON_GAP + 6, CurrentPPI, 96));
  end;

  { 한 번에 다 못 보이면 세로 스크롤바가 글자 자리를 먹는다. }
  if FItems.Count > FDropDownCount then
  begin
    Inc(Result, GetSystemMetricsForDpi(SM_CXVSCROLL, CurrentPPI));
  end;
end;

procedure TCustomComboBox.CloseDropdown;
begin
  { 팝업 닫기 전 클로저 콜백 해제 — 팝업 닫히는 도중 fired Self 접근 방지 }
  if Assigned(FListBox) then
  begin
    FListBox.OnSelect := nil;
    FListBox.OnCancel := nil;
  end;

  inherited CloseDropdown;
end;

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TComboBox]);
  RegisterEnumAliases(TypeInfo(TComboStyle), ComboStyleAliases);

finalization
  UnregisterEnumAliases(TypeInfo(TComboStyle), ComboStyleAliases);

end.
