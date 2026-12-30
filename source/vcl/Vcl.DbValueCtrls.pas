/// <summary>
///   DB-bound controls tied to one value — buttons, knob, up-down, volume, verification code, shortcut, tags, range,
///   progress indicators.
/// </summary>
/// <remarks>
///   Same contract as the controls of <c>Vcl.DataControls</c>: link to a dataset with <c>DataSource</c> and
///   <c>DataField</c>, or to another source (JSON, XML) with <c>BindTo</c>. When the user changes the value the record
///   is put into edit state, and it is written to the field when the record is saved.
///   Warning: if it cannot be put into edit state (read-only dataset or field), the screen value is reverted to the
///   field value — no value is left that changed only on screen and is not saved.
/// </remarks>
unit Vcl.DbValueCtrls;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Data.DB,
  Vcl.Buttons,
  Vcl.Knob,
  Vcl.Stepper,
  Vcl.VolumeControl,
  Vcl.OtpInput,
  Vcl.KeyCaptureEdit,
  Vcl.RangeControls,
  Vcl.WaveProgressBar,
  Vcl.TagEdit,
  Vcl.RangeSlider,
  System.DataBinding,
  Vcl.DbFieldLink;
{$ENDREGION}

type
  /// <summary>Toggle button. Links <c>Checked</c> with a boolean field both ways.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBToggleButton = class(TToggleButton)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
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
    /// <summary>Fired when the value changes (both user action and field change).</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>Segmented button. Links the number of the picked cell (<c>SelectedIndex</c>) with an integer field both ways. If the field is NULL the first cell shows (this button has no unselected state).</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBSegmentedButton = class(TSegmentedButton)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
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
    /// <summary>Fired when the value changes (both user action and field change).</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>Knob. Links <c>Position</c> with a numeric field both ways. The value is clamped to <c>Min</c>~<c>Max</c>.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBKnob = class(TKnob)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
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
    /// <summary>Fired when the value changes (both user action and field change).</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>Up-down button. Links <c>Value</c> with a numeric field both ways.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBStepper = class(TStepper)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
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
    /// <summary>Fired when the value changes (both user action and field change).</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>Volume control. Links <c>Volume</c> (0~100) with a numeric field both ways. Mute is not linked.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBVolumeControl = class(TVolumeControl)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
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
    /// <summary>Fired when the value changes (both user action and field change).</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>Verification code input. Links <c>Text</c> with a string field both ways.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBOtpInput = class(TOtpInput)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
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
    /// <summary>Fired when the value changes (both user action and field change).</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>Shortcut input. Links the <c>Shortcut</c> text (e.g. 'Ctrl+Shift+K') with a string field both ways.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBKeyCaptureEdit = class(TKeyCaptureEdit)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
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
    /// <summary>Fired when the value changes (both user action and field change).</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>Progress bar. Only shows the value of a numeric field as <c>Position</c>.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBProgressBar = class(TProgressBar)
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

  /// <summary>Wave progress indicator. Only shows the value of a numeric field as <c>Position</c>.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBWaveProgressBar = class(TWaveProgressBar)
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

  /// <summary>
  ///   Tag input. Links the tag list, joined by a delimiter, with one string field both ways.
  /// </summary>
  /// <remarks>Warning: a delimiter in a tag's text splits it in two when read — choose a delimiter not used in tags.</remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBTagEdit = class(TTagEdit)
  strict private
    FLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnChange: TNotifyEvent;
    FDelimiter: Char;
    procedure BeginChange;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure InternalOnChange(ASender: TObject);
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDelimiter(AValue: Char);
    procedure UpdateData(ASender: TObject);
  protected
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
    /// <summary>Character put between tags when writing to the field. Default comma.</summary>
    property Delimiter: Char read FDelimiter write SetDelimiter default ',';
    /// <summary>Fired when the tags change (both user action and field change).</summary>
    property OnTagsChanged: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

  /// <summary>
  ///   Range slider. Links the lower (<c>LowValue</c>) and upper (<c>HighValue</c>) bounds with two numeric fields
  ///   both ways.
  /// </summary>
  /// <remarks>Both fields must be in the same data source. Setting only one field is fine — only that side is linked.</remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBRangeSlider = class(TRangeSlider)
  strict private
    FLowLink: TDBFieldLink;
    FHighLink: TDBFieldLink;
    FUpdatingFromField: Boolean;
    FEnteringEdit: Boolean;
    FUserOnChange: TNotifyEvent;
    procedure DataChange(ASender: TObject);
    function  GetDataSource: TDataSource;
    function  GetHighDataField: string;
    function  GetLowDataField: string;
    procedure InternalOnChange(ASender: TObject);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetHighDataField(const AValue: string);
    procedure SetLowDataField(const AValue: string);
    procedure UpdateHigh(ASender: TObject);
    procedure UpdateLow(ASender: TObject);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>Data source to link (shared by both fields).</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Field name holding the lower bound.</summary>
    property LowDataField: string read GetLowDataField write SetLowDataField;
    /// <summary>Field name holding the upper bound.</summary>
    property HighDataField: string read GetHighDataField write SetHighDataField;
    /// <summary>Fired when the range changes (both user action and field change).</summary>
    property OnChange: TNotifyEvent read FUserOnChange write FUserOnChange;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

{$REGION 'TDBToggleButton'}

constructor TDBToggleButton.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBToggleButton.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — InternalOnChange 가 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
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

procedure TDBToggleButton.InternalOnChange(ASender: TObject);
begin
  if (not FUpdatingFromField) and FLink.Binding.IsBound then
  begin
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

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

procedure TDBToggleButton.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetAsBoolean(Checked);
end;

procedure TDBToggleButton.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDBToggleButton.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBToggleButton.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBToggleButton.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBToggleButton.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBToggleButton.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBToggleButton.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDBSegmentedButton'}

constructor TDBSegmentedButton.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBSegmentedButton.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — InternalOnChange 가 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      SelectedIndex := Integer(FLink.Binding.GetAsInteger);
    end
    else
    begin
      SelectedIndex := 0;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

procedure TDBSegmentedButton.InternalOnChange(ASender: TObject);
begin
  if (not FUpdatingFromField) and FLink.Binding.IsBound then
  begin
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

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

procedure TDBSegmentedButton.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetAsInteger(SelectedIndex);
end;

procedure TDBSegmentedButton.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDBSegmentedButton.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBSegmentedButton.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBSegmentedButton.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBSegmentedButton.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBSegmentedButton.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBSegmentedButton.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDBKnob'}

constructor TDBKnob.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBKnob.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — InternalOnChange 가 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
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

procedure TDBKnob.InternalOnChange(ASender: TObject);
begin
  if (not FUpdatingFromField) and FLink.Binding.IsBound then
  begin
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

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

procedure TDBKnob.UpdateData(ASender: TObject);
begin
  if FLink.Binding.FieldInfo.DataType = dtInteger then
  begin
    FLink.Binding.SetAsInteger(Position);
  end
  else
  begin
    FLink.Binding.SetAsFloat(Position);
  end;
end;

procedure TDBKnob.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDBKnob.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBKnob.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBKnob.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBKnob.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBKnob.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBKnob.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDBStepper'}

constructor TDBStepper.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBStepper.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — InternalOnChange 가 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      Value := FLink.Binding.GetAsFloat;
    end
    else
    begin
      Value := Min;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

procedure TDBStepper.InternalOnChange(ASender: TObject);
begin
  if (not FUpdatingFromField) and FLink.Binding.IsBound then
  begin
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

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

procedure TDBStepper.UpdateData(ASender: TObject);
begin
  if FLink.Binding.FieldInfo.DataType = dtInteger then
  begin
    FLink.Binding.SetAsInteger(Round(Value));
  end
  else
  begin
    FLink.Binding.SetAsFloat(Value);
  end;
end;

procedure TDBStepper.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDBStepper.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBStepper.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBStepper.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBStepper.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBStepper.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBStepper.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDBVolumeControl'}

constructor TDBVolumeControl.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBVolumeControl.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — InternalOnChange 가 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      Volume := Round(FLink.Binding.GetAsFloat);
    end
    else
    begin
      Volume := 0;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

procedure TDBVolumeControl.InternalOnChange(ASender: TObject);
begin
  if (not FUpdatingFromField) and FLink.Binding.IsBound then
  begin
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

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

procedure TDBVolumeControl.UpdateData(ASender: TObject);
begin
  if FLink.Binding.FieldInfo.DataType = dtInteger then
  begin
    FLink.Binding.SetAsInteger(Volume);
  end
  else
  begin
    FLink.Binding.SetAsFloat(Volume);
  end;
end;

procedure TDBVolumeControl.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDBVolumeControl.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBVolumeControl.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBVolumeControl.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBVolumeControl.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBVolumeControl.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBVolumeControl.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDBOtpInput'}

constructor TDBOtpInput.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBOtpInput.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — InternalOnChange 가 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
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
end;

procedure TDBOtpInput.InternalOnChange(ASender: TObject);
begin
  if (not FUpdatingFromField) and FLink.Binding.IsBound then
  begin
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

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

procedure TDBOtpInput.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetText(Text);
end;

procedure TDBOtpInput.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDBOtpInput.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBOtpInput.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBOtpInput.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBOtpInput.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBOtpInput.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBOtpInput.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDBKeyCaptureEdit'}

constructor TDBKeyCaptureEdit.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBKeyCaptureEdit.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  // 필드 값을 화면에 옮기는 중임을 표시한다 — InternalOnChange 가 사용자 조작으로 보고 되쓰지 않게.
  FUpdatingFromField := True;
  try
    if FLink.Binding.IsBound and not FLink.Binding.IsNull then
    begin
      Shortcut := FLink.Binding.GetText;
    end
    else
    begin
      Shortcut := '';
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

procedure TDBKeyCaptureEdit.InternalOnChange(ASender: TObject);
begin
  if (not FUpdatingFromField) and FLink.Binding.IsBound then
  begin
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

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

procedure TDBKeyCaptureEdit.UpdateData(ASender: TObject);
begin
  FLink.Binding.SetText(Shortcut);
end;

procedure TDBKeyCaptureEdit.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDBKeyCaptureEdit.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBKeyCaptureEdit.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBKeyCaptureEdit.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBKeyCaptureEdit.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBKeyCaptureEdit.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBKeyCaptureEdit.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDBProgressBar'}

constructor TDBProgressBar.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

procedure TDBProgressBar.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound and not FLink.Binding.IsNull then
  begin
    Position := Round(FLink.Binding.GetAsFloat);
  end
  else
  begin
    Position := Min;
  end;
end;

procedure TDBProgressBar.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDBProgressBar.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBProgressBar.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBProgressBar.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBProgressBar.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBProgressBar.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBProgressBar.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDBWaveProgressBar'}

constructor TDBWaveProgressBar.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, nil);
end;

procedure TDBWaveProgressBar.DataChange(ASender: TObject);
begin
  if FLink.Binding.IsBound and not FLink.Binding.IsNull then
  begin
    Position := Round(FLink.Binding.GetAsFloat);
  end
  else
  begin
    Position := Min;
  end;
end;

procedure TDBWaveProgressBar.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDBWaveProgressBar.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBWaveProgressBar.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBWaveProgressBar.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBWaveProgressBar.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBWaveProgressBar.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBWaveProgressBar.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDBTagEdit'}

constructor TDBTagEdit.Create(AOwner: TComponent);
begin
  inherited;

  FDelimiter := ',';
  inherited OnTagsChanged := InternalOnChange;

  FLink.Setup(Self, DataChange, UpdateData);
end;

procedure TDBTagEdit.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  FUpdatingFromField := True;
  try
    var LTags := TStringList.Create;
    try
      if FLink.Binding.IsBound and not FLink.Binding.IsNull then
      begin
        for var LPart in FLink.Binding.GetText.Split([FDelimiter]) do
        begin
          var LTag := LPart.Trim;
          if LTag <> '' then
          begin
            LTags.Add(LTag);
          end;
        end;
      end;

      DropPending;   // 앞 레코드에서 치던 글자
      Tags := LTags;
    finally
      LTags.Free;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

procedure TDBTagEdit.TextTyped;
begin
  inherited TextTyped;

  { 태그가 되기 전이라도 저장하면 함께 들어가게(UpdateData) }
  if PendingText <> '' then
  begin
    BeginChange;
  end;
end;

procedure TDBTagEdit.InternalOnChange(ASender: TObject);
begin
  BeginChange;

  if Assigned(FUserOnChange) then
  begin
    FUserOnChange(Self);
  end;
end;

procedure TDBTagEdit.BeginChange;
begin
  if (not FUpdatingFromField) and FLink.Binding.IsBound then
  begin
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
end;

procedure TDBTagEdit.SetDelimiter(AValue: Char);
begin
  if FDelimiter <> AValue then
  begin
    FDelimiter := AValue;
    DataChange(Self);
  end;
end;

procedure TDBTagEdit.UpdateData(ASender: TObject);
begin
  { 치던 글자도 태그로 넣는다. 받지 않으면(중복, 개수 제한, OnTagAdding) 빠뜨린 채 저장하지 않는다 }
  CommitPending;
  if PendingText <> '' then
  begin
    DatabaseError(SLangDef('grid.edit.invalid', '값이 올바르지 않습니다'));
  end;

  if Tags.Count = 0 then
  begin
    FLink.Binding.Clear;
    Exit;
  end;

  FLink.Binding.SetText(string.Join(FDelimiter, Tags.ToStringArray));
end;

procedure TDBTagEdit.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

function TDBTagEdit.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBTagEdit.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBTagEdit.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBTagEdit.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBTagEdit.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBTagEdit.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

{$ENDREGION}

{$REGION 'TDBRangeSlider'}

constructor TDBRangeSlider.Create(AOwner: TComponent);
begin
  inherited;

  inherited OnChange := InternalOnChange;

  FLowLink.Setup(Self, DataChange, UpdateLow);
  FHighLink.Setup(Self, DataChange, UpdateHigh);
end;

procedure TDBRangeSlider.DataChange(ASender: TObject);
begin
  if FEnteringEdit then
  begin
    Exit;
  end;

  FUpdatingFromField := True;
  try
    var LLow := Min;
    var LHigh := Max;

    if FLowLink.Binding.IsBound and not FLowLink.Binding.IsNull then
    begin
      LLow := Round(FLowLink.Binding.GetAsFloat);
    end;

    if FHighLink.Binding.IsBound and not FHighLink.Binding.IsNull then
    begin
      LHigh := Round(FHighLink.Binding.GetAsFloat);
    end;

    { 주의: 하한은 상한을, 상한은 하한을 넘지 못한다(조상의 설정자가 가둔다). 새 구간이 지금 구간과
      겹치지 않으면 넣는 순서에 따라 한쪽이 잘린다 — 넓히는 쪽부터 넣는다. }
    if LHigh >= HighValue then
    begin
      HighValue := LHigh;
      LowValue := LLow;
    end
    else
    begin
      LowValue := LLow;
      HighValue := LHigh;
    end;
  finally
    FUpdatingFromField := False;
  end;
end;

function TDBRangeSlider.GetDataSource: TDataSource;
begin
  Result := FLowLink.DataSource;
end;

function TDBRangeSlider.GetHighDataField: string;
begin
  Result := FHighLink.DataField;
end;

function TDBRangeSlider.GetLowDataField: string;
begin
  Result := FLowLink.DataField;
end;

procedure TDBRangeSlider.InternalOnChange(ASender: TObject);
begin
  if not FUpdatingFromField then
  begin
    var LEditing := True;
    FEnteringEdit := True;
    try

    if FLowLink.Binding.IsBound then
    begin
      LEditing := FLowLink.Binding.BeginEdit;
      if LEditing then
      begin
        FLowLink.Binding.MarkModified;
      end;
    end;

    if LEditing and FHighLink.Binding.IsBound then
    begin
      LEditing := FHighLink.Binding.BeginEdit;
      if LEditing then
      begin
        FHighLink.Binding.MarkModified;
      end;
    end;
    finally
      FEnteringEdit := False;
    end;

    if not LEditing then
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

procedure TDBRangeSlider.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLowLink.Notify(AComponent, AOperation);
  FHighLink.Notify(AComponent, AOperation);
end;

procedure TDBRangeSlider.SetDataSource(AValue: TDataSource);
begin
  FLowLink.DataSource := AValue;
  FHighLink.DataSource := AValue;
end;

procedure TDBRangeSlider.SetHighDataField(const AValue: string);
begin
  FHighLink.DataField := AValue;
end;

procedure TDBRangeSlider.SetLowDataField(const AValue: string);
begin
  FLowLink.DataField := AValue;
end;

procedure TDBRangeSlider.UpdateHigh(ASender: TObject);
begin
  if FHighLink.Binding.FieldInfo.DataType = dtInteger then
  begin
    FHighLink.Binding.SetAsInteger(HighValue);
  end
  else
  begin
    FHighLink.Binding.SetAsFloat(HighValue);
  end;
end;

procedure TDBRangeSlider.UpdateLow(ASender: TObject);
begin
  if FLowLink.Binding.FieldInfo.DataType = dtInteger then
  begin
    FLowLink.Binding.SetAsInteger(LowValue);
  end
  else
  begin
    FLowLink.Binding.SetAsFloat(LowValue);
  end;
end;

{$ENDREGION}

end.
