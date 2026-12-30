/// <summary>
///   DB-bound controls — edit box derivatives (password, file, folder, calculator), display only (badge, link, flap,
///   viewers), signature pad (BLOB), period (two fields).
/// </summary>
/// <remarks>
///   Same contract as <c>Vcl.DataControls</c> and <c>Vcl.DbValueCtrls</c>: link to a dataset with <c>DataSource</c>
///   and <c>DataField</c>, or to another source with <c>BindTo</c>.
/// </remarks>
unit Vcl.DbExtraCtrls;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Vcl.WinControls,
  Data.DB,
  Vcl.ButtonEdit,
  Vcl.Calculator,
  Vcl.Buttons,
  Vcl.Labels,
  Vcl.FlapDisplay,
  Vcl.TextViewer,
  Vcl.HtmlViewer,
  Vcl.HexViewer,
  Vcl.SignaturePad,
  Vcl.DateRangePicker,
  System.DataBinding,
  Vcl.DbFieldLink;
{$ENDREGION}

type
  /// <summary>Password input box. Links the text with a string field both ways.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBPasswordEdit = class(TPasswordEdit)
  strict private
    FLink: TDBFieldLink;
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

  /// <summary>File path input box. Links the path with a string field both ways.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBFileEdit = class(TFileEdit)
  strict private
    FLink: TDBFieldLink;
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

  /// <summary>Folder path input box. Links the path with a string field both ways.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBDirectoryEdit = class(TDirectoryEdit)
  strict private
    FLink: TDBFieldLink;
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

  {$WARN SYMBOL_DEPRECATED OFF}
  /// <summary>Calculator input box. Links <c>Value</c> with a numeric field both ways. An empty box is NULL. New
  ///   screens use <c>TDBNumberEdit</c> (<c>Vcl.DbNumberEdit</c>).</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBCalcEdit = class(TCalcEdit)
  {$WARN SYMBOL_DEPRECATED ON}
  strict private
    FLink: TDBFieldLink;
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
  end deprecated 'TDBNumberEdit 를 쓰십시오';

  /// <summary>Badge. Only shows the field value as <c>Caption</c>.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBBadge = class(TBadge)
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

  /// <summary>Link label. Only shows the field value as <c>Caption</c>.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBLinkLabel = class(TLinkLabel)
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

  /// <summary>Split-flap display board. Only shows the field value as <c>Text</c>.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBFlapDisplay = class(TFlapDisplay)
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

  /// <summary>Text viewer. Only shows the content of a string or memo field.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBTextViewer = class(TTextViewer)
  strict private
    FLink: TDBFieldLink;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
  protected
    /// <summary>When linked to a data source, the lines are not written to the <c>.dfm</c> — the content comes from the field.</summary>
    /// <returns>True if it should be written.</returns>
    function  IsLinesStored: Boolean; override;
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

  /// <summary>HTML viewer. Only shows the HTML of a string or memo field.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBHtmlViewer = class(THtmlViewer)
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

  /// <summary>Hex viewer. Only shows the bytes of a BLOB field.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBHexViewer = class(THexViewer)
  strict private
    FLink: TDBFieldLink;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
  protected
    /// <summary>When linked to a data source, the bytes are not written to the <c>.dfm</c> — the content comes from the field.</summary>
    /// <returns>True if it should be written.</returns>
    function  IsDataStored: Boolean; override;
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

  /// <summary>
  ///   Signature pad. Links the drawn signature with a BLOB field both ways (in the pad's own storage format). An
  ///   empty signature is NULL.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TDBSignaturePad = class(TSignaturePad)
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
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source. Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the BLOB field to link.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Fired when the signature changes (both user action and field change).</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>
  ///   Period selection. Links the start (<c>StartDate</c>) and end (<c>EndDate</c>) dates with two date fields both
  ///   ways. An empty date is NULL.
  /// </summary>
  /// <remarks>Both fields must be in the same data source.</remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBDateRangePicker = class(TDateRangePicker)
  strict private
    FStartLink: TDBFieldLink;
    FEndLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;   // Entering edit state. So that the notification coming then does not overwrite with the field's old value
    FUserOnRangeChange: TDateRangeEvent;
    procedure BeginChange;
    procedure CheckRead;
    procedure DataChange(ASender: TObject);
    function  GetDataSource: TDataSource;
    function  GetEndDataField: string;
    function  GetStartDataField: string;
    procedure InternalRangeChange(ASender: TObject);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetEndDataField(const AValue: string);
    procedure SetStartDataField(const AValue: string);
    procedure UpdateEnd(ASender: TObject);
    procedure UpdateStart(ASender: TObject);
  protected
    procedure DoChange; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>Data source to link (shared by both fields).</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Field name holding the start date.</summary>
    property StartDataField: string read GetStartDataField write SetStartDataField;
    /// <summary>Field name holding the end date.</summary>
    property EndDataField: string read GetEndDataField write SetEndDataField;
    /// <summary>Fired when the period changes (both user action and field change).</summary>
    property OnRangeChange: TDateRangeEvent read FUserOnRangeChange write FUserOnRangeChange;
  end;

implementation

{$REGION 'TDBPasswordEdit'}

constructor TDBPasswordEdit.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData, ActiveChange);
end;

procedure TDBPasswordEdit.ActiveChange(ASender: TObject);
begin
  UpdateEffectiveReadOnly;
end;

procedure TDBPasswordEdit.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDBPasswordEdit.DataChange(ASender: TObject);
begin
  // 필드 값을 옮기는 동안의 변경은 사용자 입력이 아니다 — DoChange 가 편집으로 치지 않게 표시한다.
  FUpdatingFromField := True;
  try
  if FLink.Binding.IsBound then
  begin
    Text := FLink.Binding.GetText;
  end
  else
  begin
    Text := '';

    if (csDesigning in ComponentState) and (FLink.DataField <> '') then
    begin
      Placeholder := '[' + FLink.DataField + ']';
    end;
  end;
  finally
    FUpdatingFromField := False;
  end;

  UpdateEffectiveReadOnly;
end;

procedure TDBPasswordEdit.DoChange;
begin
  inherited DoChange;

  if FUpdatingFromField then
  begin
    Exit;
  end;

  if FLink.Binding.IsBound then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end;
  end;
end;

function TDBPasswordEdit.FinishEdit: Boolean;
begin
  Result := inherited FinishEdit;
  FLink.FinishEdit;
end;

procedure TDBPasswordEdit.DoExit;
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

function TDBPasswordEdit.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBPasswordEdit.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBPasswordEdit.GetField: TField;
begin
  Result := FLink.Field;
end;

function TDBPasswordEdit.GetReadOnly: Boolean;
begin
  Result := FLink.ReadOnly;
end;

procedure TDBPasswordEdit.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBPasswordEdit.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBPasswordEdit.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBPasswordEdit.SetDbReadOnly(AValue: Boolean);
begin
  FLink.ReadOnly := AValue;
  UpdateEffectiveReadOnly;
end;

procedure TDBPasswordEdit.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetText(Text);
end;

procedure TDBPasswordEdit.UpdateEffectiveReadOnly;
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

{$REGION 'TDBFileEdit'}

constructor TDBFileEdit.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData, ActiveChange);
end;

procedure TDBFileEdit.ActiveChange(ASender: TObject);
begin
  UpdateEffectiveReadOnly;
end;

procedure TDBFileEdit.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDBFileEdit.DataChange(ASender: TObject);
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

procedure TDBFileEdit.DoChange;
begin
  inherited DoChange;

  if FLink.Binding.IsBound then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end;
  end;
end;

function TDBFileEdit.FinishEdit: Boolean;
begin
  Result := inherited FinishEdit;
  FLink.FinishEdit;
end;

procedure TDBFileEdit.DoExit;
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

function TDBFileEdit.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBFileEdit.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBFileEdit.GetField: TField;
begin
  Result := FLink.Field;
end;

function TDBFileEdit.GetReadOnly: Boolean;
begin
  Result := FLink.ReadOnly;
end;

procedure TDBFileEdit.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBFileEdit.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBFileEdit.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBFileEdit.SetDbReadOnly(AValue: Boolean);
begin
  FLink.ReadOnly := AValue;
  UpdateEffectiveReadOnly;
end;

procedure TDBFileEdit.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetText(Text);
end;

procedure TDBFileEdit.UpdateEffectiveReadOnly;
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

{$REGION 'TDBDirectoryEdit'}

constructor TDBDirectoryEdit.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData, ActiveChange);
end;

procedure TDBDirectoryEdit.ActiveChange(ASender: TObject);
begin
  UpdateEffectiveReadOnly;
end;

procedure TDBDirectoryEdit.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDBDirectoryEdit.DataChange(ASender: TObject);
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

procedure TDBDirectoryEdit.DoChange;
begin
  inherited DoChange;

  if FLink.Binding.IsBound then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end;
  end;
end;

function TDBDirectoryEdit.FinishEdit: Boolean;
begin
  Result := inherited FinishEdit;
  FLink.FinishEdit;
end;

procedure TDBDirectoryEdit.DoExit;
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

function TDBDirectoryEdit.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBDirectoryEdit.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBDirectoryEdit.GetField: TField;
begin
  Result := FLink.Field;
end;

function TDBDirectoryEdit.GetReadOnly: Boolean;
begin
  Result := FLink.ReadOnly;
end;

procedure TDBDirectoryEdit.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBDirectoryEdit.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBDirectoryEdit.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBDirectoryEdit.SetDbReadOnly(AValue: Boolean);
begin
  FLink.ReadOnly := AValue;
  UpdateEffectiveReadOnly;
end;

procedure TDBDirectoryEdit.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetText(Text);
end;

procedure TDBDirectoryEdit.UpdateEffectiveReadOnly;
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

{$REGION 'TDBCalcEdit'}

constructor TDBCalcEdit.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData, ActiveChange);
end;

procedure TDBCalcEdit.ActiveChange(ASender: TObject);
begin
  UpdateEffectiveReadOnly;
end;

procedure TDBCalcEdit.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 <b>이후</b> 변화만 알린다. }
  DataChange(Self);
end;

procedure TDBCalcEdit.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound then
  begin
    // 숫자 필드의 값을 그대로 옮긴다 — 글자를 거치면 자릿수 구분·소수점 표기에 따라 다르게 읽힌다.
    if FLink.Binding.IsNull then
    begin
      SetText('');
    end
    else
    begin
      Value := FLink.Binding.GetAsFloat;
    end;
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

procedure TDBCalcEdit.DoChange;
begin
  inherited DoChange;

  if FLink.Binding.IsBound then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end;
  end;
end;

function TDBCalcEdit.FinishEdit: Boolean;
begin
  Result := inherited FinishEdit;
  if Result then
  begin
    FLink.FinishEdit;
  end;
end;

procedure TDBCalcEdit.DoExit;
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

function TDBCalcEdit.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBCalcEdit.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBCalcEdit.GetField: TField;
begin
  Result := FLink.Field;
end;

function TDBCalcEdit.GetReadOnly: Boolean;
begin
  Result := FLink.ReadOnly;
end;

procedure TDBCalcEdit.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBCalcEdit.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBCalcEdit.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBCalcEdit.SetDbReadOnly(AValue: Boolean);
begin
  FLink.ReadOnly := AValue;
  UpdateEffectiveReadOnly;
end;

procedure TDBCalcEdit.UpdateData(ASender: TObject);
begin
  if not CheckTyped(False) then
  begin
    DatabaseError(RuleError);
  end;

  if Trim(Text) = '' then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetAsFloat(Value);
  end;
end;

procedure TDBCalcEdit.UpdateEffectiveReadOnly;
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

{$REGION 'TDBBadge'}

constructor TDBBadge.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

procedure TDBBadge.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound and not FLink.Binding.IsNull then
  begin
    Caption := FLink.Binding.GetText;
  end
  else
  begin
    Caption := '';
  end;
end;

procedure TDBBadge.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDBBadge.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBBadge.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBBadge.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBBadge.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBBadge.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBBadge.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDBLinkLabel'}

constructor TDBLinkLabel.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

procedure TDBLinkLabel.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound and not FLink.Binding.IsNull then
  begin
    Caption := FLink.Binding.GetText;
  end
  else
  begin
    Caption := '';
  end;
end;

procedure TDBLinkLabel.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDBLinkLabel.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBLinkLabel.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBLinkLabel.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBLinkLabel.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBLinkLabel.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBLinkLabel.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDBFlapDisplay'}

constructor TDBFlapDisplay.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

procedure TDBFlapDisplay.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound and not FLink.Binding.IsNull then
  begin
    Text := FLink.Binding.GetText;
  end
  else
  begin
    Text := '';
  end;
end;

procedure TDBFlapDisplay.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDBFlapDisplay.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBFlapDisplay.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBFlapDisplay.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBFlapDisplay.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBFlapDisplay.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBFlapDisplay.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDBTextViewer'}

constructor TDBTextViewer.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

function TDBTextViewer.IsLinesStored: Boolean;
begin
  Result := (GetDataSource = nil) and inherited IsLinesStored;
end;

procedure TDBTextViewer.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound and not FLink.Binding.IsNull then
  begin
    Text := FLink.Binding.GetText;
  end
  else
  begin
    Text := '';
  end;
end;

procedure TDBTextViewer.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDBTextViewer.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBTextViewer.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBTextViewer.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBTextViewer.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBTextViewer.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBTextViewer.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDBHtmlViewer'}

constructor TDBHtmlViewer.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

procedure TDBHtmlViewer.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound and not FLink.Binding.IsNull then
  begin
    Html := FLink.Binding.GetText;
  end
  else
  begin
    Html := '';
  end;
end;

procedure TDBHtmlViewer.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDBHtmlViewer.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBHtmlViewer.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBHtmlViewer.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBHtmlViewer.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBHtmlViewer.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBHtmlViewer.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDBHexViewer'}

constructor TDBHexViewer.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

function TDBHexViewer.IsDataStored: Boolean;
begin
  Result := (GetDataSource = nil) and inherited IsDataStored;
end;

procedure TDBHexViewer.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound and not FLink.Binding.IsNull then
  begin
    Data := FLink.Binding.GetAsBytes;
  end
  else
  begin
    Data := nil;
  end;
end;

procedure TDBHexViewer.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDBHexViewer.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBHexViewer.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBHexViewer.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBHexViewer.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBHexViewer.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBHexViewer.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDBSignaturePad'}

constructor TDBSignaturePad.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBSignaturePad.DataChange(ASender: TObject);
begin
  // 필드 값을 화면에 옮기는 중임을 표시한다 — InternalOnChange 가 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    var LBytes: TBytes := nil;
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      LBytes := FLink.Binding.GetAsBytes;
    end;

    if Length(LBytes) = 0 then
    begin
      Clear;
      Exit;
    end;

    var LStream := TBytesStream.Create(LBytes);
    try
      try
        LoadFromStream(LStream);
      except
        // 서명판 형식이 아닌 바이트다 — 빈 판으로 둔다(레코드를 넘길 때마다 예외를 내지 않는다).
        on E: Exception do
        begin
          Clear;
        end;
      end;
    finally
      LStream.Free;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

procedure TDBSignaturePad.InternalOnChange(ASender: TObject);
begin
  if (not FUpdatingFromField) and FLink.Binding.IsBound then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end
    else
    begin
      // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
      DataChange(Self);
    end;
  end;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

procedure TDBSignaturePad.UpdateData(ASender: TObject);
begin
  if IsEmpty then
  begin
    FLink.Binding.Clear;
    Exit;
  end;

  var LStream := TBytesStream.Create;
  try
    SaveToStream(LStream);
    FLink.Binding.SetAsBytes(Copy(LStream.Bytes, 0, LStream.Size));
  finally
    LStream.Free;
  end;
end;

procedure TDBSignaturePad.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDBSignaturePad.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBSignaturePad.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBSignaturePad.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBSignaturePad.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBSignaturePad.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBSignaturePad.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDBDateRangePicker'}

constructor TDBDateRangePicker.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnRangeChange := InternalRangeChange;

  FStartLink.Setup(Self, DataChange, UpdateStart);
  FEndLink.Setup(Self, DataChange, UpdateEnd);
end;

procedure TDBDateRangePicker.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  FUpdatingFromField := True;
  try
    var LStart: TDate := 0;
    var LEnd: TDate := 0;

    if FStartLink.Binding.IsBound and not FStartLink.Binding.IsNull then
    begin
      LStart := Trunc(FStartLink.Binding.GetAsDateTime);
    end;

    if FEndLink.Binding.IsBound and not FEndLink.Binding.IsNull then
    begin
      LEnd := Trunc(FEndLink.Binding.GetAsDateTime);
    end;

    { 주의: 시작일은 끝일을 넘지 못하게 조상의 설정자가 당긴다. 새 기간이 지금 기간보다 뒤에 있으면
      시작일부터 넣을 때 옛 끝일에 걸려 잘린다 — 먼저 비우고 넣는다. }
    StartDate := 0;
    EndDate := LEnd;
    StartDate := LStart;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBDateRangePicker.GetDataSource: TDataSource;
begin
  Result := FStartLink.DataSource;
end;

function TDBDateRangePicker.GetEndDataField: string;
begin
  Result := FEndLink.DataField;
end;

function TDBDateRangePicker.GetStartDataField: string;
begin
  Result := FStartLink.DataField;
end;

procedure TDBDateRangePicker.DoChange;
begin
  inherited DoChange;

  { 친 글은 기간이 되지 않는다. 그대로 저장되지 않게 고치는 중으로 둔다(UpdateStart) }
  var LReason: string;
  if not FUpdatingFromField and InputUnread(LReason) then
  begin
    BeginChange;
  end;
end;

procedure TDBDateRangePicker.CheckRead;
begin
  var LReason: string;
  if InputUnread(LReason) then
  begin
    DatabaseError(LReason);
  end;
end;

procedure TDBDateRangePicker.InternalRangeChange(ASender: TObject);
begin
  BeginChange;

  if Assigned(FUserOnRangeChange) then
  begin
    FUserOnRangeChange(Self);
  end;
end;

procedure TDBDateRangePicker.BeginChange;
begin
  if not FUpdatingFromField then
  begin
    var LEditing := True;

    if FStartLink.Binding.IsBound then
    begin
      FEnteringEdit := True;
      try
        LEditing := FStartLink.Binding.BeginEdit;
      finally
        FEnteringEdit := False;
      end;

      if LEditing then
      begin
        FStartLink.Binding.MarkModified;
      end;
    end;

    if LEditing and FEndLink.Binding.IsBound then
    begin
      FEnteringEdit := True;
      try
        LEditing := FEndLink.Binding.BeginEdit;
      finally
        FEnteringEdit := False;
      end;

      if LEditing then
      begin
        FEndLink.Binding.MarkModified;
      end;
    end;

    if not LEditing then
    begin
      // 편집할 수 없는 레코드다 — 화면 값을 필드 값으로 되돌린다.
      DataChange(Self);
    end;
  end;
end;

procedure TDBDateRangePicker.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FStartLink.Notify(AComponent, AOperation);
  FEndLink.Notify(AComponent, AOperation);
end;

procedure TDBDateRangePicker.SetDataSource(AValue: TDataSource);
begin
  FStartLink.DataSource := AValue;
  FEndLink.DataSource := AValue;
end;

procedure TDBDateRangePicker.SetEndDataField(const AValue: string);
begin
  FEndLink.DataField := AValue;
end;

procedure TDBDateRangePicker.SetStartDataField(const AValue: string);
begin
  FStartLink.DataField := AValue;
end;

procedure TDBDateRangePicker.UpdateEnd(ASender: TObject);
begin
  CheckRead;
  if EndDate = 0 then
  begin
    FEndLink.Binding.Clear;
  end
  else
  begin
    FEndLink.Binding.SetAsDateTime(EndDate);
  end;
end;

procedure TDBDateRangePicker.UpdateStart(ASender: TObject);
begin
  CheckRead;
  if StartDate = 0 then
  begin
    FStartLink.Binding.Clear;
  end
  else
  begin
    FStartLink.Binding.SetAsDateTime(StartDate);
  end;
end;

{$ENDREGION}

end.
