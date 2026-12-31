/// <summary>
///   Calculator panel (<see cref="TCalculator"/>) and the number input field that drops it down
///   (<see cref="TCalcEdit"/>).
/// </summary>
/// <remarks>
///   Warning: why the panel is separate: there are places to put it directly on a form (POS and settlement
///   screens). Burying it as drop-down only would mean building the same thing again then.
///
///   The arithmetic is in <see cref="Vcl.CalcEngine"/>: calculator bugs are not "I pressed 7 and another number
///   came out" but arise from order, such as pressing operators in succession, pressing = twice, or what happens
///   after division by zero, and that cannot be checked on screen.
/// </remarks>
unit Vcl.Calculator;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Math,
  System.Decimals,
  Winapi.Windows,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.ButtonEdit,
  Vcl.Buttons,
  Vcl.Direct2D,       // Warning: before Vcl.CalcEngine: the ck* members of TClipKind hide the ck* of TCalcKey
  Vcl.CalcEngine,
  Vcl.Labels,
  Vcl.Panel;
{$ENDREGION}

type
  /// <summary>
  ///   Calculator panel. It can be put directly on a form and is also used as the drop-down of
  ///   <see cref="TCalcEdit"/>.
  /// </summary>
  /// <remarks>
  ///   Warning: it implements <c>IDropdownContent</c>, so when put in a drop-down it receives the current value on
  ///   opening and closes itself. Used without one, the contract stays quiet.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TCalculator = class(TPanel, IDropdownContent)
  private
    FButtons: TArray<TButton>;
    FDisplay: TLabel;
    FEngine: TCalcEngine;
    FHost: IDropdownHost;

    FOnValueChanged: TNotifyEvent;

    function  GetDisplayText: string;
    function  GetNumber: TDecimal;
    function  GetPercentOfBase: Boolean;
    function  GetValue: Double;
    function  GetValueKind: TCalcValueKind;
    procedure SetNumber(const AValue: TDecimal);
    procedure SetPercentOfBase(AValue: Boolean);
    procedure SetValue(const AValue: Double);
    procedure SetValueKind(const AValue: TCalcValueKind);

    /// <summary>Creates one button. <c>Tag</c> is the <see cref="TCalcKey"/>.</summary>
    function  AddKey(const ACaption: string; AKey: TCalcKey): TButton;
    procedure BuildKeys;
    procedure KeyClick(ASender: TObject);
    /// <summary>Brings the display text and enabled states in line with the current engine.</summary>
    procedure SyncDisplay;
  protected
    procedure CreateWnd; override;
    /// <summary>Draws the panel and then lays the focus ring on top.</summary>
    /// <remarks>
    ///   Warning: this control has <c>TabStop</c> on, so Tab stops here once. All child controls have
    ///   <c>TabStop = False</c>, so focus stays on this container itself; without a ring the screen would not change
    ///   at all.
    /// </remarks>
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>Raises <see cref="OnValueChanged"/>.</summary>
    procedure DoValueChanged; virtual;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
    procedure Resize; override;

    {$REGION 'IDropdownContent'}
    procedure SetDropdownHost(const AHost: IDropdownHost);
    procedure PrepareDropdown(const AValue: string);
    function  DropdownPreferredHeight: Integer;
    {$ENDREGION}
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Feeds one key (the same as pressing the button).</summary>
    /// <param name="AKey">Key to press.</param>
    procedure PressKey(AKey: TCalcKey);

    /// <summary>Width that places the keys at their natural size. It is the width of a newly created panel.</summary>
    function  PreferredWidth: Integer;

    /// <summary>Feeds one character as if the button were pressed. <c>=</c> and Enter confirm the drop-down.</summary>
    /// <returns>True if the calculator knows the character.</returns>
    /// <remarks>Used when a drop-down whose focus stays in the input field passes on typed characters.</remarks>
    function  TypeKey(AChar: Char): Boolean;

    /// <summary>Clears everything.</summary>
    procedure Clear;

    /// <summary>String shown on screen.</summary>
    property DisplayText: string read GetDisplayText;

    /// <summary>Whether <see cref="Number"/> is a computed result. Pressing <c>=</c> on a number that was only typed
/// gives False.</summary>
    function  Calculated: Boolean;

    /// <summary>The current value, exact.</summary>
    property Number: TDecimal read GetNumber write SetNumber;

    /// <summary>Whether to compute <c>1200 + 10 % =</c> as 1320. The same as
/// <c>TCalcEngine.PercentOfBase</c>.</summary>
    property PercentOfBase: Boolean read GetPercentOfBase write SetPercentOfBase;
  published
    /// <summary>The current value.</summary>
    property Value: Double read GetValue write SetValue;

    /// <summary>
    ///   Which kind of number to treat the value as. With <c>cvkCurrency</c> it is rounded to the fourth decimal
    ///   place at each operation, so errors do not accumulate.
    /// </summary>
    property ValueKind: TCalcValueKind read GetValueKind write SetValueKind default cvkFloat;

    /// <summary>Occurs when the value changed.</summary>
    property OnValueChanged: TNotifyEvent read FOnValueChanged write FOnValueChanged;
  end;

  /// <summary>
  ///   Number input field with a calculator. Pressing the drop-down button opens the calculator.
  /// </summary>
  /// <example>
  ///   <code>
  ///   edtAmount.ValueKind := cvkCurrency;   // amount field: errors do not accumulate
  ///   edtAmount.Value := 12500;
  ///   </code>
  /// </example>
  /// <remarks>
  ///   Warning: you can also just type without opening the drop-down: the calculator only helps, and it must work as
  ///   a number field first. Allowing input only through the calculator would slow down people who type quickly.
  ///   <para>Warning: for new screens use <c>TNumberEdit</c> (<c>Vcl.NumberEdit</c>). It has the same calculator,
  ///   its value is exact, it distinguishes an empty field from 0, and thousands separators appear while
  ///   typing.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TCalcEdit = class(TDropdownEdit)
  private
    FCalculator: TCalculator;
    { Drop-down size the constructor set from the calculator size: not written to the form file when it is this value. }
    FDefaultDropdownHeight: Integer;
    FDefaultDropdownWidth: Integer;
    FDecimalPlaces: Integer;
    FMax: Double;
    FMin: Double;
    FValueKind: TCalcValueKind;

    function  GetValue: Double;
    procedure SetDecimalPlaces(const AValue: Integer);
    procedure SetMax(const AValue: Double);
    procedure SetMin(const AValue: Double);
    procedure SetValue(const AValue: Double);
    procedure SetValueKind(const AValue: TCalcValueKind);
    function  IsDropdownHeightStored: Boolean;
    function  IsDropdownWidthStored: Boolean;

    /// <summary>Reads the current text as a number, adjusts it to range and decimal places and writes it
/// again.</summary>
    procedure NormalizeText;
  protected
    { Whether the typed text is a number this field can hold. If not, leaves the text as it is and writes the reason
  in ErrorText }
    function  CheckTyped(ATell: Boolean): Boolean;
    procedure DoChange; override;
    procedure TextAssigned; override;
    /// <summary>True: it is opened to compute with the opened calculator. To just type numbers, do not open it.
/// </summary>
    function  KeysGoToDropdown: Boolean; override;
    procedure DoExit; override;
    procedure KeyPress(var Key: Char); override;
  public
    /// <summary>See <see cref="Vcl.Base.Controls.TControl.KeyHints"/>.</summary>
    procedure KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc); override;
    /// <summary>Receives the calculator's value. A computed value is rounded to <see cref="DecimalPlaces"/>.</summary>
    procedure AcceptDropdownValue(const AValue: string); override;
    /// <summary>Commits what was being typed as a value (without OnExit). See
/// <see cref="TControl.FinishEdit"/>.</summary>
    function FinishEdit: Boolean; override;
    /// <summary>See <see cref="Vcl.Base.Controls.TControl.InputUnread"/>.</summary>
    function InputUnread(out AReason: string): Boolean; override;
    function LeaveByKey: Boolean; override;
    function ValidateInput(out AError: string): Boolean; override;
    constructor Create(AOwner: TComponent); override;

    /// <summary>Calculator panel placed in the drop-down.</summary>
    property Calculator: TCalculator read FCalculator;
  published
    /// <summary>Number of decimal places. With <c>cvkCurrency</c> it cannot exceed 4.</summary>
    property DecimalPlaces: Integer read FDecimalPlaces write SetDecimalPlaces default 2;

    /// <summary>Allowed maximum. If equal to <see cref="Min"/>, the range is not checked.</summary>
    property Max: Double read FMax write SetMax;

    /// <summary>Allowed minimum.</summary>
    property Min: Double read FMin write SetMin;

    /// <summary>Current value. Held after being clamped to <see cref="Min"/> to <see cref="Max"/>.</summary>
    property Value: Double read GetValue write SetValue;

    /// <summary>
    ///   Which kind of number to treat the value as; the calculator and this field use the same rule.
    /// </summary>
    /// <remarks>
    ///   Warning: for an amount field set <c>cvkCurrency</c>. The repository rule is "do not compute money in
    ///   <c>Double</c>", and the calculator divides, so this property is the way to keep the rule: each operation is
    ///   rounded to the fourth decimal place (as defined for <c>Currency</c>), so no dust accumulates.
    ///   <para>Warning: in return, division is cut off there (1÷3 = 0.3333). Use <c>cvkFloat</c> for general numeric
    ///   calculation.</para>
    /// </remarks>
    property ValueKind: TCalcValueKind read FValueKind write SetValueKind default cvkFloat;
    /// <summary>Drop-down height. By default the height the calculator wants; left so, it is not written to the
/// form file.</summary>
    property DropdownHeight stored IsDropdownHeightStored nodefault;
    /// <summary>Drop-down width. By default the calculator width; left so, it is not written to the
/// form file.</summary>
    property DropdownWidth stored IsDropdownWidthStored nodefault;
  end deprecated 'TNumberEdit 를 쓰십시오';

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.Lang,
  Vcl.Edit,
  Vcl.Themes;
{$ENDREGION}

const
  { 96DPI 기준 논리값 }
  KEY_W = 44;
  KEY_H = 32;
  KEY_GAP = 4;
  PAD = 8;
  DISPLAY_H = 30;

  KEY_COLS = 4;
  KEY_ROWS = 5;

  /// <summary>자판 배열 — 왼쪽 위부터 행 우선. <c>ckNone</c> 은 빈칸이다.</summary>
  KEY_LAYOUT: array[0..KEY_ROWS * KEY_COLS - 1] of TCalcKey = (
    ckClear,      ckClearEntry, ckBack,    ckDiv,
    ck7,          ck8,          ck9,       ckMul,
    ck4,          ck5,          ck6,       ckSub,
    ck1,          ck2,          ck3,       ckAdd,
    ckSign,       ck0,          ckDot,     ckEquals
  );

/// <summary>키의 화면 글자.</summary>
type
  { 판의 키 }
  TCalculatorKey = class(TButton)
  protected
    function ContentPadding: TRect; override;
  end;

function KeyCaption(AKey: TCalcKey): string;
begin
  case AKey of
    ck0..ck9:
      Result := IntToStr(Ord(AKey) - Ord(ck0));

    ckDot:
      Result := System.SysUtils.FormatSettings.DecimalSeparator;

    ckAdd:
      Result := '+';

    ckSub:
      Result := '−';

    ckMul:
      Result := '×';

    ckDiv:
      Result := '÷';

    ckEquals:
      Result := '=';

    ckClear:
      Result := 'C';

    ckClearEntry:
      Result := 'CE';

    ckSign:
      Result := '±';

    ckPercent:
      Result := '%';

    ckBack:
      Result := '⌫';
  else
    Result := '';
  end;
end;

{$REGION 'TCalculator'}
procedure TCalculator.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  inherited DoPaintD2D(ACanvas);

  { 패널을 그린 뒤 같은 프레임에 얹는다 — 컨테이너 자신이 포커스를 갖는 컨트롤이라
    여기 말고는 표시할 자리가 없다(선언부 주석 참조). }
  if not (Focused and Enabled) then
  begin
    Exit;
  end;

  ACanvas.DrawRect(ClientRect, Theme('border.focus'), 1.0, Sc(1.5));
end;

function TCalculatorKey.ContentPadding: TRect;
begin
  { 글자 하나둘이 좁은 키를 채운다. 대화상자 단추의 여백을 두면 CE 가 들어가지 않는다. }
  Result := TRect.Empty;
end;

constructor TCalculator.Create(AOwner: TComponent);
begin
  inherited;

  FEngine := TCalcEngine.Create;

  { 키보드를 받아야 한다 — 드롭다운으로 열렸을 때 손이 자판에 있다. }
  TabStop := True;

  Width := PreferredWidth;
  Height := DropdownPreferredHeight;
end;

destructor TCalculator.Destroy;
begin
  { 주의: 호스트 참조를 먼저 끊는다 — 드롭다운이 살아 있는 채로 내용이 사라지면
    닫히면서 죽은 인터페이스를 부른다. }
  FHost := nil;
  FreeAndNil(FEngine);

  inherited;
end;

function TCalculator.AddKey(const ACaption: string; AKey: TCalcKey): TButton;
begin
  Result := TCalculatorKey.Create(Self);
  Result.Parent := Self;              { 주의: Parent 먼저 — 핸들이 있어야 배치가 선다 }
  Result.Caption := ACaption;
  Result.Tag := Ord(AKey);
  Result.OnClick := KeyClick;

  { 주의: 버튼이 포커스를 가져가면 자판 입력이 판으로 오지 않는다 — 눌러도 포커스는 판에 둔다. }
  Result.TabStop := False;

  FButtons := FButtons + [Result];
end;

procedure TCalculator.BuildKeys;
begin
  if FDisplay <> nil then
  begin
    Exit;
  end;

  FDisplay := TLabel.Create(Self);
  FDisplay.Parent := Self;
  FDisplay.AutoSize := False;
  FDisplay.Alignment := taRightJustify;

  for var I := Low(KEY_LAYOUT) to High(KEY_LAYOUT) do
  begin
    if KEY_LAYOUT[I] = ckNone then
    begin
      Continue;
    end;

    AddKey(KeyCaption(KEY_LAYOUT[I]), KEY_LAYOUT[I]);
  end;

  SyncDisplay;
end;

procedure TCalculator.Clear;
begin
  FEngine.Reset;
  SyncDisplay;
  DoValueChanged;
end;

procedure TCalculator.CreateWnd;
begin
  inherited;

  { 핸들이 생긴 뒤에 만든다 — 버튼이 Parent 를 요구한다. }
  BuildKeys;
  Resize;
end;

procedure TCalculator.DoValueChanged;
begin
  if Assigned(FOnValueChanged) then
  begin
    FOnValueChanged(Self);
  end;
end;

function TCalculator.PreferredWidth: Integer;
begin
  Result := ScaleValue(PAD * 2 + KEY_COLS * KEY_W + (KEY_COLS - 1) * KEY_GAP);
end;

function TCalculator.DropdownPreferredHeight: Integer;
begin
  Result := ScaleValue(PAD * 2 + DISPLAY_H + KEY_GAP + KEY_ROWS * KEY_H + (KEY_ROWS - 1) * KEY_GAP);
end;

function TCalculator.GetDisplayText: string;
begin
  Result := FEngine.Display;
end;

function TCalculator.Calculated: Boolean;
begin
  Result := FEngine.Calculated;
end;

function TCalculator.GetNumber: TDecimal;
begin
  Result := FEngine.Number;
end;

function TCalculator.GetPercentOfBase: Boolean;
begin
  Result := FEngine.PercentOfBase;
end;

function TCalculator.GetValue: Double;
begin
  Result := FEngine.Value;
end;

function TCalculator.GetValueKind: TCalcValueKind;
begin
  Result := FEngine.ValueKind;
end;

procedure TCalculator.KeyClick(ASender: TObject);
begin
  { 주의: 캡션이 아니라 <b>Tag</b> 로 판별한다 — 캡션은 소수점 기호처럼 지역 설정에 따라
    달라지고, 번역되면 비교가 조용히 깨진다. }
  PressKey(TCalcKey((ASender as TButton).Tag));
end;

procedure TCalculator.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { 칸에 포커스가 남아 있을 때와 같은 키 }
  if (Key = VK_DELETE) and (Shift = []) then
  begin
    PressKey(ckClearEntry);
    Key := 0;
  end
  else
  if (Key = VK_F4) and (Shift = []) and Assigned(FHost) then
  begin
    FHost.CloseDropdown;
    Key := 0;
  end;

  if Key <> 0 then
  begin
    inherited;
  end;
end;

procedure TCalculator.KeyPress(var Key: Char);
begin
  { '=' 과 Enter 는 단추와 같이 값을 넘긴다 — 작은 폼에서는 계산기가 제 창으로 떠 포커스가 여기 온다 }
  if TypeKey(Key) then
  begin
    { 계산기가 먹은 글자는 위로 올리지 않는다. }
    Key := #0;

    Exit;
  end;

  inherited;
end;

procedure TCalculator.PrepareDropdown(const AValue: string);
begin
  { 열릴 때 에디트의 값을 이어받는다 — 다시 치게 하지 않는다. }
  FEngine.Number := AValue.ToDecimal(TDecimal.Zero);
  SyncDisplay;
end;

procedure TCalculator.PressKey(AKey: TCalcKey);
begin
  FEngine.Press(AKey);
  SyncDisplay;
  DoValueChanged;

  { '=' 은 값을 확정한다 — 드롭다운으로 열려 있으면 그 자리에서 닫고 넘긴다. }
  if (AKey = ckEquals) and (not FEngine.HasError) and Assigned(FHost) then
  begin
    FHost.AcceptDropdownValue(FEngine.Display);
  end;
end;

procedure TCalculator.Resize;
begin
  inherited;

  if FDisplay = nil then
  begin
    Exit;
  end;

  var LPad := ScaleValue(PAD);
  var LGap := ScaleValue(KEY_GAP);
  var LDispH := ScaleValue(DISPLAY_H);

  FDisplay.SetBounds(LPad, LPad, System.Math.Max(0, ClientWidth - LPad * 2), LDispH);

  { 남은 자리를 격자로 나눈다 — 고정 px 로 박으면 폼에 얹어 늘렸을 때 따라오지 않는다. }
  var LGridTop := LPad + LDispH + LGap;
  var LGridW := System.Math.Max(0, ClientWidth - LPad * 2);
  var LGridH := System.Math.Max(0, ClientHeight - LGridTop - LPad);

  var LKeyW := (LGridW - (KEY_COLS - 1) * LGap) div KEY_COLS;
  var LKeyH := (LGridH - (KEY_ROWS - 1) * LGap) div KEY_ROWS;

  for var I := 0 to High(FButtons) do
  begin
    var LRow := I div KEY_COLS;
    var LCol := I mod KEY_COLS;

    FButtons[I].SetBounds(LPad + LCol * (LKeyW + LGap), LGridTop + LRow * (LKeyH + LGap),
      LKeyW, LKeyH);
  end;
end;

procedure TCalculator.SetDropdownHost(const AHost: IDropdownHost);
begin
  FHost := AHost;
end;

procedure TCalculator.SetNumber(const AValue: TDecimal);
begin
  FEngine.Number := AValue;
  SyncDisplay;
end;

procedure TCalculator.SetPercentOfBase(AValue: Boolean);
begin
  FEngine.PercentOfBase := AValue;
end;

function TCalculator.TypeKey(AChar: Char): Boolean;
begin
  if (AChar = '=') or (AChar = #13) then
  begin
    PressKey(ckEquals);

    Exit(True);
  end;

  Result := FEngine.PressChar(AChar);
  if Result then
  begin
    SyncDisplay;
    DoValueChanged;
  end;
end;

procedure TCalculator.SetValue(const AValue: Double);
begin
  FEngine.Value := AValue;
  SyncDisplay;
end;

procedure TCalculator.SetValueKind(const AValue: TCalcValueKind);
begin
  FEngine.ValueKind := AValue;
  SyncDisplay;
end;

procedure TCalculator.SyncDisplay;
begin
  if FDisplay = nil then
  begin
    Exit;
  end;

  FDisplay.Caption := FEngine.Display;

  { 오류는 색으로도 알린다 — 글자만으로는 눈에 안 들어온다. }
  if FEngine.HasError then
  begin
    FDisplay.Font.Color := Theme('status.danger');
  end
  else
  begin
    FDisplay.Font.Color := Theme('text');
  end;
end;
{$ENDREGION}

{$REGION 'TCalcEdit'}
constructor TCalcEdit.Create(AOwner: TComponent);
begin
  inherited;

  FDecimalPlaces := 2;

  FCalculator := TCalculator.Create(Self);
  FCalculator.Visible := False;      { 드롭다운이 띄우기 전까지는 보이지 않는다 }
  DropdownControl := FCalculator;
  DropdownHeight := FCalculator.DropdownPreferredHeight;
  DropdownWidth := FCalculator.Width;
  FDefaultDropdownHeight := DropdownHeight;
  FDefaultDropdownWidth := DropdownWidth;
end;

function TCalcEdit.IsDropdownHeightStored: Boolean;
begin
  Result := (csAncestor in ComponentState) or (DropdownHeight <> FDefaultDropdownHeight);
end;

function TCalcEdit.IsDropdownWidthStored: Boolean;
begin
  Result := (csAncestor in ComponentState) or (DropdownWidth <> FDefaultDropdownWidth);
end;

function TCalcEdit.CheckTyped(ATell: Boolean): Boolean;
begin
  Result := True;
  if (Text = '') or (Text = '-') then
  begin
    Exit;
  end;

  var LValue: TDecimal;
  var LError: string;
  Result := ReadTypedNumber(Text, FDecimalPlaces, LValue, LError);
  if not Result then
  begin
    SetRuleError(LError);
    if ATell then
    begin
      TellReason(LError);
    end;
  end;
end;

procedure TCalcEdit.DoChange;
begin
  ClearRuleError;

  inherited;
end;

procedure TCalcEdit.TextAssigned;
begin
  ClearRuleError;

  inherited;
end;

procedure TCalcEdit.AcceptDropdownValue(const AValue: string);
begin
  inherited;

  { 치기만 한 수는 칸에 친 수와 같다 — 반올림하지 않고 떠날 때 본다 }
  if FCalculator.Calculated then
  begin
    NormalizeText;
    SelectAll;
  end;
end;

function TCalcEdit.LeaveByKey: Boolean;
begin
  Result := inherited LeaveByKey and CheckTyped(True);
end;

function TCalcEdit.FinishEdit: Boolean;
begin
  if not CheckTyped(True) then
  begin
    Exit(False);
  end;

  NormalizeText;
  Result := inherited FinishEdit;
end;

function TCalcEdit.ValidateInput(out AError: string): Boolean;
begin
  if not CheckTyped(False) then
  begin
    var LName := ValidationDisplayName;
    AError := if LName = '' then RuleError else LName + ': ' + RuleError;

    Exit(False);
  end;

  Result := inherited ValidateInput(AError);
end;

procedure TCalcEdit.KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc);
begin
  if not ReadOnly then
  begin
    AAdd(VK_F4, SLangDef('fieldkey.calculator', '계산기'));
  end;
end;

function TCalcEdit.KeysGoToDropdown: Boolean;
begin
  Result := True;
end;

function TCalcEdit.InputUnread(out AReason: string): Boolean;
begin
  Result := not IsReadOnly and not CheckTyped(False);
  AReason := if Result then RuleError else '';
end;

procedure TCalcEdit.DoExit;
begin
  if CheckTyped(False) then
  begin
    NormalizeText;
  end;

  inherited;
end;

function TCalcEdit.GetValue: Double;
begin
  var LValue: TDecimal;
  var LError: string;
  if not ReadTypedNumber(Text, MaxInt, LValue, LError) or not LValue.TryToDouble(Result) then
  begin
    Result := 0;
  end;
end;

procedure TCalcEdit.KeyPress(var Key: Char);
begin
  { 숫자 사이에 뜻이 있는 기호는 받는다 — 버리면 1234,5 가 12345 가 된다. 수가 아니면 떠날 때 알린다. }
  if (Key >= #32) and not CharInSet(Key, ['0'..'9', '-', '+', '*', '/', ',', '.']) and
     (Key <> System.SysUtils.FormatSettings.DecimalSeparator) and
     (Key <> System.SysUtils.FormatSettings.ThousandSeparator) then
  begin
    Key := #0;

    Exit;
  end;

  inherited;
end;

procedure TCalcEdit.NormalizeText;
begin
  if Text = '' then
  begin
    Exit;
  end;

  var LValue := GetValue;

  { Min = Max 면 범위를 보지 않는다 — 둘 다 0 인 기본 상태에서 값이 0 으로 묶이면 안 된다. }
  if not SameValue(FMin, FMax) then
  begin
    LValue := EnsureRange(LValue, FMin, FMax);
  end;

  var LAmount: Currency;
  if (FValueKind = cvkCurrency) and TryFloatToCurr(LValue, LAmount) then
  begin
    LValue := CurrToFloat(LAmount);
  end;

  Text := System.SysUtils.Format('%.*f', [FDecimalPlaces, LValue]);
end;

procedure TCalcEdit.SetDecimalPlaces(const AValue: Integer);
begin
  var LValue := EnsureRange(AValue, 0, 15);

  { 주의: 통화는 소수 넷째 자리가 정의값이다 — 그보다 많이 보여 주면 없는 정밀도를 약속한다. }
  if FValueKind = cvkCurrency then
  begin
    LValue := System.Math.Min(LValue, 4);
  end;

  if FDecimalPlaces = LValue then
  begin
    Exit;
  end;

  FDecimalPlaces := LValue;
  NormalizeText;
end;

procedure TCalcEdit.SetMax(const AValue: Double);
begin
  FMax := AValue;
  NormalizeText;
end;

procedure TCalcEdit.SetMin(const AValue: Double);
begin
  FMin := AValue;
  NormalizeText;
end;

procedure TCalcEdit.SetValue(const AValue: Double);
begin
  Text := System.SysUtils.Format('%.*f', [FDecimalPlaces, AValue]);
  NormalizeText;
end;

procedure TCalcEdit.SetValueKind(const AValue: TCalcValueKind);
begin
  if FValueKind = AValue then
  begin
    Exit;
  end;

  FValueKind := AValue;

  { 계산기와 <b>같은 규칙</b>을 쓴다 — 갈라지면 드롭다운에서 넣은 값과 칸의 값이 달라진다. }
  if Assigned(FCalculator) then
  begin
    FCalculator.ValueKind := AValue;
  end;

  if FValueKind = cvkCurrency then
  begin
    SetDecimalPlaces(FDecimalPlaces);   { 4 를 넘으면 여기서 잘린다 }
  end;

  NormalizeText;
end;
{$ENDREGION}

end.
