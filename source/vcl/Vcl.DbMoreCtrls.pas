/// <summary>
///   DB-bound controls — up-down and scroll bar, font, line and pattern combos, color palette, check and radio
///   groups, drop-down button, dual lists, search box, folder picker, name/value table and display only (gauge,
///   scrolling text; barcode is Vcl.DbBarcode).
/// </summary>
/// <remarks>
///   Same contract as <c>Vcl.DataControls</c> and <c>Vcl.DbValueCtrls</c>: link to a dataset with <c>DataSource</c>
///   and <c>DataField</c>, or to another source (JSON, XML) with <c>BindTo</c>. When the user changes the value the
///   record is put into edit state, and it is written to the field when the record is saved.
///   Warning: if it cannot be put into edit state (read-only dataset or field), the screen value is reverted to the
///   field value — no value is left that changed only on screen and is not saved.
/// </remarks>
unit Vcl.DbMoreCtrls;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.UITypes,
  Vcl.WinControls,
  Vcl.Graphics,
  Data.DB,
  Vcl.UpDown,
  Vcl.RangeControls,
  Vcl.FontTypes,
  Vcl.FontComboBox,
  Vcl.LineCombos,
  Vcl.BrushComboBox,
  Vcl.ColorButton,
  Vcl.FontStyleGroup,
  Vcl.CheckControls,
  Vcl.CheckGroup,
  Vcl.DropDownButton,
  Vcl.ListBox,
  Vcl.DualListBox,
  Vcl.WinXCtrls,
  Vcl.Shell.ShellCtrls,
  Vcl.TreeView,
  Vcl.ValEdit,
  Vcl.Gauge,
  Vcl.ScrollText,
  System.DataBinding,
  Vcl.DbFieldLink;
{$ENDREGION}

type
  /// <summary>Up-down button. Links <c>Position</c> with an integer field both ways. If the field is NULL it shows <c>Min</c>.</summary>
  /// <remarks>
  ///   Warning: only operations by the buttons and keys count as editing. A value code puts into <c>Position</c> is
  ///   not written to the field (the ancestor does not raise <c>OnClick</c> on that path).
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBUpDown = class(TUpDown)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnClick: TUpDownClickEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalClick(ASender: TObject; AButton: TUpDownButton);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the field to link.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Fired when the value was stepped with buttons or keys.</summary>
    property OnClick: TUpDownClickEvent read FUserOnClick write FUserOnClick;
  end;

  /// <summary>Scroll bar. Links <c>Position</c> with an integer field both ways. If the field is NULL it shows <c>Min</c>.</summary>
  /// <remarks>
  ///   Warning: the ancestor raises <c>OnChange</c> also for values code puts into <c>Position</c> — so a position
  ///   moved by code is also treated as editing and written to the field.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBScrollBar = class(TScrollBar)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnChange: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalOnChange(ASender: TObject);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the field to link.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Fired when the position changes (both user action and field change).</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>Font combo. Links the font name (<c>SelectedFont</c>) with a string field both ways. If the field is NULL the box is emptied.</summary>
  /// <remarks>
  ///   Warning: only a committed value (pick from the list, Enter, focus move) is written to the field. Text being
  ///   typed is not written.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBFontComboBox = class(TFontComboBox)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnFontChange: TFontNameEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalFontChange(ASender: TObject; const AName: string);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the field to link.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Fired when the user committed a font.</summary>
    property OnFontChange: TFontNameEvent read FUserOnFontChange write FUserOnFontChange;
  end;

  /// <summary>Font size combo. Links the size (<c>SelectedSize</c>) with a float field both ways. If the field is NULL the box is emptied.</summary>
  /// <remarks>
  ///   Warning: only a committed value (pick from the list, Enter, focus move) is written to the field. The ancestor
  ///   does not treat text that cannot be read as a number as committed, so it does not reach the field.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBFontSizeComboBox = class(TFontSizeComboBox)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnSizeChange: TFontSizeEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalSizeChange(ASender: TObject; ASize: Double);
  protected
    /// <summary>Editing starts as soon as text is changed. <c>OnSizeChange</c> comes when the box is left.</summary>
    procedure DoChange; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the field to link.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Fired when the user committed a size.</summary>
    property OnSizeChange: TFontSizeEvent read FUserOnSizeChange write FUserOnSizeChange;
  end;

  /// <summary>Line shape combo. Links the ordinal of the picked shape (<c>Kind</c>) with an integer field both ways.</summary>
  /// <remarks>
  ///   Warning: if the field is NULL or an ordinal not in the list, nothing is selected (<c>ItemIndex = -1</c>) —
  ///   leaving it would make the previous record's shape look like this record's value. In that state <c>Kind</c>
  ///   returns <c>lskSolid</c>.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBLineStyleComboBox = class(TLineStyleComboBox)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnChange: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalOnChange(ASender: TObject);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the field to link.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Fired when the picked value changes.</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>Line width combo. Links the picked width (<c>LineWidth</c>) with a float field both ways.</summary>
  /// <remarks>
  ///   Warning: a width not in the list shows as the nearest item (the ancestor's rule). Until the user picks, the
  ///   field value is not touched, so merely viewing does not change the value.
  ///   Warning: if the field is NULL, nothing is selected (<c>ItemIndex = -1</c>).
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBLineWidthComboBox = class(TLineWidthComboBox)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnChange: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalOnChange(ASender: TObject);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the field to link.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Fired when the picked value changes.</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>Fill pattern combo. Links the ordinal of the picked pattern (<c>BrushStyle</c>) with an integer field both ways.</summary>
  /// <remarks>
  ///   Warning: if the field is NULL or outside the <c>TBrushStyle</c> range, nothing is selected
  ///   (<c>ItemIndex = -1</c>). In that state <c>BrushStyle</c> returns <c>bsSolid</c>.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBBrushComboBox = class(TBrushComboBox)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnChange: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalOnChange(ASender: TObject);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the field to link.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Fired when the picked value changes.</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>Color palette. Links the picked color (<c>Selected</c>) as the <c>TColor</c> value with an integer field both ways. <c>clNone</c> if the field is NULL.</summary>
  /// <remarks>
  ///   When the user picks a color, <c>Selected</c> is moved to it and then written to the field (the ancestor only
  ///   reports the picked color and leaves <c>Selected</c> to the caller). <c>OnPick</c> still fires afterwards.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBColorPalette = class(TColorPalette)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
  protected
    /// <summary>Moves the picked color to <c>Selected</c> and the field, then raises the ancestor's notification.</summary>
    /// <param name="AColor">Color the user picked.</param>
    procedure DoPick(AColor: TColor); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the field to link.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
  end;

  /// <summary>Font style button group. Links the turned-on attributes (<c>Features</c>) as a bit mask with an integer field both ways. All off if the field is NULL.</summary>
  /// <remarks>Bit numbers are <c>Ord(TFontFeature)</c> — bold 1, italic 2, underline 4, strikeout 8, superscript 16, subscript 32.</remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBFontStyleGroup = class(TFontStyleGroup)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnFeatureToggle: TFontFeatureEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalFeatureToggle(ASender: TObject; AFeature: TFontFeature; AOn: Boolean);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the field to link.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Fired when the user turned an attribute button on or off.</summary>
    property OnFeatureToggle: TFontFeatureEvent read FUserOnFeatureToggle write FUserOnFeatureToggle;
  end;

  /// <summary>One radio button. It is on if the field text equals <c>ValueChecked</c>; pressing it writes <c>ValueChecked</c> to the field.</summary>
  /// <remarks>
  ///   Put one button per choice of a field, with the same <c>DataField</c> and <c>GroupIndex</c> and different
  ///   <c>ValueChecked</c>. If the field is NULL or matches no value, all are off.
  ///   Warning: pressing puts the record into edit state and writes to the field right then (saving happens when the
  ///   record is saved). Postponing until save like other controls would let another button of the same field turn
  ///   back on with the old value on the edit notification and turn off the button just pressed.
  ///   Warning: the comparison is case-sensitive.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBRadioButton = class(TRadioButton)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnClick: TNotifyEvent;
    FValueChecked: string;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalClick(ASender: TObject);
    procedure RevertGroup;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the field to link.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Field value this button stands for. It is on when the field text equals this.</summary>
    property ValueChecked: string read FValueChecked write FValueChecked;
    /// <summary>Fired when turned on by pressing.</summary>
    property OnClick: TNotifyEvent read FUserOnClick write FUserOnClick;
  end;

  /// <summary>
  ///   Check group. Links the turned-on items to an integer field as a bit mask of item numbers, or, with
  ///   <c>StoreValues</c> on, to a string field as a list of stored values. If the field is NULL all are off.
  /// </summary>
  /// <remarks>
  ///   In the bit mask, item 0 is 1, item 1 is 2, item 2 is 4 … . The indeterminate state (<c>scsGrayed</c>) is
  ///   written as off.
  ///   Warning: a bit points at the position of an item. If items are inserted or moved, or <c>Sorted</c> changes the
  ///   order, values already saved point at other items — add new items only at the end. If positions can change, use
  ///   <c>StoreValues</c>.
  ///   Warning: a 32-bit integer field holds up to 31, a 64-bit field up to 63.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBCheckGroup = class(TCheckGroup)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnItemCheck: TCheckGroupItemEvent;
    FStoreValues: Boolean;
    FDelimiter: Char;
    { the items the field was last read for, see ItemsKey }
    FReadKey: string;
    { checked by the user and not written yet }
    FPending: Boolean;
    function  FieldParts: TArray<string>;
    function  FieldTextOfChecks: string;
    function  IndexOfPart(const APart: string): Integer;
    function  ItemsKey: string;
    procedure ReadAgain;
    procedure SetDelimiter(AValue: Char);
    procedure SetStoreValues(AValue: Boolean);
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalItemCheck(ASender: TObject; AIndex: Integer);
  protected
    /// <summary>Matches the field value again to items that arrived after the record, or whose position or stored value changed. Does not change the field.</summary>
    procedure ItemsCountChanged; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the field to link.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Writes turned-on items as stored values (<c>Value</c>, or the caption if none) instead of position bits: <c>A,C</c>. Default False.</summary>
    /// <remarks>
    ///   <para>The stored meaning stays the same even if items are moved, sorted or added in the middle. Links to a
    ///   string field. The rule for finding stored values is the same as for a radio group, and NULL is written if
    ///   nothing is on.</para>
    ///   <para>A value in the field but not among the items is not shown but not erased either — it stays at the end
    ///   even after changing checks and saving.</para>
    ///   <para>Warning: turning on an item whose stored value is empty or contains <c>Delimiter</c>, or a list longer
    ///   than the field, raises <c>EDatabaseError</c> on write. A truncated list is not saved.</para>
    ///   <para>Warning: it does not convert bit values already saved. To turn it on for a field with data, migrate
    ///   the data first.</para>
    /// </remarks>
    property StoreValues: Boolean read FStoreValues write SetStoreValues default False;
    /// <summary>Character separating stored values within the field when <c>StoreValues</c> (default comma).</summary>
    property Delimiter: Char read FDelimiter write SetDelimiter default ',';
    /// <summary>Fired when the check state of one item changes (both user action and field change).</summary>
    property OnItemCheck: TCheckGroupItemEvent read FUserOnItemCheck write FUserOnItemCheck;
  end;

  /// <summary>Check list drop-down button. Links the captions of checked items, joined by <c>Delimiter</c>, with a string field both ways. All off if the field is NULL.</summary>
  /// <remarks>
  ///   Warning: names written in the field that are not in <c>Items</c> are not shown, and when the user changes
  ///   checks and saves, they disappear from the field too. A caption containing the <c>Delimiter</c> character is
  ///   read as split.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBDropDownCheckBoxButton = class(TDropDownCheckBoxButton)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FDelimiter: Char;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
  protected
    /// <summary>Moves a check change in the list to the field, then raises the ancestor's notification (<c>OnCheckChange</c>).</summary>
    /// <param name="AContent">The open drop-down content.</param>
    procedure DoContentPreview(AContent: TDropDownContent); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the field to link.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Character separating names within the field (default comma).</summary>
    property Delimiter: Char read FDelimiter write FDelimiter default ',';
  end;

  /// <summary>Dual lists. Links the texts of the right (chosen) list, joined by <c>Delimiter</c>, with a string field both ways. Nothing chosen if the field is NULL.</summary>
  /// <remarks>
  ///   All selectable items are put in beforehand (<c>AddAvailable</c>). When the record changes they are moved to the
  ///   right in the order written in the field, and the rest stay on the left.
  ///   Warning: names written in the field that are in neither list are not shown, and when the user moves items and
  ///   saves, they disappear from the field too. A text containing the <c>Delimiter</c> character is read as split.
  ///   Warning: locked items (<c>Locked</c>) are also moved according to the field value — locking only blocks user
  ///   actions.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBDualListBox = class(TDualListBox)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FDelimiter: Char;
    FUserOnMove: TDualMoveEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalMove(ASender: TObject; AToSelected: Boolean);
  protected
    /// <summary>When linked to a data source, the chosen list is not written to the <c>.dfm</c> — it comes from the field value.</summary>
    /// <returns>True if it should be written.</returns>
    function  IsSelectedItemsStored: Boolean; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the field to link.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Character separating names within the field (default comma).</summary>
    property Delimiter: Char read FDelimiter write FDelimiter default ',';
    /// <summary>Fired each time the user moves an item.</summary>
    property OnMove: TDualMoveEvent read FUserOnMove write FUserOnMove;
  end;

  /// <summary>Search box. Links the text with a string field both ways. If the field is NULL the box is emptied.</summary>
  /// <remarks>
  ///   <c>OnTextChanged</c> reports text changes batched (<c>ChangeDelay</c>), but typed text reaches the field right
  ///   away.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBSearchBox = class(TSearchBox)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
  protected
    /// <summary>Moves text the user changed to the field, then raises the ancestor's notification (<c>OnTextChanged</c>).</summary>
    /// <param name="AText">Changed search term.</param>
    procedure DoTextChanged(const AText: string); override;
    procedure TextTyped; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the field to link.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
  end;

  /// <summary>Folder picker box. Links the picked path (<c>Path</c>) with a string field both ways. If the field is NULL the box is emptied.</summary>
  /// <remarks>Even if the field's path does not exist on this computer now, it shows as text — existence is checked only when the drop-down opens.</remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBShellTreeComboBox = class(TShellTreeComboBox)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnChange: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalOnChange(ASender: TObject);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the field to link.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Fired when the user picked a folder.</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>Multi-column list drop-down button. Links the text of the <c>KeyColumn</c> cell of the picked row with a string field both ways.</summary>
  /// <remarks>
  ///   The first row whose <c>KeyColumn</c> cell equals the field value shows as selected, and the button shows that
  ///   row's first cell (the same as the ancestor does on picking).
  ///   Warning: if the field is NULL or no row matches, nothing is selected (<c>SelectedRow = -1</c>) and the button
  ///   text is emptied.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBListButton = class(TListButton)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FKeyColumn: Integer;
    FUserOnSelect: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalSelect(ASender: TObject);
    function  KeyOfRow(ARow: Integer; const AKey: string): Boolean;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the field to link.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Column number (from 0, default 0) holding the value to store in the field.</summary>
    property KeyColumn: Integer read FKeyColumn write FKeyColumn default 0;
    /// <summary>Fired when the user picked and confirmed a row.</summary>
    property OnSelect: TNotifyEvent read FUserOnSelect write FUserOnSelect;
  end;

  /// <summary>Tree drop-down button. Links the path of the picked node (node texts from the root joined by <c>PathDelimiter</c>) with a string field both ways.</summary>
  /// <remarks>
  ///   Storing only node text could not tell apart nodes of the same name in different branches, so the path is
  ///   stored.
  ///   Warning: the ancestor's <c>SelectedNode</c> changes only when picked in the drop-down and cannot be set from
  ///   outside. So this class redeclares <c>SelectedNode</c> and returns the node the field points at — reading it
  ///   through a variable of the ancestor type (<c>TDropDownTreeViewButton</c>) gives the node last picked in the
  ///   drop-down.
  ///   Warning: if the field is NULL or no node matches the path, <c>SelectedNode</c> is nil and the button text is
  ///   emptied.
  ///   The path breaks if node text contains <c>PathDelimiter</c>.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBDropDownTreeViewButton = class(TDropDownTreeViewButton)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FNodePath: string;
    FPathDelimiter: Char;
    FUserOnSelect: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    function  FindNode(const APath: string): TTreeNode;
    function  GetSelectedNode: TTreeNode;
    procedure InternalSelect(ASender: TObject);
    function  PathOf(ANode: TTreeNode): string;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
    /// <summary>Node the field points at (or just picked). nil if none.</summary>
    /// <remarks>Warning: looked up by path each time — it does not point at a gone node after nodes are deleted or renamed.</remarks>
    property SelectedNode: TTreeNode read GetSelectedNode;
    /// <summary>Path of the picked node. The same as the value stored in the field.</summary>
    property SelectedPath: string read FNodePath;
  published
    /// <summary>Name of the field to link.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Character separating node texts in the path (default <c>/</c>).</summary>
    property PathDelimiter: Char read FPathDelimiter write FPathDelimiter default '/';
    /// <summary>Fired when the user picked and confirmed a node.</summary>
    property OnSelect: TNotifyEvent read FUserOnSelect write FUserOnSelect;
  end;

  /// <summary>Name/value table. Writes rows as <c>name=value</c> lines and links them with one memo or string field both ways.</summary>
  /// <remarks>
  ///   With <c>RowsFromField</c> off (default) the rows stay as set in the control and only values are filled by name
  ///   — names missing from the field get an empty value, and if the field is NULL all values are empty. On, the rows
  ///   are rebuilt from the field's lines for each record.
  ///   Warning: when off, names only in the field are not shown, and when the user edits values and saves, they
  ///   disappear from the field too.
  ///   Warning: a line break in a value makes the next line read as another row. Names cannot use <c>=</c>.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBValueListEditor = class(TValueListEditor)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FRowsFromField: Boolean;
    FUserOnValueChanged: TValueListEditChangeEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UserChanged;
    procedure InternalValueChanged(ASender: TObject; AIndex: Integer; const AKey, AValue: string);
    procedure SetRowsFromField(AValue: Boolean);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the field to link.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>On, rows are rebuilt from the field's lines for each record. Off (default), only values are filled into the set rows.</summary>
    /// <remarks>Warning: when on, rows put in by code or the designer are erased the moment the field is read.</remarks>
    property RowsFromField: Boolean read FRowsFromField write SetRowsFromField default False;
    /// <summary>Fired when the user edited and confirmed a value.</summary>
    property OnValueChanged: TValueListEditChangeEvent read FUserOnValueChanged write FUserOnValueChanged;
  end;

  /// <summary>Gauge. Only shows the value of a numeric field as <c>Value</c>. If the field is NULL it points at <c>Minimum</c>.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBGauge = class(TGauge)
  strict private
    FLink: TDBFieldLink;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the field to show.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
  end;

  /// <summary>Scrolling text board. Only shows the content of a string or memo field as <c>Lines</c>. Emptied if the field is NULL.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBScrollText = class(TScrollText)
  strict private
    FLink: TDBFieldLink;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the field to show.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

resourcestring
  SCheckGroupValueNotStored = 'The value "%s" of the item "%s" cannot be stored in a list separated by "%s"';
  SCheckGroupListTooLong = 'The checked values "%s" do not fit in the field %s';

const
  { 비트마스크로 담을 수 있는 항목 수 — 부호 비트를 뺀 Int64. }
  C_MASK_BITS = 63;

{ 「이름=값」 한 줄을 가른다. 빈 줄이면 False. '=' 가 없으면 줄 전체가 이름이고 값은 비어 있다. }
function SplitKeyValue(const ALine: string; out AKey, AValue: string): Boolean;
begin
  AKey := '';
  AValue := '';

  if ALine.Trim = '' then
  begin
    Exit(False);
  end;

  var LPos := ALine.IndexOf('=');
  if LPos < 0 then
  begin
    AKey := ALine;
  end
  else
  begin
    AKey := ALine.Substring(0, LPos);
    AValue := ALine.Substring(LPos + 1);
  end;

  Result := True;
end;

{$REGION 'TDBUpDown'}

constructor TDBUpDown.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnClick := InternalClick;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBUpDown.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBUpDown.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      Position := Integer(FLink.Binding.GetAsInteger);
    end
    else
    begin
      Position := Min;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBUpDown.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBUpDown.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBUpDown.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBUpDown.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBUpDown.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBUpDown.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBUpDown.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetAsInteger(Position);
end;

procedure TDBUpDown.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBUpDown.InternalClick(ASender: TObject; AButton: TUpDownButton);
begin
  { 끝값에서 더 누르면 값은 그대로인데 이벤트는 온다 — 바뀐 것이 없으면 레코드를 편집 상태로 올리지 않는다. }
  if FLink.Binding.IsNull or (FLink.Binding.GetAsInteger <> Position) then
  begin
    UserChanged;
  end;

  if Assigned(FUserOnClick) then
  begin
    FUserOnClick(Self, AButton);
  end;
end;

{$ENDREGION}

{$REGION 'TDBScrollBar'}

constructor TDBScrollBar.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBScrollBar.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBScrollBar.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      Position := Integer(FLink.Binding.GetAsInteger);
    end
    else
    begin
      Position := Min;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBScrollBar.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBScrollBar.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBScrollBar.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBScrollBar.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBScrollBar.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBScrollBar.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBScrollBar.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetAsInteger(Position);
end;

procedure TDBScrollBar.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBScrollBar.InternalOnChange(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TDBFontComboBox'}

constructor TDBFontComboBox.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnFontChange := InternalFontChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBFontComboBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBFontComboBox.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      SelectedFont := FLink.Binding.GetText;
    end
    else
    begin
      SelectedFont := '';
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBFontComboBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBFontComboBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBFontComboBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBFontComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBFontComboBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBFontComboBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBFontComboBox.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetText(SelectedFont);
end;

procedure TDBFontComboBox.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBFontComboBox.InternalFontChange(ASender: TObject; const AName: string);
begin
  UserChanged;

  if Assigned(FUserOnFontChange) then
  begin
    FUserOnFontChange(Self, AName);
  end;
end;

{$ENDREGION}

{$REGION 'TDBFontSizeComboBox'}

constructor TDBFontSizeComboBox.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnSizeChange := InternalSizeChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBFontSizeComboBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBFontSizeComboBox.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      SelectedSize := FLink.Binding.GetAsFloat;
    end
    else
    begin
      { 주의: 0 을 먼저 넣는다. 조상은 「마지막으로 알린 크기」와 같은 값은 확정으로 알리지 않는데, 글자만 비우면
        그 기준이 앞 레코드의 크기로 남아 같은 크기를 고른 조작이 필드에 가지 않는다. }
      SelectedSize := 0;
      Text := '';
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBFontSizeComboBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBFontSizeComboBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBFontSizeComboBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBFontSizeComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBFontSizeComboBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBFontSizeComboBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBFontSizeComboBox.UpdateData(ASender: TObject);
begin
  if (SelectedSize <= 0) and (string(Text).Trim <> '') then
  begin
    DatabaseError(SLangDef('grid.edit.invalid', '값이 올바르지 않습니다'));
  end;

  if SelectedSize <= 0 then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetAsFloat(SelectedSize);
  end;
end;

procedure TDBFontSizeComboBox.DoChange;
begin
  inherited DoChange;

  UserChanged;
end;

procedure TDBFontSizeComboBox.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBFontSizeComboBox.InternalSizeChange(ASender: TObject; ASize: Double);
begin
  UserChanged;

  if Assigned(FUserOnSizeChange) then
  begin
    FUserOnSizeChange(Self, ASize);
  end;
end;

{$ENDREGION}

{$REGION 'TDBLineStyleComboBox'}

constructor TDBLineStyleComboBox.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBLineStyleComboBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBLineStyleComboBox.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    var LIndex := -1;
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      var LValue := FLink.Binding.GetAsInteger;
      if (LValue >= Ord(Low(TLineStyleKind))) and (LValue <= Ord(High(TLineStyleKind))) then
      begin
        LIndex := Integer(LValue);
      end;
    end;

    ItemIndex := LIndex;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBLineStyleComboBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBLineStyleComboBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBLineStyleComboBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBLineStyleComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBLineStyleComboBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBLineStyleComboBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBLineStyleComboBox.UpdateData(ASender: TObject);
begin
  if ItemIndex < 0 then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetAsInteger(Ord(Kind));
  end;
end;

procedure TDBLineStyleComboBox.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBLineStyleComboBox.InternalOnChange(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TDBLineWidthComboBox'}

constructor TDBLineWidthComboBox.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBLineWidthComboBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBLineWidthComboBox.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      LineWidth := FLink.Binding.GetAsFloat;
    end
    else
    begin
      ItemIndex := -1;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBLineWidthComboBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBLineWidthComboBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBLineWidthComboBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBLineWidthComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBLineWidthComboBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBLineWidthComboBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBLineWidthComboBox.UpdateData(ASender: TObject);
begin
  if ItemIndex < 0 then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetAsFloat(LineWidth);
  end;
end;

procedure TDBLineWidthComboBox.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBLineWidthComboBox.InternalOnChange(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TDBBrushComboBox'}

constructor TDBBrushComboBox.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBBrushComboBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBBrushComboBox.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    var LKnown := False;
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      var LValue := FLink.Binding.GetAsInteger;
      if (LValue >= Ord(Low(TBrushStyle))) and (LValue <= Ord(High(TBrushStyle))) then
      begin
        BrushStyle := TBrushStyle(LValue);
        LKnown := True;
      end;
    end;

    if not LKnown then
    begin
      ItemIndex := -1;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBBrushComboBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBBrushComboBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBBrushComboBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBBrushComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBBrushComboBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBBrushComboBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBBrushComboBox.UpdateData(ASender: TObject);
begin
  if ItemIndex < 0 then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetAsInteger(Ord(BrushStyle));
  end;
end;

procedure TDBBrushComboBox.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBBrushComboBox.InternalOnChange(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TDBColorPalette'}

constructor TDBColorPalette.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBColorPalette.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBColorPalette.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      Selected := TColor(FLink.Binding.GetAsInteger);
    end
    else
    begin
      Selected := clNone;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBColorPalette.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBColorPalette.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBColorPalette.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBColorPalette.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBColorPalette.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBColorPalette.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBColorPalette.UpdateData(ASender: TObject);
begin
  if Selected = clNone then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetAsInteger(Selected);
  end;
end;

procedure TDBColorPalette.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBColorPalette.DoPick(AColor: TColor);
begin
  Selected := AColor;
  UserChanged;

  inherited DoPick(AColor);
end;

{$ENDREGION}

{$REGION 'TDBFontStyleGroup'}

constructor TDBFontStyleGroup.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnFeatureToggle := InternalFeatureToggle;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBFontStyleGroup.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBFontStyleGroup.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    var LFeatures: TFontFeatures := [];
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      var LMask := FLink.Binding.GetAsInteger;
      for var LFeature := Low(TFontFeature) to High(TFontFeature) do
      begin
        if (LMask and (Int64(1) shl Ord(LFeature))) <> 0 then
        begin
          Include(LFeatures, LFeature);
        end;
      end;
    end;

    Features := LFeatures;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBFontStyleGroup.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBFontStyleGroup.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBFontStyleGroup.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBFontStyleGroup.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBFontStyleGroup.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBFontStyleGroup.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBFontStyleGroup.UpdateData(ASender: TObject);
begin
  var LMask: Int64 := 0;
  var LFeatures := Features;
  for var LFeature := Low(TFontFeature) to High(TFontFeature) do
  begin
    if LFeature in LFeatures then
    begin
      LMask := LMask or (Int64(1) shl Ord(LFeature));
    end;
  end;

  FLink.Binding.SetAsInteger(LMask);
end;

procedure TDBFontStyleGroup.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBFontStyleGroup.InternalFeatureToggle(ASender: TObject; AFeature: TFontFeature; AOn: Boolean);
begin
  UserChanged;

  if Assigned(FUserOnFeatureToggle) then
  begin
    FUserOnFeatureToggle(Self, AFeature, AOn);
  end;
end;

{$ENDREGION}

{$REGION 'TDBRadioButton'}

constructor TDBRadioButton.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnClick := InternalClick;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBRadioButton.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBRadioButton.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    Checked := FLink.Binding.IsBound and not FLink.Binding.IsNull and (FLink.Binding.GetText = FValueChecked);
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBRadioButton.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBRadioButton.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBRadioButton.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBRadioButton.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBRadioButton.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBRadioButton.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBRadioButton.UpdateData(ASender: TObject);
begin
  // 꺼진 단추는 쓸 값이 없다 — 같은 필드의 켜진 단추가 쓴다.
  if Checked then
  begin
    FLink.Binding.SetText(FValueChecked);
  end;
end;

procedure TDBRadioButton.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    { 주의: 여기서 바로 쓴다. 편집 상태로 들어가는 통지에 같은 필드의 다른 단추가 옛 값으로 되켜지면서 이 단추를
      껐을 수 있다 — 필드가 바뀌면 묶음의 단추가 모두 새 값으로 다시 맞춰진다. }
    FLink.Binding.SetText(FValueChecked);
    Checked := True;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    RevertGroup;
  end;
end;

procedure TDBRadioButton.InternalClick(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnClick) then
  begin
    FUserOnClick(Self);
  end;
end;

procedure TDBRadioButton.RevertGroup;
begin
  DataChange(Self);

  if Parent = nil then
  begin
    Exit;
  end;

  { 주의: 이 단추를 켜는 순간 조상이 같은 묶음의 다른 단추를 껐다. 이 단추만 되돌리면 묶음 전체가 꺼진 채
    남으므로 묶음의 단추들도 제 필드 값으로 되돌린다. }
  for var I := 0 to Parent.ControlCount - 1 do
  begin
    var LControl := Parent.Controls[I];
    if (LControl <> Self) and (LControl is TDBRadioButton) and (TDBRadioButton(LControl).GroupIndex = GroupIndex) then
    begin
      TDBRadioButton(LControl).DataChange(LControl);
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TDBCheckGroup'}

constructor TDBCheckGroup.Create(AOwner: TComponent);
begin
  inherited;

  FDelimiter := ',';
  inherited OnItemCheck := InternalItemCheck;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBCheckGroup.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBCheckGroup.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    FPending := False;
    FReadKey := ItemsKey;

    var LOn: TArray<Boolean> := nil;
    SetLength(LOn, ItemList.Count);
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      if FStoreValues then
      begin
        for var LPart in FieldParts do
        begin
          var LIndex := IndexOfPart(LPart);
          if LIndex >= 0 then
          begin
            LOn[LIndex] := True;
          end;
        end;
      end
      else
      begin
        var LMask := FLink.Binding.GetAsInteger;
        for var I := 0 to High(LOn) do
        begin
          LOn[I] := (I < C_MASK_BITS) and ((LMask and (Int64(1) shl I)) <> 0);
        end;
      end;
    end;

    for var I := 0 to High(LOn) do
    begin
      Checked[I] := LOn[I];
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

{ the values in the field, as they are written there }
function TDBCheckGroup.FieldParts: TArray<string>;
begin
  Result := nil;
  if FLink.Binding.IsNull then
  begin
    Exit;
  end;

  for var LPart in FLink.Binding.GetText.Split([FDelimiter]) do
  begin
    if LPart.Trim <> '' then
    begin
      Result := Result + [LPart];
    end;
  end;
end;

{ -1: no item has it. "A, B" written by another program is A and B }
function TDBCheckGroup.IndexOfPart(const APart: string): Integer;
begin
  Result := ItemList.IndexOfValue(APart);
  if Result < 0 then
  begin
    Result := ItemList.IndexOfValue(APart.Trim);
  end;
end;

{ the checked items' values, then those of the field that no item has: they were not seen, so nobody took them away }
function TDBCheckGroup.FieldTextOfChecks: string;
begin
  var LParts: TArray<string> := nil;
  for var I := 0 to ItemList.Count - 1 do
  begin
    if not Checked[I] then
    begin
      Continue;
    end;

    var LValue := ItemList[I].StoredValue;
    if (LValue.Trim = '') or LValue.Contains(FDelimiter) then
    begin
      raise EDatabaseError.CreateFmt(SCheckGroupValueNotStored, [LValue, ItemList[I].Caption, FDelimiter]);
    end;
    LParts := LParts + [LValue];
  end;

  for var LPart in FieldParts do
  begin
    if IndexOfPart(LPart) < 0 then
    begin
      LParts := LParts + [LPart];
    end;
  end;

  Result := string.Join(FDelimiter, LParts);

  { a text field cuts what is too long without a word: the last value would be lost or become another }
  var LField := FLink.Binding.FieldInfo;
  if (LField.DataType = dtString) and (LField.Size > 0) and (Length(Result) > LField.Size) then
  begin
    raise EDatabaseError.CreateFmt(SCheckGroupListTooLong, [Result, LField.Name]);
  end;
end;

{ which items there are, in which order, with which values - not whether they are checked }
function TDBCheckGroup.ItemsKey: string;
begin
  Result := '';
  for var I := 0 to ItemList.Count - 1 do
  begin
    Result := Result + ItemList[I].ID.ToString + '=' + ItemList[I].StoredValue + #0;
  end;
end;

procedure TDBCheckGroup.ItemsCountChanged;
begin
  inherited;

  { checking an item comes here too: that is no other item }
  if FUpdatingFromField or (csDestroying in ComponentState) or (ItemsKey = FReadKey) then
  begin
    Exit;
  end;

  ReadAgain;
end;

procedure TDBCheckGroup.ReadAgain;
begin
  { what the user has checked is not taken back }
  if not FPending and FLink.Binding.IsBound then
  begin
    DataChange(Self);
  end;
end;

procedure TDBCheckGroup.SetDelimiter(AValue: Char);
begin
  if FDelimiter <> AValue then
  begin
    FDelimiter := AValue;
    ReadAgain;
  end;
end;

procedure TDBCheckGroup.SetStoreValues(AValue: Boolean);
begin
  if FStoreValues <> AValue then
  begin
    FStoreValues := AValue;
    ReadAgain;
  end;
end;

function TDBCheckGroup.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBCheckGroup.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBCheckGroup.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBCheckGroup.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBCheckGroup.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBCheckGroup.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBCheckGroup.UpdateData(ASender: TObject);
begin
  if FStoreValues then
  begin
    var LText := FieldTextOfChecks;
    if LText = '' then
    begin
      FLink.Binding.Clear;
    end
    else
    begin
      FLink.Binding.SetText(LText);
    end;

    FPending := False;
    Exit;
  end;

  var LMask: Int64 := 0;
  for var I := 0 to ItemList.Count - 1 do
  begin
    if (I < C_MASK_BITS) and Checked[I] then
    begin
      LMask := LMask or (Int64(1) shl I);
    end;
  end;

  FLink.Binding.SetAsInteger(LMask);
  FPending := False;
end;

procedure TDBCheckGroup.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FPending := True;
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBCheckGroup.InternalItemCheck(ASender: TObject; AIndex: Integer);
begin
  UserChanged;

  if Assigned(FUserOnItemCheck) then
  begin
    FUserOnItemCheck(Self, AIndex);
  end;
end;

{$ENDREGION}

{$REGION 'TDBDropDownCheckBoxButton'}

constructor TDBDropDownCheckBoxButton.Create(AOwner: TComponent);
begin
  inherited;

  FDelimiter := ',';

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBDropDownCheckBoxButton.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBDropDownCheckBoxButton.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    var LNames: TArray<string> := nil;
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      LNames := FLink.Binding.GetText.Split([FDelimiter]);
    end;

    for var I := 0 to Items.Count - 1 do
    begin
      var LChecked := False;
      for var LName in LNames do
      begin
        if LName.Trim = Items[I].Caption then
        begin
          LChecked := True;
          Break;
        end;
      end;

      Items[I].Checked := LChecked;
    end;

    Invalidate;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBDropDownCheckBoxButton.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBDropDownCheckBoxButton.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBDropDownCheckBoxButton.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBDropDownCheckBoxButton.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBDropDownCheckBoxButton.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBDropDownCheckBoxButton.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBDropDownCheckBoxButton.UpdateData(ASender: TObject);
begin
  var LText := string.Join(FDelimiter, CheckedCaptions);
  if LText = '' then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetText(LText);
  end;
end;

procedure TDBDropDownCheckBoxButton.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBDropDownCheckBoxButton.DoContentPreview(AContent: TDropDownContent);
begin
  UserChanged;

  // 되돌렸을 수 있다 — 열려 있는 목록도 지금 체크 상태로 다시 그린다.
  if AContent <> nil then
  begin
    AContent.Invalidate;
  end;

  inherited DoContentPreview(AContent);
end;

{$ENDREGION}

{$REGION 'TDBDualListBox'}

constructor TDBDualListBox.Create(AOwner: TComponent);
begin
  inherited;

  FDelimiter := ',';
  inherited OnMove := InternalMove;

  FLink.Setup(Self, DataChange, UpdateData);
end;

function TDBDualListBox.IsSelectedItemsStored: Boolean;
begin
  Result := (GetDataSource = nil) and inherited IsSelectedItemsStored;
end;

procedure TDBDualListBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBDualListBox.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    var LNames: TArray<string> := nil;
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      LNames := FLink.Binding.GetText.Split([FDelimiter]);
    end;

    // 고른 것을 모두 왼쪽으로 돌려보낸 뒤 필드에 적힌 순서대로 다시 옮긴다 — 오른쪽의 순서가 필드와 같아진다.
    while Selected.Items.Count > 0 do
    begin
      Selected.Items[0].Collection := Available.Items;
    end;

    for var LName in LNames do
    begin
      var LCaption := LName.Trim;
      for var I := 0 to Available.Items.Count - 1 do
      begin
        if Available.Items[I].Caption = LCaption then
        begin
          Available.Items[I].Collection := Selected.Items;
          Break;
        end;
      end;
    end;

    Available.SelectedIndex := -1;
    Selected.SelectedIndex := -1;
    Available.Invalidate;
    Selected.Invalidate;

    { 주의: 가운데 단추의 켜짐 상태는 조상이 비공개로 계산한다. 조상이 목록의 체크 클릭에 걸어 둔 처리기가 그 계산만
      하므로 그것을 부른다 — 부르지 않으면 항목이 건너왔는데도 「모두 옮기기」가 꺼진 채 남는다. }
    if Assigned(Available.OnCheckClick) then
    begin
      Available.OnCheckClick(Available, -1);
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBDualListBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBDualListBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBDualListBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBDualListBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBDualListBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBDualListBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBDualListBox.UpdateData(ASender: TObject);
begin
  var LText := string.Join(FDelimiter, SelectedCaptions);
  if LText = '' then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetText(LText);
  end;
end;

procedure TDBDualListBox.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBDualListBox.InternalMove(ASender: TObject; AToSelected: Boolean);
begin
  UserChanged;

  if Assigned(FUserOnMove) then
  begin
    FUserOnMove(Self, AToSelected);
  end;
end;

{$ENDREGION}

{$REGION 'TDBSearchBox'}

constructor TDBSearchBox.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBSearchBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBSearchBox.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      SetText(FLink.Binding.GetText);
    end
    else
    begin
      SetText('');
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBSearchBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBSearchBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBSearchBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBSearchBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBSearchBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBSearchBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBSearchBox.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetText(Text);
end;

procedure TDBSearchBox.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBSearchBox.TextTyped;
begin
  inherited TextTyped;

  { 모아서 알릴 때까지 기다리지 않는다. 치자마자 저장해도 필드에 들어가게 }
  UserChanged;
end;

procedure TDBSearchBox.DoTextChanged(const AText: string);
begin
  { 고른 제안과 지우기 단추. 모아서 늦게 온 것은 이미 저장된 글이니 레코드를 다시 고치지 않는다 }
  if FLink.Binding.IsBound and (FLink.Binding.GetText <> AText) then
  begin
    UserChanged;
  end;

  inherited DoTextChanged(AText);
end;

{$ENDREGION}

{$REGION 'TDBShellTreeComboBox'}

constructor TDBShellTreeComboBox.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBShellTreeComboBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBShellTreeComboBox.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      Path := FLink.Binding.GetText;
    end
    else
    begin
      Path := '';
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBShellTreeComboBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBShellTreeComboBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBShellTreeComboBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBShellTreeComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBShellTreeComboBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBShellTreeComboBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBShellTreeComboBox.UpdateData(ASender: TObject);
begin
  if Path = '' then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetText(Path);
  end;
end;

procedure TDBShellTreeComboBox.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBShellTreeComboBox.InternalOnChange(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TDBListButton'}

constructor TDBListButton.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnSelect := InternalSelect;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBListButton.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBListButton.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    var LRow := -1;
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      var LKey := FLink.Binding.GetText;
      for var I := 0 to Rows.Count - 1 do
      begin
        if KeyOfRow(I, LKey) then
        begin
          LRow := I;
          Break;
        end;
      end;
    end;

    SelectedRow := LRow;

    if (LRow >= 0) and (Length(Rows[LRow].Cells) > 0) then
    begin
      Caption := Rows[LRow].Cells[0];
    end
    else
    begin
      Caption := '';
    end;

    Invalidate;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBListButton.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBListButton.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBListButton.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBListButton.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBListButton.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBListButton.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBListButton.UpdateData(ASender: TObject);
begin
  var LRow := SelectedRow;
  if (LRow >= 0) and (LRow < Rows.Count) and (FKeyColumn >= 0) and (FKeyColumn < Length(Rows[LRow].Cells)) then
  begin
    FLink.Binding.SetText(Rows[LRow].Cells[FKeyColumn]);
  end
  else
  begin
    FLink.Binding.Clear;
  end;
end;

procedure TDBListButton.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBListButton.InternalSelect(ASender: TObject);
begin
  UserChanged;

  if Assigned(FUserOnSelect) then
  begin
    FUserOnSelect(Self);
  end;
end;

function TDBListButton.KeyOfRow(ARow: Integer; const AKey: string): Boolean;
begin
  var LCells := Rows[ARow].Cells;
  Result := (FKeyColumn >= 0) and (FKeyColumn < Length(LCells)) and (LCells[FKeyColumn] = AKey);
end;

{$ENDREGION}

{$REGION 'TDBDropDownTreeViewButton'}

constructor TDBDropDownTreeViewButton.Create(AOwner: TComponent);
begin
  inherited;

  FPathDelimiter := '/';
  inherited OnSelect := InternalSelect;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBDropDownTreeViewButton.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBDropDownTreeViewButton.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      FNodePath := FLink.Binding.GetText;
    end
    else
    begin
      FNodePath := '';
    end;

    var LNode := FindNode(FNodePath);
    if LNode <> nil then
    begin
      Caption := LNode.Text;
    end
    else
    begin
      Caption := '';
    end;

    Invalidate;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBDropDownTreeViewButton.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBDropDownTreeViewButton.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBDropDownTreeViewButton.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBDropDownTreeViewButton.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBDropDownTreeViewButton.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBDropDownTreeViewButton.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBDropDownTreeViewButton.UpdateData(ASender: TObject);
begin
  if FNodePath = '' then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetText(FNodePath);
  end;
end;

procedure TDBDropDownTreeViewButton.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

function TDBDropDownTreeViewButton.FindNode(const APath: string): TTreeNode;
begin
  Result := nil;
  if APath = '' then
  begin
    Exit;
  end;

  var LNodes := RootNodes;
  for var LName in APath.Split([FPathDelimiter]) do
  begin
    var LFound: TTreeNode := nil;
    if LNodes <> nil then
    begin
      for var I := 0 to LNodes.Count - 1 do
      begin
        if LNodes[I].Text = LName then
        begin
          LFound := LNodes[I];
          Break;
        end;
      end;
    end;

    if LFound = nil then
    begin
      Exit(nil);
    end;

    Result := LFound;
    LNodes := LFound.Children;
  end;
end;

function TDBDropDownTreeViewButton.GetSelectedNode: TTreeNode;
begin
  Result := FindNode(FNodePath);
end;

procedure TDBDropDownTreeViewButton.InternalSelect(ASender: TObject);
begin
  var LNode := inherited SelectedNode;
  if LNode <> nil then
  begin
    FNodePath := PathOf(LNode);
  end;

  UserChanged;

  if Assigned(FUserOnSelect) then
  begin
    FUserOnSelect(Self);
  end;
end;

function TDBDropDownTreeViewButton.PathOf(ANode: TTreeNode): string;
begin
  Result := ANode.Text;

  var LParent := ANode.Parent;
  while LParent <> nil do
  begin
    Result := LParent.Text + FPathDelimiter + Result;
    LParent := LParent.Parent;
  end;
end;

{$ENDREGION}

{$REGION 'TDBValueListEditor'}

constructor TDBValueListEditor.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnValueChanged := InternalValueChanged;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBValueListEditor.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBValueListEditor.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — 그동안의 변화를 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    var LLines := TStringList.Create;
    try
      if FLink.Binding.IsBound and not FLink.Binding.IsNull then
      begin
        LLines.Text := FLink.Binding.GetText;
      end;

      var LKey: string;
      var LValue: string;

      if FRowsFromField then
      begin
        Clear;
        for var I := 0 to LLines.Count - 1 do
        begin
          if SplitKeyValue(LLines[I], LKey, LValue) then
          begin
            Items.Add(LKey, LValue);
          end;
        end;
      end
      else
      begin
        for var I := 0 to Items.Count - 1 do
        begin
          var LFound := '';
          for var J := 0 to LLines.Count - 1 do
          begin
            if SplitKeyValue(LLines[J], LKey, LValue) and (LKey = Items[I].Key) then
            begin
              LFound := LValue;
              Break;
            end;
          end;

          SetValue(I, LFound);
        end;
      end;
    finally
      LLines.Free;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBValueListEditor.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBValueListEditor.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBValueListEditor.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBValueListEditor.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBValueListEditor.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBValueListEditor.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBValueListEditor.UpdateData(ASender: TObject);
begin
  if Items.Count = 0 then
  begin
    FLink.Binding.Clear;
    Exit;
  end;

  var LLines := TStringList.Create;
  try
    // 마지막 줄 뒤에 줄바꿈을 붙이지 않는다 — 붙이면 읽고 쓸 때마다 필드 글자가 달라진다.
    LLines.TrailingLineBreak := False;
    for var I := 0 to Items.Count - 1 do
    begin
      LLines.Add(Items[I].Key + '=' + Items[I].Value);
    end;

    FLink.Binding.SetText(LLines.Text);
  finally
    LLines.Free;
  end;
end;

procedure TDBValueListEditor.UserChanged;
begin
  if FUpdatingFromField or not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다. 그 통지를 그대로 받으면
    사용자가 방금 바꾼 값이 필드의 옛 값으로 덮인다(첫 조작이 사라진다). 들어가는 동안은 받지 않는다. }
  var LEditing: Boolean;
  FEnteringEdit := True;
  try
    LEditing := FLink.Binding.BeginEdit;
  finally
    FEnteringEdit := False;
  end;

  if LEditing then
  begin
    FLink.Binding.MarkModified;
  end
  else
  begin
    // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
    DataChange(Self);
  end;
end;

procedure TDBValueListEditor.InternalValueChanged(ASender: TObject; AIndex: Integer; const AKey, AValue: string);
begin
  UserChanged;

  if Assigned(FUserOnValueChanged) then
  begin
    FUserOnValueChanged(Self, AIndex, AKey, AValue);
  end;
end;

procedure TDBValueListEditor.SetRowsFromField(AValue: Boolean);
begin
  if FRowsFromField = AValue then
  begin
    Exit;
  end;

  FRowsFromField := AValue;

  // 행을 만드는 규칙이 달라졌다 — 로드 중이 아니면 지금 필드로 다시 맞춘다.
  if not (csLoading in ComponentState) then
  begin
    DataChange(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TDBGauge'}

constructor TDBGauge.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

procedure TDBGauge.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBGauge.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound and not FLink.Binding.IsNull then
  begin
    Value := FLink.Binding.GetAsFloat;
  end
  else
  begin
    Value := Minimum;
  end;
end;

function TDBGauge.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBGauge.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBGauge.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBGauge.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBGauge.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBGauge.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}


{$REGION 'TDBScrollText'}

constructor TDBScrollText.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

procedure TDBScrollText.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBScrollText.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound and not FLink.Binding.IsNull then
  begin
    Lines.Text := FLink.Binding.GetText;
  end
  else
  begin
    Lines.Clear;
  end;
end;

function TDBScrollText.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBScrollText.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBScrollText.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBScrollText.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBScrollText.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBScrollText.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

end.
