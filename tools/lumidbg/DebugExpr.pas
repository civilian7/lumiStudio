{ The debugger's expressions: operators over the values the program's names have (Evaluate, watches, a breakpoint's
  condition) - Pascal's precedence, and/or stopping as soon as the answer is known, literals, parentheses. An
  operand (Box.Width, List[2], Twice(3)) is asked for as its text. }
unit DebugExpr;

interface

type
  { an operand's value as the debugger shows it; False: AError says why }
  TOperandValue = reference to function(const AText: string; out AValue, AError: string): Boolean;

  TCalculated = (
    { a single operand, nothing to calculate: the caller's own way }
    calcOperand,
    calcDone,
    calcFailed);

function Calculate(const AExpression: string; const AOperand: TOperandValue; out AValue, ATypeName, AError: string): TCalculated;

implementation

uses
  System.SysUtils, System.Math;

type
  EExpression = class(Exception);

  TValueKind = (vkInteger, vkReal, vkText, vkBoolean,
    { an enumeration's, a set's, a pointer's: compared as shown }
    vkShown,
    { a name that is no variable: an enumeration's value, compared with a vkShown one }
    vkName);

  TValue = record
    Kind: TValueKind;
    Whole: Int64;
    Real: Double;
    Text: string;
    { why a vkName has no value }
    Error: string;
    function AsReal: Double;
    function IsNumber: Boolean;
  end;

  TCalculator = class
  public
    Source: string;
    Position: Integer;
    Token: string;
    { the token is a literal text ('...'), its characters in Token }
    TokenIsText: Boolean;
    Operand: TOperandValue;
    { operators and literals met: none of them, a plain operand }
    Worked: Boolean;
    procedure Next;
    function TokenIs(const AText: string): Boolean;
    function OperandText: string;
    function Relation(ASkip: Boolean): TValue;
    function Sum(ASkip: Boolean): TValue;
    function Term(ASkip: Boolean): TValue;
    function Factor(ASkip: Boolean): TValue;
  end;

const
  NameStart = ['A'..'Z', 'a'..'z', '_'];
  NameChars = NameStart + ['0'..'9'];

function TValue.AsReal: Double;
begin
  Result := if Kind = vkInteger then Whole else Real;
end;

function TValue.IsNumber: Boolean;
begin
  Result := Kind in [vkInteger, vkReal];
end;

function WholeValue(AWhole: Int64): TValue;
begin
  Result := Default(TValue);
  Result.Kind := vkInteger;
  Result.Whole := AWhole;
end;

function RealValue(AReal: Double): TValue;
begin
  Result := Default(TValue);
  Result.Kind := vkReal;
  Result.Real := AReal;
end;

function BooleanValue(AHolds: Boolean): TValue;
begin
  Result := Default(TValue);
  Result.Kind := vkBoolean;
  Result.Whole := Ord(AHolds);
end;

function TextValue(const AText: string; AKind: TValueKind = vkText): TValue;
begin
  Result := Default(TValue);
  Result.Kind := AKind;
  Result.Text := AText;
end;

{ a value as the debugger shows it }
function ShownValue(const AShown: string): TValue;
begin
  var Whole: Int64;
  var Real: Double;
  if (Length(AShown) >= 2) and (AShown[1] = '''') and (AShown[Length(AShown)] = '''') then
    Result := TextValue(Copy(AShown, 2, Length(AShown) - 2).Replace('''''', ''''))
  else if SameText(AShown, 'True') or SameText(AShown, 'False') then
    Result := BooleanValue(SameText(AShown, 'True'))
  else if TryStrToInt64(AShown, Whole) then
    Result := WholeValue(Whole)
  else if TryStrToFloat(AShown, Real, TFormatSettings.Invariant) then
    Result := RealValue(Real)
  else
    Result := TextValue(AShown, vkShown);
end;

procedure NeedKnown(const AValue: TValue);
begin
  if AValue.Kind = vkName then
    raise EExpression.Create(AValue.Error);
end;

procedure Mismatch(const AOperator: string);
begin
  raise EExpression.Create('types do not fit ' + AOperator);
end;

procedure TCalculator.Next;
begin
  while (Position <= Length(Source)) and (Source[Position] <= ' ') do
    Inc(Position);
  Token := '';
  TokenIsText := False;
  if Position > Length(Source) then
    Exit;
  var Start := Position;
  var Ch := Source[Position];
  if Ch = '''' then
  begin
    TokenIsText := True;
    Inc(Position);
    while True do
    begin
      if Position > Length(Source) then
        raise EExpression.Create('a text without its end');
      if Source[Position] = '''' then
      begin
        if (Position = Length(Source)) or (Source[Position + 1] <> '''') then
          Break;
        Inc(Position);
      end;
      Token := Token + Source[Position];
      Inc(Position);
    end;
    Inc(Position);
    Exit;
  end;
  if CharInSet(Ch, NameStart) then
    while (Position <= Length(Source)) and CharInSet(Source[Position], NameChars) do
      Inc(Position)
  else if Ch = '$' then
  begin
    Inc(Position);
    while (Position <= Length(Source)) and CharInSet(Source[Position], ['0'..'9', 'A'..'F', 'a'..'f']) do
      Inc(Position);
  end
  else if CharInSet(Ch, ['0'..'9']) then
  begin
    while (Position <= Length(Source)) and CharInSet(Source[Position], ['0'..'9']) do
      Inc(Position);
    if (Position < Length(Source)) and (Source[Position] = '.') and CharInSet(Source[Position + 1], ['0'..'9']) then
    begin
      Inc(Position);
      while (Position <= Length(Source)) and CharInSet(Source[Position], ['0'..'9']) do
        Inc(Position);
    end;
  end
  else
  begin
    Inc(Position);
    if (Position <= Length(Source)) and (((Ch = '<') and CharInSet(Source[Position], ['=', '>'])) or
      ((Ch = '>') and (Source[Position] = '='))) then
      Inc(Position);
  end;
  Token := Copy(Source, Start, Position - Start);
end;

function TCalculator.TokenIs(const AText: string): Boolean;
begin
  Result := not TokenIsText and SameText(Token, AText);
end;

{ the name in Token with what follows it: .Field, [Index], ^, (arguments) }
function TCalculator.OperandText: string;
begin
  Result := Token;
  while Position <= Length(Source) do
  begin
    var Ch := Source[Position];
    var Start := Position;
    if Ch = '^' then
      Inc(Position)
    else if Ch = '.' then
    begin
      Inc(Position);
      while (Position <= Length(Source)) and CharInSet(Source[Position], NameChars) do
        Inc(Position);
    end
    else if CharInSet(Ch, ['[', '(']) then
    begin
      var Depth := 0;
      var InText := False;
      repeat
        if Position > Length(Source) then
          raise EExpression.Create('no closing bracket');
        var Inner := Source[Position];
        if Inner = '''' then
          InText := not InText
        else if not InText and CharInSet(Inner, ['[', '(']) then
          Inc(Depth)
        else if not InText and CharInSet(Inner, [']', ')']) then
          Dec(Depth);
        Inc(Position);
      until Depth = 0;
    end
    else
      Break;
    Result := Result + Copy(Source, Start, Position - Start);
  end;
end;

function TCalculator.Relation(ASkip: Boolean): TValue;
begin
  Result := Sum(ASkip);
  while not TokenIsText and ((Token = '=') or (Token = '<>') or (Token = '<') or (Token = '<=') or (Token = '>') or (Token = '>=')) do
  begin
    var Operator_ := Token;
    Worked := True;
    Next;
    var Right := Sum(ASkip);
    if ASkip then
      Continue;
    { an enumeration's value by its name: only beside a value shown by one }
    if (Result.Kind = vkName) and (Right.Kind <> vkShown) then
      NeedKnown(Result);
    if (Right.Kind = vkName) and (Result.Kind <> vkShown) then
      NeedKnown(Right);
    { nil beside a pointer shown as its address }
    if (Result.Kind = vkInteger) and (Right.Kind = vkShown) and SameText(Right.Text, 'nil') then
      Right := WholeValue(0)
    else if (Right.Kind = vkInteger) and (Result.Kind = vkShown) and SameText(Result.Text, 'nil') then
      Result := WholeValue(0);
    var Compared: Integer;
    if Result.IsNumber and Right.IsNumber then
      Compared := if (Result.Kind = vkInteger) and (Right.Kind = vkInteger) then CompareValue(Result.Whole, Right.Whole)
        else CompareValue(Result.AsReal, Right.AsReal)
    else if (Result.Kind = vkBoolean) and (Right.Kind = vkBoolean) then
      Compared := CompareValue(Result.Whole, Right.Whole)
    else if (Result.Kind = vkText) and (Right.Kind = vkText) then
      Compared := CompareStr(Result.Text, Right.Text)
    else if (Result.Kind in [vkShown, vkName]) and (Right.Kind in [vkShown, vkName]) and ((Operator_ = '=') or (Operator_ = '<>')) then
      Compared := CompareText(Result.Text, Right.Text)
    else
    begin
      Compared := 0;
      Mismatch(Operator_);
    end;
    Result := BooleanValue(((Operator_ = '=') and (Compared = 0)) or ((Operator_ = '<>') and (Compared <> 0)) or
      ((Operator_ = '<') and (Compared < 0)) or ((Operator_ = '<=') and (Compared <= 0)) or
      ((Operator_ = '>') and (Compared > 0)) or ((Operator_ = '>=') and (Compared >= 0)));
  end;
end;

function TCalculator.Sum(ASkip: Boolean): TValue;
begin
  Result := Term(ASkip);
  while TokenIs('+') or TokenIs('-') or TokenIs('or') or TokenIs('xor') do
  begin
    var Operator_ := LowerCase(Token);
    Worked := True;
    Next;
    var Known := not ASkip and (Operator_ = 'or') and (Result.Kind = vkBoolean) and (Result.Whole <> 0);
    var Right := Term(ASkip or Known);
    if ASkip or Known then
      Continue;
    NeedKnown(Result);
    NeedKnown(Right);
    if (Operator_ = '+') and (Result.Kind = vkText) and (Right.Kind = vkText) then
      Result.Text := Result.Text + Right.Text
    else if (Operator_ = 'or') or (Operator_ = 'xor') then
    begin
      if (Result.Kind <> Right.Kind) or not (Result.Kind in [vkInteger, vkBoolean]) then
        Mismatch(Operator_);
      Result.Whole := if Operator_ = 'or' then Result.Whole or Right.Whole else Result.Whole xor Right.Whole;
    end
    else if not Result.IsNumber or not Right.IsNumber then
      Mismatch(Operator_)
    else if (Result.Kind = vkInteger) and (Right.Kind = vkInteger) then
      Result.Whole := if Operator_ = '+' then Result.Whole + Right.Whole else Result.Whole - Right.Whole
    else
      Result := RealValue(if Operator_ = '+' then Result.AsReal + Right.AsReal else Result.AsReal - Right.AsReal);
  end;
end;

function TCalculator.Term(ASkip: Boolean): TValue;
begin
  Result := Factor(ASkip);
  while TokenIs('*') or TokenIs('/') or TokenIs('div') or TokenIs('mod') or TokenIs('and') or TokenIs('shl') or TokenIs('shr') do
  begin
    var Operator_ := LowerCase(Token);
    Worked := True;
    Next;
    var Known := not ASkip and (Operator_ = 'and') and (Result.Kind = vkBoolean) and (Result.Whole = 0);
    var Right := Factor(ASkip or Known);
    if ASkip or Known then
      Continue;
    NeedKnown(Result);
    NeedKnown(Right);
    if (Operator_ = 'and') and (Result.Kind = vkBoolean) and (Right.Kind = vkBoolean) then
      Result.Whole := Result.Whole and Right.Whole
    else if not Result.IsNumber or not Right.IsNumber then
      Mismatch(Operator_)
    else if Operator_ = '/' then
    begin
      if Right.AsReal = 0 then
        raise EExpression.Create('division by zero');
      Result := RealValue(Result.AsReal / Right.AsReal);
    end
    else if (Result.Kind = vkInteger) and (Right.Kind = vkInteger) then
    begin
      if ((Operator_ = 'div') or (Operator_ = 'mod')) and (Right.Whole = 0) then
        raise EExpression.Create('division by zero');
      if Operator_ = '*' then Result.Whole := Result.Whole * Right.Whole
      { Low(Int64) div -1 is no Int64: the processor's fault, not a result }
      else if (Operator_ = 'div') and (Right.Whole = -1) then Result.Whole := -Result.Whole
      else if (Operator_ = 'mod') and (Right.Whole = -1) then Result.Whole := 0
      else if Operator_ = 'div' then Result.Whole := Result.Whole div Right.Whole
      else if Operator_ = 'mod' then Result.Whole := Result.Whole mod Right.Whole
      else if Operator_ = 'and' then Result.Whole := Result.Whole and Right.Whole
      else if Operator_ = 'shl' then Result.Whole := Result.Whole shl (Right.Whole and 63)
      else Result.Whole := Result.Whole shr (Right.Whole and 63);
    end
    else if Operator_ = '*' then
      Result := RealValue(Result.AsReal * Right.AsReal)
    else
      Mismatch(Operator_);
  end;
end;

function TCalculator.Factor(ASkip: Boolean): TValue;
begin
  Result := WholeValue(0);
  if TokenIsText then
  begin
    Worked := True;
    Result := TextValue(Token);
    Next;
    Exit;
  end;
  if Token = '' then
    raise EExpression.Create('a value is missing');
  if TokenIs('(') then
  begin
    Worked := True;
    Next;
    Result := Relation(ASkip);
    if not TokenIs(')') then
      raise EExpression.Create('no closing bracket');
    Next;
    Exit;
  end;
  if TokenIs('not') or TokenIs('-') or TokenIs('+') then
  begin
    var Operator_ := LowerCase(Token);
    Worked := True;
    Next;
    Result := Factor(ASkip);
    if ASkip then
      Exit;
    NeedKnown(Result);
    if (Operator_ = 'not') and (Result.Kind = vkBoolean) then
      Result.Whole := 1 - Result.Whole
    else if (Operator_ = 'not') and (Result.Kind = vkInteger) then
      Result.Whole := not Result.Whole
    else if (Operator_ = 'not') or not Result.IsNumber then
      Mismatch(Operator_)
    else if Operator_ = '-' then
    begin
      Result.Whole := -Result.Whole;
      Result.Real := -Result.Real;
    end;
    Exit;
  end;
  if CharInSet(Token[1], ['0'..'9', '$']) then
  begin
    Worked := True;
    Result := ShownValue(Token);
    if not Result.IsNumber then
      raise EExpression.Create('not a number ' + Token);
    Next;
    Exit;
  end;
  if not CharInSet(Token[1], NameStart) then
    raise EExpression.Create('unexpected ' + Token);
  if TokenIs('True') or TokenIs('False') or TokenIs('nil') then
  begin
    Worked := True;
    Result := ShownValue(Token);
    Next;
    Exit;
  end;
  var Text := OperandText;
  Next;
  if ASkip then
    Exit;
  { a single operand: the caller's way, not asked for here }
  if (Token = '') and not TokenIsText and not Worked then
    Exit;
  var Shown, Error: string;
  if Operand(Text, Shown, Error) then
    Result := ShownValue(Shown)
  else
  begin
    Result := TextValue(Text, vkName);
    Result.Error := Error;
  end;
end;

function Calculate(const AExpression: string; const AOperand: TOperandValue; out AValue, ATypeName, AError: string): TCalculated;
begin
  AValue := '';
  ATypeName := '';
  AError := '';
  Result := calcFailed;
  var Calculator := TCalculator.Create;
  try
    Calculator.Source := AExpression;
    Calculator.Position := 1;
    Calculator.Operand := AOperand;
    try
      Calculator.Next;
      var Value := Calculator.Relation(False);
      if (Calculator.Token <> '') or Calculator.TokenIsText then
        raise EExpression.Create('unexpected ' + Calculator.Token);
      if not Calculator.Worked then
        Exit(calcOperand);
      NeedKnown(Value);
      case Value.Kind of
        vkInteger:
          begin
            AValue := IntToStr(Value.Whole);
            ATypeName := 'Int64';
          end;
        vkReal:
          begin
            AValue := FloatToStr(Value.Real, TFormatSettings.Invariant);
            ATypeName := 'Double';
          end;
        vkBoolean:
          begin
            AValue := if Value.Whole <> 0 then 'True' else 'False';
            ATypeName := 'Boolean';
          end;
        vkText:
          begin
            AValue := '''' + Value.Text.Replace('''', '''''') + '''';
            ATypeName := 'string';
          end;
      else
        AValue := Value.Text;
      end;
      Result := calcDone;
    except
      on Problem: EExpression do
        AError := Problem.Message;
    end;
  finally
    Calculator.Free;
  end;
end;

end.
