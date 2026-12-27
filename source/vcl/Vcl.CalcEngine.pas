/// <summary>
///   계산기의 <b>셈만</b> 담은 상태 기계. 화면도 VCL 도 모른다.
/// </summary>
/// <remarks>
///   주의: <b>컨트롤과 가른 이유</b>: 계산기의 버그는 「7 을 눌렀는데 다른 수가 나온다」가 아니라
///   <b>연산자를 잇달아 눌렀을 때·= 를 두 번 눌렀을 때·0 으로 나눈 뒤</b> 같은 <b>순서</b>에서
///   난다. 그런 것은 화면으로 확인할 수 없고 눌러 본 사람만 안다 — 여기 있으면 시험할 수 있다.
///
///   주의: <b>0 으로 나누면 오류 상태로 들어간다.</b> 예외를 던지지 않는다 — 계산기는 사용자가
///   실수하는 것이 정상인 물건이라, 오류마다 예외가 올라오면 앱이 그것을 삼키느라 바빠진다.
///   <see cref="TCalcEngine.HasError"/> 로 묻고, 아무 숫자나 누르면 풀린다.
///
///   <para>셈은 십진수(<c>TDecimal</c>)로 한다. 0.1 을 열 번 더하면 정확히 1 이고, 19자리 정수나 큰 금액도 끝자리가
///   틀리지 않는다.</para>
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
  /// <summary>계산기가 받는 입력.</summary>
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
    /// <summary>소수점.</summary>
    ckDot,
    ckAdd,
    ckSub,
    ckMul,
    ckDiv,
    ckEquals,
    /// <summary>전부 지우기(C).</summary>
    ckClear,
    /// <summary>지금 친 수만 지우기(CE).</summary>
    ckClearEntry,
    /// <summary>부호 바꾸기(±).</summary>
    ckSign,
    /// <summary>백분율(%).</summary>
    ckPercent,
    /// <summary>한 글자 지우기(⌫).</summary>
    ckBack
  );

  /// <summary>값을 어떤 수로 다룰지.</summary>
  TCalcValueKind = (
    /// <summary>일반 수치 계산. 나누기는 유효 숫자 40자리까지 구합니다.</summary>
    cvkFloat,
    /// <summary>
    ///   통화(<c>Currency</c>). 연산마다 소수 넷째 자리로 맞춰 <b>오차가 쌓이지 않는다</b>.
    /// </summary>
    cvkCurrency
  );

  /// <summary>계산에 쓰는 수의 종류를 화면에 표시할 때 쓰는 도우미.</summary>
  TCalcValueKindHelper = record helper for TCalcValueKind
    /// <summary><c>cvkCurrency</c>면 「통화」, 그 밖에는 「부동소수」를 돌려준다.</summary>
    function ToString: string;
  end;

  /// <summary>
  ///   계산기 상태 기계. <see cref="Press"/> 로 키를 넣고 <see cref="Display"/> 를 읽는다.
  /// </summary>
  TCalcEngine = class
  private
    FCalculated: Boolean;
    FEntry: string;
    { 치는 중이 아닐 때 FEntry 가 보이는 수. 글은 자릿수를 줄여 보일 수 있어, 셈은 이것으로 잇는다. }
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
    /// <summary>셈한 값을 화면에 놓는다.</summary>
    procedure ShowNumber(const AValue: TDecimal);
    function  EntryValue: TDecimal;
    /// <summary>지금 값을 화면 문자열로.</summary>
    function  Format(const AValue: TDecimal): string;
    /// <summary>대기 중인 연산을 적용한다. 0 나눗셈이면 오류 상태로 들어간다.</summary>
    procedure ApplyPending(const AOperand: TDecimal);
    procedure PressDigit(AKey: TCalcKey);
    procedure PressOperator(AKey: TCalcKey);
    procedure PressEquals;
    procedure SetValue(const AValue: Double);
    procedure SetValueKind(const AValue: TCalcValueKind);
    /// <summary>
    ///   통화 모드면 소수 넷째 자리로 맞춘다.
    /// </summary>
    /// <remarks>
    ///   <b>매 연산마다</b> 맞춘다. 화면에 보이는 수로 셈을 이어야 손으로 검산한 것과 같다. 딱 절반은 짝수 쪽으로
    ///   보낸다(<c>Currency</c> 의 반올림과 같다).
    /// </remarks>
    function  Snap(const AValue: TDecimal): TDecimal;
  public
    constructor Create;

    /// <summary>키 하나를 넣습니다.</summary>
    /// <param name="AKey">누른 키.</param>
    procedure Press(AKey: TCalcKey);

    /// <summary>
    ///   글자 하나를 키로 바꿔 넣습니다(키보드 입력용).
    /// </summary>
    /// <param name="ACh">받은 글자.</param>
    /// <returns>알아본 글자면 True. False 면 아무 일도 하지 않았습니다.</returns>
    /// <remarks>
    ///   <c>0~9</c> · <c>.</c> · <c>,</c> · <c>+ - * / =</c> · <c>Enter</c> · <c>Esc</c> ·
    ///   <c>Backspace</c> · <c>%</c> 를 받습니다.
    ///   주의: 소수점은 <b><c>.</c> 와 <c>,</c> 를 모두</b> 받는다 — 숫자 키패드의 소수점 키가
    ///   지역 설정에 따라 <c>,</c> 를 내는 기계가 있다.
    /// </remarks>
    function  PressChar(ACh: Char): Boolean;

    /// <summary>전부 지웁니다(C 와 같습니다).</summary>
    procedure Reset;

    /// <summary><see cref="Number"/> 가 셈한 결과인지. 치기만 한 수에 <c>=</c> 를 누르면 False 입니다.</summary>
    property Calculated: Boolean read FCalculated;

    /// <summary>화면에 보일 문자열.</summary>
    property Display: string read FEntry;

    /// <summary>0 으로 나누는 등으로 오류 상태인지. 숫자를 누르면 풀립니다.</summary>
    property HasError: Boolean read FHasError;

    /// <summary>지금 값. 대입하면 입력 상태가 초기화됩니다.</summary>
    /// <remarks>넣을 때는 유효 숫자 15자리로 읽습니다. 정확한 값은 <see cref="Number"/> 입니다.</remarks>
    property Value: Double read GetValue write SetValue;

    /// <summary>지금 값, 정확히. 대입하면 입력 상태가 초기화됩니다.</summary>
    property Number: TDecimal read FValue write SetNumber;

    /// <summary>
    ///   더하기·빼기 뒤의 <c>%</c> 를 앞 수의 백분율로 볼지. 켜면 <c>1200 + 10 % =</c> 이 1320 이고, 끄면(기본) 친 수를
    ///   100 으로 나누기만 해 1200.1 입니다. 곱하기·나누기 뒤에서는 언제나 100 으로 나눕니다.
    /// </summary>
    property PercentOfBase: Boolean read FPercentOfBase write FPercentOfBase;

    /// <summary>
    ///   값을 어떤 수로 다룰지. 바꾸면 지금 값도 그 규칙으로 다시 맞춥니다.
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
