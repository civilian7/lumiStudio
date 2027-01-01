unit Vcl.DataControls;

// TDBEdit — adds TDataSource/TDataField binding to TEdit (port of VCL TDBEdit).
// TDBCheckBox — adds TDataSource/TDataField binding to TCheckBox (port of VCL TDBCheckBox).

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.Classes,
  System.SysUtils,
  Winapi.Windows,
  Vcl.WinControls,
  Vcl.DBCtrls,
  Data.DB,
  Vcl.Edit,
  Vcl.Mask,
  Vcl.ButtonEdit,
  Vcl.ComboBox,
  Vcl.DateTimePicker,
  Vcl.Memo,
  Vcl.ListBox,
  Vcl.WinXCtrls,
  Vcl.MonthCalendar,
  Vcl.Rating,
  Vcl.ColorButton,
  Vcl.ImageBox,
  System.DataBinding,
  Vcl.DbFieldLink,
  Vcl.Labels,
  Vcl.CheckControls,
  Vcl.RangeControls,
  Vcl.Samples.Spin,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>A one-line box of a field: set <c>DataSource</c> and <c>DataField</c>; typing puts the dataset in Edit state.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBEdit = class(TEdit)
  strict private
    FLink: TDBFieldLink;
    FReverting: Boolean;   // Restoring the screen to the field value because editing is not possible (the restore raises a change notification again)
    procedure ActiveChange(ASender: TObject);
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    function  GetReadOnly: Boolean;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDbReadOnly(AValue: Boolean);
    procedure UpdateData(ASender: TObject);
    procedure UpdateEffectiveReadOnly;
  protected
    procedure DoChange; override;
    procedure KeyPress(var Key: Char); override;
    function TakesComposedText: Boolean; override;
    procedure AskCharacter(var AKey: Char); override;
    procedure DoExit; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Commits what was being typed as a value (without OnExit). See
/// <see cref="TControl.FinishEdit"/>.</summary>
    function FinishEdit: Boolean; override;
    /// <summary>Creates the TFieldDataLink and connects the DataChange/UpdateData/ActiveChange events.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Currently bound field (runtime only). nil if DataSource/DataField are not set or the field is not
    ///   found.</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   Attaches a source other than <c>TDataSet</c> (JSON, XML and so on) directly.
    /// </summary>
    /// <param name="ABinding">Binding to attach. <c>nil</c> returns to the <c>DataSource</c> path.</param>
    /// <remarks>
    ///   When set, <c>DataSource</c>/<c>DataField</c> are ignored — do not mix the two.
    ///   When the source reports a value change, the screen updates automatically (same behavior as the dataset
    ///   path).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Reads the external source's current value into the screen again.</summary>
    procedure RefreshBinding;
  published
    /// <summary>Field name to bind. Finds the field of this name in the DataSource's dataset and links to it.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>TDataSource to bind. Field values are read and edits applied through this data source.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Read-only intent set by the user (delegated to FDataLink.ReadOnly). Actual editability combines this with
    ///   the CanModify state of the dataset/field into the inherited ReadOnly.</summary>
    property ReadOnly: Boolean read GetReadOnly write SetDbReadOnly default False;
  end;

  /// <summary>
  ///   Check box bound to <c>DataSource</c>/<c>DataField</c>. Reads and writes the current record's value; editing
  ///   puts the dataset into <c>Edit</c> state.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TDBCheckBox = class(TCustomCheckBox)
  strict private
    FLink: TDBFieldLink;
    FValueChecked: string;
    FValueUnchecked: string;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    function  GetFieldChecked: Boolean;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    function  IsValueCheckedStored: Boolean;
    function  IsValueUncheckedStored: Boolean;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    /// <summary>Puts the record into edit state and changes it — mouse, space and UIA all pass through here.</summary>
    procedure Toggle; override;
    /// <summary>Moves the field value into the check state — called whenever the record moves or the field changes.</summary>
    procedure ShowFieldValue; virtual;
  public
    /// <summary>Creates the TFieldDataLink, connects the DataChange/UpdateData events and initializes the
    ///   ValueChecked/ValueUnchecked defaults to 'True'/'False'.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Currently bound field (runtime only). nil if DataSource/DataField are not set or the field is not
    ///   found.</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   Attaches a source other than <c>TDataSet</c> (JSON, XML and so on) directly.
    /// </summary>
    /// <param name="ABinding">Binding to attach. <c>nil</c> returns to the <c>DataSource</c> path.</param>
    /// <remarks>
    ///   When set, <c>DataSource</c>/<c>DataField</c> are ignored — do not mix the two.
    ///   When the source reports a value change, the screen updates automatically (same behavior as the dataset
    ///   path).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>Field name to bind. Finds the field of this name in the DataSource's dataset and links to it.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>TDataSource to bind. The check state is read and edits applied through this data source.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>String treated as 'checked' when the field is not ftBoolean (case-insensitive, default 'True').</summary>
    property ValueChecked: string read FValueChecked write FValueChecked stored IsValueCheckedStored;
    /// <summary>String treated as 'unchecked' when the field is not ftBoolean (case-insensitive, default 'False').</summary>
    property ValueUnchecked: string read FValueUnchecked write FValueUnchecked stored IsValueUncheckedStored;
  end;

  /// <summary>
  ///   Button editor bound to <c>DataSource</c>/<c>DataField</c>. Reads and writes the current record's value;
  ///   editing puts the dataset into <c>Edit</c> state.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TDBButtonEdit = class(TButtonEdit)
  strict private
    FLink: TDBFieldLink;
    FReverting: Boolean;   // Restoring the screen to the field value because editing is not possible (the restore raises a change notification again)
    procedure ActiveChange(ASender: TObject);
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    function  GetReadOnly: Boolean;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDbReadOnly(AValue: Boolean);
    procedure UpdateData(ASender: TObject);
    procedure UpdateEffectiveReadOnly;
  protected
    procedure DoChange; override;
    procedure KeyPress(var Key: Char); override;
    function TakesComposedText: Boolean; override;
    procedure AskCharacter(var AKey: Char); override;
    procedure DoExit; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Commits what was being typed as a value (without OnExit). See
/// <see cref="TControl.FinishEdit"/>.</summary>
    function FinishEdit: Boolean; override;
    /// <summary>Creates the TFieldDataLink and connects the DataChange/UpdateData/ActiveChange events.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Currently bound field (runtime only). nil if DataSource/DataField are not set or the field is not
    ///   found.</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   Attaches a source other than <c>TDataSet</c> (JSON, XML and so on) directly.
    /// </summary>
    /// <param name="ABinding">Binding to attach. <c>nil</c> returns to the <c>DataSource</c> path.</param>
    /// <remarks>
    ///   When set, <c>DataSource</c>/<c>DataField</c> are ignored — do not mix the two.
    ///   When the source reports a value change, the screen updates automatically (same behavior as the dataset
    ///   path).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>Field name to bind. Finds the field of this name in the DataSource's dataset and links to it.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>TDataSource to bind. Field values are read and edits applied through this data source.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Read-only intent set by the user (delegated to FDataLink.ReadOnly). Actual editability combines this with
    ///   the CanModify state of the dataset/field into the inherited ReadOnly.</summary>
    property ReadOnly: Boolean read GetReadOnly write SetDbReadOnly default False;
  end;

  /// <summary>
  ///   Spin editor bound to <c>DataSource</c>/<c>DataField</c>. Reads and writes the current record's value; editing
  ///   puts the dataset into <c>Edit</c> state.
  /// </summary>
  /// <remarks><c>Min</c>·<c>Max</c> block values only on the side that is set. If not set, or both set to the same number, there is no range.</remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBSpinEdit = class(TSpinEdit)
  strict private
    FLink: TDBFieldLink;
    FReverting: Boolean;   // Restoring the screen to the field value because editing is not possible (the restore raises a change notification again)
    FUserOnChange: TNotifyEvent;
    procedure ActiveChange(ASender: TObject);
    procedure BeginChange;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    function  GetReadOnly: Boolean;
    procedure InternalOnChange(ASender: TObject);
    function  IsBlank: Boolean;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDbReadOnly(AValue: Boolean);
    procedure UpdateData(ASender: TObject);
    procedure UpdateEffectiveReadOnly;
  protected
    procedure DoChange; override;
    procedure DoExit; override;
    { The record's value is not cut by the 0 of a side that was not set }
    function  HasDefaultLimits: Boolean; override;
    procedure FinishInput; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Commits what was being typed as a value (without OnExit). See
/// <see cref="TControl.FinishEdit"/>.</summary>
    function FinishEdit: Boolean; override;
    /// <summary>Creates the TFieldDataLink, connects the DataChange/UpdateData/ActiveChange events and intercepts the
    ///   inherited OnChange notification point with an internal handler so that the DB update happens when the value
    ///   actually changes (on the SetValue call). The OnChange set by the user is kept separately and still
    ///   called.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Currently bound field (runtime only). nil if DataSource/DataField are not set or the field is not
    ///   found.</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   Attaches a source other than <c>TDataSet</c> (JSON, XML and so on) directly.
    /// </summary>
    /// <param name="ABinding">Binding to attach. <c>nil</c> returns to the <c>DataSource</c> path.</param>
    /// <remarks>
    ///   When set, <c>DataSource</c>/<c>DataField</c> are ignored — do not mix the two.
    ///   When the source reports a value change, the screen updates automatically (same behavior as the dataset
    ///   path).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>Field name to bind. Finds the field of this name in the DataSource's dataset and links to it.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>TDataSource to bind. Field values are read and edits applied through this data source.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Fired when the value actually changes (on the SetValue call). Called after the DB update is done first.
    ///   Warning: this interception works by static type — if you reference this instance through a variable or
    ///   parameter of type TSpinEdit/TCustomEdit and assign OnChange, it writes directly into the ancestor's
    ///   FOnChange field, silently cutting both the DB update and the user handler call. Always reference it as
    ///   type TDBSpinEdit.</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
    /// <summary>Read-only intent set by the user (delegated to FDataLink.ReadOnly). Actual editability combines this with
    ///   the CanModify state of the dataset/field into the inherited ReadOnly.</summary>
    property ReadOnly: Boolean read GetReadOnly write SetDbReadOnly default False;
  end;

  /// <summary>
  ///   Label that shows a field value read-only. Corresponds to VCL <c>TDBText</c>.
  /// </summary>
  /// <remarks>
  ///   Warning: why the name is not <c>TDBLabel</c> — DB controls in this unit are named not by ancestor name but by
  ///   one-to-one correspondence with VCL DB controls (<c>TDBEdit</c>→<c>TDBEdit</c>,
  ///   <c>TDBMemo</c>→<c>TDBMemo</c> …). VCL named the DB version of <c>TLabel</c> <c>TDBText</c>, not
  ///   <c>TDBLabel</c>, so it is <c>Text</c> here too.
  ///   <para>By an ancestor-name rule it stands out as the only non-<c>*Label</c> in the label family
  ///   (<c>TLabel</c>, <c>TLinkLabel</c>), but switching to that axis would also break <see cref="TDBRadioGroup"/>
  ///   — 19 of the 20 already follow the VCL correspondence, so changing would break consistency instead.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBText = class(TCustomLabel)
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
    /// <summary>Creates the TFieldDataLink and connects the DataChange event.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Currently bound field (runtime only). nil if DataSource/DataField are not set or the field is not
    ///   found.</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   Attaches a source other than <c>TDataSet</c> (JSON, XML and so on) directly.
    /// </summary>
    /// <param name="ABinding">Binding to attach. <c>nil</c> returns to the <c>DataSource</c> path.</param>
    /// <remarks>Display only, so no value is written. It updates automatically when the source notifies.</remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>Field name to bind. Finds the field of this name in the DataSource's dataset and shows it in Caption.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>TDataSource to bind. It is a read-only display, so no edits are applied.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
  end;

  /// <summary>
  ///   Date/time picker bound to <c>DataSource</c>/<c>DataField</c>. Reads and writes the current record's value;
  ///   editing puts the dataset into <c>Edit</c> state.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TDBDateTimePicker = class(TDateTimePicker)
  public
    /// <summary>Commits what was typed as the value and puts it into the field (does not <c>Post</c>).</summary>
    function  FinishEdit: Boolean; override;
  strict private
    FLink: TDBFieldLink;
    FReverting: Boolean;   // Restoring the screen to the field value because editing is not possible (the restore raises a change notification again)
    procedure ActiveChange(ASender: TObject);
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    function  GetReadOnly: Boolean;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDbReadOnly(AValue: Boolean);
    procedure UpdateData(ASender: TObject);
    procedure UpdateEffectiveReadOnly;
  protected
    procedure DoChange; override;
    procedure TypingDigit; override;
    procedure DoExit; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the TFieldDataLink and connects the DataChange/UpdateData/ActiveChange events.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Currently bound field (runtime only). nil if DataSource/DataField are not set or the field is not
    ///   found.</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   Attaches a source other than <c>TDataSet</c> (JSON, XML and so on) directly.
    /// </summary>
    /// <param name="ABinding">Binding to attach. <c>nil</c> returns to the <c>DataSource</c> path.</param>
    /// <remarks>
    ///   When set, <c>DataSource</c>/<c>DataField</c> are ignored — do not mix the two.
    ///   When the source reports a value change, the screen updates automatically (same behavior as the dataset
    ///   path).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>Field name to bind. Finds the field of this name in the DataSource's dataset and links to it.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>TDataSource to bind. Field values are read and edits applied through this data source.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Read-only intent set by the user (delegated to FDataLink.ReadOnly). Actual editability combines this with
    ///   the CanModify state of the dataset/field into the inherited ReadOnly.</summary>
    property ReadOnly: Boolean read GetReadOnly write SetDbReadOnly default False;
    /// <summary>Whether Delete can clear the value. Default True — shows the field's NULL as "no value".</summary>
    property AllowEmpty default True;
  protected
    /// <summary>Not written when bound to a field — the value comes from the field.</summary>
    /// <returns>True if it should be written.</returns>
    function  IsDateTimeStored: Boolean; override;
    /// <summary>Not written when bound to a field — off means the field is NULL.</summary>
    /// <returns>True if it should be written.</returns>
    function  IsCheckedStored: Boolean; override;
  end;

  /// <summary>
  ///   Multi-line editor bound to <c>DataSource</c>/<c>DataField</c>. Reads and writes the current record's value;
  ///   editing puts the dataset into <c>Edit</c> state.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TDBMemo = class(TCustomMemo)
  strict private
    FLink: TDBFieldLink;
    FReverting: Boolean;   // Restoring the screen to the field value because editing is not possible (the restore raises a change notification again)
    FUpdatingFromField: Boolean;
    procedure ActiveChange(ASender: TObject);
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    function  GetReadOnly: Boolean;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDbReadOnly(AValue: Boolean);
    procedure UpdateData(ASender: TObject);
    procedure UpdateEffectiveReadOnly;
  protected
    procedure DoChange; override;
    procedure DoExit; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Commits what was being typed as a value (without OnExit). See
/// <see cref="TControl.FinishEdit"/>.</summary>
    function FinishEdit: Boolean; override;
    /// <summary>Creates the TFieldDataLink and connects the DataChange/UpdateData/ActiveChange events.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Currently bound field (runtime only). nil if DataSource/DataField are not set or the field is not
    ///   found.</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   Attaches a source other than <c>TDataSet</c> (JSON, XML and so on) directly.
    /// </summary>
    /// <param name="ABinding">Binding to attach. <c>nil</c> returns to the <c>DataSource</c> path.</param>
    /// <remarks>
    ///   When set, <c>DataSource</c>/<c>DataField</c> are ignored — do not mix the two.
    ///   When the source reports a value change, the screen updates automatically (same behavior as the dataset
    ///   path).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>Field name to bind. Finds the field of this name in the DataSource's dataset and links to it.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>TDataSource to bind. Field values are read and edits applied through this data source.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Read-only intent set by the user (delegated to FDataLink.ReadOnly). Actual editability combines this with
    ///   the CanModify state of the dataset/field into the inherited ReadOnly.</summary>
    property ReadOnly: Boolean read GetReadOnly write SetDbReadOnly default False;
  end;

  /// <summary>
  ///   Combo box bound to <c>DataSource</c>/<c>DataField</c>. Reads and writes the current record's value; editing
  ///   puts the dataset into <c>Edit</c> state.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TDBComboBox = class(TCustomComboBox)
  strict private
    FLink: TDBFieldLink;
    FReverting: Boolean;   // Restoring the screen to the field value because editing is not possible (the restore raises a change notification again)
    FUpdatingFromField: Boolean;
    FUserOnChange: TComboChangeEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure InternalOnChange(ASender: TObject);
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
  protected
    procedure ItemsReloaded; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the TFieldDataLink, connects the DataChange/UpdateData events and intercepts the inherited
    ///   OnChange notification point with an internal handler. The OnChange set by the user is kept separately and
    ///   still called.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Currently bound field (runtime only). nil if DataSource/DataField are not set or the field is not
    ///   found.</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   Attaches a source other than <c>TDataSet</c> (JSON, XML and so on) directly.
    /// </summary>
    /// <param name="ABinding">Binding to attach. <c>nil</c> returns to the <c>DataSource</c> path.</param>
    /// <remarks>
    ///   When set, <c>DataSource</c>/<c>DataField</c> are ignored — do not mix the two.
    ///   When the source reports a value change, the screen updates automatically (same behavior as the dataset
    ///   path).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>Field name to bind. Finds the field of this name in the DataSource's dataset and links to it.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>TDataSource to bind. Value (stored value) is read and edits applied through this data source.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Fired when the selection actually changes. Called after the DB update is done first.</summary>
    property OnChange: TComboChangeEvent read FUserOnChange write FUserOnChange;
    property OnPaintItem;
    property OnDrawItem;
    property OnMeasureItem;
  end;

  /// <summary>
  ///   Group that picks a field value with radio items. Corresponds to VCL <c>TDBRadioGroup</c>.
  /// </summary>
  /// <remarks>
  ///   Warning: the ancestor is <c>TRadioButtonGroup</c> but the name is <c>TDBRadioGroup</c> — it follows the VCL
  ///   counterpart name for the same reason as <see cref="TDBText"/>.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBRadioGroup = class(TRadioButtonGroup)
  strict private
    FLink: TDBFieldLink;
    FReverting: Boolean;   // Restoring the screen to the field value because editing is not possible (the restore raises a change notification again)
    FUserOnChange: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure InternalOnChange(ASender: TObject);
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
  protected
    procedure ItemsChanged(Sender: TObject; AItem: TCollectionItem); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the TFieldDataLink, connects the DataChange/UpdateData events and intercepts the inherited
    ///   OnChange notification point with an internal handler. The OnChange set by the user is kept separately and
    ///   still called.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Currently bound field (runtime only). nil if DataSource/DataField are not set or the field is not
    ///   found.</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   Attaches a source other than <c>TDataSet</c> (JSON, XML and so on) directly.
    /// </summary>
    /// <param name="ABinding">Binding to attach. <c>nil</c> returns to the <c>DataSource</c> path.</param>
    /// <remarks>
    ///   When set, <c>DataSource</c>/<c>DataField</c> are ignored — do not mix the two.
    ///   When the source reports a value change, the screen updates automatically (same behavior as the dataset
    ///   path).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>Field name to bind. Finds the field of this name in the DataSource's dataset and links to it.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>TDataSource to bind. Value (stored value) is read and edits applied through this data source.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Fired when the selection changes. Called after the DB update is done first.</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>
  ///   List box bound to <c>DataSource</c>/<c>DataField</c>. Reads and writes the current record's value; editing
  ///   puts the dataset into <c>Edit</c> state.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TDBListBox = class(TCustomListBox)
  strict private
    FLink: TDBFieldLink;
    FReverting: Boolean;   // Restoring the screen to the field value because editing is not possible (the restore raises a change notification again)
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
  protected
    { Warning: interception is not done by assigning an event — the component would then occupy the OnSelect slot the
      user will use. The virtual dispatcher is overridden to apply to the DB first and then pass it on. }
    procedure DoSelect(AIndex: Integer); override;
    procedure ItemsReloaded; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the TFieldDataLink and connects the DataChange/UpdateData events.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Currently bound field (runtime only). nil if DataSource/DataField are not set or the field is not
    ///   found.</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   Attaches a source other than <c>TDataSet</c> (JSON, XML and so on) directly.
    /// </summary>
    /// <param name="ABinding">Binding to attach. <c>nil</c> returns to the <c>DataSource</c> path.</param>
    /// <remarks>
    ///   When set, <c>DataSource</c>/<c>DataField</c> are ignored — do not mix the two.
    ///   When the source reports a value change, the screen updates automatically (same behavior as the dataset
    ///   path).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>Field name to bind. Finds the field of this name in the DataSource's dataset and links to it.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>TDataSource to bind. Value (stored value) is read and edits applied through this data source.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
  end;

  /// <summary>Image control adding TDataSource/TDataField binding to TImageBox (port of VCL TDBImage).
  ///   Reads and shows the bytes of a BLOB (graphic) field; when a new image is given by loading
  ///   (LoadFromFile/Execute/double-click), it puts the dataset into edit mode and writes it to the field. If the
  ///   dataset cannot be edited (CanModify=False), interactive loading is blocked automatically.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBImage = class(TImageBox)
  strict private
    FLink: TDBFieldLink;
    procedure ActiveChange(ASender: TObject);
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
    procedure UpdateEffectiveReadOnly;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure SetImageData(const ABytes: TBytes); override;
  public
    /// <summary>Creates the TFieldDataLink and connects the DataChange/UpdateData/ActiveChange events.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Currently bound field (runtime only). nil if DataSource/DataField are not set or the field is not
    ///   found.</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   Attaches a source other than <c>TDataSet</c> (JSON, XML and so on) directly.
    /// </summary>
    /// <param name="ABinding">Binding to attach. <c>nil</c> returns to the <c>DataSource</c> path.</param>
    /// <remarks>
    ///   When set, <c>DataSource</c>/<c>DataField</c> are ignored — do not mix the two.
    ///   When the source reports a value change, the screen updates automatically (same behavior as the dataset
    ///   path).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>Field name to bind. Finds the BLOB (graphic) field of this name in the DataSource's dataset, reads its
    ///   bytes to show as an image, and writes loaded images to this field.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>TDataSource to bind. The image is read and edits applied through this data source.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
  end;

  /// <summary>Data-aware switch adding TDataSource/TDataField binding to TSwitch.
  ///   Links a Boolean field and Checked both ways.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBSwitch = class(TSwitch)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FUserOnChange: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure InternalOnChange(ASender: TObject);
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the TFieldDataLink, connects the DataChange/UpdateData events and intercepts the inherited
    ///   OnChange with an internal handler.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Currently bound field (runtime only).</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   Attaches a source other than <c>TDataSet</c> (JSON, XML and so on) directly.
    /// </summary>
    /// <param name="ABinding">Binding to attach. <c>nil</c> returns to the <c>DataSource</c> path.</param>
    /// <remarks>
    ///   When set, <c>DataSource</c>/<c>DataField</c> are ignored — do not mix the two.
    ///   When the source reports a value change, the screen updates automatically (same behavior as the dataset
    ///   path).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>Boolean field name to bind.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>TDataSource to bind.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Fired when the value changes. Called after the DB update is done first.</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>Data-aware calendar adding TDataSource/TDataField binding to TMonthCalendar.
  ///   Links a date field and Date both ways.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBMonthCalendar = class(TMonthCalendar)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FUserOnDateChange: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure InternalDateChange(ASender: TObject);
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
  protected
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the TFieldDataLink, connects the DataChange/UpdateData events and intercepts the inherited
    ///   OnDateChange with an internal handler.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Currently bound field (runtime only).</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   Attaches a source other than <c>TDataSet</c> (JSON, XML and so on) directly.
    /// </summary>
    /// <param name="ABinding">Binding to attach. <c>nil</c> returns to the <c>DataSource</c> path.</param>
    /// <remarks>
    ///   When set, <c>DataSource</c>/<c>DataField</c> are ignored — do not mix the two.
    ///   When the source reports a value change, the screen updates automatically (same behavior as the dataset
    ///   path).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>Date field name to bind.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>TDataSource to bind.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Fired when the date changes. Called after the DB update is done first.</summary>
    property OnDateChange: TNotifyEvent read FUserOnDateChange write FUserOnDateChange;
  end;

  /// <summary>Data-aware rating adding TDataSource/TDataField binding to TRating.
  ///   Links an integer field and Value both ways.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBRating = class(TRating)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FUserOnChange: TNotifyEvent;
    procedure ActiveChange(ASender: TObject);
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    function  GetReadOnly: Boolean;
    procedure InternalOnChange(ASender: TObject);
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDbReadOnly(AValue: Boolean);
    procedure UpdateData(ASender: TObject);
    procedure UpdateEffectiveReadOnly;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the TFieldDataLink, connects DataChange/UpdateData/ActiveChange and intercepts the inherited
    ///   OnChange with an internal handler.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Currently bound field (runtime only).</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   Attaches a source other than <c>TDataSet</c> (JSON, XML and so on) directly.
    /// </summary>
    /// <param name="ABinding">Binding to attach. <c>nil</c> returns to the <c>DataSource</c> path.</param>
    /// <remarks>
    ///   When set, <c>DataSource</c>/<c>DataField</c> are ignored — do not mix the two.
    ///   When the source reports a value change, the screen updates automatically (same behavior as the dataset
    ///   path).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>Integer field name to bind.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>TDataSource to bind.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Fired when the value changes. Called after the DB update is done first.</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
    /// <summary>User's read-only intent (combined with CanModify into the inherited ReadOnly).</summary>
    property ReadOnly: Boolean read GetReadOnly write SetDbReadOnly default False;
  end;

  /// <summary>Data-aware mask editor adding TDataSource/TDataField binding to TMaskEdit.
  ///   Links Text and the field (AsString) both ways (same pattern as the VCL TDBEdit port — follows TDBEdit).</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBMaskEdit = class(TMaskEdit)
  strict private
    FLink: TDBFieldLink;
    FReverting: Boolean;   // Restoring the screen to the field value because editing is not possible (the restore raises a change notification again)
    procedure ActiveChange(ASender: TObject);
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    function  GetReadOnly: Boolean;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDbReadOnly(AValue: Boolean);
    procedure UpdateData(ASender: TObject);
    procedure UpdateEffectiveReadOnly;
  protected
    procedure DoChange; override;
    procedure DoExit; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Commits what was being typed as a value (without OnExit). See
/// <see cref="TControl.FinishEdit"/>.</summary>
    function FinishEdit: Boolean; override;
    /// <summary>Creates the TFieldDataLink and connects the DataChange/UpdateData/ActiveChange events.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Currently bound field (runtime only). nil if DataSource/DataField are not set or the field is not
    ///   found.</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   Attaches a source other than <c>TDataSet</c> (JSON, XML and so on) directly.
    /// </summary>
    /// <param name="ABinding">Binding to attach. <c>nil</c> returns to the <c>DataSource</c> path.</param>
    /// <remarks>
    ///   When set, <c>DataSource</c>/<c>DataField</c> are ignored — do not mix the two.
    ///   When the source reports a value change, the screen updates automatically (same behavior as the dataset
    ///   path).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>Field name to bind. Finds the field of this name in the DataSource's dataset and links to it.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>TDataSource to bind. Field values are read and edits applied through this data source.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Read-only intent set by the user (delegated to FDataLink.ReadOnly). Actual editability combines this with
    ///   the CanModify state of the dataset/field into the inherited ReadOnly.</summary>
    property ReadOnly: Boolean read GetReadOnly write SetDbReadOnly default False;
  end;

  /// <summary>Data-aware combo editor adding TDataSource/TDataField binding to TComboBox.
  ///   Links Text and the field (AsString) both ways (same pattern as the VCL TDBEdit port — follows TDBEdit).</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBComboEdit = class(TComboBox)
  strict private
    FLink: TDBFieldLink;
    FReverting: Boolean;   // Restoring the screen to the field value because editing is not possible (the restore raises a change notification again)
    procedure ActiveChange(ASender: TObject);
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    function  GetReadOnly: Boolean;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDbReadOnly(AValue: Boolean);
    procedure UpdateData(ASender: TObject);
    procedure UpdateEffectiveReadOnly;
  protected
    procedure DoChange; override;
    procedure DoExit; override;
    function  KeepsTextOnReload(AItemIndex: Integer): Boolean; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Commits what was being typed as a value (without OnExit). See
/// <see cref="TControl.FinishEdit"/>.</summary>
    function FinishEdit: Boolean; override;
    /// <summary>Creates the TFieldDataLink and connects the DataChange/UpdateData/ActiveChange events.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Currently bound field (runtime only). nil if DataSource/DataField are not set or the field is not
    ///   found.</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   Attaches a source other than <c>TDataSet</c> (JSON, XML and so on) directly.
    /// </summary>
    /// <param name="ABinding">Binding to attach. <c>nil</c> returns to the <c>DataSource</c> path.</param>
    /// <remarks>
    ///   When set, <c>DataSource</c>/<c>DataField</c> are ignored — do not mix the two.
    ///   When the source reports a value change, the screen updates automatically (same behavior as the dataset
    ///   path).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>Field name to bind. Finds the field of this name in the DataSource's dataset and links to it.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>TDataSource to bind. Field values are read and edits applied through this data source.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Read-only intent set by the user (delegated to FDataLink.ReadOnly). Actual editability combines this with
    ///   the CanModify state of the dataset/field into the inherited ReadOnly.</summary>
    property ReadOnly: Boolean read GetReadOnly write SetDbReadOnly default False;
    /// <summary>Input style. Default <c>cbsDropDown</c> — values not in the list can be typed too.</summary>
    property Style default cbsDropDown;
  end;

  /// <summary>Data-aware slider adding TDataSource/TDataField binding to TSlider.
  ///   Links Position (Integer) and a numeric field both ways. The field value is clamped to the slider's Min/Max
  ///   automatically (SetPosition handles it with EnsureRange).</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBSlider = class(TSlider)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FUserOnChange: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure InternalOnChange(ASender: TObject);
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the TFieldDataLink, connects the DataChange/UpdateData events and intercepts the inherited
    ///   OnChange with an internal handler. The OnChange set by the user is kept separately and still called.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Currently bound field (runtime only).</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   Attaches a source other than <c>TDataSet</c> (JSON, XML and so on) directly.
    /// </summary>
    /// <param name="ABinding">Binding to attach. <c>nil</c> returns to the <c>DataSource</c> path.</param>
    /// <remarks>
    ///   When set, <c>DataSource</c>/<c>DataField</c> are ignored — do not mix the two.
    ///   When the source reports a value change, the screen updates automatically (same behavior as the dataset
    ///   path).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>Numeric field name to bind.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>TDataSource to bind.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Fired when Position changes. Called after the DB update is done first.</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>Data-aware color button adding TDataSource/TDataField binding to TColorButton.
  ///   Links Color (TColor) and an integer field (AsInteger) both ways (TColor = integer).</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBColorButton = class(TColorButton)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FUserOnChange: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure InternalOnChange(ASender: TObject);
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure UpdateData(ASender: TObject);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the TFieldDataLink, connects the DataChange/UpdateData events and intercepts the inherited
    ///   OnChange with an internal handler. The OnChange set by the user is kept separately and still called.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Currently bound field (runtime only).</summary>
    property Field: TField read GetField;

    /// <summary>
    ///   Attaches a source other than <c>TDataSet</c> (JSON, XML and so on) directly.
    /// </summary>
    /// <param name="ABinding">Binding to attach. <c>nil</c> returns to the <c>DataSource</c> path.</param>
    /// <remarks>
    ///   When set, <c>DataSource</c>/<c>DataField</c> are ignored — do not mix the two.
    ///   When the source reports a value change, the screen updates automatically (same behavior as the dataset
    ///   path).
    /// </remarks>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>Integer (color) field name to bind.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>TDataSource to bind.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Fired when the color changes. Called after the DB update is done first.</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

implementation

{$REGION 'uses'}
uses
  Data.MemoryDataSet;   // TMemoryDataSet - registered with the controls (the form file's Data Access)
{$ENDREGION}

{$REGION 'TDBEdit'}

constructor TDBEdit.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData, ActiveChange);
end;

procedure TDBEdit.ActiveChange(ASender: TObject);
begin
  UpdateEffectiveReadOnly;
end;

procedure TDBEdit.DataChange(ASender: TObject);
begin
  { 주의: 소스는 IFieldBinding 하나로만 만진다 — TField 를 직접 보면 JSON·XML 소스가
    붙을 때 이 컨트롤을 다시 고쳐야 한다. }
  var LBinding := FLink.Binding;

  if (LBinding <> nil) and LBinding.IsBound then
  begin
    MaxLength := FLink.TextLimit(MaxLength);
    SetText(LBinding.GetText);
  end
  else
  begin
    SetText('');

    if (csDesigning in ComponentState) and (FLink.DataField <> '') then
    begin
      Placeholder := '[' + FLink.DataField + ']';
    end;
  end;

  UpdateEffectiveReadOnly;
end;

{ a field of numbers: a composition would take the place of the value, and then be refused }
function TDBEdit.TakesComposedText: Boolean;
begin
  Result := inherited TakesComposedText and FLink.TakesChar(#$AC00);
end;

procedure TDBEdit.AskCharacter(var AKey: Char);
begin
  if not FLink.TakesChar(AKey) then
  begin
    MessageBeep(0);
    AKey := #0;
    Exit;
  end;

  inherited;
end;

procedure TDBEdit.KeyPress(var Key: Char);
begin
  if not FLink.TakesChar(Key) then
  begin
    MessageBeep(0);
    Key := #0;
  end;

  inherited;
end;

procedure TDBEdit.DoChange;
begin
  inherited DoChange;

  var LBinding := FLink.Binding;
  if (LBinding = nil) or not LBinding.IsBound then
  begin
    Exit;
  end;

  { 편집을 못 여는 소스(읽기전용 XML 등)면 조용히 물러난다 — 예외가 아니라. }
  if LBinding.BeginEdit then
  begin
    LBinding.MarkModified;
  end
  else
  if not FReverting then
  begin
    // 편집할 수 없는 레코드다(읽기 전용·AutoEdit 꺼짐) — 저장되지 않을 값을 화면에 남기지 않는다.
    FReverting := True;
    try
      DataChange(Self);
    finally
      FReverting := False;
    end;
  end;
end;

function TDBEdit.FinishEdit: Boolean;
begin
  Result := inherited FinishEdit;
  FLink.FinishEdit;
end;

procedure TDBEdit.DoExit;
begin
  var LBinding := FLink.Binding;

  if (LBinding <> nil) and LBinding.IsEditing then
  begin
    try
      LBinding.CommitRecord;
    except
      // 필드 검증 실패 시 포커스를 이 컨트롤에 붙잡아두고 값을 선택 상태로 남긴다(VCL TDBEdit.CMExit 동일 동작).
      SelectAll;
      SetFocus;
      raise;
    end;
  end;

  inherited DoExit;
end;

function TDBEdit.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBEdit.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBEdit.GetField: TField;
begin
  Result := FLink.Field;
end;

function TDBEdit.GetReadOnly: Boolean;
begin
  Result := FLink.ReadOnly;
end;

procedure TDBEdit.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBEdit.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);
  RefreshBinding;
end;

procedure TDBEdit.RefreshBinding;
begin
  { 데이터셋 경로와 같은 갱신 코드를 탄다 — 두 벌을 만들지 않는다. }
  DataChange(Self);
end;

procedure TDBEdit.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBEdit.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBEdit.SetDbReadOnly(AValue: Boolean);
begin
  FLink.ReadOnly := AValue;
  UpdateEffectiveReadOnly;
end;

procedure TDBEdit.UpdateData(ASender: TObject);
begin
  var LBinding := FLink.Binding;
  if (LBinding <> nil) and LBinding.IsBound then
  begin
    LBinding.SetText(Text);
  end;
end;

procedure TDBEdit.UpdateEffectiveReadOnly;
begin
  { DataSource 미연결(순수 TEdit 용도)이면 CanModify(항상 False)를 섞지 않고
    사용자가 설정한 ReadOnly 만 반영한다. }
  if FLink.DataSource = nil then
  begin
    SetReadOnly(FLink.ReadOnly);

    Exit;
  end;

  { 주의: <b>사용자 의도(FLink.ReadOnly)를 반드시 섞는다.</b> CanModify 만 보면
    앱이 <c>ReadOnly := True</c> 로 잠가도 <b>다음 데이터 이벤트(레코드 이동·데이터셋
    오픈·필터 변경)에 풀린다</b> — 이 메서드가 그때마다 불리기 때문이다.
    주의: 증상이 드러나지 않는다 — GetReadOnly 는 FLink.ReadOnly 를 읽으므로
    <b>프로퍼티는 True 를 돌려주면서 실제로는 편집된다</b>. }
  var LBinding := FLink.Binding;
  SetReadOnly(FLink.ReadOnly or (LBinding = nil) or not LBinding.CanModify);
end;

{$ENDREGION}

{$REGION 'TDBCheckBox'}

function TDBCheckBox.IsValueUncheckedStored: Boolean;
begin
  Result := (csAncestor in ComponentState) or (FValueUnchecked <> 'False');
end;

function TDBCheckBox.IsValueCheckedStored: Boolean;
begin
  Result := (csAncestor in ComponentState) or (FValueChecked <> 'True');
end;

constructor TDBCheckBox.Create(AOwner: TComponent);
begin
  inherited;

  FValueChecked := 'True';
  FValueUnchecked := 'False';

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBCheckBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDBCheckBox.DataChange(ASender: TObject);
begin
  ShowFieldValue;
end;

procedure TDBCheckBox.ShowFieldValue;
begin
  Checked := GetFieldChecked;
end;

function TDBCheckBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBCheckBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBCheckBox.GetField: TField;
begin
  Result := FLink.Field;
end;

function TDBCheckBox.GetFieldChecked: Boolean;
begin
  Result := False;

  if not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  if FLink.Binding.IsNull then
  begin
    Exit;
  end;

  if FLink.Binding.FieldInfo.DataType = dtBoolean then
  begin
    Result := FLink.Binding.GetAsBoolean;
  end
  else
  begin
    Result := SameText(FLink.Binding.GetText, FValueChecked);
  end;
end;

procedure TDBCheckBox.Toggle;
begin
  if not FLink.Binding.IsBound then
  begin
    inherited;
    Exit;
  end;

  { 편집할 수 없는 레코드면 바뀌지 않는다. 고쳤다는 표시는 OnClick 보다 먼저다 — 처리기가 바로 저장할 수 있다. }
  if not FLink.Binding.BeginEdit then
  begin
    Exit;
  end;
  FLink.Binding.MarkModified;

  inherited;
end;

procedure TDBCheckBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBCheckBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBCheckBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBCheckBox.UpdateData(ASender: TObject);
begin
  if FLink.Binding.FieldInfo.DataType = dtBoolean then
  begin
    FLink.Binding.SetAsBoolean(Checked);
  end
  else
  if Checked then
  begin
    FLink.Binding.SetText(FValueChecked);
  end
  else
  begin
    FLink.Binding.SetText(FValueUnchecked);
  end;
end;

{$ENDREGION}

{$REGION 'TDBButtonEdit'}

constructor TDBButtonEdit.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData, ActiveChange);
end;

procedure TDBButtonEdit.ActiveChange(ASender: TObject);
begin
  UpdateEffectiveReadOnly;
end;

procedure TDBButtonEdit.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDBButtonEdit.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound then
  begin
    MaxLength := FLink.TextLimit(MaxLength);
    SetText(FLink.Binding.GetText);
  end
  else
  begin
    SetText('');

    if (csDesigning in ComponentState) and (FLink.DataField <> '') then
    begin
      Placeholder := '[' + FLink.DataField + ']';
    end;
  end;

  UpdateEffectiveReadOnly;
end;

{ a field of numbers: a composition would take the place of the value, and then be refused }
function TDBButtonEdit.TakesComposedText: Boolean;
begin
  Result := inherited TakesComposedText and FLink.TakesChar(#$AC00);
end;

procedure TDBButtonEdit.AskCharacter(var AKey: Char);
begin
  if not FLink.TakesChar(AKey) then
  begin
    MessageBeep(0);
    AKey := #0;
    Exit;
  end;

  inherited;
end;

procedure TDBButtonEdit.KeyPress(var Key: Char);
begin
  if not FLink.TakesChar(Key) then
  begin
    MessageBeep(0);
    Key := #0;
  end;

  inherited;
end;

procedure TDBButtonEdit.DoChange;
begin
  inherited DoChange;

  if FLink.Binding.IsBound then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end
    else
    if not FReverting then
    begin
      // 편집할 수 없는 레코드다(읽기 전용·AutoEdit 꺼짐) — 저장되지 않을 값을 화면에 남기지 않는다.
      FReverting := True;
      try
        DataChange(Self);
      finally
        FReverting := False;
      end;
    end;
  end;
end;

function TDBButtonEdit.FinishEdit: Boolean;
begin
  Result := inherited FinishEdit;
  FLink.FinishEdit;
end;

procedure TDBButtonEdit.DoExit;
begin
  if FLink.Binding.IsEditing then
  begin
    try
      FLink.Binding.CommitRecord;
    except
      SelectAll;
      SetFocus;
      raise;
    end;
  end;

  inherited DoExit;
end;

function TDBButtonEdit.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBButtonEdit.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBButtonEdit.GetField: TField;
begin
  Result := FLink.Field;
end;

function TDBButtonEdit.GetReadOnly: Boolean;
begin
  Result := FLink.ReadOnly;
end;

procedure TDBButtonEdit.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBButtonEdit.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBButtonEdit.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBButtonEdit.SetDbReadOnly(AValue: Boolean);
begin
  FLink.ReadOnly := AValue;
  UpdateEffectiveReadOnly;
end;

procedure TDBButtonEdit.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetText(Text);
end;

procedure TDBButtonEdit.UpdateEffectiveReadOnly;
begin
  if FLink.DataSource = nil then
  begin
    SetReadOnly(FLink.ReadOnly);

    Exit;
  end;

  { 주의: 사용자 의도를 섞는 이유는 TDBEdit.UpdateEffectiveReadOnly 참조.
    Binding 검사는 방어다 — 이 경로에서는 실제로 nil 이 아니다. GetDataSource 가
    FDataLink.DataSource 를 읽으므로 위의 DataSource 검사를 통과했다면 FDataLink 가 있고,
    그러면 GetBinding 이 FBinding 을 만들어 돌려준다. TDBEdit 과 형태를 맞춰 둔다. }
  var LBinding := FLink.Binding;
  SetReadOnly(FLink.ReadOnly or (LBinding = nil) or not LBinding.CanModify);
end;

{$ENDREGION}

{$REGION 'TDBSpinEdit'}

constructor TDBSpinEdit.Create(AOwner: TComponent);
begin
  inherited;

  FOnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData, ActiveChange);
end;

procedure TDBSpinEdit.ActiveChange(ASender: TObject);
begin
  UpdateEffectiveReadOnly;
end;

procedure TDBSpinEdit.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDBSpinEdit.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound then
  begin
    { 주의: 글자와 함께 값도 맞춘다. 증감 단추·휠은 글자가 아니라 값에서 더하고 빼므로, 글자만 넣으면
      레코드 값이 50 인데 ▲ 가 51 이 아니라 앞 레코드의 값 + 1 을 쓴다. }
    if not FLink.Binding.IsNull then
    begin
      SyncValue(FLink.Binding.GetAsFloat);
    end;

    { 취소한 뒤 칸을 떠나며 다시 고치기 시작하지 않게 }
    ForgetTyped;
    SetText(FLink.Binding.GetText);
    ForgetTyped;
  end
  else
  begin
    SetText('');

    if (csDesigning in ComponentState) and (FLink.DataField <> '') then
    begin
      Placeholder := '[' + FLink.DataField + ']';
    end;
  end;

  UpdateEffectiveReadOnly;
end;

function TDBSpinEdit.FinishEdit: Boolean;
begin
  Result := inherited FinishEdit;
  if Result then
  begin
    FLink.FinishEdit;
  end;
end;

function TDBSpinEdit.HasDefaultLimits: Boolean;
begin
  Result := False;
end;

function TDBSpinEdit.IsBlank: Boolean;
begin
  var LText := string(Text).Trim;
  Result := (LText = '') or (LText = '-');
end;

{ 고치기 시작한다. 편집할 수 없는 레코드면 화면을 되돌린다 }
procedure TDBSpinEdit.BeginChange;
begin
  if not FLink.Binding.IsBound then
  begin
    Exit;
  end;

  if FLink.Binding.BeginEdit then
  begin
    FLink.Binding.MarkModified;
  end
  else
  if not FReverting then
  begin
    // 편집할 수 없는 레코드다(읽기 전용·AutoEdit 꺼짐) — 저장되지 않을 값을 화면에 남기지 않는다.
    FReverting := True;
    try
      DataChange(Self);
    finally
      FReverting := False;
    end;
  end;
end;

procedure TDBSpinEdit.DoChange;
begin
  inherited DoChange;

  { 치는 즉시 편집을 시작한다. OnChange 는 칸을 떠날 때 오므로, 그때까지 미루면 단축키로 저장할 때 친 값이 빠진다. }
  BeginChange;
end;

procedure TDBSpinEdit.FinishInput;
begin
  { 비운 칸은 필드의 값을 다시 보인다. 치다 지운 숫자나 앞 레코드의 값이 남아 저장되지 않게 }
  var LIsBlank := FLink.Binding.IsBound and IsBlank;
  inherited FinishInput;

  if not LIsBlank then
  begin
    Exit;
  end;

  if FLink.DataLink.IsModified then
  begin
    FLink.DataLink.Reset;
  end
  else
  begin
    DataChange(Self);
  end;
end;

procedure TDBSpinEdit.DoExit;
begin
  // TSpinEdit.DoExit 가 텍스트->Value 파싱(SetValue 경유, 아래 InternalOnChange 트리거)을
  // 그 안에서 수행하므로, FLink 반영 여부를 확인하려면 inherited 를 먼저 호출해야 한다.
  inherited DoExit;

  if FLink.Binding.IsEditing then
  begin
    try
      FLink.Binding.CommitRecord;
    except
      SelectAll;
      SetFocus;
      raise;
    end;
  end;
end;

function TDBSpinEdit.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBSpinEdit.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBSpinEdit.GetField: TField;
begin
  Result := FLink.Field;
end;

function TDBSpinEdit.GetReadOnly: Boolean;
begin
  Result := FLink.ReadOnly;
end;

procedure TDBSpinEdit.InternalOnChange(ASender: TObject);
begin
  BeginChange;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

procedure TDBSpinEdit.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBSpinEdit.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBSpinEdit.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBSpinEdit.SetDbReadOnly(AValue: Boolean);
begin
  FLink.ReadOnly := AValue;
  UpdateEffectiveReadOnly;
end;

procedure TDBSpinEdit.UpdateData(ASender: TObject);
begin
  if not CheckTyped(False) then
  begin
    DatabaseError(RuleError);
  end;

  { 칸을 떠날 때처럼 범위에 맞추고 OnChange 를 낸 값을 넣는다. 비운 칸은 필드의 값으로 돌아간다 }
  var LIsBlank := IsBlank;
  FinishInput;
  if not LIsBlank then
  begin
    FLink.Binding.SetText(Text);
  end;
end;

procedure TDBSpinEdit.UpdateEffectiveReadOnly;
begin
  if FLink.DataSource = nil then
  begin
    SetReadOnly(FLink.ReadOnly);

    Exit;
  end;

  { 사용자 의도를 섞는 이유는 TDBEdit, Binding 검사가 방어인 이유는 TDBButtonEdit 참조. }
  var LBinding := FLink.Binding;
  SetReadOnly(FLink.ReadOnly or (LBinding = nil) or not LBinding.CanModify);
end;

{$ENDREGION}

{$REGION 'TDBText'}

constructor TDBText.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

procedure TDBText.DataChange(ASender: TObject);
begin
  { 소스는 IFieldBinding 하나로만 만진다 — TField 를 직접 보면 JSON·XML 소스가
    붙을 때 이 컨트롤을 다시 고쳐야 한다. }
  var LBinding := FLink.Binding;

  if (LBinding <> nil) and LBinding.IsBound then
  begin
    Caption := LBinding.GetText;
  end
  else
  begin
    Caption := '';
  end;
end;

function TDBText.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBText.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBText.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBText.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBText.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);
  DataChange(Self);
end;

procedure TDBText.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBText.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDBDateTimePicker'}

constructor TDBDateTimePicker.Create(AOwner: TComponent);
begin
  inherited;

  // 필드는 NULL 일 수 있다 — Delete 로 비울 수 있게 한다.
  AllowEmpty := True;
  FLink.Setup(Self, DataChange, UpdateData, ActiveChange);
end;

procedure TDBDateTimePicker.ActiveChange(ASender: TObject);
begin
  UpdateEffectiveReadOnly;
end;

procedure TDBDateTimePicker.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

function TDBDateTimePicker.IsDateTimeStored: Boolean;
begin
  Result := (not FLink.Binding.IsBound) and inherited IsDateTimeStored;
end;

function TDBDateTimePicker.IsCheckedStored: Boolean;
begin
  Result := (not FLink.Binding.IsBound) and inherited IsCheckedStored;
end;

procedure TDBDateTimePicker.DataChange(ASender: TObject);
begin
  { 다른 레코드로 옮겼을 수 있다 — 치던 숫자가 거기 들어가지 않게 한다. }
  if FLink.Binding.IsBound and not FLink.Binding.IsEditing then
  begin
    DropTyped;
  end;

  { 주의: NULL 은 「값 없음」으로 보인다. 날짜로 읽으면 1899-12-30 이 나오고, 그대로 저장하면 그 날짜가 들어간다.
    채우기 시작하면 오늘에서 출발한다 — 앞 레코드의 날짜가 이 레코드로 옮겨 오지 않게. }
  if FLink.Binding.IsBound then
  begin
    if FLink.Binding.IsNull then
    begin
      ClearTo(if Kind = dtkDate then System.SysUtils.Date else System.SysUtils.Now);
    end
    else
    begin
      { a date outside MinDate and MaxDate is the record's all the same: shown as another one, the user would take that
        for it, and editing would save it }
      ShowStored(FLink.Binding.GetAsDateTime);
    end;
  end;

  UpdateEffectiveReadOnly;
end;

procedure TDBDateTimePicker.DoChange;
begin
  inherited DoChange;

  if FLink.Binding.IsBound then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end
    else
    if not FReverting then
    begin
      // 편집할 수 없는 레코드다(읽기 전용·AutoEdit 꺼짐) — 저장되지 않을 값을 화면에 남기지 않는다.
      FReverting := True;
      try
        DataChange(Self);
      finally
        FReverting := False;
      end;
    end;
  end;
end;

function TDBDateTimePicker.FinishEdit: Boolean;
begin
  Result := inherited FinishEdit;
  if Result then
  begin
    FLink.FinishEdit;
  end;
end;

procedure TDBDateTimePicker.TypingDigit;
begin
  { 치던 숫자가 남아 있는 채로 Post 하면 UpdateData 가 마저 넣도록 }
  if FLink.Binding.IsBound and FLink.Binding.BeginEdit then
  begin
    FLink.Binding.MarkModified;
  end;
end;

procedure TDBDateTimePicker.DoExit;
begin
  { 치던 숫자까지 필드에 들어가도록 먼저 }
  FinishTyping;

  if FLink.Binding.IsEditing then
  begin
    try
      FLink.Binding.CommitRecord;
    except
      // TDateTimePicker 에는 SelectAll 이 없다 — 포커스만 되돌린다.
      SetFocus;
      raise;
    end;
  end;

  inherited DoExit;
end;

function TDBDateTimePicker.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBDateTimePicker.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBDateTimePicker.GetField: TField;
begin
  Result := FLink.Field;
end;

function TDBDateTimePicker.GetReadOnly: Boolean;
begin
  Result := FLink.ReadOnly;
end;

procedure TDBDateTimePicker.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBDateTimePicker.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBDateTimePicker.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBDateTimePicker.SetDbReadOnly(AValue: Boolean);
begin
  FLink.ReadOnly := AValue;
  UpdateEffectiveReadOnly;
end;

procedure TDBDateTimePicker.UpdateData(ASender: TObject);
begin
  var LReason: string;
  if InputUnread(LReason) then
  begin
    DatabaseError(LReason);
  end;

  if IsEmpty then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetAsDateTime(DateTime);
  end;
end;

procedure TDBDateTimePicker.UpdateEffectiveReadOnly;
begin
  // TDateTimePicker.ReadOnly 의 write 지정자는 private 필드(FReadOnly) 직접 대입이라
  // 이 클래스에서 재선언한 ReadOnly 프로퍼티와 이름이 겹친다 — 반드시 inherited 로 조상의
  // 프로퍼티에 대입해야 한다(그냥 ReadOnly := 는 자신의 재선언 프로퍼티를 다시 호출해
  // SetDbReadOnly → UpdateEffectiveReadOnly 무한재귀에 빠진다).
  if FLink.DataSource = nil then
  begin
    inherited ReadOnly := FLink.ReadOnly;

    Exit;
  end;

  { 사용자 의도를 섞는 이유는 TDBEdit, Binding 검사가 방어인 이유는 TDBButtonEdit 참조. }
  var LBinding := FLink.Binding;
  inherited ReadOnly := FLink.ReadOnly or (LBinding = nil) or not LBinding.CanModify;
end;

{$ENDREGION}

{$REGION 'TDBMemo'}

constructor TDBMemo.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData, ActiveChange);
end;

procedure TDBMemo.ActiveChange(ASender: TObject);
begin
  UpdateEffectiveReadOnly;
end;

procedure TDBMemo.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDBMemo.DataChange(ASender: TObject);
begin
  // TMemo.SetText 는 항상 DoChange 를 호출하므로(프로그램적 대입이든 사용자
  // 입력이든 구분 없음), 필드→화면 반영 중임을 가드로 표시해 DoChange 가 이
  // 반영을 다시 FLink.Binding.BeginEdit 호출로 착각하지 않게 막는다.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound then
    begin
      Text := FLink.Binding.GetText;
    end
    else
    begin
      Text := '';
    end;
  finally
    FUpdatingFromField := False;
  end;

  UpdateEffectiveReadOnly;
end;

procedure TDBMemo.DoChange;
begin
  inherited DoChange;

  if (not FUpdatingFromField) and (FLink.Binding.IsBound) then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end
    else
    if not FReverting then
    begin
      // 편집할 수 없는 레코드다(읽기 전용·AutoEdit 꺼짐) — 저장되지 않을 값을 화면에 남기지 않는다.
      FReverting := True;
      try
        DataChange(Self);
      finally
        FReverting := False;
      end;
    end;
  end;
end;

function TDBMemo.FinishEdit: Boolean;
begin
  Result := inherited FinishEdit;
  FLink.FinishEdit;
end;

procedure TDBMemo.DoExit;
begin
  if FLink.Binding.IsEditing then
  begin
    try
      FLink.Binding.CommitRecord;
    except
      SelectAll;
      SetFocus;
      raise;
    end;
  end;

  inherited DoExit;
end;

function TDBMemo.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBMemo.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBMemo.GetField: TField;
begin
  Result := FLink.Field;
end;

function TDBMemo.GetReadOnly: Boolean;
begin
  Result := FLink.ReadOnly;
end;

procedure TDBMemo.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBMemo.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBMemo.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBMemo.SetDbReadOnly(AValue: Boolean);
begin
  FLink.ReadOnly := AValue;
  UpdateEffectiveReadOnly;
end;

procedure TDBMemo.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetText(Text);
end;

procedure TDBMemo.UpdateEffectiveReadOnly;
begin
  // TMemo.ReadOnly 의 write 지정자(SetReadOnly)가 private(유닛 스코프)라 이름으로
  // 직접 호출할 수 없다 — inherited 프로퍼티 대입으로 조상 구현에 도달한다(무한재귀 방지
  // 이유는 TDBDateTimePicker.UpdateEffectiveReadOnly 주석 참조 — 동일 원리).
  if FLink.DataSource = nil then
  begin
    inherited ReadOnly := FLink.ReadOnly;

    Exit;
  end;

  { 사용자 의도를 섞는 이유는 TDBEdit, Binding 검사가 방어인 이유는 TDBButtonEdit 참조. }
  var LBinding := FLink.Binding;
  inherited ReadOnly := FLink.ReadOnly or (LBinding = nil) or not LBinding.CanModify;
end;

{$ENDREGION}

{ The field is NULL and has no text for it (an OnGetText may give one: then that is looked for as any value). The list, the
  radio group and the combo box that only picks show the item given an empty value: a database may keep '' as NULL (Oracle),
  and the item just chosen has to be seen again. }
function IsNullShown(const ABinding: IFieldBinding): Boolean;
begin
  Result := ABinding.IsBound and ABinding.IsNull and (ABinding.GetText = '');
end;

{$REGION 'TDBComboBox'}

constructor TDBComboBox.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData);

  inherited OnChange := InternalOnChange;
end;

procedure TDBComboBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDBComboBox.DataChange(ASender: TObject);
begin
  // SelectByValue/ItemIndex 는 SetItemIndex 를 거쳐 항상 OnChange 를 발생시키므로,
  // 필드→화면 반영 중임을 가드로 표시해 InternalOnChange 가 이를 사용자 선택으로
  // 착각해 FLink.Binding.BeginEdit 를 다시 호출하지 않게 막는다.
  FUpdatingFromField := True;
  try
    { 주의: 목록에 없는 값이나 NULL 이면 고른 것이 없어야 한다. 그대로 두면 앞 레코드의 선택이 남아
      이 레코드의 값처럼 보인다. }
    if IsNullShown(FLink.Binding) and PicksOnly then
      ItemIndex := IndexOfNullValue
    else if (not FLink.Binding.IsBound) or (FLink.Binding.IsNull and not PicksOnly) or
       not SelectByValue(FLink.Binding.GetText) then
    begin
      ItemIndex := -1;

      { 직접 칠 수 있는 콤보는 목록에 없는 값도 보인다 — 비워 두면 값이 없는 레코드로 보인다 }
      if FLink.Binding.IsBound and not FLink.Binding.IsNull and not PicksOnly then
        Text := FLink.Binding.GetText;
    end
    { the item is found though its letters' case differs: where the item's text is the value itself and may be typed over,
      the field's own letters are shown, not the item's }
    else if not PicksOnly then
    begin
      var FieldText := FLink.Binding.GetText.TrimRight([' ']);
      if (Text <> FieldText) and (Text = SelectedValue) then
        Text := FieldText;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBComboBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBComboBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBComboBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBComboBox.InternalOnChange(ASender: TObject);
begin
  if (not FUpdatingFromField) and (FLink.Binding.IsBound) then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end
    else
    if not FReverting then
    begin
      // 편집할 수 없는 레코드다(읽기 전용·AutoEdit 꺼짐) — 저장되지 않을 값을 화면에 남기지 않는다.
      FReverting := True;
      try
        DataChange(Self);
      finally
        FReverting := False;
      end;
    end;
  end;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

{ the list came after the record: its value is looked for in it }
procedure TDBComboBox.ItemsReloaded;
begin
  inherited;
  if (ItemIndex < 0) and FLink.Binding.IsBound and ((Text = '') or (Text = FLink.Binding.GetText)) then
    DataChange(Self);
end;

procedure TDBComboBox.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  if (AKey in [VK_SPACE, VK_F4, VK_UP, VK_DOWN]) and not ((AKey = VK_F4) and (ssAlt in AShift)) and (FLink.Binding.IsBound) and (not FLink.Binding.BeginEdit) then
  begin
    AKey := 0;
    Exit;
  end;

  inherited;
end;

procedure TDBComboBox.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton = mbLeft) and (FLink.Binding.IsBound) and (not FLink.Binding.BeginEdit) then
  begin
    Exit;
  end;

  inherited;
end;

procedure TDBComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBComboBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBComboBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBComboBox.UpdateData(ASender: TObject);
begin
  { 목록에 없는 글을 직접 쳤으면 그 글이 값이다 — SelectedValue 는 고른 항목이 없어 빈 글이다 }
  if (ItemIndex < 0) and not PicksOnly then
    FLink.Binding.SetText(Text)
  else
    FLink.Binding.SetText(SelectedValue);
end;

{$ENDREGION}

{$REGION 'TDBRadioGroup'}

constructor TDBRadioGroup.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData);

  inherited OnChange := InternalOnChange;
end;

procedure TDBRadioGroup.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDBRadioGroup.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound then
  begin
    ItemIndex := if IsNullShown(FLink.Binding) then Items.IndexOfNullValue
      else Items.IndexOfValue(FLink.Binding.GetText);
  end
  else
  begin
    ItemIndex := -1;
  end;
end;

function TDBRadioGroup.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBRadioGroup.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBRadioGroup.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBRadioGroup.InternalOnChange(ASender: TObject);
begin
  if FLink.Binding.IsBound then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end
    else
    if not FReverting then
    begin
      // 편집할 수 없는 레코드다(읽기 전용·AutoEdit 꺼짐) — 저장되지 않을 값을 화면에 남기지 않는다.
      FReverting := True;
      try
        DataChange(Self);
      finally
        FReverting := False;
      end;
    end;
  end;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

{ items that came after the record: its value is looked for in them. No edit begins, nothing is written }
procedure TDBRadioGroup.ItemsChanged(Sender: TObject; AItem: TCollectionItem);
begin
  inherited;
  if (ItemIndex < 0) and not (csDestroying in ComponentState) and FLink.Binding.IsBound then
    DataChange(Self);
end;

procedure TDBRadioGroup.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBRadioGroup.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBRadioGroup.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBRadioGroup.UpdateData(ASender: TObject);
begin
  if (ItemIndex >= 0) and (ItemIndex < Items.Count) then
  begin
    FLink.Binding.SetText(Items[ItemIndex].StoredValue);
  end;
end;

{$ENDREGION}

{$REGION 'TDBListBox'}

constructor TDBListBox.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBListBox.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDBListBox.DataChange(ASender: TObject);
begin
  // SelectedIndex 는 세터 없는 단순 필드라 대입만으론 재도색되지 않는다 — 수동 Invalidate 필요.
  if FLink.Binding.IsBound then
  begin
    SelectedIndex := if IsNullShown(FLink.Binding) then IndexOfNullValue
      else IndexOfValue(FLink.Binding.GetText);
  end
  else
  begin
    SelectedIndex := -1;
  end;

  Invalidate;
end;

function TDBListBox.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBListBox.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBListBox.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBListBox.DoSelect(AIndex: Integer);
begin
  { DB 반영이 먼저다 — 사용자 핸들러가 그 결과를 읽을 수 있어야 한다. }
  if FLink.Binding.IsBound then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end
    else
    if not FReverting then
    begin
      // 편집할 수 없는 레코드다(읽기 전용·AutoEdit 꺼짐) — 저장되지 않을 값을 화면에 남기지 않는다.
      FReverting := True;
      try
        DataChange(Self);
      finally
        FReverting := False;
      end;
    end;
  end;

  inherited;
end;

{ the list came after the record: its value is looked for in it }
procedure TDBListBox.ItemsReloaded;
begin
  inherited;
  if (SelectedIndex < 0) and FLink.Binding.IsBound then
    DataChange(Self);
end;

procedure TDBListBox.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  { 주의: 선택을 <b>바꾸는</b> 키에만 편집을 건다. 아무 키에나 걸면 Ctrl+C 나 기능 키만 눌러도 데이터셋이
    편집 상태가 되고, 편집할 수 없는 레코드에서는 모든 키가 삼켜진다. }
  if (AKey in [VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT, VK_HOME, VK_END, VK_SPACE]) and
     (FLink.Binding.IsBound) and (not FLink.Binding.BeginEdit) then
  begin
    AKey := 0;
    Exit;
  end;

  inherited;
end;

procedure TDBListBox.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton = mbLeft) and (FLink.Binding.IsBound) and (not FLink.Binding.BeginEdit) then
  begin
    Exit;
  end;

  inherited;
end;

procedure TDBListBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBListBox.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBListBox.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBListBox.UpdateData(ASender: TObject);
begin
  if SelectedIndex >= 0 then
  begin
    FLink.Binding.SetText(GetSelectedValue);
  end;
end;

{$ENDREGION}

{$REGION 'TDBImage'}

constructor TDBImage.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData, ActiveChange);
end;

procedure TDBImage.ActiveChange(ASender: TObject);
begin
  UpdateEffectiveReadOnly;
end;

procedure TDBImage.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDBImage.DataChange(ASender: TObject);
begin
  // 필드→화면: BLOB(그래픽) 필드의 원시 바이트를 읽어 표시한다. 미바인딩/NULL 이면 비운다.
  // Data 세터로 직접 반영하므로(불러오기 경로인 SetImageData 를 거치지 않음) 편집이 유발되지 않는다.
  if (FLink.Binding.IsBound) and (not FLink.Binding.IsNull) then
  begin
    Data := FLink.Binding.GetAsBytes;
  end
  else
  begin
    Data := nil;
  end;

  UpdateEffectiveReadOnly;
end;

function TDBImage.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBImage.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBImage.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBImage.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBImage.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBImage.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBImage.SetImageData(const ABytes: TBytes);
begin
  // 불러오기 경로(LoadFromFile/Execute/더블클릭/Clear)가 최종적으로 거치는 지점.
  // 미바인딩이면 단순 표시, 바인딩돼 있으면 편집 모드로 전환 후 반영하고 Modified 로 표시해
  // 게시(Post) 시 UpdateData 가 필드에 기록하도록 한다.
  if not FLink.Binding.IsBound then
  begin
    inherited SetImageData(ABytes);
    Exit;
  end;

  if not FLink.Binding.BeginEdit then
  begin
    Exit;
  end;

  inherited SetImageData(ABytes);
  FLink.Binding.MarkModified;
end;

procedure TDBImage.UpdateData(ASender: TObject);
begin
  // 화면→필드: 현재 이미지 바이트를 필드에 기록한다. 빈 이미지는 NULL 로 지운다.
  if Length(Data) > 0 then
  begin
    FLink.Binding.SetAsBytes(Data);
  end
  else
  begin
    FLink.Binding.Clear;
  end;
end;

procedure TDBImage.UpdateEffectiveReadOnly;
begin
  // DataSource 연결 시 데이터셋의 CanModify 로 대화형 불러오기 허용 여부를 결정한다.
  // 미연결(순수 표시 용도)이면 자유롭게 불러올 수 있게 둔다.
  if FLink.DataSource = nil then
  begin
    ReadOnly := False;

    Exit;
  end;

  { Binding 검사가 방어인 이유는 TDBButtonEdit 참조.
    주의: <b>이 클래스는 ReadOnly 를 재선언하지 않아</b> 사용자 의도를 담을 FLink.ReadOnly 가
    없다 — 그래서 형제들과 달리 의도를 섞지 않는다. 앱이 ReadOnly 로 잠글 수 있게 하려면
    SetDbReadOnly 를 추가해야 하고 그것은 API 추가라 별건이다. }
  var LBinding := FLink.Binding;
  ReadOnly := (LBinding = nil) or not LBinding.CanModify;
end;

{$ENDREGION}

{$REGION 'TDBSwitch'}

constructor TDBSwitch.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBSwitch.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDBSwitch.DataChange(ASender: TObject);
begin
  // 필드→화면 반영 중임을 가드로 표시해, InternalOnChange 가 이를 되쓰기로 착각하지 않게 막는다.
  FUpdatingFromField := True;
  try
    if (FLink.Binding.IsBound) and (not FLink.Binding.IsNull) then
    begin
      Checked := FLink.Binding.GetAsBoolean;
    end
    else
    begin
      Checked := False;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBSwitch.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBSwitch.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBSwitch.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBSwitch.InternalOnChange(ASender: TObject);
begin
  if (not FUpdatingFromField) and (FLink.Binding.IsBound) then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end
    else
    begin
      // 편집할 수 없는 레코드다 — 저장되지 않을 값을 화면에 남기지 않는다.
      DataChange(Self);
    end;
  end;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

procedure TDBSwitch.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBSwitch.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBSwitch.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBSwitch.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetAsBoolean(Checked);
end;

{$ENDREGION}

{$REGION 'TDBMonthCalendar'}

constructor TDBMonthCalendar.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnDateChange := InternalDateChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBMonthCalendar.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDBMonthCalendar.DataChange(ASender: TObject);
begin
  // 필드→화면 반영 중 되쓰기 방지 가드.
  FUpdatingFromField := True;
  try
    { 주의: NULL 이면 강조를 지운다. 그대로 두면 앞 레코드의 날짜가 이 레코드의 값처럼 보인다. }
    if FLink.Binding.IsBound then
    begin
      if FLink.Binding.IsNull then
      begin
        ClearDate;
      end
      else
      begin
        Date := FLink.Binding.GetAsDateTime;
      end;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBMonthCalendar.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBMonthCalendar.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBMonthCalendar.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBMonthCalendar.InternalDateChange(ASender: TObject);
begin
  if (not FUpdatingFromField) and (FLink.Binding.IsBound) then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end
    else
    begin
      // 편집할 수 없는 레코드다 — 저장되지 않을 값을 화면에 남기지 않는다.
      DataChange(Self);
    end;
  end;

  if Assigned(FUserOnDateChange) then
  begin
    FUserOnDateChange(Self);
  end;
end;

procedure TDBMonthCalendar.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { Delete — 날짜를 비운다(필드를 NULL 로). 달력에는 「고른 날 없음」으로 가는 마우스 조작이 없어 키로 둔다. }
  if (Key = VK_DELETE) and (Shift = []) and FLink.Binding.IsBound and HasDate then
  begin
    Key := 0;

    if FLink.Binding.BeginEdit then
    begin
      ClearDate;
      FLink.Binding.MarkModified;

      if Assigned(FUserOnDateChange) then
      begin
        FUserOnDateChange(Self);
      end;
    end;

    Exit;
  end;

  inherited;
end;

procedure TDBMonthCalendar.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBMonthCalendar.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBMonthCalendar.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBMonthCalendar.UpdateData(ASender: TObject);
begin
  if HasDate then
  begin
    FLink.Binding.SetAsDateTime(Date);
  end
  else
  begin
    FLink.Binding.Clear;
  end;
end;

{$ENDREGION}

{$REGION 'TDBRating'}

constructor TDBRating.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData, ActiveChange);
end;

procedure TDBRating.ActiveChange(ASender: TObject);
begin
  UpdateEffectiveReadOnly;
end;

procedure TDBRating.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDBRating.DataChange(ASender: TObject);
begin
  FUpdatingFromField := True;
  try
    if (FLink.Binding.IsBound) and (not FLink.Binding.IsNull) then
    begin
      Value := FLink.Binding.GetAsInteger;
    end
    else
    begin
      Value := 0;
    end;
  finally
    FUpdatingFromField := False;
  end;

  UpdateEffectiveReadOnly;
end;

function TDBRating.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBRating.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBRating.GetField: TField;
begin
  Result := FLink.Field;
end;

function TDBRating.GetReadOnly: Boolean;
begin
  Result := FLink.ReadOnly;
end;

procedure TDBRating.InternalOnChange(ASender: TObject);
begin
  if (not FUpdatingFromField) and (FLink.Binding.IsBound) then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end
    else
    begin
      // 편집할 수 없는 레코드다 — 저장되지 않을 값을 화면에 남기지 않는다.
      DataChange(Self);
    end;
  end;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

procedure TDBRating.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBRating.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBRating.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBRating.SetDbReadOnly(AValue: Boolean);
begin
  FLink.ReadOnly := AValue;
  UpdateEffectiveReadOnly;
end;

procedure TDBRating.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetAsInteger(Value);
end;

procedure TDBRating.UpdateEffectiveReadOnly;
begin
  { inherited 로 대입하는 이유는 TDBDateTimePicker.UpdateEffectiveReadOnly 주석 참조. }
  if FLink.DataSource = nil then
  begin
    inherited ReadOnly := FLink.ReadOnly;

    Exit;
  end;

  { 사용자 의도를 섞는 이유는 TDBEdit, Binding 검사가 방어인 이유는 TDBButtonEdit 참조. }
  var LBinding := FLink.Binding;
  inherited ReadOnly := FLink.ReadOnly or (LBinding = nil) or not LBinding.CanModify;
end;

{$ENDREGION}

{$REGION 'TDBMaskEdit'}

constructor TDBMaskEdit.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData, ActiveChange);
end;

procedure TDBMaskEdit.ActiveChange(ASender: TObject);
begin
  UpdateEffectiveReadOnly;
end;

procedure TDBMaskEdit.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDBMaskEdit.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound then
  begin
    SetText(FLink.Binding.GetText);
  end
  else
  begin
    SetText('');

    if (csDesigning in ComponentState) and (FLink.DataField <> '') then
    begin
      Placeholder := '[' + FLink.DataField + ']';
    end;
  end;

  UpdateEffectiveReadOnly;
end;

procedure TDBMaskEdit.DoChange;
begin
  inherited DoChange;

  if FLink.Binding.IsBound then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end
    else
    if not FReverting then
    begin
      // 편집할 수 없는 레코드다(읽기 전용·AutoEdit 꺼짐) — 저장되지 않을 값을 화면에 남기지 않는다.
      FReverting := True;
      try
        DataChange(Self);
      finally
        FReverting := False;
      end;
    end;
  end;
end;

function TDBMaskEdit.FinishEdit: Boolean;
begin
  Result := inherited FinishEdit;
  FLink.FinishEdit;
end;

procedure TDBMaskEdit.DoExit;
begin
  if FLink.Binding.IsEditing then
  begin
    try
      FLink.Binding.CommitRecord;
    except
      // 필드 검증 실패 시 포커스를 이 컨트롤에 붙잡아두고 값을 선택 상태로 남긴다.
      SelectAll;
      SetFocus;
      raise;
    end;
  end;

  inherited DoExit;
end;

function TDBMaskEdit.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBMaskEdit.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBMaskEdit.GetField: TField;
begin
  Result := FLink.Field;
end;

function TDBMaskEdit.GetReadOnly: Boolean;
begin
  Result := FLink.ReadOnly;
end;

procedure TDBMaskEdit.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBMaskEdit.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBMaskEdit.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBMaskEdit.SetDbReadOnly(AValue: Boolean);
begin
  FLink.ReadOnly := AValue;
  UpdateEffectiveReadOnly;
end;

procedure TDBMaskEdit.UpdateData(ASender: TObject);
begin
  { 치다 만 것을 저장하지 않는다(델파이의 ValidateEdit 와 같다) }
  var LReason: string;
  if InputUnread(LReason) then
  begin
    DatabaseError(LReason);
  end;

  FLink.Binding.SetText(Text);
end;

procedure TDBMaskEdit.UpdateEffectiveReadOnly;
begin
  if FLink.DataSource = nil then
  begin
    SetReadOnly(FLink.ReadOnly);

    Exit;
  end;

  { 사용자 의도를 섞는 이유는 TDBEdit, Binding 검사가 방어인 이유는 TDBButtonEdit 참조. }
  var LBinding := FLink.Binding;
  SetReadOnly(FLink.ReadOnly or (LBinding = nil) or not LBinding.CanModify);
end;

{$ENDREGION}

{$REGION 'TDBComboEdit'}

constructor TDBComboEdit.Create(AOwner: TComponent);
begin
  inherited;
  { 주의: 합쳐진 콤보의 기본은 <b>고르기 전용</b>이다 — 여기는 직접 입력을 받아야 하므로 명시한다. }
  Style := cbsDropDown;

  FLink.Setup(Self, DataChange, UpdateData, ActiveChange);
end;

procedure TDBComboEdit.ActiveChange(ASender: TObject);
begin
  UpdateEffectiveReadOnly;
end;

procedure TDBComboEdit.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDBComboEdit.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound then
  begin
    SetText(FLink.Binding.GetText);
  end
  else
  begin
    SetText('');

    if (csDesigning in ComponentState) and (FLink.DataField <> '') then
    begin
      Placeholder := '[' + FLink.DataField + ']';
    end;
  end;

  UpdateEffectiveReadOnly;
end;

procedure TDBComboEdit.DoChange;
begin
  inherited DoChange;

  if FLink.Binding.IsBound then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end
    else
    if not FReverting then
    begin
      // 편집할 수 없는 레코드다(읽기 전용·AutoEdit 꺼짐) — 저장되지 않을 값을 화면에 남기지 않는다.
      FReverting := True;
      try
        DataChange(Self);
      finally
        FReverting := False;
      end;
    end;
  end;
end;

{ the text is the field's value, in the list or not }
function TDBComboEdit.KeepsTextOnReload(AItemIndex: Integer): Boolean;
begin
  Result := FLink.Binding.IsBound or inherited KeepsTextOnReload(AItemIndex);
end;

function TDBComboEdit.FinishEdit: Boolean;
begin
  Result := inherited FinishEdit;
  FLink.FinishEdit;
end;

procedure TDBComboEdit.DoExit;
begin
  if FLink.Binding.IsEditing then
  begin
    try
      FLink.Binding.CommitRecord;
    except
      SelectAll;
      SetFocus;
      raise;
    end;
  end;

  inherited DoExit;
end;

function TDBComboEdit.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBComboEdit.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBComboEdit.GetField: TField;
begin
  Result := FLink.Field;
end;

function TDBComboEdit.GetReadOnly: Boolean;
begin
  Result := FLink.ReadOnly;
end;

procedure TDBComboEdit.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBComboEdit.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBComboEdit.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBComboEdit.SetDbReadOnly(AValue: Boolean);
begin
  FLink.ReadOnly := AValue;
  UpdateEffectiveReadOnly;
end;

procedure TDBComboEdit.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetText(Text);
end;

procedure TDBComboEdit.UpdateEffectiveReadOnly;
begin
  if FLink.DataSource = nil then
  begin
    SetReadOnly(FLink.ReadOnly);

    Exit;
  end;

  { 사용자 의도를 섞는 이유는 TDBEdit, Binding 검사가 방어인 이유는 TDBButtonEdit 참조. }
  var LBinding := FLink.Binding;
  SetReadOnly(FLink.ReadOnly or (LBinding = nil) or not LBinding.CanModify);
end;

{$ENDREGION}

{$REGION 'TDBSlider'}

constructor TDBSlider.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBSlider.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDBSlider.DataChange(ASender: TObject);
begin
  // 필드→화면 반영 중임을 가드로 표시해, InternalOnChange 가 이를 되쓰기로 착각하지 않게 막는다.
  // Position 은 Integer 이므로 필드값을 반올림해 대입한다(정수/실수 필드 공통 처리).
  // SetPosition 이 EnsureRange 로 Min/Max 범위를 자동 클램프한다.
  FUpdatingFromField := True;
  try
    if (FLink.Binding.IsBound) and (not FLink.Binding.IsNull) then
    begin
      Position := Round(FLink.Binding.GetAsFloat);
    end
    else
    begin
      Position := Min;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBSlider.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBSlider.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBSlider.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBSlider.InternalOnChange(ASender: TObject);
begin
  if (not FUpdatingFromField) and (FLink.Binding.IsBound) then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end
    else
    begin
      // 편집할 수 없는 레코드다 — 저장되지 않을 값을 화면에 남기지 않는다.
      DataChange(Self);
    end;
  end;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

procedure TDBSlider.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBSlider.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBSlider.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBSlider.UpdateData(ASender: TObject);
begin
  // 정수 계열 필드면 AsInteger, 그 외(실수 등)는 AsFloat 로 기록한다.
  { 논리 타입이라 VCL 의 정수 종류 7가지를 나열할 필요가 없다. }
  if FLink.Binding.FieldInfo.DataType = dtInteger then
  begin
    FLink.Binding.SetAsInteger(Position);
  end
  else
  begin
    FLink.Binding.SetAsFloat(Position);
  end;
end;

{$ENDREGION}

{$REGION 'TDBColorButton'}

constructor TDBColorButton.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBColorButton.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDBColorButton.DataChange(ASender: TObject);
begin
  // 필드→화면 반영 중 되쓰기 방지 가드. TColor 는 정수이므로 AsInteger 로 읽는다.
  FUpdatingFromField := True;
  try
    if (FLink.Binding.IsBound) and (not FLink.Binding.IsNull) then
    begin
      Color := TColor(FLink.Binding.GetAsInteger);
    end
    else
    begin
      Color := clNone;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBColorButton.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBColorButton.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBColorButton.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBColorButton.InternalOnChange(ASender: TObject);
begin
  if (not FUpdatingFromField) and (FLink.Binding.IsBound) then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end
    else
    begin
      // 편집할 수 없는 레코드다 — 저장되지 않을 값을 화면에 남기지 않는다.
      DataChange(Self);
    end;
  end;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

procedure TDBColorButton.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBColorButton.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBColorButton.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBColorButton.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetAsInteger(Integer(Color));
end;

{$ENDREGION}

initialization
  { the form file finds them by name (the palette's Data Controls page; the data source and the in-memory dataset
    they are bound to: Data Access) }
  RegisterClasses([TDataSource, TMemoryDataSet, TDBEdit, TDBCheckBox, TDBButtonEdit, TDBSpinEdit, TDBText, TDBDateTimePicker, TDBMemo, TDBComboBox, TDBRadioGroup, TDBListBox, TDBImage, TDBSwitch, TDBMonthCalendar, TDBRating, TDBMaskEdit, TDBComboEdit, TDBSlider, TDBColorButton]);

end.
