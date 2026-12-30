/// <summary>
///   <see cref="TDBNumberEdit"/>, a number input box bound to a numeric field, and <see cref="TDBNumberLink"/>, which
///   links a number box to a field.
/// </summary>
unit Vcl.DbNumberEdit;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Decimals,
  System.DataBinding,
  Data.DB,
  Data.FmtBcd,
  Vcl.DbFieldLink,
  Vcl.NumberEdit;
{$ENDREGION}

type
  /// <summary>
  ///   Links one number input box to a field: moves values and derives the box's rules from the field type.
  /// </summary>
  /// <remarks>
  ///   Any data version of <c>TCustomNumberEdit</c> keeps one of this object and uses it.
  ///   <para>Values are moved in the field's type as is: <c>Largeint</c>, <c>Currency</c> and <c>TBcd</c> do not pass
  ///   through <c>Double</c>.</para>
  /// </remarks>
  TDBNumberLink = class
  private
    FEdit: TCustomNumberEdit;
    FLink: TDBFieldLink;

    procedure ActiveChange(ASender: TObject);
    procedure DataChange(ASender: TObject);
    procedure UpdateData(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    function  GetReadOnly: Boolean;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetReadOnly(AValue: Boolean);
    procedure UpdateReadOnly;
  public
    constructor Create(AEdit: TCustomNumberEdit);

    /// <summary>Kind suited to the field type. Integer if there is no field.</summary>
    function  Kind: TNumberKind;
    /// <summary>Number of decimal places of the field. -1 if not set.</summary>
    function  Places: Integer;
    /// <summary>The field's range (<c>MinValue</c>, <c>MaxValue</c>). If both are 0 there is no range.</summary>
    function  Range(out AMin, AMax: TDecimal): Boolean;

    procedure Bind(const ABinding: IFieldBinding);
    /// <summary>Called after a person changed the value: puts the dataset into edit state.</summary>
    procedure Changed;
    /// <summary>Called when leaving the box: writes the value to the field. If the field refuses, the exception comes as is.</summary>
    procedure Commit;
    procedure Notify(AComponent: TComponent; AOperation: TOperation);

    property DataField: string read GetDataField write SetDataField;
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    property Field: TField read GetField;
    property ReadOnly: Boolean read GetReadOnly write SetReadOnly;
  end;

  /// <summary>
  ///   Number input box bound to <c>DataSource</c>/<c>DataField</c>. NULL is an empty box.
  /// </summary>
  /// <remarks>
  ///   Kind, decimal places and range come from the field: integer fields are integer, <c>TBCDField</c> and
  ///   <c>TCurrencyField</c> currency, <c>TFMTBCDField</c> decimal, other floating point fields float. If
  ///   <c>NumberKind</c>, <c>DecimalPlaces</c>, <c>MinValue</c> or <c>MaxValue</c> are set directly, they take
  ///   precedence.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBNumberEdit = class(TNumberEdit)
  private
    FKindGiven: Boolean;
    FLink: TDBNumberLink;

    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    function  GetNumberKind: TNumberKind;
    function  GetReadOnly: Boolean;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDbReadOnly(AValue: Boolean);
    procedure SetNumberKind(AValue: TNumberKind);
  protected
    function  DefinedPlaces: Integer; override;
    procedure DoChange; override;
    procedure DoExit; override;
    function  EffectiveKind: TNumberKind; override;
    function  IsValueTextStored: Boolean; override;
    function  LowerBound(out AValue: TDecimal): Boolean; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    function  UpperBound(out AValue: TDecimal): Boolean; override;
  public
    /// <summary>Commits what was being typed as a value (without OnExit). See
/// <see cref="TControl.FinishEdit"/>.</summary>
    function FinishEdit: Boolean; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Bound field. nil if none.</summary>
    property Field: TField read GetField;

    /// <summary>Attaches a source other than <c>TDataSet</c> (JSON, XML and so on) directly. <c>nil</c> returns to <c>DataSource</c>.</summary>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>Name of the field to bind.</summary>
    property DataField: string read GetDataField write SetDataField;
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Kind of number held. If not set, it follows the field type.</summary>
    property NumberKind: TNumberKind read GetNumberKind write SetNumberKind stored FKindGiven;
    /// <summary>Whether a person cannot edit. If the field or dataset is read-only, it cannot be edited even with this off.</summary>
    property ReadOnly: Boolean read GetReadOnly write SetDbReadOnly default False;
  end;

  /// <summary>Reads and writes the number input box's value as <c>TBcd</c>.</summary>
  TNumberEditBcdHelper = class helper for TCustomNumberEdit
  private
    function  GetAsBcd: TBcd;
    procedure SetAsBcd(const AValue: TBcd);
  public
    /// <summary>Value as <c>TBcd</c>. An empty box is 0.</summary>
    property AsBcd: TBcd read GetAsBcd write SetAsBcd;
  end;

/// <summary><c>TBcd</c> to decimal, exactly.</summary>
function BcdToDecimal(const AValue: TBcd): TDecimal;
/// <summary>Decimal to <c>TBcd</c>, exactly.</summary>
/// <exception cref="ERangeError">When more than 64 digits.</exception>
function DecimalToBcd(const AValue: TDecimal): TBcd;
/// <summary>The field's range (<c>MinValue</c>, <c>MaxValue</c>). If both are 0 there is no range (False).</summary>
function FieldRange(AField: TField; out AMin, AMax: TDecimal): Boolean;

implementation

type
  { protected 메서드를 부르는 자리 }
  TNumberEditAccess = class(TCustomNumberEdit);

function BcdToDecimal(const AValue: TBcd): TDecimal;
begin
  Result := Data.DB.BcdToDecimal(AValue);
end;

function DecimalToBcd(const AValue: TDecimal): TBcd;
begin
  Result := Data.DB.DecimalToBcd(AValue);
end;

{ 필드의 값. 글 필드가 수가 아니면 False. }
function ReadField(AField: TField; out AValue: TDecimal): Boolean;
begin
  Result := True;

  if AField is TNumericField then
  begin
    AValue := AField.AsDecimal;
  end
  else
  begin
    Result := TDecimal.TryParse(AField.AsString.Trim, AValue) or
      TDecimal.TryParse(AField.AsString, AValue, FormatSettings);
  end;
end;

procedure WriteField(AField: TField; const AValue: TDecimal);
begin
  if AField is TNumericField then
  begin
    AField.AsDecimal := AValue;
  end
  else
  begin
    AField.AsString := AValue.ToString;
  end;
end;

function FieldRange(AField: TField; out AMin, AMax: TDecimal): Boolean;

  procedure Take(const AFrom, ATo: TDecimal);
  begin
    AMin := AFrom;
    AMax := ATo;
  end;

begin
  Take(0, 0);

  if AField is TLongintField then
  begin
    Take(TLongintField(AField).MinValue, TLongintField(AField).MaxValue);
  end
  else
  if AField is TLargeintField then
  begin
    Take(TLargeintField(AField).MinValue, TLargeintField(AField).MaxValue);
  end
  else
  if AField is TLongWordField then
  begin
    Take(TLongWordField(AField).MinValue, TLongWordField(AField).MaxValue);
  end
  else
  if AField is TBCDField then
  begin
    Take(TBCDField(AField).MinValue, TBCDField(AField).MaxValue);
  end
  else
  if AField is TFMTBCDField then
  begin
    { 글로 주는 범위는 로캘의 소수점으로 적혀 있다 }
    Take(TDecimal.Parse(TFMTBCDField(AField).MinValue, FormatSettings),
      TDecimal.Parse(TFMTBCDField(AField).MaxValue, FormatSettings));
  end
  else
  if AField is TFloatField then
  begin
    Take(TFloatField(AField).MinValue, TFloatField(AField).MaxValue);
  end
  else
  if AField is TSingleField then
  begin
    Take(TDecimal.FromDouble(TSingleField(AField).MinValue, 7), TDecimal.FromDouble(TSingleField(AField).MaxValue, 7));
  end
  else
  if AField is TExtendedField then
  begin
    Take(TExtendedField(AField).MinValue, TExtendedField(AField).MaxValue);
  end;

  { 데이터셋의 규칙과 같다: 둘 다 0 이면 범위가 없다 }
  Result := not (AMin.IsZero and AMax.IsZero);
end;

{$REGION 'TDBNumberLink'}

constructor TDBNumberLink.Create(AEdit: TCustomNumberEdit);
begin
  inherited Create;

  FEdit := AEdit;
  FLink.Setup(AEdit, DataChange, UpdateData, ActiveChange);
end;

function TDBNumberLink.Kind: TNumberKind;
begin
  Result := nkInteger;

  var LField := FLink.Field;
  if LField = nil then
  begin
    Exit;
  end;

  if (LField is TBCDField) or (LField is TCurrencyField) then
  begin
    Result := nkCurrency;
  end
  else
  if (LField is TFloatField) or (LField is TSingleField) or (LField is TExtendedField) then
  begin
    Result := nkFloat;
  end
  else
  if not ((LField is TLongintField) or (LField is TLargeintField) or (LField is TLongWordField)) then
  begin
    Result := nkDecimal;
  end;
end;

function TDBNumberLink.Places: Integer;
begin
  Result := -1;

  var LField := FLink.Field;
  if LField is TFMTBCDField then
  begin
    { 주의: Size 0 은 소수가 없다는 뜻이 아니다 — sum(amount) 처럼 서버가 자릿수를 알리지 않는 열도 0 이다 }
    Result := LField.DecimalLimit;
  end
  else
  { 4 는 소수 자릿수를 알 수 없는 통화 필드의 기본값이기도 하다 — 그때는 0 을 채우지 않는다 }
  if (LField is TBCDField) and (LField.Size < 4) then
  begin
    Result := LField.Size;
  end;
end;

function TDBNumberLink.Range(out AMin, AMax: TDecimal): Boolean;
begin
  Result := FieldRange(FLink.Field, AMin, AMax);
end;

procedure TDBNumberLink.ActiveChange(ASender: TObject);
begin
  UpdateReadOnly;
end;

procedure TDBNumberLink.Bind(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  { 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 이후의 변화만 알린다. }
  DataChange(Self);
end;

procedure TDBNumberLink.DataChange(ASender: TObject);
begin
  var LEdit := TNumberEditAccess(FEdit);
  var LBinding := FLink.Binding;

  if LBinding.IsBound and not LBinding.IsNull then
  begin
    var LValue: TDecimal;
    var LRead := if FLink.Field <> nil then ReadField(FLink.Field, LValue)
      else (TDecimal.TryParse(LBinding.GetText.Trim, LValue) or
        TDecimal.TryParse(LBinding.GetText, LValue, FormatSettings));

    if LRead then
    begin
      LEdit.LoadValue(LValue);
    end
    else
    begin
      LEdit.PutText('');
    end;
  end
  else
  begin
    LEdit.PutText('');

    if (csDesigning in FEdit.ComponentState) and not LBinding.IsBound and (FLink.DataField <> '') then
    begin
      FEdit.Placeholder := '[' + FLink.DataField + ']';
    end;
  end;

  UpdateReadOnly;
end;

procedure TDBNumberLink.UpdateData(ASender: TObject);
begin
  var LBinding := FLink.Binding;

  { 툴바로 저장하면 칸을 떠나지 않은 채 온다. 틀린 식을 두고 옛 값을 저장하지 않는다. }
  if not TNumberEditAccess(FEdit).FinishTyped(True) then
  begin
    DatabaseError(TNumberEditAccess(FEdit).RuleError);
  end;

  if FEdit.IsEmpty then
  begin
    LBinding.Clear;
  end
  else
  if FLink.Field <> nil then
  begin
    WriteField(FLink.Field, FEdit.Value);
  end
  else
  begin
    LBinding.SetText(FEdit.Value.ToString);
  end;
end;

procedure TDBNumberLink.Changed;
begin
  var LBinding := FLink.Binding;
  if LBinding.IsBound and LBinding.BeginEdit then
  begin
    LBinding.MarkModified;
  end;
end;

procedure TDBNumberLink.Commit;
begin
  if not FLink.Binding.IsEditing then
  begin
    Exit;
  end;

  try
    FLink.Binding.CommitRecord;
  except
    FEdit.SelectAll;
    FEdit.SetFocus;
    raise;
  end;
end;

procedure TDBNumberLink.Notify(AComponent: TComponent; AOperation: TOperation);
begin
  FLink.Notify(AComponent, AOperation);
end;

procedure TDBNumberLink.UpdateReadOnly;
begin
  var LBinding := FLink.Binding;
  TNumberEditAccess(FEdit).SetReadOnly(FLink.ReadOnly or
    ((FLink.DataSource <> nil) and ((LBinding = nil) or not LBinding.CanModify)));
end;

function TDBNumberLink.GetDataField: string;
begin
  Result := FLink.DataField;
end;

procedure TDBNumberLink.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

function TDBNumberLink.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

procedure TDBNumberLink.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

function TDBNumberLink.GetField: TField;
begin
  Result := FLink.Field;
end;

function TDBNumberLink.GetReadOnly: Boolean;
begin
  Result := FLink.ReadOnly;
end;

procedure TDBNumberLink.SetReadOnly(AValue: Boolean);
begin
  FLink.ReadOnly := AValue;
  UpdateReadOnly;
end;

{$ENDREGION}

{$REGION 'TDBNumberEdit'}

constructor TDBNumberEdit.Create(AOwner: TComponent);
begin
  { 조상의 생성자가 이미 종류와 자릿수를 묻는다 }
  FLink := TDBNumberLink.Create(Self);

  inherited;
end;

destructor TDBNumberEdit.Destroy;
begin
  inherited;

  FreeAndNil(FLink);
end;

function TDBNumberEdit.EffectiveKind: TNumberKind;
begin
  Result := if FKindGiven or (FLink = nil) or (FLink.Field = nil) then inherited EffectiveKind else FLink.Kind;
end;

function TDBNumberEdit.DefinedPlaces: Integer;
begin
  Result := inherited DefinedPlaces;
  if (Result < 0) and (FLink <> nil) then
  begin
    Result := FLink.Places;
  end;
end;

function TDBNumberEdit.LowerBound(out AValue: TDecimal): Boolean;
begin
  var LOther: TDecimal;
  Result := inherited LowerBound(AValue) or ((FLink <> nil) and FLink.Range(AValue, LOther));
end;

function TDBNumberEdit.UpperBound(out AValue: TDecimal): Boolean;
begin
  var LOther: TDecimal;
  Result := inherited UpperBound(AValue) or ((FLink <> nil) and FLink.Range(LOther, AValue));
end;

function TDBNumberEdit.IsValueTextStored: Boolean;
begin
  { 값은 필드의 것이다 }
  Result := False;
end;

procedure TDBNumberEdit.BindTo(const ABinding: IFieldBinding);
begin
  FLink.Bind(ABinding);
end;

procedure TDBNumberEdit.DoChange;
begin
  inherited;

  FLink.Changed;
end;

function TDBNumberEdit.FinishEdit: Boolean;
begin
  Result := inherited FinishEdit;
  if Result then
  begin
    FLink.Commit;
  end;
end;

procedure TDBNumberEdit.DoExit;
begin
  { 다듬은 값(범위에 맞추기 등)이 필드에 가도록 먼저 마무리한다 }
  FinishInput;
  FLink.Commit;

  inherited;
end;

procedure TDBNumberEdit.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if FLink <> nil then
  begin
    FLink.Notify(AComponent, AOperation);
  end;
end;

function TDBNumberEdit.GetDataField: string;
begin
  Result := FLink.DataField;
end;

procedure TDBNumberEdit.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

function TDBNumberEdit.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

procedure TDBNumberEdit.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

function TDBNumberEdit.GetField: TField;
begin
  Result := FLink.Field;
end;

function TDBNumberEdit.GetNumberKind: TNumberKind;
begin
  Result := EffectiveKind;
end;

procedure TDBNumberEdit.SetNumberKind(AValue: TNumberKind);
begin
  FKindGiven := True;
  inherited NumberKind := AValue;
  RulesChanged;
end;

function TDBNumberEdit.GetReadOnly: Boolean;
begin
  Result := FLink.ReadOnly;
end;

procedure TDBNumberEdit.SetDbReadOnly(AValue: Boolean);
begin
  FLink.ReadOnly := AValue;
end;

{$ENDREGION}

{$REGION 'TNumberEditBcdHelper'}

function TNumberEditBcdHelper.GetAsBcd: TBcd;
begin
  Result := DecimalToBcd(Value);
end;

procedure TNumberEditBcdHelper.SetAsBcd(const AValue: TBcd);
begin
  Value := BcdToDecimal(AValue);
end;

{$ENDREGION}

initialization
  RegisterClasses([TDBNumberEdit]);

end.
