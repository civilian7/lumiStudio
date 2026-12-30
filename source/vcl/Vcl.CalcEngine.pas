/// <summary>
///   State machine holding only the arithmetic of a calculator. It knows neither the screen nor the VCL.
/// </summary>
/// <remarks>
///   Warning: why it is separated from the control: calculator bugs are not "I pressed 7 and another number came
///   out" but arise from order, such as pressing operators in succession, pressing = twice, or what happens after
///   division by zero. Those cannot be checked on screen and are known only to someone who presses the keys; here
///   they can be tested.
///
///   Warning: division by zero enters an error state. It does not raise an exception: a calculator is something
///   where users make mistakes as a matter of course, and if an exception rose for every error the app would be busy
///   swallowing them. Ask with <see cref="TCalcEngine.HasError"/>; pressing any digit clears it.
///
///   <para>Arithmetic is decimal (<c>TDecimal</c>). Adding 0.1 ten times gives exactly 1, and 19-digit integers or
///   large amounts do not have wrong trailing digits.</para>
/// </remarks>
unit Vcl.CalcEngine;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Decimals,
  System.Lang;
{$ENDREGION}

type
  /// <summary>Input the calculator accepts.</summary>
  TCalcKey = (
    ckNone,
    ck0,
    ck1,
    ck2,
    ck3,
    ck4,
    ck5,
    ck6,
    ck7,
    ck8,
    ck9,
    /// <summary>Decimal point.</summary>
    ckDot,
    ckAdd,
    ckSub,
    ckMul,
    ckDiv,
    ckEquals,
    /// <summary>Clear all (C).</summary>
    ckClear,
    /// <summary>Clear only the number being typed (CE).</summary>
    ckClearEntry,
    /// <summary>Change sign (±).</summary>
    ckSign,
    /// <summary>Percent (%).</summary>
    ckPercent,
    /// <summary>Delete one character (⌫).</summary>
    ckBack
  );

  /// <summary>Which kind of number to treat the value as.</summary>
  TCalcValueKind = (
    /// <summary>General numeric calculation. Division is computed to 40 significant digits.</summary>
    cvkFloat,
    /// <summary>
    ///   Currency (<c>Currency</c>). Rounded to the fourth decimal place at each operation, so errors do not
    ///   accumulate.
    /// </summary>
    cvkCurrency
  );

  /// <summary>Helper used to show the kind of number used in calculation on screen.</summary>
  TCalcValueKindHelper = record helper for TCalcValueKind
    /// <summary>Returns "통화" (currency) for <c>cvkCurrency</c> and "부동소수" (floating point) otherwise.</summary>
    function ToString: string;
  end;

  /// <summary>
  ///   Calculator state machine. Feed keys with <see cref="Press"/> and read <see cref="Display"/>.
  /// </summary>
  TCalcEngine = class
  private
    FCalculated: Boolean;
    FEntry: string;
    { The number FEntry shows when not typing. The text may show fewer digits, so arithmetic continues with this. }
    FEntryNumber: TDecimal;
    FHasError: Boolean;
    FLastOp: TCalcKey;
    FPendingOp: TCalcKey;
    FPercentOfBase: Boolean;
    FRepeatOperand: TDecimal;
    FTyping: Boolean;
    FValue: TDecimal;
    FValueKind: TCalcValueKind;

    procedure Fail(const AMessage: string);
    function  GetValue: Double;
    procedure SetNumber(const AValue: TDecimal);
    /// <summary>Puts a computed value on the display.</summary>
    procedure ShowNumber(const AValue: TDecimal);
    function  EntryValue: TDecimal;
    /// <summary>The current value as a display string.</summary>
    function  Format(const AValue: TDecimal): string;
    /// <summary>Applies the pending operation. Division by zero enters an error state.</summary>
    procedure ApplyPending(const AOperand: TDecimal);
    procedure PressDigit(AKey: TCalcKey);
    procedure PressOperator(AKey: TCalcKey);
    procedure PressEquals;
    procedure SetValue(const AValue: Double);
    procedure SetValueKind(const AValue: TCalcValueKind);
    /// <summary>
    ///   In currency mode, rounds to the fourth decimal place.
    /// </summary>
    /// <remarks>
    ///   Rounded at each operation. Arithmetic must continue with the number shown on screen to equal a check done by
    ///   hand. An exact half goes to the even side (the same as <c>Currency</c> rounding).
    /// </remarks>
    function  Snap(const AValue: TDecimal): TDecimal;
  public
    constructor Create;

    /// <summary>Feeds one key.</summary>
    /// <param name="AKey">The key pressed.</param>
    procedure Press(AKey: TCalcKey);

    /// <summary>
    ///   Converts one character into a key and feeds it (for keyboard input).
    /// </summary>
    /// <param name="ACh">Received character.</param>
    /// <returns>True if the character was recognized. If False, nothing was done.</returns>
    /// <remarks>
    ///   Accepts <c>0~9</c>, <c>.</c>, <c>,</c>, <c>+ - * / =</c>, <c>Enter</c>, <c>Esc</c>, <c>Backspace</c> and
    ///   <c>%</c>.
    ///   Warning: both <c>.</c> and <c>,</c> are accepted as the decimal point: on some machines the decimal key of
    ///   the numeric keypad produces <c>,</c> depending on the regional settings.
    /// </remarks>
    function  PressChar(ACh: Char): Boolean;

    /// <summary>Clears everything (the same as C).</summary>
    procedure Reset;

    /// <summary>Whether <see cref="Number"/> is a computed result. Pressing <c>=</c> on a number that was only typed
/// gives False.</summary>
    property Calculated: Boolean read FCalculated;

    /// <summary>String to show on screen.</summary>
    property Display: string read FEntry;

    /// <summary>Whether it is in an error state, for example from division by zero. Pressing a digit clears
/// it.</summary>
    property HasError: Boolean read FHasError;

    /// <summary>The current value. Assigning it resets the input state.</summary>
    /// <remarks>Read with 15 significant digits when set. The exact value is <see cref="Number"/>.</remarks>
    property Value: Double read GetValue write SetValue;

    /// <summary>The current value, exact. Assigning it resets the input state.</summary>
    property Number: TDecimal read FValue write SetNumber;

    /// <summary>
    ///   Whether <c>%</c> after addition or subtraction is taken as a percentage of the previous number. When on,
    ///   <c>1200 + 10 % =</c> is 1320; when off (default) the typed number is only divided by 100, giving 1200.1.
    ///   After multiplication and division it is always divided by 100.
    /// </summary>
    property PercentOfBase: Boolean read FPercentOfBase write FPercentOfBase;

    /// <summary>
    ///   Which kind of number to treat the value as. Changing it fits the current value to the new rule too.
    /// </summary>
    property ValueKind: TCalcValueKind read FValueKind write SetValueKind;
  end;

implementation

const
  /// <summary>그대로 보일 수 있는 자릿수. 정수가 이보다 길면 지수 표기로 넘어간다.</summary>
  EXACT_DIGITS = 28;

  /// <summary>끝나지 않는 몫(1 ÷ 3)과 지수 표기의 유효 자릿수.</summary>
  DISPLAY_DIGITS = 15;

  /// <summary>정수가 이보다 길면 넘친 것으로 본다 — <c>Double</c> 이 담는 만큼이다.</summary>
  MAX_INTEGER_DIGITS = 308;

  /// <summary><c>Currency</c> 의 소수 자릿수 — 이 타입의 정의값이라 상수로 둔다.</summary>
  CURRENCY_DECIMALS = 4;

{$REGION 'TCalcValueKindHelper'}
function TCalcValueKindHelper.ToString: string;
begin
  case Self of
    cvkCurrency:
      Result := SLangDef('calc.currency', '통화');
  else
    Result := SLangDef('calc.float', '부동소수');
  end;
end;
{$ENDREGION}

{$REGION 'TCalcEngine'}
constructor TCalcEngine.Create;
begin
  inherited;
  Reset;
end;

procedure TCalcEngine.ApplyPending(const AOperand: TDecimal);
begin
  var LResult := AOperand;

  case FPendingOp of
    ckAdd:
      LResult := FValue + AOperand;

    ckSub:
      LResult := FValue - AOperand;

    ckMul:
      LResult := FValue * AOperand;

    ckDiv:
      begin
        { 주의: 0 으로 나누면 <b>예외를 던지지 않는다</b> — 사용자가 실수하는 것이 정상인
          물건이라, 오류마다 예외가 올라오면 앱이 그것을 삼키느라 바빠진다. }
        if AOperand.IsZero then
        begin
          Fail(SLangDef('calc.divide_by_zero', '0으로 나눌 수 없습니다'));

          Exit;
        end;

        LResult := FValue / AOperand;
      end;
  end;

  if LResult.IntegerDigits > MAX_INTEGER_DIGITS then
  begin
    Fail(SLangDef('calc.overflow', '수가 너무 큽니다'));

    Exit;
  end;

  if FPendingOp <> ckNone then
  begin
    LResult := Snap(LResult);
  end;

  FValue := LResult;
  FCalculated := True;
  FPendingOp := ckNone;
end;

procedure TCalcEngine.Fail(const AMessage: string);
begin
  FHasError := True;
  FValue := 0;
  FEntry := AMessage;
  FEntryNumber := 0;
  FPendingOp := ckNone;
end;

function TCalcEngine.EntryValue: TDecimal;
begin
  if not FTyping then
  begin
    Exit(FEntryNumber);
  end;

  { 친 글은 숫자, 소수점 하나, 맨 앞의 부호뿐이다 }
  var LText := FEntry.Replace(System.SysUtils.FormatSettings.DecimalSeparator, '.');
  if LText.EndsWith('.') then
  begin
    LText := LText.Substring(0, Length(LText) - 1);
  end;

  if not TDecimal.TryParse(LText, Result) then
  begin
    Result := 0;
  end;
end;

function TCalcEngine.Format(const AValue: TDecimal): string;
begin
  var LShown := AValue;
  if AValue.SignificantDigits > EXACT_DIGITS then
  begin
    LShown := AValue.RoundSignificant(DISPLAY_DIGITS);
  end;

  { 아주 크거나 아주 작은 수만 지수 표기. 통화는 자릿수가 정해져 있어 작은 쪽이 없다. }
  if (LShown.IntegerDigits > EXACT_DIGITS) or
    ((FValueKind <> cvkCurrency) and not LShown.IsZero and (LShown.Abs < TDecimal.Parse('0.00001'))) then
  begin
    Exit(FloatToStrF(LShown.ToDouble, ffGeneral, DISPLAY_DIGITS, 0));
  end;

  Result := LShown.ToText(0, System.SysUtils.FormatSettings.DecimalSeparator);
end;

function TCalcEngine.GetValue: Double;
begin
  Result := FValue.ToDouble;
end;

procedure TCalcEngine.ShowNumber(const AValue: TDecimal);
begin
  FEntryNumber := AValue;
  FEntry := Format(AValue);
end;

function TCalcEngine.Snap(const AValue: TDecimal): TDecimal;
begin
  Result := if FValueKind = cvkCurrency then AValue.Round(CURRENCY_DECIMALS, drHalfEven) else AValue;
end;

procedure TCalcEngine.Press(AKey: TCalcKey);
begin
  case AKey of
    ck0..ck9, ckDot:
      PressDigit(AKey);

    ckAdd, ckSub, ckMul, ckDiv:
      PressOperator(AKey);

    ckEquals:
      PressEquals;

    ckClear:
      Reset;

    ckClearEntry:
      begin
        FEntry := '0';
        FEntryNumber := 0;
        FTyping := False;
        FHasError := False;
      end;

    ckSign:
      begin
        if FHasError then
        begin
          Exit;
        end;

        if not FTyping then
        begin
          ShowNumber(-FEntryNumber);

          Exit;
        end;

        if FEntry.StartsWith('-') then
        begin
          FEntry := FEntry.Substring(1);
        end
        else
        if FEntry <> '0' then
        begin
          FEntry := '-' + FEntry;
        end;
      end;

    ckPercent:
      begin
        if FHasError then
        begin
          Exit;
        end;

        { 기본은 「a + b %」 관행을 쓰지 않는다 — 그 규칙은 계산기마다 다르다. 지금 친 수를 100으로 나누면 언제나 같은
          뜻이다. 관행대로를 원하는 쪽만 켠다. }
        if FPercentOfBase and (FPendingOp in [ckAdd, ckSub]) then
        begin
          ShowNumber(Snap(FValue * EntryValue / 100));
        end
        else
        begin
          ShowNumber(Snap(EntryValue / 100));
        end;

        FCalculated := True;
        FTyping := False;
      end;

    ckBack:
      begin
        { 주의: 계산 결과는 지우는 대상이 아니다 — 지우면 「1E+20」 이 「1E+2」(=100)가 되고 「12.5」 가 쳐 넣던 글처럼
          「12.」 이 됐다. 일반 계산기처럼 입력 중일 때만 한 글자씩 지운다. }
        if FHasError or not FTyping then
        begin
          Exit;
        end;

        if Length(FEntry) <= 1 then
        begin
          FEntry := '0';
          FEntryNumber := 0;
          FTyping := False;

          Exit;
        end;

        FEntry := FEntry.Substring(0, Length(FEntry) - 1);
        if (FEntry = '') or (FEntry = '-') then
        begin
          FEntry := '0';
          FEntryNumber := 0;
          FTyping := False;
        end;
      end;
  end;
end;

function TCalcEngine.PressChar(ACh: Char): Boolean;
begin
  Result := True;

  case ACh of
    '0'..'9':
      Press(TCalcKey(Ord(ck0) + Ord(ACh) - Ord('0')));

    { 주의: 소수점은 '.' 와 ',' 를 모두 받는다 — 숫자 키패드가 지역 설정에 따라 ',' 를 낸다. }
    '.', ',':
      Press(ckDot);

    '+':
      Press(ckAdd);

    '-':
      Press(ckSub);

    '*', 'x', 'X':
      Press(ckMul);

    '/':
      Press(ckDiv);

    '=', #13:
      Press(ckEquals);

    #27:
      Press(ckClear);

    #8:
      Press(ckBack);

    '%':
      Press(ckPercent);
  else
    Result := False;
  end;
end;

procedure TCalcEngine.PressDigit(AKey: TCalcKey);
begin
  { 오류 상태에서 숫자를 누르면 풀린다 — 다시 C 를 누르게 하지 않는다. }
  if FHasError then
  begin
    Reset;
  end;

  if AKey = ckDot then
  begin
    if not FTyping then
    begin
      FEntry := '0';
      FTyping := True;
    end;

    if not FEntry.Contains(System.SysUtils.FormatSettings.DecimalSeparator) then
    begin
      FEntry := FEntry + System.SysUtils.FormatSettings.DecimalSeparator;
    end;

    Exit;
  end;

  var LDigit := Char(Ord('0') + Ord(AKey) - Ord(ck0));

  if not FTyping then
  begin
    FEntry := LDigit;
    FTyping := True;

    Exit;
  end;

  { '0' 하나만 있는데 숫자를 누르면 갈아 끼운다 — '007' 이 되지 않게. }
  if FEntry = '0' then
  begin
    FEntry := LDigit;

    Exit;
  end;

  FEntry := FEntry + LDigit;
end;

procedure TCalcEngine.PressEquals;
begin
  if FHasError then
  begin
    Exit;
  end;

  if FPendingOp <> ckNone then
  begin
    { 다음 번 '=' 이 되풀이할 것을 기억해 둔다. }
    FLastOp := FPendingOp;
    FRepeatOperand := EntryValue;
    ApplyPending(FRepeatOperand);
  end
  else
  if FLastOp <> ckNone then
  begin
    { 주의: <b>'=' 을 다시 누르면 마지막 연산을 되풀이한다</b> — 흔한 계산기의 동작이고,
      이것이 없으면 「같은 수를 여러 번 더하기」를 할 수 없다. }
    FValue := EntryValue;
    FPendingOp := FLastOp;
    ApplyPending(FRepeatOperand);
  end
  else
  begin
    FCalculated := FCalculated and not FTyping;
    FValue := EntryValue;
  end;

  if not FHasError then
  begin
    ShowNumber(FValue);
  end;

  FTyping := False;
end;

procedure TCalcEngine.PressOperator(AKey: TCalcKey);
begin
  if FHasError then
  begin
    Exit;
  end;

  if FTyping then
  begin
    { 수를 치던 중이면 그것으로 대기 연산을 끝낸다 — 2 + 3 + 를 누르면 5 가 보인다. }
    if FPendingOp <> ckNone then
    begin
      ApplyPending(EntryValue);
    end
    else
    begin
      FValue := EntryValue;
    end;

    if FHasError then
    begin
      Exit;
    end;

    ShowNumber(FValue);
  end
  else
  begin
    { 주의: 연산자를 <b>잇달아</b> 누르면 마지막 것만 남는다(2 + × 3 = 6).
      새 대기 연산으로 갈아 끼우기만 하면 저절로 그렇게 된다. }
    FValue := EntryValue;
  end;

  FPendingOp := AKey;
  FLastOp := ckNone;
  FTyping := False;
end;

procedure TCalcEngine.Reset;
begin
  FEntry := '0';
  FEntryNumber := 0;
  FHasError := False;
  FLastOp := ckNone;
  FPendingOp := ckNone;
  FRepeatOperand := 0;
  FTyping := False;
  FCalculated := False;
  FValue := 0;
end;

procedure TCalcEngine.SetValue(const AValue: Double);
begin
  SetNumber(AValue);
end;

procedure TCalcEngine.SetNumber(const AValue: TDecimal);
begin
  FValue := Snap(AValue);
  FCalculated := False;
  ShowNumber(FValue);
  FTyping := False;
  FHasError := False;
  FPendingOp := ckNone;
  FLastOp := ckNone;
end;

procedure TCalcEngine.SetValueKind(const AValue: TCalcValueKind);
begin
  if FValueKind = AValue then
  begin
    Exit;
  end;

  FValueKind := AValue;

  { 규칙이 바뀌었으니 지금 값도 그 규칙으로 다시 맞춘다 — 안 그러면 화면과 셈이 갈린다. }
  SetNumber(FValue);
end;
{$ENDREGION}

end.
