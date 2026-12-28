/// <summary>
///   숫자 필드에 묶은 숫자 입력 칸 <see cref="TDBNumberEdit"/> 와, 숫자 칸을 필드에 잇는 <see cref="TDBNumberLink"/>.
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
  ///   숫자 입력 칸 하나를 필드에 잇는다: 값을 옮기고, 필드의 타입에서 칸의 규칙을 정한다.
  /// </summary>
  /// <remarks>
  ///   <c>TCustomNumberEdit</c> 의 데이터 판이면 어느 것이든 이 객체를 하나 두고 쓴다.
  ///   <para>값은 필드의 타입 그대로 옮긴다: <c>Largeint</c>·<c>Currency</c>·<c>TBcd</c> 는 <c>Double</c> 을 거치지
  ///   않는다.</para>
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

    /// <summary>필드의 타입에 맞는 종류. 필드가 없으면 정수.</summary>
    function  Kind: TNumberKind;
    /// <summary>필드의 소수 자릿수. 정해져 있지 않으면 -1.</summary>
    function  Places: Integer;
    /// <summary>필드의 범위(<c>MinValue</c>, <c>MaxValue</c>). 둘 다 0 이면 범위가 없습니다.</summary>
    function  Range(out AMin, AMax: TDecimal): Boolean;

    procedure Bind(const ABinding: IFieldBinding);
    /// <summary>사람이 값을 바꾼 뒤 부른다: 데이터셋을 편집 상태로 둔다.</summary>
    procedure Changed;
    /// <summary>칸을 떠날 때 부른다: 값을 필드에 쓴다. 필드가 거부하면 예외가 그대로 온다.</summary>
    procedure Commit;
    procedure Notify(AComponent: TComponent; AOperation: TOperation);

    property DataField: string read GetDataField write SetDataField;
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    property Field: TField read GetField;
    property ReadOnly: Boolean read GetReadOnly write SetReadOnly;
  end;

  /// <summary>
  ///   숫자 입력 칸을 <c>DataSource</c>/<c>DataField</c> 에 묶은 판. NULL 은 빈 칸입니다.
  /// </summary>
  /// <remarks>
  ///   종류, 소수 자릿수, 범위는 필드에서 옵니다: 정수 필드는 정수, <c>TBCDField</c> 와 <c>TCurrencyField</c> 는 통화,
  ///   <c>TFMTBCDField</c> 는 십진수, 나머지 실수 필드는 실수. <c>NumberKind</c>, <c>DecimalPlaces</c>, <c>MinValue</c>,
  ///   <c>MaxValue</c> 를 직접 정하면 그것이 우선합니다.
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
    /// <summary>치던 것을 값으로 확정한다(OnExit 없이). <see cref="TControl.FinishEdit"/> 참조.</summary>
    function FinishEdit: Boolean; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>묶인 필드. 없으면 nil.</summary>
    property Field: TField read GetField;

    /// <summary><c>TDataSet</c> 이 아닌 소스(JSON·XML 등)를 직접 붙입니다. <c>nil</c> 이면 <c>DataSource</c> 로 돌아갑니다.</summary>
    procedure BindTo(const ABinding: IFieldBinding);
  published
    /// <summary>묶을 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>담는 수의 종류. 정하지 않으면 필드의 타입을 따릅니다.</summary>
    property NumberKind: TNumberKind read GetNumberKind write SetNumberKind stored FKindGiven;
    /// <summary>사람이 고칠 수 없게 할지. 필드나 데이터셋이 읽기 전용이면 이것이 꺼져 있어도 고칠 수 없습니다.</summary>
    property ReadOnly: Boolean read GetReadOnly write SetDbReadOnly default False;
  end;

  /// <summary>숫자 입력 칸의 값을 <c>TBcd</c> 로 읽고 쓴다.</summary>
  TNumberEditBcdHelper = class helper for TCustomNumberEdit
  private
    function  GetAsBcd: TBcd;
    procedure SetAsBcd(const AValue: TBcd);
  public
    /// <summary>값, <c>TBcd</c> 로. 빈 칸은 0 입니다.</summary>
    property AsBcd: TBcd read GetAsBcd write SetAsBcd;
  end;

/// <summary><c>TBcd</c> 를 십진수로, 정확히.</summary>
function BcdToDecimal(const AValue: TBcd): TDecimal;
/// <summary>십진수를 <c>TBcd</c> 로, 정확히.</summary>
/// <exception cref="ERangeError">64자리를 넘을 때.</exception>
function DecimalToBcd(const AValue: TDecimal): TBcd;
/// <summary>필드의 범위(<c>MinValue</c>, <c>MaxValue</c>). 둘 다 0 이면 범위가 없습니다(False).</summary>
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
