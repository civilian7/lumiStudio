/// <summary>
///   D2D spin edit (TSpinEdit): a single-class unit with number input + up/down step buttons.
/// </summary>
unit Vcl.Samples.Spin;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.Classes,
  System.Types,
  System.Decimals,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Direct2D,
  Vcl.Edit,
  Vcl.ScrollController,
  Vcl.UIAProvider;
{$ENDREGION}

type
  /// <summary>
  ///   D2D spin edit. Number input + ↑↓ buttons.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TSpinEdit = class(TCustomEdit)
  private
    FDecimalPlaces: Integer;
    FIncrement: Double;
    FMax: Double;
    FMin: Double;
    { Who set it: it counts as set even when the value equals an unset 0 }
    FMaxGiven: Boolean;
    FMinGiven: Boolean;
    FPageIncrement: Double;
    FHotPart: Integer;          // hovered part of the spin buttons (0=none, 1=up, 2=down)
    FPressedPart: Integer;      // pressed part of the spin buttons (0=none, 1=up, 2=down)
    FRepeatDelta: Double;       // value added on each firing during repeat (+Increment / -Increment)
    FRepeater: TScrollRepeater;
    FValue: Double;
    FTypedPending: Boolean;   // the value changed while typing and OnChange has not been raised yet

    function  ClearValue: Double;
    { Min equals Max: no range, like Delphi }
    function  IsUnlimited: Boolean;
    function  LimitsCross: Boolean;
    { Value confined to the range. Not confined while a form file is being read: the next line changes the range (Loaded adjusts it) }
    function  KeptInLimits(AValue: Double): Double;
    /// <summary>Determines which cell of the spin button the coordinates are in (0=outside, 1=up, 2=down).</summary>
    function  SpinPartAt(AX, AY: Integer): Integer;
    /// <summary>Updates the hover part and repaints if it changed.</summary>
    procedure SetHotPart(AValue: Integer);
    /// <summary>Handler fired repeatedly while the button is held.</summary>
    procedure DoSpinRepeat(ASender: TObject);
    function  FormatValue: string;
    { Reads the field text. Unfinished text ('', '-') is the current value. False: a number that does not fit; AError is the reason }
    function  ReadTyped(out AValue: Double; out AError: string): Boolean;
    { The reason if the number cannot be held to the last digit by a Double. Numbers that would be cut for being out of range are not judged here }
    function  DigitsError: string;
    function  LimitText(AValue: Double): string;
    function  OutsideLimits(AValue: Double): Boolean;
    procedure LimitsChanged;
    procedure SetDecimalPlaces(AValue: Integer);
    procedure SetMax(AValue: Double);
    procedure SetMin(AValue: Double);
    procedure SetValue(AValue: Double);
    procedure SyncTextFromValue;
    function  IsIncrementStored: Boolean;
    function  IsMaxStored: Boolean;
    function  IsMinStored: Boolean;
    function  IsPageIncrementStored: Boolean;
  protected
    procedure Loaded; override;
    { Whether the typed text is a number that fits in this field. If not, text and value are left as they are and the reason is written to ErrorText }
    function  CheckTyped(ATell: Boolean): Boolean;
    { The reason the typed text cannot be accepted. Accepted if empty }
    function  TypedError: string; virtual;
    { The typed number to the last digit. False for unfinished text ('', '-'), with AError empty }
    function  ReadTypedDecimal(out AValue: TDecimal; out AError: string): Boolean;
    { If only one side is set, is the other 0 (Delphi)? Otherwise only the set side is limited, and there is no range with Min equal to Max only when both were set }
    function  HasDefaultLimits: Boolean; virtual;
    { Range the value is confined to }
    function  LowerLimit: Double; virtual;
    function  UpperLimit: Double; virtual;
    function  IsBlankText: Boolean;
    /// <summary>Always False: the text is <c>Value</c> written with <c>DecimalPlaces</c>.</summary>
    /// <returns>False.</returns>
    function  IsTextStored: Boolean; override;
    /// <summary>Adjusts only the value without touching the text (no events). Used by descendants that set the text
/// from outside.</summary>
    /// <param name="AValue">New value, confined to the range.</param>
    /// <remarks>Warning: the step buttons and wheel add to and subtract from this value, not the text. Changing
    /// only the text and leaving the value makes the buttons count from the old value.</remarks>
    procedure SyncValue(AValue: Double);
    { The shown text is changed from outside: there is no OnChange to raise on leaving }
    procedure ForgetTyped;
    /// <summary>
    ///   Puts the clear (X) button on the left. A spin edit's value is right-aligned (taRightJustify) and the
    ///   step buttons are on the right, so an X in its default (right) position would squeeze between the number and
    ///   the step buttons and cover the number. The left is always empty because of right alignment.
    /// </summary>
    function  ClearButtonOnLeft: Boolean; override;
    /// <summary>
    ///   Hides the X button if the value is already the clear reference (<see cref="ClearValue"/>): the base judges
    ///   by "is the text empty", but a spin edit still has '0' after clearing, so a button that does nothing when
    ///   pressed would stay visible.
    /// </summary>
    function  CanShowClearButton: Boolean; override;
    procedure DoChange; override;
    { Value changes are reported by SetValue }
    procedure TextAssigned; override;
    procedure DoExit; override;
    { A person moves the value with arrows, wheel or buttons }
    procedure StepBy(ADelta: Double); virtual;
    { Commits the typed text to the value and raises the deferred OnChange. Calling it several times is the same }
    procedure FinishInput; virtual;
    /// <summary>Width reserved for the right spin button area (device px). The base GetEditContentRect excludes this
    ///   value from the text area (Clear(X) is placed on the left).</summary>
    function  RightReservedWidth: Integer; override;
    function  SpinButtonWidth: Integer;
    /// <summary>Click hit width of the spin button (device px). The visual width (<see cref="SpinButtonWidth"/>)
    ///   stays and only the hit area is widened to hit.min (the same pattern as TSplitter.HotZone). Clamped to half
    ///   the control width so as not to eat the text area.</summary>
    function  SpinHitWidth: Integer;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure PaintOverlay(AD2D: TD2DCanvas); override;
    function  ProcessChar(var AChar: Char; APos: Integer): Boolean; override;
    procedure ThemeChanged; override;
  public
    /// <summary>Commits what was being typed as a value (without OnExit). See
/// <see cref="TControl.FinishEdit"/>.</summary>
    function FinishEdit: Boolean; override;
    /// <summary>See <see cref="Vcl.Base.Controls.TControl.InputUnread"/>.</summary>
    function InputUnread(out AReason: string): Boolean; override;
    function LeaveByKey: Boolean; override;
    function ValidateInput(out AError: string): Boolean; override;
    function ArrowsLeave: Boolean; override;
    /// <summary>Restores the value before editing. See <see cref="TControl.UndoEdit"/>.</summary>
    function UndoEdit: Boolean; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Clears the value: restores 0, not an empty string (clamped to Min/Max if out of range).
    ///   The display follows <see cref="DecimalPlaces"/> (integer <c>0</c>, 2 decimals <c>0.00</c>).
    /// </summary>
    /// <remarks>
    ///   "Empty" is not a valid state for a spin edit: emptying the text would disagree with Value, and it would be
    ///   unclear which value revives when focus is lost.
    /// </remarks>
    procedure Clear; override;

    /// <summary>
    ///   IAccessibleControl: adds the RangeValue pattern to the base (edit Value).
    /// </summary>
    /// <remarks>
    ///   The UIA standard for spinners is the RangeValue pattern, not exposing the step buttons as elements:
    ///   automation sets the value directly without clicking buttons N times, and screen readers read the minimum,
    ///   maximum and increment too. The role stays <c>urEdit</c> (TUIARole has no spinner role, and urSlider would
    ///   be misread as a slider by screen readers).
    /// </remarks>
    function  UIAPatterns: TUIAPatterns; override;
    /// <summary>IAccessibleControl: value, minimum, maximum and increment bundle (source of the RangeValue
/// pattern).</summary>
    function  UIARange: TUIARange; override;
    /// <summary>IAccessibleControl: sets the value through RangeValue (SetValue clamps to Min/Max).</summary>
    /// <param name="AValue">New value to set.</param>
    procedure UIARangeSetValue(const AValue: Double); override;

    /// <summary>Number of decimal places shown. 0 is integer mode, 1 or more is real mode.
    /// Changing it sets Increment/PageIncrement to the mode defaults automatically
    /// (integer: 1 / 10, real: 0.1 / 1). Set them individually afterwards if needed.</summary>
  published
    /// <summary>
    ///   Number of decimal places. 0 (default) treats it as an integer.
    /// </summary>
    property DecimalPlaces: Integer read FDecimalPlaces write SetDecimalPlaces default 0;
    /// <summary>Step per press of up/down arrow, wheel or spin button.</summary>
    property Increment: Double read FIncrement write FIncrement stored IsIncrementStored;
    /// <summary>Maximum allowed value.</summary>
    /// <remarks>If equal to <see cref="Min"/> there is no range. Initially both are 0, so there is no range. Setting
    ///   only a <c>Min</c> greater than 0 leaves no upper limit. Delphi then makes every value 0.</remarks>
    property Max: Double read FMax write SetMax stored IsMaxStored;
    /// <summary>Minimum allowed value.</summary>
    /// <remarks>If equal to <see cref="Max"/> there is no range. Initially both are 0, so there is no range; setting
    ///   only <c>Max</c> makes the minimum 0. Same as Delphi's <c>MinValue</c>.</remarks>
    property Min: Double read FMin write SetMin stored IsMinStored;
    /// <summary>Step per PageUp/PageDown.</summary>
    property PageIncrement: Double read FPageIncrement write FPageIncrement stored IsPageIncrementStored;
    /// <summary>
    ///   Whether to show the clear (X) button. A spin edit always has up/down step buttons, and adding an X button
    ///   would crowd narrow widths, so it is off by default.
    /// </summary>
    property ShowClearButton default False;
    /// <summary>Number alignment. Right by default.</summary>
    property Alignment default taRightJustify;
    property TabOrder;
    property TabStop;
    /// <summary>
    ///   Current value. A value set from code is stored corrected to the <see cref="Min"/> to <see cref="Max"/>
    ///   range. Not corrected if the two are equal.
    /// </summary>
    /// <remarks>A number typed by a person beyond the range is not corrected: the typed text stays with the reason
    ///   shown, and the value is the previous one. The OK button does not respond until that field is fixed.</remarks>
    property Value: Double read FValue write SetValue;

    property OnChange;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Winapi.Windows,
  Vcl.Controls,
  Vcl.Style,
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

{$REGION 'TSpinEdit'}

const
  { 생성자 기본값 — 이 값이면 .dfm 에 쓰지 않는다. 실수는 default 를 달 수 없어 stored 로 가른다. }
  CSpinDefaultIncrement = 1;
  { Double 이 정확히 담는 유효 숫자 }
  CSpinDigits = 15;
  CSpinDefaultPageIncrement = 10;

constructor TSpinEdit.Create(AOwner: TComponent);
begin
  inherited;

  Width := 80;
  Height := ControlHeightFor(csMedium, ControlPPI);
  Alignment := taRightJustify;
  FDecimalPlaces := 0;
  FMin := 0;
  FMax := 0;
  FValue := 0;
  FIncrement := CSpinDefaultIncrement;
  FPageIncrement := CSpinDefaultPageIncrement;
  FHotPart := 0;
  FPressedPart := 0;
  ShowClearButton := False;   // published default 와 일치

  { 스핀 버튼 연속 눌림 — 스크롤바 화살표와 같은 리피터를 재사용한다. }
  FRepeater := TScrollRepeater.Create(Self);
  FRepeater.OnRepeat := DoSpinRepeat;

  Text := '0';
end;

function TSpinEdit.IsTextStored: Boolean;
begin
  Result := False;
end;

function TSpinEdit.IsIncrementStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FIncrement = CSpinDefaultIncrement);
end;

function TSpinEdit.IsMaxStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, if HasDefaultLimits then FMax = 0 else not FMaxGiven);
end;

function TSpinEdit.IsMinStored: Boolean;
begin
  Result := HasDefaultLimits or StoredUnlessDefault(Self, not FMinGiven);
end;

function TSpinEdit.HasDefaultLimits: Boolean;
begin
  Result := True;
end;

function TSpinEdit.IsUnlimited: Boolean;
begin
  Result := (FMin = FMax) and (HasDefaultLimits or (FMinGiven and FMaxGiven));
end;

{ no value is in 10..0: the side still at 0 was not set (Min alone, or Max not yet), and is no limit. Delphi makes every
  value 0 there. With both set the wrong way round neither is }
function TSpinEdit.LimitsCross: Boolean;
begin
  Result := (FMin > FMax) and (HasDefaultLimits or (FMinGiven and FMaxGiven));
end;

function TSpinEdit.KeptInLimits(AValue: Double): Double;
begin
  Result := AValue;
  if csLoading in ComponentState then
  begin
    Exit;
  end;

  if AValue < LowerLimit then
  begin
    Result := LowerLimit;
  end
  else
  if AValue > UpperLimit then
  begin
    Result := UpperLimit;
  end;
end;

procedure TSpinEdit.Loaded;
begin
  inherited;

  if not SameValue(FValue, KeptInLimits(FValue)) then
  begin
    SyncValue(FValue);
    SyncTextFromValue;
  end;
end;

function TSpinEdit.LowerLimit: Double;
begin
  Result := if (FMinGiven or HasDefaultLimits) and not IsUnlimited and not (LimitsCross and (FMax <> 0)) then FMin else -MaxDouble;
end;

function TSpinEdit.UpperLimit: Double;
begin
  Result := if (FMaxGiven or HasDefaultLimits) and not IsUnlimited and not (LimitsCross and (FMin <> 0)) then FMax else MaxDouble;
end;

function TSpinEdit.IsPageIncrementStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FPageIncrement = CSpinDefaultPageIncrement);
end;

destructor TSpinEdit.Destroy;
begin
  { 타이머가 도는 중에 컨트롤이 사라지면 콜백이 죽은 객체를 건드린다 — inherited 보다 먼저
    확실히 멈추고 해제한다. }
  FreeAndNil(FRepeater);
  inherited;
end;

function TSpinEdit.ClearButtonOnLeft: Boolean;
begin
  Result := True;
end;

/// <summary>
///   지우기가 되돌릴 값. 0 이 [Min..Max] 밖이면 그 경계로 클램프한다 —
///   Min 이 10 인 컨트롤에서 "0 으로 지우기"는 성립하지 않으므로 Min(=10)이 된다.
/// </summary>
function TSpinEdit.ClearValue: Double;
begin
  Result := KeptInLimits(0);
end;

function TSpinEdit.CanShowClearButton: Boolean;
begin
  // 이미 지우기 기준값이면 숨긴다(눌러도 아무 일이 없는 버튼을 띄우지 않는다).
  Result := inherited CanShowClearButton and not SameValue(FValue, ClearValue);
end;

procedure TSpinEdit.Clear;
begin
  // 빈 문자열이 아니라 0(범위 밖이면 클램프)으로 되돌린다. SetValue 가 텍스트 동기화와
  // OnChange 통지까지 수행하므로 베이스 Clear(SetText('') + DoChange)는 호출하지 않는다.
  Value := ClearValue;
end;

function TSpinEdit.FormatValue: string;
begin
  if FDecimalPlaces <= 0 then
  begin
    { 주의: FloatToStrF 는 1E15 부터 지수로 적는다 }
    Result := if Abs(FValue) < 1E15 then FloatToStrF(FValue, ffFixed, 15, 0) else TDecimal.FromDouble(FValue).Round.ToString;
  end
  else
  begin
    Result := FormatFloat('0.' + StringOfChar('0', FDecimalPlaces), FValue);
  end;
end;

procedure TSpinEdit.SyncTextFromValue;
begin
  { 캐럿·언두 초기화 포함. OnChange 는 나지 않는다(TextAssigned) — SetValue 가 직접 처리 }
  Text := FormatValue;
end;

procedure TSpinEdit.SetDecimalPlaces(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FDecimalPlaces <> AValue then
  begin
    FDecimalPlaces := AValue;
    { 모드 전환 시 증감량을 모드 기본값으로 자동 설정 (정수 1/10, 실수 0.1/1) }
    if FDecimalPlaces = 0 then
    begin
      FIncrement := 1;
      FPageIncrement := 10;
    end
    else
    begin
      FIncrement := 0.1;
      FPageIncrement := 1;
    end;

    SyncTextFromValue;
    Invalidate;
  end;
end;

procedure TSpinEdit.LimitsChanged;
begin
  { 범위 밖이라 붙잡아 둔 글이 이제 맞는 수다 }
  if (RuleError <> '') and (TypedError = '') then
  begin
    ClearRuleError;
    FinishInput;
  end;
end;

procedure TSpinEdit.SetMax(AValue: Double);
begin
  FMaxGiven := True;
  if not SameValue(FMax, AValue) then
  begin
    FMax := AValue;
    Invalidate;
  end;

  LimitsChanged;

  { 범위가 없던 칸의 값은 다른 쪽 끝도 넘어 있을 수 있다 }
  if (FValue > UpperLimit) or ((FValue < LowerLimit) and (LowerLimit <= UpperLimit)) then
  begin
    SetValue(FValue);
  end;
end;

procedure TSpinEdit.SetMin(AValue: Double);
begin
  FMinGiven := True;
  if not SameValue(FMin, AValue) then
  begin
    FMin := AValue;
    Invalidate;
  end;

  LimitsChanged;

  if (FValue < LowerLimit) or ((FValue > UpperLimit) and (LowerLimit <= UpperLimit)) then
  begin
    SetValue(FValue);
  end;
end;

function TSpinEdit.UIAPatterns: TUIAPatterns;
begin
  Result := inherited UIAPatterns + [upRangeValue];
end;

function TSpinEdit.UIARange: TUIARange;
begin
  Result.Value := FValue;
  Result.Min := LowerLimit;
  Result.Max := UpperLimit;
  Result.SmallChange := FIncrement;      // 화살표/휠 1회
  Result.LargeChange := FPageIncrement;  // PageUp/PageDown 1회
  Result.ReadOnly := ReadOnly;
end;

procedure TSpinEdit.UIARangeSetValue(const AValue: Double);
begin
  if ReadOnly then
  begin
    Exit;
  end;

  Value := AValue;   // SetValue 가 EnsureRange 로 Min/Max 클램프한다.
end;

procedure TSpinEdit.ForgetTyped;
begin
  FTypedPending := False;
end;

procedure TSpinEdit.SyncValue(AValue: Double);
begin
  FValue := KeptInLimits(AValue);
end;

procedure TSpinEdit.SetValue(AValue: Double);
begin
  AValue := KeptInLimits(AValue);
  if not SameValue(FValue, AValue) then
  begin
    FValue := AValue;
    SyncTextFromValue;
    if Assigned(FOnChange) then
    begin
      FOnChange(Self);
    end;
  end
  else
  begin
    { 값은 같아도 칸에는 받을 수 없는 수가 남아 있을 수 있다 }
    var LTyped: Double;
    var LError: string;
    if not ReadTyped(LTyped, LError) or OutsideLimits(LTyped) then
    begin
      SyncTextFromValue;
    end;
  end;
end;

procedure TSpinEdit.TextAssigned;
begin
  ClearRuleError;
end;

function TSpinEdit.IsBlankText: Boolean;
begin
  var LText := Text.Trim;
  Result := (LText = '') or (LText = '-');
end;

function TSpinEdit.ReadTypedDecimal(out AValue: TDecimal; out AError: string): Boolean;
begin
  AError := '';
  AValue := 0;

  { 이 칸은 천 단위를 가르지 않는다 — '.' 은 어느 로캘에서나 소수점이다 }
  Result := not IsBlankText and ReadTypedNumber(Text.Trim.Replace('.', FormatSettings.DecimalSeparator), FDecimalPlaces,
    AValue, AError);
end;

function TSpinEdit.ReadTyped(out AValue: Double; out AError: string): Boolean;
begin
  AValue := FValue;

  var LNumber: TDecimal;
  if not ReadTypedDecimal(LNumber, AError) then
  begin
    Exit(AError = '');
  end;

  Result := LNumber.TryToDouble(AValue);
  if not Result then
  begin
    AError := TooManyDigits(CSpinDigits);
  end;
end;

function TSpinEdit.DigitsError: string;
begin
  var LNumber: TDecimal;
  var LValue: Double;
  if ReadTypedDecimal(LNumber, Result) and (LNumber.SignificantDigits > CSpinDigits) and LNumber.TryToDouble(LValue) and
    (LValue >= LowerLimit) and (LValue <= UpperLimit) then
  begin
    Result := TooManyDigits(CSpinDigits);
  end;
end;

function TSpinEdit.LimitText(AValue: Double): string;
begin
  Result := FloatToStrF(AValue, ffFixed, CSpinDigits, FDecimalPlaces);
end;

function TSpinEdit.OutsideLimits(AValue: Double): Boolean;
begin
  Result := (AValue < LowerLimit) or (AValue > UpperLimit);
end;

function TSpinEdit.TypedError: string;
begin
  var LValue: Double;
  { 까닭을 보인 칸은 떠났다 돌아와 그대로 있어도 손댄 칸이다 }
  if ReadTyped(LValue, Result) and ((BeforeKept and (Text <> BeforeText)) or (RuleError <> '')) then
  begin
    { 손대지 않은 칸은 긴 수여도, 범위 밖이어도 그대로 둔다 }
    Result := DigitsError;
    if (Result = '') and not IsBlankText and OutsideLimits(LValue) then
    begin
      Result := OutsideRange(if LowerLimit = -MaxDouble then '' else LimitText(LowerLimit),
        if UpperLimit = MaxDouble then '' else LimitText(UpperLimit));
    end;
  end;
end;

function TSpinEdit.CheckTyped(ATell: Boolean): Boolean;
begin
  var LError := TypedError;
  Result := LError = '';
  if not Result then
  begin
    SetRuleError(LError);
    if ATell then
    begin
      TellReason(LError);
    end;
  end;
end;

function TSpinEdit.LeaveByKey: Boolean;
begin
  Result := CheckTyped(True) and inherited LeaveByKey;
end;

function TSpinEdit.ValidateInput(out AError: string): Boolean;
begin
  if not CheckTyped(False) then
  begin
    var LName := ValidationDisplayName;
    AError := if LName = '' then RuleError else LName + ': ' + RuleError;

    Exit(False);
  end;

  Result := inherited ValidateInput(AError);
end;

procedure TSpinEdit.DoChange;
begin
  { 숫자 입력 중 키스트로크마다 OnChange 미발화 — SetValue 가 직접 처리.
    단 FModified 는 베이스와 동일하게 설정해 Modified 상태가 정상 추적되도록 함 }
  FModified := True;

  { 주의: 친 숫자를 값에도 바로 맞춘다. 포커스를 떠날 때만 맞추면, 숫자를 치고 Enter(기본 단추)나 단축키로
    저장할 때 포커스가 아직 여기 있어 Value 가 옛 값이다. 담기지 않는 수는 값에 넣지 않고 떠날 때 알린다. }
  var LTyped: Double;
  var LError: string;
  var LFits := ReadTyped(LTyped, LError);
  if not LFits and (LError = TooManyDecimals(FDecimalPlaces)) then
  begin
    { 더 쳐도 맞는 수가 되지 않는다 — 바로 보인다 }
    if RuleError = '' then
    begin
      MessageBeep(MB_ICONWARNING);
    end;

    SetRuleError(LError);
  end
  else
  begin
    ClearRuleError;
  end;

  { 범위를 넘는 수를 끝값으로 바꾸지 않는다 — 앞의 값을 두고, 떠날 때 까닭을 알린다(TypedError) }
  if LFits and not (BeforeKept and OutsideLimits(LTyped)) then
  begin
    var LNew := KeptInLimits(LTyped);
    if not SameValue(FValue, LNew) then
    begin
      FValue := LNew;
      // OnChange 는 입력이 끝날 때(DoExit) 한 번 낸다 — 그때 값이 이미 같아 보여도 내도록 적어 둔다.
      FTypedPending := True;
    end;
  end;
end;

procedure TSpinEdit.DoExit;
begin
  FinishInput;

  inherited;
end;

procedure TSpinEdit.StepBy(ADelta: Double);
begin
  if not CheckTyped(True) then
  begin
    Exit;
  end;

  { 끝자리를 담지 못하는 수에서 세면 다른 수가 된다 }
  var LError := DigitsError;
  if LError <> '' then
  begin
    SetRuleError(LError);
    TellReason(LError);

    Exit;
  end;

  BeginUserChange;
  try
    Value := FValue + ADelta;
  finally
    EndUserChange;
  end;
end;

function TSpinEdit.ArrowsLeave: Boolean;
begin
  Result := False;
end;

function TSpinEdit.UndoEdit: Boolean;
begin
  Result := inherited UndoEdit;
  if Result then
  begin
    { 되돌린 값의 OnChange 를 바로 낸다 }
    FinishInput;
  end;
end;

function TSpinEdit.FinishEdit: Boolean;
begin
  { 손대지 않은 칸은 범위 밖의 값이어도 그대로 둔다 }
  if Vcl.Base.Controls.FinishingInPlace and not BeforeKept and (ErrorText = '') then
  begin
    Exit(inherited FinishEdit);
  end;

  if not CheckTyped(True) then
  begin
    Exit(False);
  end;

  FinishInput;
  Result := inherited FinishEdit;
end;

function TSpinEdit.InputUnread(out AReason: string): Boolean;
begin
  Result := not IsReadOnly and not CheckTyped(False);
  AReason := if Result then RuleError else '';
end;

procedure TSpinEdit.FinishInput;
begin
  { 치지 않은 칸은 값을 줄여 보인 글을 되읽지 않는다 — 1.005 가 들르기만 해도 1.01 이 된다 }
  if not FTypedPending and (Text = FormatValue) then
  begin
    Exit;
  end;

  { 반올림하거나 옛 값으로 되돌리지 않는다 — 친 글을 두고 까닭을 보인다 }
  if not CheckTyped(False) then
  begin
    Exit;
  end;

  { 편집 완료 시 텍스트 → Value 파싱 }
  var LVal: Double;
  var LError: string;
  if not IsBlankText and ReadTyped(LVal, LError) then
  begin
    var LPending := FTypedPending;
    FTypedPending := False;
    var LBefore := FValue;
    SetValue(LVal);

    { 치는 동안 값은 이미 맞춰 두었다(DoChange). SetValue 는 값이 같으면 아무것도 하지 않으므로,
      글자를 다듬고 OnChange 를 내는 일을 여기서 한다. }
    if LPending and SameValue(LBefore, FValue) then
    begin
      SyncTextFromValue;
      if Assigned(FOnChange) then
      begin
        FOnChange(Self);
      end;
    end;
  end
  else
  begin
    FTypedPending := False;
    SyncTextFromValue;
  end;
end;

function TSpinEdit.SpinButtonWidth: Integer;
begin
  { 컨트롤 높이에 비례하되 <b>하한·상한</b>을 둔다(리뷰 69).
    높이의 절반만 쓰면 흔한 높이(26)에서 13px 이 되어 화살표가 좌우 여백 없이 답답하고,
    반대로 높이가 큰 컨트롤에서는 버튼만 과도하게 넓어진다.
    주의: 하한·상한은 Vcl.Controls 의 공용 표준(SPIN_BUTTON_MIN_W/MAX_W)을 쓴다 —
    TDateTimePicker 의 인라인 버튼과 폭을 맞추기 위함이다. 여기만 바꾸면 두 컨트롤을
    나란히 놓았을 때 어긋난다. }
  Result := EnsureRange(Height div 2,
    MulDiv(SPIN_BUTTON_MIN_W, CurrentPPI, 96),
    MulDiv(SPIN_BUTTON_MAX_W, CurrentPPI, 96));
end;

function TSpinEdit.SpinHitWidth: Integer;
begin
  { 주의: <b>그려진 버튼이 곧 누를 수 있는 영역</b>이다.

    전에는 hit.min(40px)까지 넓혀 두었다 — 좁은 버튼도 터치로 누를 수 있게 하려던
    것이었는데, 그려진 버튼은 16~22px 이라 나머지 18~24px 이 <b>보이지 않는 판정
    영역</b>으로 텍스트 위에 얹혔다. 이 컨트롤의 숫자는 우측 정렬이라 그 자리가 바로
    마지막 자릿수 위다 — 숫자를 눌러 캐럿을 놓으려 하면 값이 증감했고, 숫자 위에
    마우스만 올려도 버튼에 호버 표시가 들어왔다.

    주의: 넓히기(hit.min)는 <b>옆에 다른 조작 대상이 없을 때만</b> 옳다. TSplitter 에서
      가져온 방식인데, 스플리터 옆은 빈 여백이고 여기 옆은 편집 가능한 텍스트다.
      경쟁하는 대상 위를 덮게 되면 넓히기가 양보해야 한다.
    주의: 'Width div 2' 클램프는 이 사고를 못 막았다 — 200px 컨트롤에서 상한이 100px 이라
      아무것도 자르지 않았다. 계산은 있었지만 실제로 작동한 적이 없다.
    형제인 TDateTimePicker 는 텍스트 오른쪽 끝을 실측해 그 선을 넘지 않게 한다.
    여기서는 우측 정렬이라 텍스트가 늘 버튼에 붙으므로 넓힐 여지 자체가 없다. }
  Result := SpinButtonWidth;
end;

function TSpinEdit.RightReservedWidth: Integer;
begin
  // 스핀 버튼 폭(높이의 절반)을 베이스가 텍스트 영역에서 제외한다
  Result := SpinButtonWidth;
end;

function TSpinEdit.ProcessChar(var AChar: Char; APos: Integer): Boolean;
begin
  { 선택이 있으면 입력이 그 선택을 대체한다 — 부호·소수점 검사는 선택을 뺀 글을 기준으로 한다(윈도우 에디트 동작) }
  var LText := Text;
  var LPos := APos;
  if SelLength > 0 then
  begin
    LPos := SelStart + (APos - FCaret);
    LText := Copy(LText, 1, SelStart) + Copy(LText, SelStart + SelLength + 1, MaxInt);
  end;

  { 숫자 }
  if CharInSet(AChar, ['0'..'9']) then
  begin
    Result := True;
    Exit;
  end;

  { 소수점, 구분 기호와 연산 기호는 숫자 뒤에서 받는다. 버리고 다음 숫자를 받으면 12.5 가 125 가 된다. 이 칸에 담기는
    수인지는 떠날 때 본다. }
  if (AChar = '.') or (AChar = FormatSettings.DecimalSeparator) then
  begin
    { 소수점을 두 번 눌렀으면 한 번 친 것이다 }
    Exit((LPos = 0) or (LPos > Length(LText)) or (LText[LPos] <> AChar));
  end;

  if (LPos > 0) and (CharInSet(AChar, ['-', '+', '*', '/', ',']) or (AChar = FormatSettings.ThousandSeparator)) then
  begin
    Exit(True);
  end;

  { 부호 — Min < 0 이고 캐럿이 맨 앞(APos = 0)이며 부호가 아직 없을 때 }
  if (AChar = '-') and (LowerLimit < 0) and (LPos = 0) and (Pos('-', LText) = 0) then
  begin
    Result := True;
    Exit;
  end;

  Result := False;
end;

procedure TSpinEdit.PaintOverlay(AD2D: TD2DCanvas);

  { 위/아래 칸의 호버·눌림 배경 — 부분(part) 스타일 'spinbutton'. 컨트롤 오른쪽 가장자리에
    접한 모서리만 둥글게 남긴다. }
  procedure PaintPartBg(APart: Integer; const ARect: TRect; ACorners: TCornerFlags);
  begin
    var LPartState := ssNormal;
    if FPressedPart = APart then
    begin
      LPartState := ssPressed;
    end
    else
    if (FHotPart = APart) and (FPressedPart = 0) then
    begin
      LPartState := ssHover;
    end;

    if LPartState = ssNormal then
    begin
      Exit;
    end;

    var LDefault: TColor;
    if LPartState = ssPressed then
    begin
      LDefault := Theme('button.pressed');
    end
    else
    begin
      LDefault := Theme('button.hover');
    end;

    var LColor: TColor;
    if ResolveStyleColor(ResolvedPartStyle('spinbutton', LPartState).Bg, LDefault, LColor) then
    begin
      AD2D.FillRoundRectCorners(ARect, FrameRadius, ACorners, LColor);
    end;
  end;

begin
  var LBtnW := SpinButtonWidth;
  { 구분선이 외곽 테두리 선을 가로지르지 않도록 프레임 두께만큼 안쪽으로 들인다 }
  var LInset := FrameInset;

  { 호버/눌림 배경 — 글리프보다 먼저 깔아야 화살표가 위에 얹힌다.
    주의: TButtonEdit 과 같은 캔버스 메서드(FillRoundRectCorners)를 쓴다. }
  var LMidY := Height div 2;
  PaintPartBg(1, Rect(Width - LBtnW, LInset, Width - LInset, LMidY), [cfTopRight]);
  PaintPartBg(2, Rect(Width - LBtnW, LMidY, Width - LInset, Height - LInset), [cfBottomRight]);

  { 세로 구분선 + 버튼 내부(가로 구분선 + ▲▼) 색 — 부분(part) 스타일 'spinbutton'. }
  var LSpinPartStyle := ResolvedPartStyle('spinbutton', ssNormal);
  var LDividerColor: TColor;
  ResolveStyleColor(LSpinPartStyle.BorderColor, Theme('border'), LDividerColor);
  var LGlyphColor: TColor;
  ResolveStyleColor(LSpinPartStyle.Fg, Theme('text'), LGlyphColor);

  { 텍스트 영역과 가르는 세로 구분선 — 이건 레이아웃이라 컨트롤이 직접 그린다 }
  AD2D.DrawVLine(Width - LBtnW, LInset, Height - LInset, LDividerColor);

  { 버튼 내부(가로 구분선 + ▲▼)는 공용 글리프 렌더러에 맡긴다 — TDateTimePicker 와
    같은 함수를 거치므로 모양이 갈라질 수 없다. 오른쪽은 컨트롤 가장자리라 인셋을 뺀다. }
  AD2D.DrawSpinButtons(Rect(Width - LBtnW, LInset, Width - LInset, Height - LInset),
    LGlyphColor, LDividerColor, CurrentPPI);
end;

procedure TSpinEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { 스핀 전용 키(위/아래·PageUp/PageDown)는 inherited 전에 처리한다. Home/End 는 윈도우 스핀처럼
    캐럿 이동이라 베이스에 맡긴다. }
  // 읽기 전용이면 값을 바꾸는 키를 받지 않는다(휠·보조기술 경로와 같은 규칙).
  if ReadOnly and (Key in [VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT]) then
  begin
    Key := 0;
    Exit;
  end;

  if Key in [VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT] then
  begin
    { 편집 중 텍스트를 현재 값으로 반영 }
    var LVal: Double;
    var LError: string;
    if ReadTyped(LVal, LError) and not ((BeforeKept or (RuleError <> '')) and OutsideLimits(LVal)) then
    begin
      FValue := KeptInLimits(LVal);
    end;

    case Key of
      VK_UP:
        StepBy(FIncrement);
      VK_DOWN:
        StepBy(-FIncrement);
      VK_PRIOR:
        StepBy(FPageIncrement);
      VK_NEXT:
        StepBy(-FPageIncrement);
    end;

    Key := 0;
    Exit;
  end;

  { 그 외 키(문자 입력·좌우 방향키 등)는 베이스로 위임 }
  inherited;
end;

procedure TSpinEdit.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton = mbLeft) and (AX >= Width - SpinHitWidth) and not ReadOnly then
  begin
    if CanFocus then
    begin
      SetFocus;
    end;

    { 누른 즉시 1회 반영하고, 누르고 있는 동안 반복한다.
      주의: 스크롤바 화살표에서 쓰는 TScrollRepeater 를 그대로 재사용한다 — 첫 발화 지연과
        반복 간격이 스크롤바와 같아 조작감이 일치한다. }
    if AY < Height div 2 then
    begin
      FRepeatDelta := FIncrement;
      FPressedPart := 1;
    end
    else
    begin
      FRepeatDelta := -FIncrement;
      FPressedPart := 2;
    end;

    Invalidate;   // 눌린 칸 배경 표시
    StepBy(FRepeatDelta);
    FRepeater.Start;
  end
  else
  begin
    inherited;
  end;
end;

procedure TSpinEdit.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  { 버튼에서 손을 떼면 반복 종료. 커서가 버튼 밖으로 나간 뒤 떼도 반드시 멈춰야 하므로
    좌표를 보지 않고 무조건 멈춘다. }
  FRepeater.Stop;

  if FPressedPart <> 0 then
  begin
    FPressedPart := 0;
    Invalidate;
  end;

  inherited;
end;

function TSpinEdit.SpinPartAt(AX, AY: Integer): Integer;
begin
  Result := 0;
  if AX < Width - SpinHitWidth then
  begin
    Exit;
  end;

  if AY < Height div 2 then
  begin
    Result := 1;
  end
  else
  begin
    Result := 2;
  end;
end;

procedure TSpinEdit.SetHotPart(AValue: Integer);
begin
  if FHotPart = AValue then
  begin
    Exit;
  end;

  FHotPart := AValue;
  Invalidate;
end;

procedure TSpinEdit.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  SetHotPart(SpinPartAt(AX, AY));
end;

procedure TSpinEdit.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  SetHotPart(0);
end;

procedure TSpinEdit.DoSpinRepeat(ASender: TObject);
begin
  { 범위 끝에 닿으면 더 돌 이유가 없다 — SetValue 가 클램프하므로 값이 그대로면 멈춘다. }
  var LBefore := FValue;
  StepBy(FRepeatDelta);

  if SameValue(FValue, LBefore) then
  begin
    FRepeater.Stop;
  end;
end;

function TSpinEdit.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  { 주의: <b>포커스가 있을 때만 값을 바꾼다.</b> 커서만 얹고 굴렸는데 숫자가 바뀌면
    <b>바뀐 줄도 모르고</b> 지나간다 — 스크롤과 달리 되돌릴 단서가 화면에 안 남는다.
    <c>TComboBox</c> 가 같은 이유로 같은 가드를 두고 있다(OS 관례이기도 하다). }
  if not Focused or ReadOnly or not Enabled then
  begin
    Exit(inherited DoMouseWheel(AShift, AWheelDelta, AMousePos));
  end;

  Result := True;
  if AWheelDelta > 0 then
  begin
    StepBy(FIncrement);
  end
  else
  begin
    StepBy(-FIncrement);
  end;
end;

procedure TSpinEdit.ThemeChanged;
begin
  inherited;
end;

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TSpinEdit]);

end.
