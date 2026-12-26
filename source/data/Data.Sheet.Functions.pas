unit Data.Sheet.Functions;

{ The functions a formula may call. }

interface

{$REGION 'uses'}
uses
  Data.Sheet.Calc;
{$ENDREGION}

{ nil when there is none; AName in capitals }
function FindSheetFunction(const AName: string): PSheetFunctionInfo;
{ in their order }
function SheetFunctionNames: TArray<string>;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.StrUtils,
  System.Math,
  System.DateUtils,
  System.Generics.Collections,
  System.Generics.Defaults,
  Data.Sheet.Types,
  Data.Sheet.Formulas,
  Data.Sheet.Formats,
  Data.Sheet.Filters;
{$ENDREGION}

{ ---- numbers ---- }

{ to that many decimals as one does on paper: 1.005 is 1.01 }
function Rounded(AValue: Double; ADigits: Int64; AMode: Integer): Double;
begin
  if (ADigits > 15) or (AValue = 0) then
    Exit(AValue);
  if ADigits < -308 then
    Exit(0);
  var Scale := Power(10, Abs(ADigits));
  var Whole := if ADigits >= 0 then Abs(AValue) * Scale else Abs(AValue) / Scale;
  if Whole > 1E15 then
    Exit(AValue);
  case AMode of
    1: Whole := Ceil64(Whole * (1 - 9E-16));
    2: Whole := Int(Whole * (1 + 9E-16));
  else
    Whole := Int(Whole * (1 + 9E-16) + 0.5);
  end;
  Result := Sign(AValue) * (if ADigits >= 0 then Whole / Scale else Whole * Scale);
end;

function SumOf(const AItems: TArray<Double>): Double;
begin
  { one after the other, as Excel does: a sum that carries along what is lost would differ from it in the last digits }
  Result := 0;
  for var Item in AItems do
    Result := Added(Result, Item);
end;

function MeanOf(const AItems: TArray<Double>): Double;
begin
  Result := if Length(AItems) = 0 then 0 else SumOf(AItems) / Length(AItems);
end;

{ the squares of what lies between each and the mean }
function SpreadOf(const AItems: TArray<Double>): Double;
begin
  var Mean := MeanOf(AItems);
  Result := 0;
  for var Item in AItems do
    Result := Result + Sqr(Item - Mean);
end;

{ the sum and the number of all numbers; False when there is an error among them }
function AddUp(var C: TSheetCall; out ASum: Double; out ACount: Int64): Boolean;
begin
  ASum := 0;
  ACount := 0;
  for var I := 0 to C.Count - 1 do
    if not C.Calculator.AddRange(C.Args[I], ASum, ACount) then
    begin
      var Items := C.Numbers(I, I);
      if C.Error <> '' then
        Exit(False);
      for var Item in Items do
        ASum := Added(ASum, Item);
      Inc(ACount, Length(Items));
    end;
  Result := True;
end;

procedure DoSum(var C: TSheetCall);
begin
  var Sum: Double;
  var Count: Int64;
  if AddUp(C, Sum, Count) then
    C.Give(Sum);
end;

procedure DoProduct(var C: TSheetCall);
begin
  var Items := C.Numbers;
  var Product := if Length(Items) = 0 then 0.0 else 1.0;
  for var Item in Items do
    Product := Product * Item;
  C.Give(Product);
end;

{ the statistics of a list: 0 AVERAGE, 1 MAX, 2 MIN, 3 MEDIAN, 4 STDEV, 5 STDEVP, 6 VAR, 7 VARP, 8 SUMSQ, 9 GEOMEAN,
  10 HARMEAN, 11 DEVSQ, 12 AVEDEV, 13 MODE, 14 PRODUCT, 15 SUM }
procedure Describe(var C: TSheetCall; AItems: TArray<Double>; AKind: Integer);
begin
  var Count := Length(AItems);
  if (Count = 0) and (AKind in [0, 3..7, 9, 10, 12, 13]) then
  begin
    C.Fail(if AKind in [3, 9, 10, 12] then ErrorNumber else (if AKind = 13 then ErrorMissing else ErrorDiv));
    Exit;
  end;
  if (Count = 1) and (AKind in [4, 6]) then
  begin
    C.Fail(ErrorDiv);
    Exit;
  end;
  case AKind of
    0: C.Give(MeanOf(AItems));
    1, 2:
      begin
        var Best := if Count = 0 then 0.0 else AItems[0];
        for var Item in AItems do
          Best := if AKind = 1 then Max(Best, Item) else Min(Best, Item);
        C.Give(Best);
      end;
    3:
      begin
        TArray.Sort<Double>(AItems);
        C.Give(if Odd(Count) then AItems[Count div 2] else (AItems[Count div 2 - 1] + AItems[Count div 2]) / 2);
      end;
    4: C.Give(Sqrt(SpreadOf(AItems) / (Count - 1)));
    5: C.Give(Sqrt(SpreadOf(AItems) / Count));
    6: C.Give(SpreadOf(AItems) / (Count - 1));
    7: C.Give(SpreadOf(AItems) / Count);
    8, 9, 10, 12:
      begin
        var Sum := 0.0;
        var Mean := if AKind = 12 then MeanOf(AItems) else 0.0;
        for var Item in AItems do
        begin
          if (AKind in [9, 10]) and (Item <= 0) then
          begin
            C.Fail(ErrorNumber);
            Exit;
          end;
          case AKind of
            8: Sum := Sum + Sqr(Item);
            9: Sum := Sum + Ln(Item);
            10: Sum := Sum + 1 / Item;
          else
            Sum := Sum + Abs(Item - Mean);
          end;
        end;
        case AKind of
          8: C.Give(Sum);
          9: C.Give(Exp(Sum / Count));
          10: C.Give(Count / Sum);
        else
          C.Give(Sum / Count);
        end;
      end;
    11: C.Give(SpreadOf(AItems));
    13:
      begin
        var Counts := autofree TDictionary<Double, Integer>.Create;
        var Most := 1;
        for var Item in AItems do
        begin
          var Seen: Integer;
          if not Counts.TryGetValue(Item, Seen) then
            Seen := 0;
          Counts.AddOrSetValue(Item, Seen + 1);
          Most := Max(Most, Seen + 1);
        end;
        if Most > 1 then
          for var Item in AItems do
            if Counts[Item] = Most then
            begin
              C.Give(Item);
              Exit;
            end;
        C.Fail(ErrorMissing);
      end;
    14:
      begin
        var Product := if Count = 0 then 0.0 else 1.0;
        for var Item in AItems do
          Product := Product * Item;
        C.Give(Product);
      end;
    15: C.Give(SumOf(AItems));
  end;
end;

procedure DoDescribe(var C: TSheetCall);
begin
  if C.Mode in [1, 2] then
  begin
    var Best: Double := 0;
    var Found := Int64(0);
    for var I := 0 to C.Count - 1 do
      if not C.Calculator.BestOfRange(C.Args[I], C.Mode = 2, Best, Found) then
      begin
        var Items := C.Numbers(I, I);
        if C.Error <> '' then
          Exit;
        for var Item in Items do
        begin
          if (Found = 0) or (if C.Mode = 2 then Item < Best else Item > Best) then
            Best := Item;
          Inc(Found);
        end;
      end;
    C.Give(Best);
    Exit;
  end;
  if C.Mode <> 0 then
  begin
    Describe(C, C.Numbers, C.Mode);
    Exit;
  end;
  var Sum: Double;
  var Count: Int64;
  if not AddUp(C, Sum, Count) then
    Exit;
  if Count = 0 then
    C.Fail(ErrorDiv)
  else
    C.Give(Sum / Count);
end;

{ AVERAGEA, MAXA, MINA: a text is 0, a boolean 1 or 0 }
procedure DoDescribeAll(var C: TSheetCall);
begin
  var Items: TArray<Double> := nil;
  for var I := 0 to C.Count - 1 do
    for var J := 0 to C.Args[I].FilledRows - 1 do
      for var K := 0 to C.Args[I].FilledCols - 1 do
      begin
        var Item := C.Args[I].At(J, K);
        if Item^.IsError then
          C.Fail(Item^.Text)
        else if not Item^.IsEmpty then
          Items := Items + [Item^.Number];
      end;
  Describe(C, Items, C.Mode);
end;

{ 0 COUNT, 1 COUNTA, 2 COUNTBLANK }
procedure DoCount(var C: TSheetCall);
begin
  var Count := Int64(0);
  for var I := 0 to C.Count - 1 do
  begin
    if C.Args[I].Kind = okMissing then
    begin
      Inc(Count);
      Continue;
    end;
    var Sum: Double := 0;
    if (C.Mode = 0) and C.Calculator.AddRange(C.Args[I], Sum, Count) then
      Continue;
    for var J := 0 to C.Args[I].FilledRows - 1 do
      for var K := 0 to C.Args[I].FilledCols - 1 do
      begin
        var Item := C.Args[I].At(J, K);
        case C.Mode of
          0:
            if Item^.IsNumber then
              Inc(Count)
            else if C.Args[I].Kind = okValue then
            begin
              var Number: Double;
              if not Item^.IsEmpty and (ToNumber(Item^, Number) = '') then
                Inc(Count);
            end;
          1:
            if not Item^.IsEmpty then
              Inc(Count);
        else
          if not Item^.IsEmpty and not ((Item^.Kind = svText) and (Item^.Text = '')) then
            Inc(Count);
        end;
      end;
    if C.Mode = 2 then
      Count := Int64(C.Args[I].RowCount) * C.Args[I].ColCount - Count;
  end;
  C.Give(Double(Count));
end;

procedure DoSubtotal(var C: TSheetCall);
const
  { AVERAGE, COUNT, COUNTA, MAX, MIN, PRODUCT, STDEV, STDEVP, SUM, VAR, VARP }
  Kinds: array[1..11] of Integer = (0, -1, -2, 1, 2, 14, 4, 5, 15, 6, 7);
begin
  var Which := C.Int(0);
  var IsAggregate := C.Mode = 1;
  var First := if IsAggregate then 2 else 1;
  var SkipsErrors := False;
  var SkipsHidden := False;
  if IsAggregate then
  begin
    var Option := C.Int(1);
    SkipsErrors := Option in [2, 3, 6, 7];
    SkipsHidden := Option in [1, 3, 5, 7];
  end
  else if Which > 100 then
  begin
    SkipsHidden := True;
    Dec(Which, 100);
  end;
  var Items: TArray<Double> := nil;
  var Found := 0;
  var Filled := 0;
  for var I := First to C.Count - 1 do
  begin
    if IsAggregate and (Which >= 14) and (I > 2) then
      Break;
    if C.Args[I].Kind = okMissing then
      Continue;
    var IsArea := C.Args[I].Kind = okArea;
    { while a filter lets only some rows through, SUBTOTAL leaves out all hidden ones of the sheet }
    var IsSeenOnly := SkipsHidden or (IsArea and not IsAggregate and C.Args[I].Cells.IsFiltered);
    for var J := 0 to C.Args[I].FilledRows - 1 do
    begin
      if IsArea and IsSeenOnly and C.Args[I].Cells.IsHiddenRow(C.Args[I].Area.Top + J) then
        Continue;
      for var K := 0 to C.Args[I].FilledCols - 1 do
      begin
        { it does not read the others of its kind, nor itself }
        if IsArea and C.Args[I].Cells.IsSubtotal(C.Args[I].Area.Top + J, C.Args[I].Area.Left + K) then
          Continue;
        var Item := C.Args[I].At(J, K);
        if Item^.IsEmpty then
          Continue;
        if Item^.IsError then
        begin
          if not SkipsErrors and (Which <> 2) and (Which <> 3) then
            C.Fail(Item^.Text);
          if not SkipsErrors then
            Inc(Filled);
          Continue;
        end;
        Inc(Filled);
        if Item^.IsNumber then
        begin
          if Found = Length(Items) then
            SetLength(Items, Found * 2 + 16);
          Items[Found] := Item^.Number;
          Inc(Found);
        end;
      end;
    end;
  end;
  SetLength(Items, Found);
  if (Which >= 1) and (Which <= 11) then
    case Kinds[Which] of
      -1: C.Give(Double(Found));
      -2: C.Give(Double(Filled));
    else
      Describe(C, Items, Kinds[Which]);
    end
  else if IsAggregate and (Which = 12) then
    Describe(C, Items, 3)
  else if IsAggregate and (Which in [14, 15]) then
  begin
    var Place := C.Int(3);
    TArray.Sort<Double>(Items);
    if (Place < 1) or (Place > Found) then
      C.Fail(ErrorNumber)
    else
      C.Give(if Which = 14 then Items[Found - Place] else Items[Place - 1]);
  end
  else
    C.Fail(ErrorValue);
end;

procedure DoSumProduct(var C: TSheetCall);
begin
  var Rows := 1;
  var Cols := 1;
  for var I := 0 to C.Count - 1 do
  begin
    if (C.Args[I].RowCount <> C.Args[0].RowCount) or (C.Args[I].ColCount <> C.Args[0].ColCount) then
      C.Fail(ErrorValue);
    Rows := if I = 0 then C.Args[I].FilledRows else Min(Rows, C.Args[I].FilledRows);
    Cols := if I = 0 then C.Args[I].FilledCols else Min(Cols, C.Args[I].FilledCols);
  end;
  var Sum := 0.0;
  for var J := 0 to Rows - 1 do
    for var K := 0 to Cols - 1 do
    begin
      var Product := 1.0;
      for var I := 0 to C.Count - 1 do
      begin
        var Item := C.Args[I].At(J, K);
        if Item^.IsError then
          C.Fail(Item^.Text);
        Product := Product * (if Item^.IsNumber then Item^.Number else 0);
      end;
      Sum := Added(Sum, Product);
    end;
  C.Give(Sum);
end;

{ of one number: 0 ABS, 1 SIGN, 2 INT, 3 SQRT, 4 EXP, 5 LN, 6 LOG10, 7 SIN, 8 COS, 9 TAN, 10 ASIN, 11 ACOS, 12 ATAN,
  13 SINH, 14 COSH, 15 TANH, 16 DEGREES, 17 RADIANS, 18 FACT, 19 EVEN, 20 ODD, 21 SQRTPI }
procedure DoMath(var C: TSheetCall);
begin
  var X := C.Num(0);
  if C.Error <> '' then
    Exit;
  case C.Mode of
    0: C.Give(Abs(X));
    1: C.Give(Double(Sign(X)));
    2: C.Give(Double(Floor64(X + Abs(X) * 4E-16)));
    3, 21:
      if X < 0 then
        C.Fail(ErrorNumber)
      else
        C.Give(Sqrt(if C.Mode = 3 then X else X * Pi));
    4: C.Give(Exp(X));
    5, 6:
      if X <= 0 then
        C.Fail(ErrorNumber)
      else
        C.Give(if C.Mode = 5 then Ln(X) else Log10(X));
    7: C.Give(Sin(X));
    8: C.Give(Cos(X));
    9: C.Give(Tan(X));
    10, 11:
      if Abs(X) > 1 then
        C.Fail(ErrorNumber)
      else
        C.Give(if C.Mode = 10 then ArcSin(X) else ArcCos(X));
    12: C.Give(ArcTan(X));
    13: C.Give(Sinh(X));
    14: C.Give(Cosh(X));
    15: C.Give(Tanh(X));
    16: C.Give(X * 180 / Pi);
    17: C.Give(X * Pi / 180);
    18:
      if (X < 0) or (X >= 171) then
        C.Fail(ErrorNumber)
      else
      begin
        var Product := 1.0;
        for var I := 2 to Trunc(X) do
          Product := Product * I;
        C.Give(Product);
      end;
    19, 20:
      begin
        var Whole := Ceil64(Abs(X) - 1E-12);
        if Odd(Whole) <> (C.Mode = 20) then
          Inc(Whole);
        C.Give(Double(Whole) * (if X < 0 then -1 else 1));
      end;
  end;
end;

procedure DoRound(var C: TSheetCall);
begin
  var X := C.Num(0);
  var Digits := C.Int(1, 0);
  if C.Error = '' then
    C.Give(Rounded(X, Digits, C.Mode));
end;

{ 0 MROUND, 1 CEILING, 2 FLOOR }
procedure DoRoundTo(var C: TSheetCall);
begin
  var X := C.Num(0);
  var Step := C.Num(1, 1);
  if (C.Error <> '') or (Step = 0) or (X = 0) then
  begin
    if (Step = 0) and (C.Mode = 2) and (X <> 0) then
      C.Fail(ErrorDiv);
    C.Give(0);
    Exit;
  end;
  if (X > 0) and (Step < 0) or ((C.Mode = 0) and (X < 0) and (Step > 0)) then
  begin
    C.Fail(ErrorNumber);
    Exit;
  end;
  var Times := X / Step;
  case C.Mode of
    0: Times := Rounded(Times, 0, 0);
    1: Times := Ceil64(Times - Abs(Times) * 9E-16);
  else
    Times := Floor64(Times + Abs(Times) * 9E-16);
  end;
  C.Give(Rounded(Times * Step, 12, 0));
end;

{ what is left of AValue, exactly: 5.5 has 1.1 (a little more than that) four times in it }
function ExactRest(AValue, ABy: Double): Double;
begin
  Result := Abs(AValue);
  ABy := Abs(ABy);
  while Result >= ABy do
  begin
    var Part := ABy;
    while Part * 2 <= Result do
      Part := Part * 2;
    Result := Result - Part;
  end;
  if AValue < 0 then
    Result := -Result;
end;

procedure DoMod(var C: TSheetCall);
begin
  var X := C.Num(0);
  var By := C.Num(1);
  if By = 0 then
    C.Fail(ErrorDiv);
  if C.Error <> '' then
    Exit;
  if C.Mode = 1 then
    C.Give(Int(X / By))
  else
  begin
    { the sign is that of the divisor }
    if Abs(X / By) >= 1125900000000 then
    begin
      C.Fail(ErrorNumber);
      Exit;
    end;
    var Rest := ExactRest(X, By);
    if (Rest <> 0) and ((Rest < 0) <> (By < 0)) then
      Rest := Rest + By;
    C.Give(Rest);
  end;
end;

procedure DoPower(var C: TSheetCall);
begin
  var X := C.Num(0);
  var By := C.Num(1);
  if (X = 0) and (By < 0) then
    C.Fail(ErrorDiv)
  else if ((X = 0) and (By = 0)) or ((X < 0) and (Frac(By) <> 0)) then
    C.Fail(ErrorNumber)
  else
    C.Give(Power(X, By));
end;

procedure DoLog(var C: TSheetCall);
begin
  var X := C.Num(0);
  var Base := C.Num(1, 10);
  if (X <= 0) or (Base <= 0) then
    C.Fail(ErrorNumber)
  else if Base = 1 then
    C.Fail(ErrorDiv)
  else
    C.Give(Rounded(Ln(X) / Ln(Base), 14, 0));
end;

procedure DoAtan2(var C: TSheetCall);
begin
  var X := C.Num(0);
  var Y := C.Num(1);
  if (X = 0) and (Y = 0) then
    C.Fail(ErrorDiv)
  else
    C.Give(ArcTan2(Y, X));
end;

procedure DoPi(var C: TSheetCall);
begin
  C.Give(Pi);
end;

procedure DoRandom(var C: TSheetCall);
begin
  if C.Mode = 0 then
    C.Give(Random)
  else
  begin
    var Low := C.Int(0);
    var High := C.Int(1);
    if High < Low then
      C.Fail(ErrorNumber)
    else
      C.Give(Double(Low + Trunc(Random * (High - Low + 1))));
  end;
end;

{ 0 COMBIN, 1 PERMUT }
procedure DoChoices(var C: TSheetCall);
begin
  var All := C.Int(0);
  var Some := C.Int(1);
  if (All < 0) or (Some < 0) or (Some > All) then
  begin
    C.Fail(ErrorNumber);
    Exit;
  end;
  if C.Mode = 0 then
    Some := Min(Some, All - Some);
  var Product := 1.0;
  for var I := 1 to Some do
  begin
    Product := Product * (All - Some + I);
    if C.Mode = 0 then
      Product := Product / I;
    if Product > 1E300 then
      C.Fail(ErrorNumber);
    if C.Error <> '' then
      Exit;
  end;
  C.Give(Rounded(Product, 0, 0));
end;

{ 0 GCD, 1 LCM }
procedure DoCommon(var C: TSheetCall);
begin
  var Common := Int64(0);
  for var Item in C.Numbers do
  begin
    if (Item < 0) or (Item > 9E15) then
    begin
      C.Fail(ErrorNumber);
      Exit;
    end;
    var Left := Common;
    var Right := Int64(Trunc(Item));
    while Right <> 0 do
    begin
      var Rest := Left mod Right;
      Left := Right;
      Right := Rest;
    end;
    if C.Mode = 0 then
      Common := Left
    else if Common = 0 then
      Common := Trunc(Item)
    else if Left <> 0 then
      Common := Common div Left * Trunc(Item);
  end;
  C.Give(Double(Common));
end;

{ DEC2BIN, DEC2OCT, DEC2HEX and back: the mode is the base, below zero for back }
procedure DoBase(var C: TSheetCall);
const
  Signs = '0123456789ABCDEF';
begin
  var Base := Abs(C.Mode);
  if C.Mode > 0 then
  begin
    var Number := C.Int(0);
    var Text := '';
    if Number < 0 then
      Number := Number + Round(Power(Base, 10));
    if (Number < 0) or (Number >= Power(Base, 10)) or ((Base = 2) and (C.Int(0) > 511)) then
      C.Fail(ErrorNumber);
    if C.Error <> '' then
      Exit;
    repeat
      Text := Signs[Number mod Base + 1] + Text;
      Number := Number div Base;
    until Number = 0;
    C.Give(Text.PadLeft(C.Int(1, 0), '0'));
  end
  else
  begin
    var Number := Int64(0);
    var Text := UpperCase(C.Str(0));
    for var Letter in Text do
    begin
      var Digit := Pos(Letter, Signs) - 1;
      if (Digit < 0) or (Digit >= Base) or (Length(Text) > 10) then
      begin
        C.Fail(ErrorNumber);
        Exit;
      end;
      Number := Number * Base + Digit;
    end;
    if Number >= Power(Base, 10) / 2 then
      Number := Number - Round(Power(Base, 10));
    C.Give(Double(Number));
  end;
end;

procedure DoMatrixProduct(var C: TSheetCall);
begin
  var Inner := C.Args[0].ColCount;
  if Inner <> C.Args[1].RowCount then
  begin
    C.Fail(ErrorValue);
    Exit;
  end;
  var Rows := C.Args[0].RowCount;
  var Cols := C.Args[1].ColCount;
  if Int64(Rows) * Cols > 1000000 then
  begin
    C.Fail(ErrorValue);
    Exit;
  end;
  C.Output := TOperand.OfArray(Rows, Cols);
  for var I := 0 to Rows - 1 do
    for var J := 0 to Cols - 1 do
    begin
      var Sum := 0.0;
      for var K := 0 to Inner - 1 do
      begin
        var Left := C.Args[0].At(I, K);
        var Right := C.Args[1].At(K, J);
        if not Left^.IsNumber or not Right^.IsNumber then
        begin
          C.Fail(ErrorValue);
          Exit;
        end;
        Sum := Sum + Left^.Number * Right^.Number;
      end;
      C.Output.Items[I * Cols + J] := TSheetValue.OfNumber(Sum);
    end;
end;

procedure DoTranspose(var C: TSheetCall);
begin
  var Rows := C.Args[0].FilledRows;
  var Cols := C.Args[0].FilledCols;
  C.Output := TOperand.OfArray(Cols, Rows);
  for var I := 0 to Rows - 1 do
    for var J := 0 to Cols - 1 do
      C.Output.Items[J * Rows + I] := C.Args[0].At(I, J)^;
end;

{ ---- by a condition ---- }

type
  { '>=10', '<>', '서울*', 10 }
  TCriterion = record
    Sign: string;
    Value: TSheetValue;
    HasPattern: Boolean;
    procedure Read(const AFrom: TSheetValue);
    function Fits(AItem: PSheetValue): Boolean;
  end;

procedure TCriterion.Read(const AFrom: TSheetValue);
begin
  Sign := '=';
  Value := AFrom;
  HasPattern := False;
  if AFrom.IsEmpty then
    Value := TSheetValue.OfNumber(0);
  if AFrom.Kind <> svText then
    Exit;
  var Text := AFrom.Text;
  for var Candidate in ['<>', '>=', '<=', '>', '<', '='] do
    if Text.StartsWith(Candidate) then
    begin
      Sign := Candidate;
      Text := Copy(Text, Length(Candidate) + 1, MaxInt);
      Break;
    end;
  var Shown: string;
  Value := if Text = '' then TSheetValue.OfText('') else ReadTyped(Text, Shown);
  if (Text <> '') and (Text[1] = '''') then
    Value := TSheetValue.OfText(Text);
  if Value.Kind = svText then
  begin
    HasPattern := (Sign[1] in ['=', '<']) and (Sign <> '<') and (Sign <> '<=') and HasPatternSigns(Value.Text);
    if HasPattern then
      Value.Text := AnsiUpperCase(Value.Text);
  end;
end;

function TCriterion.Fits(AItem: PSheetValue): Boolean;
begin
  if (Sign = '=') or (Sign = '<>') then
  begin
    if HasPattern then
      Result := (AItem^.Kind = svText) and FitsPattern(AnsiUpperCase(AItem^.Text), Value.Text)
    else if (Value.Kind = svText) and (Value.Text = '') then
      Result := AItem^.IsEmpty or ((AItem^.Kind = svText) and (AItem^.Text = '') and (Sign = '='))
    else if AItem^.IsEmpty then
      Result := False
    else if Value.IsNumber and (AItem^.Kind = svText) then
    begin
      var Number: Double;
      Result := TryPlainNumber(AItem^.Text, Number) and (CompareNumbers(Number, Value.Number) = 0);
    end
    else
      Result := (AItem^.Kind = Value.Kind) and (CompareValues(AItem^, Value) = 0);
    if Sign = '<>' then
      Result := not Result;
    Exit;
  end;
  if AItem^.Kind <> Value.Kind then
    Exit(False);
  var Order := CompareValues(AItem^, Value);
  case Sign of
    '<': Result := Order < 0;
    '<=': Result := Order <= 0;
    '>': Result := Order > 0;
  else
    Result := Order >= 0;
  end;
end;

{ 0 SUM, 1 COUNT, 2 AVERAGE, 3 MAX, 4 MIN of the cells that all the conditions let through }
procedure DoWhere(var C: TSheetCall);
begin
  { SUMIF(range, condition, sums), SUMIFS(sums, range, condition, ...) }
  var IsPlural := C.Mode >= 10;
  var Kind := C.Mode mod 10;
  var Conditions: TArray<Integer> := nil;
  var Sums := -1;
  if IsPlural then
  begin
    var I := if Kind = 1 then 0 else 1;
    Sums := if Kind = 1 then -1 else 0;
    if Odd(C.Count - I) then
      C.Fail(ErrorValue);
    while I + 1 < C.Count do
    begin
      Conditions := Conditions + [I];
      Inc(I, 2);
    end;
  end
  else
  begin
    Conditions := [0];
    if Kind <> 1 then
      Sums := if C.Has(2) then 2 else 0;
  end;
  if C.Error <> '' then
    Exit;

  var Criteria: TArray<TCriterion>;
  SetLength(Criteria, Length(Conditions));
  var Rows := C.Args[Conditions[0]].RowCount;
  var Cols := C.Args[Conditions[0]].ColCount;
  var FilledRows := 0;
  var FilledCols := 0;
  for var I := 0 to High(Conditions) do
  begin
    Criteria[I].Read(C.Value(Conditions[I] + 1));
    if (C.Args[Conditions[I]].RowCount <> Rows) or (C.Args[Conditions[I]].ColCount <> Cols) then
      C.Fail(ErrorValue);
    FilledRows := Max(FilledRows, C.Args[Conditions[I]].FilledRows);
    FilledCols := Max(FilledCols, C.Args[Conditions[I]].FilledCols);
  end;
  if Sums >= 0 then
  begin
    if IsPlural and ((C.Args[Sums].RowCount <> Rows) or (C.Args[Sums].ColCount <> Cols)) then
      C.Fail(ErrorValue);
    { the first cell of the sums counts, and the range gives the size }
    if C.Args[Sums].Kind = okArea then
    begin
      var Area := C.Args[Sums].Area;
      C.Args[Sums].Area := TSheetArea.Make(Area.Top, Area.Left, Min(SheetRowLimit - 1, Area.Top + Rows - 1),
        Min(SheetColLimit - 1, Area.Left + Cols - 1));
    end;
    FilledRows := Max(FilledRows, C.Args[Sums].FilledRows);
    FilledCols := Max(FilledCols, C.Args[Sums].FilledCols);
  end;
  if C.Error <> '' then
    Exit;

  { a condition for one value knows its rows: the one with the fewest, when there are several }
  var Index: TValueIndex := nil;
  var Group := -1;
  var IsNumber := False;
  if Cols = 1 then
    for var I := 0 to High(Conditions) do
    begin
      if (Criteria[I].Sign <> '=') or Criteria[I].HasPattern then
        Continue;
      var OtherIndex: TValueIndex;
      var OtherGroup: Integer;
      if not C.Calculator.FindEqual(C.Args[Conditions[I]], Criteria[I].Value, OtherIndex, OtherGroup) then
        Continue;
      if (Index <> nil) and (Index.SizeOf(Group) <= OtherIndex.SizeOf(OtherGroup)) then
        Continue;
      Index := OtherIndex;
      Group := OtherGroup;
      IsNumber := Criteria[I].Value.IsNumber;
    end;
  if (Index <> nil) and (Length(Conditions) = 1) and (Kind <= 2) and ((Sums < 0) or (C.Args[Sums].Kind = okArea)) then
  begin
    var Total: TGroupSum;
    if C.Calculator.TotalOf(Index, Group, FilledRows, IsNumber, if Sums < 0 then TOperand.Missing else C.Args[Sums], Total) then
    begin
      case Kind of
        0: C.Give(Total.Sum);
        1: C.Give(Double(Total.Rows));
      else
        if Total.Numbers = 0 then
          C.Fail(ErrorDiv)
        else
          C.Give(Total.Sum / Total.Numbers);
      end;
      Exit;
    end;
  end;

  { empty cells beyond the end count when nothing is asked for }
  var Count := Int64(0);
  var Items: TArray<Double> := nil;
  var Found := 0;
  var J := if Index = nil then 0 else Index.FirstOf(Group);
  while (J >= 0) and (J < FilledRows) do
  begin
    for var K := 0 to FilledCols - 1 do
    begin
      var IsIn := True;
      for var I := 0 to High(Conditions) do
        if not Criteria[I].Fits(C.Args[Conditions[I]].At(J, K)) then
        begin
          IsIn := False;
          Break;
        end;
      if not IsIn then
        Continue;
      Inc(Count);
      if Sums < 0 then
        Continue;
      var Item := C.Args[Sums].At(J, K);
      if Item^.IsError then
        C.Fail(Item^.Text)
      else if Item^.IsNumber then
      begin
        if Found = Length(Items) then
          SetLength(Items, Found * 2 + 16);
        Items[Found] := Item^.Number;
        Inc(Found);
      end;
    end;
    J := if Index = nil then J + 1 else Index.NextOf(J, IsNumber);
  end;
  SetLength(Items, Found);
  case Kind of
    0: C.Give(SumOf(Items));
    1:
      begin
        var Nothing := TSheetValue.Empty;
        var IsIn := True;
        for var I := 0 to High(Conditions) do
          IsIn := IsIn and Criteria[I].Fits(@Nothing);
        if IsIn then
          Count := Count + Int64(Rows) * Cols - Int64(FilledRows) * FilledCols;
        C.Give(Double(Count));
      end;
    2: Describe(C, Items, 0);
    3: Describe(C, Items, 1);
  else
    Describe(C, Items, 2);
  end;
end;

{ ---- places in a list ---- }

{ 0 LARGE, 1 SMALL }
procedure DoPlaced(var C: TSheetCall);
begin
  var Items := C.Numbers(0, 0);
  var Place := C.Int(1);
  if C.Error <> '' then
    Exit;
  if (Place < 1) or (Place > Length(Items)) then
  begin
    C.Fail(ErrorNumber);
    Exit;
  end;
  TArray.Sort<Double>(Items);
  C.Give(if C.Mode = 0 then Items[Length(Items) - Place] else Items[Place - 1]);
end;

{ 0 RANK, 1 RANK.AVG }
procedure DoRank(var C: TSheetCall);
begin
  var X := C.Num(0);
  var IsRising := C.Bool(2, False);
  var Before := 0;
  var Same := 0;
  for var Item in C.Numbers(1, 1) do
    if CompareNumbers(Item, X) = 0 then
      Inc(Same)
    else if (Item < X) = IsRising then
      Inc(Before);
  if Same = 0 then
    C.Fail(ErrorMissing)
  else
    C.Give(Before + 1 + (if C.Mode = 1 then (Same - 1) / 2 else 0.0));
end;

{ 0 PERCENTILE, 1 QUARTILE; 10 and 11 without the ends }
procedure DoPercentile(var C: TSheetCall);
begin
  var Items := C.Numbers(0, 0);
  var Part := C.Num(1);
  if Odd(C.Mode) then
    Part := Int(Part) / 4;
  var Count := Length(Items);
  if (Count = 0) or (Part < 0) or (Part > 1) then
    C.Fail(ErrorNumber);
  if C.Error <> '' then
    Exit;
  TArray.Sort<Double>(Items);
  var Place := if C.Mode < 10 then Part * (Count - 1) else Part * (Count + 1) - 1;
  if (Place < 0) or (Place > Count - 1) then
  begin
    C.Fail(ErrorNumber);
    Exit;
  end;
  var Low := Trunc(Place);
  var High := Min(Low + 1, Count - 1);
  C.Give(Items[Low] + (Items[High] - Items[Low]) * (Place - Low));
end;

{ 0 CORREL, 1 SLOPE, 2 INTERCEPT, 3 RSQ, 4 FORECAST(x, ys, xs) }
procedure DoLine(var C: TSheetCall);
begin
  var First := if C.Mode = 4 then 1 else 0;
  var Ys: TArray<Double> := nil;
  var Xs: TArray<Double> := nil;
  if (C.Args[First].RowCount * C.Args[First].ColCount) <> (C.Args[First + 1].RowCount * C.Args[First + 1].ColCount) then
  begin
    C.Fail(ErrorMissing);
    Exit;
  end;
  for var J := 0 to C.Args[First].FilledRows - 1 do
    for var K := 0 to C.Args[First].FilledCols - 1 do
    begin
      var Y := C.Args[First].At(J, K);
      var X := C.Args[First + 1].At(J, K);
      if Y^.IsNumber and X^.IsNumber then
      begin
        Ys := Ys + [Y^.Number];
        Xs := Xs + [X^.Number];
      end;
    end;
  var XSpread := SpreadOf(Xs);
  var YSpread := SpreadOf(Ys);
  if (XSpread = 0) or ((C.Mode in [0, 3]) and (YSpread = 0)) then
  begin
    C.Fail(ErrorDiv);
    Exit;
  end;
  var XMean := MeanOf(Xs);
  var YMean := MeanOf(Ys);
  var Both := 0.0;
  for var I := 0 to High(Xs) do
    Both := Both + (Xs[I] - XMean) * (Ys[I] - YMean);
  var Slope := Both / XSpread;
  case C.Mode of
    0: C.Give(Both / Sqrt(XSpread * YSpread));
    1: C.Give(Slope);
    2: C.Give(YMean - Slope * XMean);
    3: C.Give(Sqr(Both) / (XSpread * YSpread));
  else
    C.Give(YMean + Slope * (C.Num(0) - XMean));
  end;
end;

{ ---- logic ---- }

{ 0 AND, 1 OR, 2 XOR }
procedure DoLogic(var C: TSheetCall);
begin
  var TrueCount := 0;
  var Count := 0;
  for var I := 0 to C.Count - 1 do
  begin
    if C.Args[I].Kind = okMissing then
      Continue;
    for var J := 0 to C.Args[I].FilledRows - 1 do
      for var K := 0 to C.Args[I].FilledCols - 1 do
      begin
        var Item := C.Args[I].At(J, K);
        if Item^.IsEmpty or ((Item^.Kind = svText) and (C.Args[I].Kind = okArea)) then
          Continue;
        var IsTrue: Boolean;
        var Problem := ToBoolean(Item^, IsTrue);
        if Problem <> '' then
          C.Fail(Problem);
        Inc(Count);
        if IsTrue then
          Inc(TrueCount);
      end;
  end;
  if Count = 0 then
    C.Fail(ErrorValue);
  case C.Mode of
    0: C.Give(TrueCount = Count);
    1: C.Give(TrueCount > 0);
  else
    C.Give(Odd(TrueCount));
  end;
end;

procedure DoNot(var C: TSheetCall);
begin
  C.Give(not C.Bool(0));
end;

procedure DoConstant(var C: TSheetCall);
begin
  case C.Mode of
    0: C.Give(False);
    1: C.Give(True);
  else
    C.Fail(ErrorMissing);
  end;
end;

{ 0 ISBLANK, 1 ISNUMBER, 2 ISTEXT, 3 ISNONTEXT, 4 ISLOGICAL, 5 ISERROR, 6 ISERR, 7 ISNA, 8 ISEVEN, 9 ISODD }
procedure DoIs(var C: TSheetCall);
begin
  var Item := C.Value(0);
  case C.Mode of
    0: C.Give(Item.IsEmpty);
    1: C.Give(Item.IsNumber);
    2: C.Give(Item.Kind = svText);
    3: C.Give(Item.Kind <> svText);
    4: C.Give(Item.Kind = svBoolean);
    5: C.Give(Item.IsError);
    6: C.Give(Item.IsError and (Item.Text <> ErrorMissing));
    7: C.Give(Item.IsError and (Item.Text = ErrorMissing));
  else
    C.Give(Odd(C.Int(0)) = (C.Mode = 9));
  end;
end;

procedure DoIsFormula(var C: TSheetCall);
begin
  if C.Args[0].Kind <> okArea then
    C.Fail(ErrorValue)
  else
    C.Give(C.Args[0].Cells.HasFormula(C.Args[0].Area.Top, C.Args[0].Area.Left));
end;

procedure DoType(var C: TSheetCall);
begin
  var Item := C.Value(0);
  if C.Mode = 1 then
  begin
    var Codes := [ErrorNull, ErrorDiv, ErrorValue, ErrorRef, ErrorName, ErrorNumber, ErrorMissing];
    for var I := 0 to High(Codes) do
      if Item.IsError and (Item.Text = Codes[I]) then
      begin
        C.Give(Double(I + 1));
        Exit;
      end;
    C.Fail(ErrorMissing);
    Exit;
  end;
  if C.Args[0].IsMany then
    C.Give(64)
  else
    case Item.Kind of
      svText: C.Give(2);
      svBoolean: C.Give(4);
      svError: C.Give(16);
    else
      C.Give(1);
    end;
end;

procedure DoN(var C: TSheetCall);
begin
  var Item := C.Value(0);
  if C.Mode = 1 then
    C.Give(if Item.Kind = svText then Item.Text else '')
  else
    C.Give(Item.Number);
end;

{ ---- texts ---- }

procedure DoPart(var C: TSheetCall);
begin
  var Text := C.Str(0);
  case C.Mode of
    0, 1:
      begin
        var Count := C.Int(1, 1);
        if Count < 0 then
          C.Fail(ErrorValue)
        else
          C.Give(if C.Mode = 0 then Copy(Text, 1, Min(Count, Length(Text)))
            else Copy(Text, Max(1, Length(Text) - Count + 1), MaxInt));
      end;
  else
    var Start := C.Int(1);
    var Count := C.Int(2);
    if (Start < 1) or (Count < 0) then
      C.Fail(ErrorValue)
    else
      C.Give(Copy(Text, Min(Start, Length(Text) + 1), Min(Count, Length(Text))));
  end;
end;

function TrimmedText(const AText: string): string;
begin
  Result := '';
  for var Letter in AText do
    if (Letter <> ' ') or ((Result <> '') and (Result[Length(Result)] <> ' ')) then
      Result := Result + Letter;
  Result := TrimRight(Result);
end;

{ 0 LEN, 1 LENB, 2 UPPER, 3 LOWER, 4 PROPER, 5 TRIM, 6 CLEAN, 7 VALUE, 8 CODE, 9 CHAR, 10 HYPERLINK }
procedure DoText(var C: TSheetCall);
begin
  if C.Mode = 9 then
  begin
    var Code := C.Int(0);
    if (Code < 1) or (Code > 65535) then
      C.Fail(ErrorValue)
    else
      C.Give(string(Char(Code)));
    Exit;
  end;
  var Text := C.Str(0);
  case C.Mode of
    0: C.Give(Double(Length(Text)));
    1:
      begin
        { a Korean letter is two }
        var Count := 0;
        for var Letter in Text do
          Inc(Count, if Letter < #$80 then 1 else 2);
        C.Give(Double(Count));
      end;
    2: C.Give(AnsiUpperCase(Text));
    3: C.Give(AnsiLowerCase(Text));
    4:
      begin
        var Proper := AnsiLowerCase(Text);
        var IsStart := True;
        for var I := 1 to Length(Proper) do
        begin
          if IsStart then
            Proper[I] := AnsiUpperCase(Proper[I])[1];
          IsStart := not (CharInSet(Proper[I], ['A'..'Z', 'a'..'z']) or (Proper[I] >= #$80));
        end;
        C.Give(Proper);
      end;
    5: C.Give(TrimmedText(Text));
    6:
      begin
        var Clean := '';
        for var Letter in Text do
          if Letter >= ' ' then
            Clean := Clean + Letter;
        C.Give(Clean);
      end;
    7:
      if Text = '' then
        C.Fail(ErrorValue)
      else
        C.Give(C.Num(0));
    8:
      if Text = '' then
        C.Fail(ErrorValue)
      else
        C.Give(Double(Ord(Text[1])));
  else
    C.Give(if C.Has(1) then C.Value(1) else C.Value(0));
  end;
end;

{ 0 CONCAT, 1 TEXTJOIN(between, without empty ones, ...) }
procedure DoJoin(var C: TSheetCall);
begin
  var Joined := autofree TStringBuilder.Create;
  var Between := if C.Mode = 1 then C.Str(0) else '';
  var SkipsEmpty := (C.Mode = 1) and C.Bool(1);
  var IsFirst := True;
  for var I := (if C.Mode = 1 then 2 else 0) to C.Count - 1 do
  begin
    if C.Args[I].Kind = okMissing then
      Continue;
    for var J := 0 to C.Args[I].FilledRows - 1 do
      for var K := 0 to C.Args[I].FilledCols - 1 do
      begin
        var Item := C.Args[I].At(J, K);
        if Item^.IsError then
          C.Fail(Item^.Text);
        var Text := Item^.AsText;
        if SkipsEmpty and (Text = '') then
          Continue;
        if not IsFirst then
          Joined.Append(Between);
        Joined.Append(Text);
        IsFirst := False;
      end;
  end;
  if Joined.Length > 32767 then
    C.Fail(ErrorValue)
  else
    C.Give(Joined.ToString);
end;

{ 0 FIND, 1 SEARCH }
procedure DoFind(var C: TSheetCall);
begin
  var Wanted := C.Str(0);
  var Text := C.Str(1);
  var Start := C.Int(2, 1);
  if (Start < 1) or (Start > Length(Text) + 1) then
    C.Fail(ErrorValue);
  if C.Error <> '' then
    Exit;
  var Found := 0;
  if C.Mode = 0 then
    Found := if Wanted = '' then Start else Pos(Wanted, Text, Start)
  else
  begin
    Wanted := AnsiUpperCase(Wanted);
    Text := AnsiUpperCase(Text);
    if Wanted = '' then
      Found := Start
    else if not HasPatternSigns(Wanted) then
      Found := Pos(Wanted, Text, Start)
    else
      for var I := Start to Length(Text) do
        if FitsPattern(Copy(Text, I, MaxInt), Wanted + '*') then
        begin
          Found := I;
          Break;
        end;
  end;
  if Found = 0 then
    C.Fail(ErrorValue)
  else
    C.Give(Double(Found));
end;

{ 0 SUBSTITUTE, 1 REPLACE, 2 REPT, 3 EXACT }
procedure DoChange(var C: TSheetCall);
begin
  var Text := C.Str(0);
  case C.Mode of
    0:
      begin
        var Old := C.Str(1);
        var Fresh := C.Str(2);
        if (Old = '') or (C.Error <> '') then
          C.Give(Text)
        else if not C.Has(3) then
          C.Give(StringReplace(Text, Old, Fresh, [rfReplaceAll]))
        else
        begin
          var Which := C.Int(3);
          if Which < 1 then
            C.Fail(ErrorValue);
          var At := Pos(Old, Text);
          while (At > 0) and (Which > 1) do
          begin
            At := Pos(Old, Text, At + Length(Old));
            Dec(Which);
          end;
          C.Give(if At = 0 then Text else Copy(Text, 1, At - 1) + Fresh + Copy(Text, At + Length(Old), MaxInt));
        end;
      end;
    1:
      begin
        var Start := C.Int(1);
        var Count := C.Int(2);
        if (Start < 1) or (Count < 0) then
          C.Fail(ErrorValue)
        else
          C.Give(Copy(Text, 1, Start - 1) + C.Str(3) + Copy(Text, Min(Start + Count, Length(Text) + 1), MaxInt));
      end;
    2:
      begin
        var Count := C.Int(1);
        if (Count < 0) or (Count * Length(Text) > 32767) then
          C.Fail(ErrorValue)
        else
          C.Give(DupeString(Text, Count));
      end;
  else
    C.Give(Text = C.Str(1));
  end;
end;

{ 0 TEXT, 1 FIXED }
procedure DoShow(var C: TSheetCall);
begin
  if C.Mode = 0 then
  begin
    var Item := C.Value(0);
    { a text that reads as a number is shown as one }
    var Number: Double;
    if (Item.Kind = svText) and (ToNumber(Item, Number) = '') then
      Item := TSheetValue.OfNumber(Number)
    else if Item.IsEmpty then
      Item := TSheetValue.OfNumber(0);
    var Text := ShowValue(Item, C.Str(1));
    { no day }
    if Item.IsNumber and Text.StartsWith('####') then
      C.Fail(ErrorValue)
    else
      C.Give(Text);
  end
  else
  begin
    var Places := EnsureRange(C.Int(1, 2), -20, 20);
    var X := Rounded(C.Num(0), Places, 0);
    C.Give(ShowValue(TSheetValue.OfNumber(X), (if C.Bool(2, False) then '0' else '#,##0') +
      (if Places > 0 then '.' + StringOfChar('0', Places) else '')));
  end;
end;

{ 0 $3.00, 1 ₩3 }
procedure DoMoney(var C: TSheetCall);
begin
  var Places := EnsureRange(C.Int(1, if C.Mode = 0 then 2 else 0), -20, 20);
  var X := Rounded(C.Num(0), Places, 0);
  var Digits := '#,##0' + (if Places > 0 then '.' + StringOfChar('0', Places) else '');
  C.Give(ShowValue(TSheetValue.OfNumber(X), if C.Mode = 0 then '$' + Digits + ';($' + Digits + ')' else '₩' + Digits + ';-₩' + Digits));
end;

{ 1 일백이십삼, 2 壹百貳拾參, 3 일이삼 }
procedure DoNumberString(var C: TSheetCall);
const
  Digits: array[0..9] of string = ('영', '일', '이', '삼', '사', '오', '육', '칠', '팔', '구');
  Formal: array[0..9] of string = ('零', '壹', '貳', #$F96B, '四', '五', '六', '七', '八', '九');
  Places: array[0..3] of string = ('', '십', '백', '천');
  FormalPlaces: array[0..3] of string = ('', #$F973, '百', '阡');
  Fours: array[0..4] of string = ('', '만', '억', '조', '경');
  FormalFours: array[0..4] of string = ('', '萬', '億', '兆', '京');
begin
  var Number := C.Int(0);
  var Kind := C.Int(1, 1);
  if (Number < 0) or (Kind < 1) or (Kind > 3) then
    C.Fail(ErrorNumber);
  if C.Error <> '' then
    Exit;
  var Text := IntToStr(Number);
  var Words := '';
  var InFour := False;
  for var I := 1 to Length(Text) do
  begin
    var Digit := Ord(Text[I]) - Ord('0');
    var Place := Length(Text) - I;
    if Kind = 3 then
    begin
      Words := Words + Digits[Digit];
      Continue;
    end;
    if Digit > 0 then
    begin
      Words := Words + (if Kind = 1 then Digits[Digit] + Places[Place mod 4] else Formal[Digit] + FormalPlaces[Place mod 4]);
      InFour := True;
    end;
    if (Place mod 4 = 0) and InFour then
    begin
      Words := Words + (if Kind = 1 then Fours[Place div 4] else FormalFours[Place div 4]);
      InFour := False;
    end;
  end;
  if Words = '' then
    Words := if Kind = 2 then Formal[0] else Digits[0];
  C.Give(Words);
end;

{ ---- dates ---- }

function DayOf(var C: TSheetCall; AIndex: Integer): Int64;
begin
  Result := C.Int(AIndex);
  if (Result < 0) or (Result > 2958465) then
  begin
    C.Fail(ErrorNumber);
    Result := 0;
  end;
end;

procedure DoDate(var C: TSheetCall);
begin
  var Year := C.Int(0);
  var Month := C.Int(1);
  var Day := C.Int(2);
  if Year < 1900 then
    Inc(Year, 1900);
  Month := Month - 1;
  Year := Year + Floor64(Month / 12);
  Month := Month - Floor64(Month / 12) * 12;
  if (Year < 1900) or (Year > 9999) or (Abs(Day) > 3000000) then
    C.Fail(ErrorNumber);
  if C.Error <> '' then
    Exit;
  var Serial := SerialOf(EncodeDate(Year, Month + 1, 1)) + Day - 1;
  if Serial < 0 then
    C.Fail(ErrorNumber)
  else
    C.Give(Double(Serial));
end;

procedure DoTime(var C: TSheetCall);
begin
  var Seconds := C.Int(0) * 3600 + C.Int(1) * 60 + C.Int(2);
  if Seconds < 0 then
    C.Fail(ErrorNumber)
  else
    C.Give(Frac(Seconds / 86400));
end;

{ 0 NOW, 1 TODAY }
procedure DoNow(var C: TSheetCall);
begin
  var Moment := Double(C.Calculator.Host.CurrentTime);
  C.Give(if C.Mode = 0 then Moment else Int(Moment));
end;

{ 0 YEAR, 1 MONTH, 2 DAY, 3 HOUR, 4 MINUTE, 5 SECOND }
procedure DoDatePart(var C: TSheetCall);
begin
  var Moment := C.Num(0);
  if (Moment < 0) or (Moment >= 2958466) then
    C.Fail(ErrorNumber);
  if C.Error <> '' then
    Exit;
  var Year, Month, Day: Word;
  DatePartsOf(Trunc(Moment), Year, Month, Day);
  var Seconds := Round(Frac(Moment) * 86400) mod 86400;
  case C.Mode of
    0: C.Give(Double(Year));
    1: C.Give(Double(Month));
    2: C.Give(Double(Day));
    3: C.Give(Double(Seconds div 3600));
    4: C.Give(Double(Seconds div 60 mod 60));
  else
    C.Give(Double(Seconds mod 60));
  end;
end;

procedure DoWeekday(var C: TSheetCall);
begin
  { 1 Sunday to 7 Saturday }
  var Day := DayOfWeek(DayOf(C, 0));
  var Kind := C.Int(1, 1);
  case Kind of
    1, 17: C.Give(Double(Day));
    2, 11..16: C.Give(Double((Day - 2 - (if Kind = 2 then 0 else Kind - 11) + 14) mod 7 + 1));
    3: C.Give(Double((Day + 5) mod 7));
  else
    C.Fail(ErrorNumber);
  end;
end;

{ 0 WEEKNUM, 1 ISOWEEKNUM }
procedure DoWeekNumber(var C: TSheetCall);
begin
  var Day := DayOf(C, 0);
  var Kind := C.Int(1, 1);
  if C.Error <> '' then
    Exit;
  if (C.Mode = 1) or (Kind = 21) then
    C.Give(Double(WeekOfTheYear(Day)))
  else
  begin
    var First := Trunc(EncodeDate(YearOf(Day), 1, 1));
    var StartsAt := if Kind in [2, 11] then 2 else (if Kind in [12..17] then (Kind - 11) mod 7 + 2 else 1);
    if StartsAt = 8 then
      StartsAt := 1;
    var Lead := (DayOfWeek(First) - StartsAt + 7) mod 7;
    C.Give(Double((Day - First + Lead) div 7 + 1));
  end;
end;

{ 0 EDATE, 1 EOMONTH }
procedure DoMonthStep(var C: TSheetCall);
begin
  var Day := DayOf(C, 0);
  var Months := C.Int(1);
  if (Abs(Months) > 120000) then
    C.Fail(ErrorNumber);
  if C.Error <> '' then
    Exit;
  var Moved := IncMonth(Day, Months);
  if C.Mode = 1 then
    Moved := Int(EndOfTheMonth(Moved));
  if Moved < 0 then
    C.Fail(ErrorNumber)
  else
    C.Give(Double(Moved));
end;

{ 0 DAYS(end, start), 1 DATEDIF, 2 DAYS360, 3 YEARFRAC }
procedure DoBetween(var C: TSheetCall);

  function By30(AFrom, ATo: Int64; AIsEuropean: Boolean): Int64;
  begin
    var Year, Month, Day, LastYear, LastMonth, LastDay: Word;
    DecodeDate(AFrom, Year, Month, Day);
    DecodeDate(ATo, LastYear, LastMonth, LastDay);
    if (Day = 31) or (not AIsEuropean and (Month = 2) and (Day = DaysInAMonth(Year, Month))) then
      Day := 30;
    if (LastDay = 31) and (AIsEuropean or (Day = 30)) then
      LastDay := 30;
    Result := (LastYear - Year) * 360 + (LastMonth - Month) * 30 + LastDay - Day;
  end;

begin
  var First := DayOf(C, 0);
  var Last := DayOf(C, 1);
  if C.Error <> '' then
    Exit;
  case C.Mode of
    0: C.Give(Double(First - Last));
    2: C.Give(Double(By30(First, Last, C.Bool(2, False))));
    3:
      begin
        if First > Last then
        begin
          var Day := First;
          First := Last;
          Last := Day;
        end;
        case C.Int(2, 0) of
          0: C.Give(By30(First, Last, False) / 360);
          1:
            begin
              var Years := YearOf(Last) - YearOf(First) + 1;
              var Days := EncodeDate(YearOf(Last) + 1, 1, 1) - EncodeDate(YearOf(First), 1, 1);
              if (Years = 2) and (IncYear(First, 1) >= Last) then
              begin
                { within a year: is there a 29th of February in it }
                var Leap := False;
                for var Year := YearOf(First) to YearOf(Last) do
                  if IsLeapYear(Year) and (EncodeDate(Year, 2, 29) >= First) and (EncodeDate(Year, 2, 29) <= Last) then
                    Leap := True;
                C.Give((Last - First) / (if Leap then 366 else 365));
              end
              else
                C.Give((Last - First) / (Days / Years));
            end;
          2: C.Give((Last - First) / 360);
          3: C.Give((Last - First) / 365);
          4: C.Give(By30(First, Last, True) / 360);
        else
          C.Fail(ErrorNumber);
        end;
      end;
  else
    if First > Last then
    begin
      C.Fail(ErrorNumber);
      Exit;
    end;
    var Year, Month, Day, LastYear, LastMonth, LastDay: Word;
    DecodeDate(First, Year, Month, Day);
    DecodeDate(Last, LastYear, LastMonth, LastDay);
    var Months := (LastYear - Year) * 12 + LastMonth - Month - (if LastDay < Day then 1 else 0);
    case UpperCase(C.Str(2)) of
      'D': C.Give(Double(Last - First));
      'M': C.Give(Double(Months));
      'Y': C.Give(Double(Months div 12));
      'YM': C.Give(Double(Months mod 12));
      'MD': C.Give(Double(Last - IncMonth(First, Months)));
      'YD': C.Give(Double(Last - IncMonth(First, Months div 12 * 12)));
    else
      C.Fail(ErrorNumber);
    end;
  end;
end;

{ NETWORKDAYS, WORKDAY: the mode 1 is for the ones with their own days off (.INTL) }
type
  TDaysOff = record
    { Monday first }
    Week: array[0..6] of Boolean;
    Others: TArray<Double>;
    procedure Read(var C: TSheetCall; AWeekAt, AOthersAt: Integer);
    function IsOff(ADay: Int64): Boolean;
  end;

procedure TDaysOff.Read(var C: TSheetCall; AWeekAt, AOthersAt: Integer);
begin
  for var I := 0 to 6 do
    Week[I] := I >= 5;
  if (AWeekAt >= 0) and C.Has(AWeekAt) then
  begin
    var Item := C.Value(AWeekAt);
    if (Item.Kind = svText) and (Length(Item.Text) = 7) then
      for var I := 0 to 6 do
        Week[I] := Item.Text[I + 1] = '1'
    else
    begin
      var Kind := C.Int(AWeekAt);
      if (Kind < 1) or (Kind > 17) or (Kind in [8..10]) then
        C.Fail(ErrorNumber)
      else
        for var I := 0 to 6 do
          Week[I] := if Kind <= 7 then (I = (Kind + 4) mod 7) or (I = (Kind + 5) mod 7) else I = (Kind - 5) mod 7;
    end;
  end;
  if C.Has(AOthersAt) then
    Others := C.Numbers(AOthersAt, AOthersAt);
end;

function TDaysOff.IsOff(ADay: Int64): Boolean;
begin
  Result := Week[(DayOfWeek(ADay) + 5) mod 7];
  if not Result then
    for var Day in Others do
      if Trunc(Day) = ADay then
        Exit(True);
end;

{ 0 NETWORKDAYS, 1 its INTL; 2 WORKDAY, 3 its INTL }
procedure DoWorkdays(var C: TSheetCall);
begin
  var Off: TDaysOff;
  Off.Others := nil;
  var HasWeek := Odd(C.Mode);
  Off.Read(C, if HasWeek then 2 else -1, if HasWeek then 3 else 2);
  var Day := DayOf(C, 0);
  var AllOff := True;
  for var I := 0 to 6 do
    AllOff := AllOff and Off.Week[I];
  if AllOff then
    C.Fail(ErrorValue);
  if C.Error <> '' then
    Exit;
  var Count := Int64(0);
  if C.Mode <= 1 then
  begin
    var Last := DayOf(C, 1);
    if C.Error <> '' then
      Exit;
    var Step := if Last >= Day then 1 else -1;
    while True do
    begin
      if not Off.IsOff(Day) then
        Inc(Count, Step);
      if Day = Last then
        Break;
      Inc(Day, Step);
    end;
    C.Give(Double(Count));
  end
  else
  begin
    var Rest := C.Int(1);
    if Abs(Rest) > 3000000 then
      C.Fail(ErrorNumber);
    if C.Error <> '' then
      Exit;
    while Rest <> 0 do
    begin
      Inc(Day, Sign(Rest));
      if not Off.IsOff(Day) then
        Dec(Rest, Sign(Rest));
    end;
    C.Give(Double(Day));
  end;
end;

procedure DoDateValue(var C: TSheetCall);
begin
  var Shown: string;
  var Item := ReadTyped(C.Str(0), Shown);
  if not Item.IsNumber or not IsDateFormat(Shown) then
    C.Fail(ErrorValue)
  else
    C.Give(if C.Mode = 0 then Int(Item.Number) else Frac(Item.Number));
end;

{ ---- looking up ---- }

function Lined(const AOperand: TOperand; AAt: Integer; AIsDown: Boolean): PSheetValue; inline;
begin
  Result := if AIsDown then AOperand.At(AAt, 0) else AOperand.At(0, AAt);
end;

{ the place of a value in the first column (AIsDown) or row; -1 none. AMode: 0 the same, -1 it or the next below,
  1 it or the next above, 2 with a pattern, 3 the last not above it in a rising list, 4 the last not below in a falling }
function PlaceOf(const AWanted: TSheetValue; const AList: TOperand; AIsDown: Boolean; AMode: Integer; AFromEnd: Boolean = False): Integer;
begin
  Result := -1;
  var Count := if AIsDown then AList.FilledRows else AList.FilledCols;
  if AMode in [3, 4] then
  begin
    { items of another kind are passed over }
    var Low := 0;
    var High := Count - 1;
    while Low <= High do
    begin
      var Middle := (Low + High) div 2;
      var At := Middle;
      while (At <= High) and (Lined(AList, At, AIsDown)^.Kind <> AWanted.Kind) do
        Inc(At);
      if At > High then
      begin
        High := Middle - 1;
        Continue;
      end;
      var Order := CompareValues(Lined(AList, At, AIsDown)^, AWanted);
      if (if AMode = 3 then Order <= 0 else Order >= 0) then
      begin
        Result := At;
        Low := At + 1;
      end
      else
        High := Middle - 1;
    end;
    Exit;
  end;
  var Pattern := if AMode = 2 then AnsiUpperCase(AWanted.Text) else '';
  var HasPattern := (AMode = 2) and (AWanted.Kind = svText) and HasPatternSigns(AWanted.Text);
  for var I := 0 to Count - 1 do
  begin
    var At := if AFromEnd then Count - 1 - I else I;
    var Item := Lined(AList, At, AIsDown);
    if Item^.Kind <> AWanted.Kind then
      Continue;
    if HasPattern then
    begin
      if FitsPattern(AnsiUpperCase(Item^.Text), Pattern) then
        Exit(At);
      Continue;
    end;
    if (AMode in [0, 2]) and (Item^.Kind = svText) and (Length(Item^.Text) <> Length(AWanted.Text)) then
      Continue;
    var Order := CompareValues(Item^, AWanted);
    if Order = 0 then
      Exit(At);
    if ((AMode = -1) and (Order < 0)) or ((AMode = 1) and (Order > 0)) then
      if (Result < 0) or (CompareValues(Item^, Lined(AList, Result, AIsDown)^) = (if AMode = -1 then 1 else -1)) then
        Result := At;
  end;
end;

function WantedValue(var C: TSheetCall; AIndex: Integer): TSheetValue;
begin
  Result := C.Value(AIndex);
  if Result.IsEmpty then
    Result := TSheetValue.OfNumber(0);
end;

{ an empty cell is a zero as a result }
procedure GiveCell(var C: TSheetCall; AItem: PSheetValue);
begin
  if AItem^.IsEmpty then
    C.Give(0)
  else
    C.Give(AItem^);
end;

{ 0 VLOOKUP, 1 HLOOKUP }
procedure DoTableLookup(var C: TSheetCall);
begin
  var IsDown := C.Mode = 0;
  var Place := C.Int(2);
  if Place < 1 then
    C.Fail(ErrorValue)
  else if Place > (if IsDown then C.Args[1].ColCount else C.Args[1].RowCount) then
    C.Fail(ErrorRef);
  var IsNear := C.Bool(3, True);
  if (C.Count > 3) and not C.Has(3) then
    IsNear := False;
  if C.Error <> '' then
    Exit;
  var Found := PlaceOf(WantedValue(C, 0), C.Args[1], IsDown, if IsNear then 3 else 2);
  if Found < 0 then
    C.Fail(ErrorMissing)
  else
    GiveCell(C, if IsDown then C.Args[1].At(Found, Place - 1) else C.Args[1].At(Place - 1, Found));
end;

procedure DoLookup(var C: TSheetCall);
begin
  var List := C.Args[1];
  var IsDown := List.RowCount >= List.ColCount;
  var Found := PlaceOf(WantedValue(C, 0), List, IsDown, 3);
  if Found < 0 then
    C.Fail(ErrorMissing)
  else if C.Has(2) then
    GiveCell(C, Lined(C.Args[2], Found, C.Args[2].RowCount >= C.Args[2].ColCount))
  else
    GiveCell(C, if IsDown then List.At(Found, List.ColCount - 1) else List.At(List.RowCount - 1, Found));
end;

{ 0 MATCH, 1 XMATCH }
procedure DoMatch(var C: TSheetCall);
begin
  if (C.Args[1].RowCount > 1) and (C.Args[1].ColCount > 1) then
  begin
    C.Fail(ErrorMissing);
    Exit;
  end;
  var Kind := C.Int(2, if C.Mode = 0 then 1 else 0);
  if C.Mode = 0 then
    Kind := if Kind = 0 then 2 else (if Kind > 0 then 3 else 4);
  if C.Error <> '' then
    Exit;
  var Found := PlaceOf(WantedValue(C, 0), C.Args[1], C.Args[1].ColCount = 1, Kind, C.Int(3, 1) < 0);
  if Found < 0 then
    C.Fail(ErrorMissing)
  else
    C.Give(Double(Found + 1));
end;

{ a row or a column of an operand }
function Slice(const AOperand: TOperand; AAt: Integer; AIsRow: Boolean): TOperand;
begin
  if AOperand.Kind = okArea then
  begin
    var Area := AOperand.Area;
    if AIsRow then
      Result := TOperand.OfArea(AOperand.Cells, TSheetArea.Make(Area.Top + AAt, Area.Left, Area.Top + AAt, Area.Right))
    else
      Result := TOperand.OfArea(AOperand.Cells, TSheetArea.Make(Area.Top, Area.Left + AAt, Area.Bottom, Area.Left + AAt));
    Exit;
  end;
  var Count := if AIsRow then AOperand.ColCount else AOperand.RowCount;
  Result := if AIsRow then TOperand.OfArray(1, Count) else TOperand.OfArray(Count, 1);
  for var I := 0 to Count - 1 do
    Result.Items[I] := (if AIsRow then AOperand.At(AAt, I) else AOperand.At(I, AAt))^;
end;

{ XLOOKUP(wanted, list, results, if none, match, direction) }
procedure DoXLookup(var C: TSheetCall);
begin
  var IsDown := C.Args[1].ColCount = 1;
  var Kind := C.Int(4, 0);
  if C.Error <> '' then
    Exit;
  var Found := PlaceOf(WantedValue(C, 0), C.Args[1], IsDown, Kind, C.Int(5, 1) < 0);
  if Found >= 0 then
  begin
    C.Output := Slice(C.Args[2], Found, IsDown);
    if not C.Output.IsMany and C.Calculator.One(C.Output).IsEmpty then
      C.Give(0);
  end
  else if C.Has(3) then
    C.Output := C.Args[3]
  else
    C.Fail(ErrorMissing);
end;

procedure DoIndex(var C: TSheetCall);
begin
  var Row := C.Int(1, 0);
  var Col := C.Int(2, 0);
  var Rows := C.Args[0].RowCount;
  var Cols := C.Args[0].ColCount;
  { of one row the number is that of a column }
  if (C.Count < 3) and (Rows = 1) and (Cols > 1) then
  begin
    Col := Row;
    Row := 1;
  end;
  if (Row < 0) or (Col < 0) then
    C.Fail(ErrorValue)
  else if (Row > Rows) or (Col > Cols) then
    C.Fail(ErrorRef);
  if C.Error <> '' then
    Exit;
  if Rows = 1 then
    Row := Max(Row, 1);
  if Cols = 1 then
    Col := Max(Col, 1);
  if (Row = 0) and (Col = 0) then
    C.Output := C.Args[0]
  else if Row = 0 then
    C.Output := Slice(C.Args[0], Col - 1, False)
  else if Col = 0 then
    C.Output := Slice(C.Args[0], Row - 1, True)
  else if C.Args[0].Kind = okArea then
    C.Output := TOperand.OfArea(C.Args[0].Cells, TSheetArea.Cell(C.Args[0].Area.Top + Row - 1, C.Args[0].Area.Left + Col - 1))
  else
    C.Give(C.Args[0].At(Row - 1, Col - 1)^);
end;

{ 0 ROW, 1 COLUMN, 2 ROWS, 3 COLUMNS }
procedure DoPlace(var C: TSheetCall);
begin
  if C.Mode >= 2 then
  begin
    C.Give(Double(if C.Mode = 2 then C.Args[0].RowCount else C.Args[0].ColCount));
    Exit;
  end;
  if not C.Has(0) then
    C.Give(Double(if C.Mode = 0 then C.Calculator.Row + 1 else C.Calculator.Col + 1))
  else if C.Args[0].Kind <> okArea then
    C.Fail(ErrorValue)
  else
  begin
    var Area := C.Args[0].Area;
    var Count := if C.Mode = 0 then Area.RowCount else Area.ColCount;
    if (Count = 1) or (Count > 100000) then
      C.Give(Double(if C.Mode = 0 then Area.Top + 1 else Area.Left + 1))
    else
    begin
      C.Output := if C.Mode = 0 then TOperand.OfArray(Count, 1) else TOperand.OfArray(1, Count);
      for var I := 0 to Count - 1 do
        C.Output.Items[I] := TSheetValue.OfNumber(if C.Mode = 0 then Area.Top + I + 1 else Area.Left + I + 1);
    end;
  end;
end;

procedure DoIndirect(var C: TSheetCall);
begin
  var Text := C.Str(0);
  if C.Error <> '' then
    Exit;
  var Tokens := FormulaTokens(Text);
  if (Length(Tokens) = 2) and (Tokens[0].Kind = tkIdentifier) then
  begin
    var Tree := C.Calculator.Host.FindName(Tokens[0].Text, C.Calculator.Cells);
    if (Tree <> nil) and (Tree.Root.Kind = nkReference) then
    begin
      Tokens[0].Kind := tkReference;
      Tokens[0].Reference := Tree.Root.Reference;
    end;
  end;
  if (Length(Tokens) = 2) and (Tokens[0].Kind in [tkTable, tkIdentifier]) then
  begin
    if Tokens[0].Kind = tkIdentifier then
      Tokens[0].Table.TableName := Text.Trim;
    var Found: TSheetCells;
    var Area: TSheetArea;
    var Problem := C.Calculator.Host.FindTable(Tokens[0].Table, C.Calculator.Cells, C.Calculator.Row, Found, Area);
    if Problem <> '' then
      C.Fail(ErrorRef)
    else
      C.Output := TOperand.OfArea(Found, Area);
    Exit;
  end;
  if (Length(Tokens) <> 2) or (Tokens[0].Kind <> tkReference) or Tokens[0].Reference.IsLost then
  begin
    C.Fail(ErrorRef);
    Exit;
  end;
  var Reference := Tokens[0].Reference;
  var Cells := C.Calculator.Cells;
  if Reference.SheetName <> '' then
    Cells := C.Calculator.Host.FindSheet(Reference.SheetName);
  if Cells = nil then
  begin
    C.Fail(ErrorRef);
    Exit;
  end;
  C.Output := TOperand.OfArea(Cells, Reference.Area);
end;

procedure DoOffset(var C: TSheetCall);
begin
  if C.Args[0].Kind <> okArea then
  begin
    C.Fail(ErrorValue);
    Exit;
  end;
  var Area := C.Args[0].Area;
  var Top := Area.Top + C.Int(1);
  var Left := Area.Left + C.Int(2);
  var Rows := C.Int(3, Area.RowCount);
  var Cols := C.Int(4, Area.ColCount);
  if Rows < 0 then
    Inc(Top, Rows + 1);
  if Cols < 0 then
    Inc(Left, Cols + 1);
  Rows := Abs(Rows);
  Cols := Abs(Cols);
  if (Rows = 0) or (Cols = 0) or (Top < 0) or (Left < 0) or (Top + Rows > SheetRowLimit) or (Left + Cols > SheetColLimit) then
    C.Fail(ErrorRef);
  if C.Error <> '' then
    Exit;
  C.Output := TOperand.OfArea(C.Args[0].Cells, TSheetArea.Make(Top, Left, Top + Rows - 1, Left + Cols - 1));
end;

procedure DoAddress(var C: TSheetCall);
begin
  var Row := C.Int(0);
  var Col := C.Int(1);
  var Kind := C.Int(2, 1);
  if (Row < 1) or (Col < 1) or (Row > SheetRowLimit) or (Col > SheetColLimit) or (Kind < 1) or (Kind > 4) then
    C.Fail(ErrorValue);
  if C.Error <> '' then
    Exit;
  C.Give((if C.Has(4) then QuotedSheet(C.Str(4)) + '!' else '') + (if Kind in [1, 3] then '$' else '') + ColumnName(Col - 1) +
    (if Kind in [1, 2] then '$' else '') + IntToStr(Row));
end;

{ ---- money ---- }

{ what a loan or savings come to after that many payments }
function FutureOf(ARate, ACount, APayment, APresent: Double; AAtStart: Boolean): Double;
begin
  if ARate = 0 then
    Exit(-(APresent + APayment * ACount));
  var Growth := Power(1 + ARate, ACount);
  Result := -(APresent * Growth + APayment * (if AAtStart then 1 + ARate else 1.0) * (Growth - 1) / ARate);
end;

function PaymentOf(ARate, ACount, APresent, AFuture: Double; AAtStart: Boolean): Double;
begin
  if ARate = 0 then
    Exit(-(APresent + AFuture) / ACount);
  var Growth := Power(1 + ARate, ACount);
  Result := -(APresent * Growth + AFuture) * ARate / ((Growth - 1) * (if AAtStart then 1 + ARate else 1.0));
end;

{ 0 PMT(rate, count, present, future, at start), 1 FV(rate, count, payment, present, at start), 2 PV(rate, count, payment,
  future, at start), 3 NPER(rate, payment, present, future, at start) }
procedure DoLoan(var C: TSheetCall);
begin
  var Rate := C.Num(0);
  var A := C.Num(1);
  var B := C.Num(2, 0);
  var D := C.Num(3, 0);
  var AtStart := C.Bool(4, False);
  if C.Error <> '' then
    Exit;
  if (C.Mode in [0]) and (A = 0) or (Rate <= -1) then
  begin
    C.Fail(ErrorNumber);
    Exit;
  end;
  var Early := if AtStart then 1 + Rate else 1.0;
  case C.Mode of
    0: C.Give(PaymentOf(Rate, A, B, D, AtStart));
    1: C.Give(FutureOf(Rate, A, B, D, AtStart));
    2:
      if Rate = 0 then
        C.Give(-(D + B * A))
      else
        C.Give(-(D + B * Early * (Power(1 + Rate, A) - 1) / Rate) / Power(1 + Rate, A));
  else
    if Rate = 0 then
    begin
      if A = 0 then
        C.Fail(ErrorNumber)
      else
        C.Give(-(B + D) / A);
      Exit;
    end;
    var Above := A * Early - D * Rate;
    var Below := B * Rate + A * Early;
    if (Below = 0) or (Above / Below <= 0) then
      C.Fail(ErrorNumber)
    else
      C.Give(Ln(Above / Below) / Ln(1 + Rate));
  end;
end;

{ 0 IPMT, 1 PPMT, 2 CUMIPMT, 3 CUMPRINC }
procedure DoLoanPart(var C: TSheetCall);

  function Interest(ARate, AWhich, ACount, APresent, AFuture: Double; AAtStart: Boolean): Double;
  begin
    var Payment := PaymentOf(ARate, ACount, APresent, AFuture, AAtStart);
    if AAtStart and (AWhich = 1) then
      Exit(0);
    Result := FutureOf(ARate, AWhich - 1, Payment, APresent, AAtStart) * ARate;
    if AAtStart then
      Result := Result / (1 + ARate);
  end;

begin
  var Rate := C.Num(0);
  if C.Mode <= 1 then
  begin
    var Which := C.Num(1);
    var Count := C.Num(2);
    var Present := C.Num(3);
    var Future := C.Num(4, 0);
    var AtStart := C.Bool(5, False);
    if (Which < 1) or (Which > Count) then
      C.Fail(ErrorNumber);
    if C.Error <> '' then
      Exit;
    var Part := Interest(Rate, Which, Count, Present, Future, AtStart);
    C.Give(if C.Mode = 0 then Part else PaymentOf(Rate, Count, Present, Future, AtStart) - Part);
  end
  else
  begin
    var Count := C.Num(1);
    var Present := C.Num(2);
    var First := C.Int(3);
    var Last := C.Int(4);
    var AtStart := C.Bool(5);
    if (Rate <= 0) or (Count <= 0) or (Present <= 0) or (First < 1) or (Last < First) or (Last > Count) then
      C.Fail(ErrorNumber);
    if C.Error <> '' then
      Exit;
    var Sum := 0.0;
    for var I := First to Last do
    begin
      var Part := Interest(Rate, I, Count, Present, 0, AtStart);
      Sum := Sum + (if C.Mode = 2 then Part else PaymentOf(Rate, Count, Present, 0, AtStart) - Part);
    end;
    C.Give(Sum);
  end;
end;

{ where AValue of a rate is zero }
function SolvedRate(const AValue: TFunc<Double, Double>; AGuess: Double; out ARate: Double): Boolean;
begin
  ARate := AGuess;
  for var I := 1 to 100 do
  begin
    var Y := AValue(ARate);
    if Abs(Y) < 1E-9 then
      Exit(True);
    var Step := Max(Abs(ARate) * 1E-6, 1E-7);
    var Slope := (AValue(ARate + Step) - Y) / Step;
    if Slope = 0 then
      Break;
    var Next := ARate - Y / Slope;
    if Next <= -0.999999 then
      Next := (ARate - 0.999999) / 2;
    if Abs(Next - ARate) < 1E-13 then
    begin
      ARate := Next;
      Exit(True);
    end;
    ARate := Next;
  end;
  { from the ends towards the middle }
  var Low := -0.9999;
  var High := 10.0;
  var AtLow := AValue(Low);
  if (AtLow > 0) = (AValue(High) > 0) then
    Exit(False);
  for var I := 1 to 200 do
  begin
    ARate := (Low + High) / 2;
    if (AValue(ARate) > 0) = (AtLow > 0) then
      Low := ARate
    else
      High := ARate;
  end;
  Result := True;
end;

procedure DoRate(var C: TSheetCall);
begin
  var Count := C.Num(0);
  var Payment := C.Num(1);
  var Present := C.Num(2);
  var Future := C.Num(3, 0);
  var AtStart := C.Bool(4, False);
  var Guess := C.Num(5, 0.1);
  if Count <= 0 then
    C.Fail(ErrorNumber);
  if C.Error <> '' then
    Exit;
  var Rate: Double;
  if SolvedRate(
    function(ARate: Double): Double
    begin
      Result := Future - FutureOf(ARate, Count, Payment, Present, AtStart);
    end, Guess, Rate) then
    C.Give(Rate)
  else
    C.Fail(ErrorNumber);
end;

function Worth(ARate: Double; const AFlow: TArray<Double>; AFrom: Integer): Double;
begin
  Result := 0;
  for var I := 0 to High(AFlow) do
    Result := Result + AFlow[I] / Power(1 + ARate, I + AFrom);
end;

{ 0 NPV, 1 IRR }
procedure DoFlow(var C: TSheetCall);
begin
  if C.Mode = 0 then
  begin
    var Rate := C.Num(0);
    var Flow := C.Numbers(1);
    if Rate = -1 then
      C.Fail(ErrorDiv)
    else if C.Error = '' then
      C.Give(Worth(Rate, Flow, 1));
    Exit;
  end;
  var Flow := C.Numbers(0, 0);
  var Guess := C.Num(1, 0.1);
  var HasIn := False;
  var HasOut := False;
  for var Item in Flow do
  begin
    HasIn := HasIn or (Item > 0);
    HasOut := HasOut or (Item < 0);
  end;
  var Rate: Double;
  if (C.Error = '') and HasIn and HasOut and SolvedRate(
    function(ARate: Double): Double
    begin
      Result := Worth(ARate, Flow, 0);
    end, Guess, Rate) then
    C.Give(Rate)
  else
    C.Fail(ErrorNumber);
end;

{ what comes in is lent again at one rate, what goes out was borrowed at the other }
procedure DoMirr(var C: TSheetCall);
begin
  var Flow := C.Numbers(0, 0);
  var Borrowed := C.Num(1);
  var Lent := C.Num(2);
  if C.Error <> '' then
    Exit;
  var Last := High(Flow);
  var Inside := 0.0;
  var Outside := 0.0;
  for var I := 0 to Last do
    if Flow[I] > 0 then
      Inside := Inside + Flow[I] * Power(1 + Lent, Last - I)
    else
      Outside := Outside - Flow[I] / Power(1 + Borrowed, I);
  if (Inside = 0) or (Outside = 0) or (Last < 1) then
    C.Fail(ErrorDiv)
  else
    C.Give(Power(Inside / Outside, 1 / Last) - 1);
end;

{ 0 SLN, 1 SYD, 2 DB, 3 DDB, 4 EFFECT, 5 NOMINAL }
procedure DoWear(var C: TSheetCall);
begin
  var Cost := C.Num(0);
  if C.Mode >= 4 then
  begin
    var Times := C.Int(1);
    if (Cost <= 0) or (Times < 1) then
      C.Fail(ErrorNumber)
    else
      C.Give(if C.Mode = 4 then Power(1 + Cost / Times, Times) - 1 else (Power(1 + Cost, 1 / Times) - 1) * Times);
    Exit;
  end;
  var Salvage := C.Num(1);
  var Life := C.Num(2);
  if Life <= 0 then
  begin
    C.Fail(if C.Mode = 0 then ErrorDiv else ErrorNumber);
    Exit;
  end;
  if C.Mode = 0 then
  begin
    C.Give((Cost - Salvage) / Life);
    Exit;
  end;
  var Period := C.Num(3);
  if (Period < 1) or (Period > Life + 1) or (Cost < 0) or (Salvage < 0) then
    C.Fail(ErrorNumber);
  if C.Error <> '' then
    Exit;
  case C.Mode of
    1: C.Give((Cost - Salvage) * (Life - Period + 1) * 2 / (Life * (Life + 1)));
    2:
      begin
        var Months := C.Num(4, 12);
        var Rate := if Cost = 0 then 0.0 else Rounded(1 - Power(Salvage / Cost, 1 / Life), 3, 0);
        var Sum := 0.0;
        var Part := 0.0;
        for var I := 1 to Trunc(Period) do
        begin
          if I = 1 then
            Part := Cost * Rate * Months / 12
          else if I > Life then
            Part := (Cost - Sum) * Rate * (12 - Months) / 12
          else
            Part := (Cost - Sum) * Rate;
          Sum := Sum + Part;
        end;
        C.Give(Part);
      end;
  else
    var Factor := C.Num(4, 2);
    var Sum := 0.0;
    var Part := 0.0;
    for var I := 1 to Trunc(Period) do
    begin
      Part := Max(0, Min((Cost - Sum) * Min(1, Factor / Life), Cost - Salvage - Sum));
      Sum := Sum + Part;
    end;
    C.Give(Part);
  end;
end;

{ ---- the table ---- }

var
  { by name; made at the first use and kept as long as the program runs }
  Table: TDictionary<string, PSheetFunctionInfo>;
  Names: TArray<string>;

procedure DoNothing(var C: TSheetCall);
begin
end;

procedure FillTable;
var
  Made: TDictionary<string, PSheetFunctionInfo>;

  function Add(const ANames: string; AMin, AMax: Integer; const AKinds: string; AAction: TSheetFunction; AMode: Integer = 0): PSheetFunctionInfo;
  begin
    Result := nil;
    { the names of one function, or of like ones whose mode goes up }
    var Mode := AMode;
    for var Name in ANames.Split([' ']) do
      for var Same in Name.Split(['=']) do
      begin
        New(Result);
        Result^ := Default(TSheetFunctionInfo);
        Result^.Name := Same;
        Result^.MinCount := AMin;
        Result^.MaxCount := AMax;
        Result^.Kinds := AKinds;
        Result^.Mode := Mode;
        Result^.Action := AAction;
        if Same = Name.Substring(Name.LastIndexOf('=') + 1) then
          Inc(Mode);
        Made.Add(Same, Result);
        Names := Names + [Same];
      end;
  end;

  procedure Mark(const ANames: string; AWhat: Integer);
  begin
    for var Name in ANames.Split([' ']) do
      case AWhat of
        0: Made[Name]^.IsLazy := True;
        1: Made[Name]^.IsVolatile := True;
      else
        Made[Name]^.IsLater := True;
      end;
  end;

begin
  Made := TDictionary<string, PSheetFunctionInfo>.Create;
  { "A=B C" is A and B in one mode, C in the next }
  Add('SUM', 1, 255, 'r', DoSum);
  Add('PRODUCT', 1, 255, 'r', DoProduct);
  Add('AVERAGE MAX MIN MEDIAN STDEV=STDEV.S STDEVP=STDEV.P VAR=VAR.S VARP=VAR.P SUMSQ GEOMEAN HARMEAN DEVSQ AVEDEV ' +
    'MODE=MODE.SNGL', 1, 255, 'r', DoDescribe);
  Add('AVERAGEA MAXA MINA', 1, 255, 'r', DoDescribeAll);
  Add('COUNT COUNTA COUNTBLANK', 1, 255, 'r', DoCount);
  Add('SUBTOTAL', 2, 255, 'vr', DoSubtotal);
  Add('AGGREGATE', 3, 255, 'vvr', DoSubtotal, 1);
  Add('SUMPRODUCT', 1, 255, 'a', DoSumProduct);
  Add('SUMIF', 2, 3, 'rer', DoWhere, 0);
  Add('COUNTIF', 2, 2, 're', DoWhere, 1);
  Add('AVERAGEIF', 2, 3, 'rer', DoWhere, 2);
  Add('SUMIFS', 3, 255, 'rc', DoWhere, 10);
  Add('COUNTIFS', 2, 255, 'c', DoWhere, 11);
  Add('AVERAGEIFS MAXIFS MINIFS', 3, 255, 'rc', DoWhere, 12);
  Add('ABS SIGN INT SQRT EXP LN LOG10 SIN COS TAN ASIN ACOS ATAN SINH COSH TANH DEGREES RADIANS FACT EVEN ODD SQRTPI', 1, 1,
    'v', DoMath);
  Add('ROUND ROUNDUP ROUNDDOWN', 1, 2, 'v', DoRound);
  Add('TRUNC', 1, 2, 'v', DoRound, 2);
  Add('MROUND', 2, 2, 'v', DoRoundTo);
  Add('CEILING=CEILING.MATH=CEILING.PRECISE FLOOR=FLOOR.MATH=FLOOR.PRECISE', 1, 2, 'v', DoRoundTo, 1);
  Add('MOD QUOTIENT', 2, 2, 'v', DoMod);
  Add('POWER', 2, 2, 'v', DoPower);
  Add('LOG', 1, 2, 'v', DoLog);
  Add('ATAN2', 2, 2, 'v', DoAtan2);
  Add('PI', 0, 0, 'v', DoPi);
  Add('RAND', 0, 0, 'v', DoRandom);
  Add('RANDBETWEEN', 2, 2, 'v', DoRandom, 1);
  Add('COMBIN PERMUT', 2, 2, 'v', DoChoices);
  Add('GCD LCM', 1, 255, 'r', DoCommon);
  Add('DEC2BIN', 1, 2, 'v', DoBase, 2);
  Add('DEC2OCT', 1, 2, 'v', DoBase, 8);
  Add('DEC2HEX', 1, 2, 'v', DoBase, 16);
  Add('BIN2DEC', 1, 1, 'v', DoBase, -2);
  Add('OCT2DEC', 1, 1, 'v', DoBase, -8);
  Add('HEX2DEC', 1, 1, 'v', DoBase, -16);
  Add('MMULT', 2, 2, 'a', DoMatrixProduct);
  Add('TRANSPOSE', 1, 1, 'a', DoTranspose);
  Add('LARGE SMALL', 2, 2, 'rv', DoPlaced);
  Add('RANK=RANK.EQ RANK.AVG', 2, 3, 'vrv', DoRank);
  Add('PERCENTILE=PERCENTILE.INC QUARTILE=QUARTILE.INC', 2, 2, 'rv', DoPercentile);
  Add('PERCENTILE.EXC QUARTILE.EXC', 2, 2, 'rv', DoPercentile, 10);
  Add('CORREL=PEARSON SLOPE INTERCEPT RSQ', 2, 2, 'r', DoLine);
  Add('FORECAST=FORECAST.LINEAR', 3, 3, 'vr', DoLine, 4);

  Add('IF', 2, 3, 'v', DoNothing);
  Add('IFERROR IFNA', 2, 2, 'v', DoNothing);
  Add('IFS', 2, 254, 'v', DoNothing);
  Add('SWITCH', 3, 254, 'v', DoNothing);
  Add('CHOOSE', 2, 255, 'v', DoNothing);
  Add('AND OR XOR', 1, 255, 'r', DoLogic);
  Add('NOT', 1, 1, 'v', DoNot);
  Add('FALSE TRUE NA', 0, 0, 'v', DoConstant);
  Add('ISBLANK ISNUMBER ISTEXT ISNONTEXT ISLOGICAL ISERROR ISERR ISNA', 1, 1, 'e', DoIs);
  Add('ISEVEN ISODD', 1, 1, 'v', DoIs, 8);
  Add('ISFORMULA', 1, 1, 'r', DoIsFormula);
  Add('TYPE', 1, 1, 'r', DoType);
  Add('ERROR.TYPE', 1, 1, 'e', DoType, 1);
  Add('N T', 1, 1, 'v', DoN);

  Add('LEFT RIGHT', 1, 2, 'v', DoPart);
  Add('MID', 3, 3, 'v', DoPart, 2);
  Add('LEN LENB UPPER LOWER PROPER TRIM CLEAN VALUE CODE=UNICODE CHAR=UNICHAR', 1, 1, 'v', DoText);
  Add('HYPERLINK', 1, 2, 'v', DoText, 10);
  Add('CONCATENATE=CONCAT', 1, 255, 'r', DoJoin);
  Add('TEXTJOIN', 3, 255, 'vvr', DoJoin, 1);
  Add('FIND SEARCH', 2, 3, 'v', DoFind);
  Add('SUBSTITUTE', 3, 4, 'v', DoChange, 0);
  Add('REPLACE', 4, 4, 'v', DoChange, 1);
  Add('REPT EXACT', 2, 2, 'v', DoChange, 2);
  Add('TEXT', 2, 2, 'v', DoShow);
  Add('FIXED', 1, 3, 'v', DoShow, 1);
  { in a Korean Excel DOLLAR is USDOLLAR }
  Add('USDOLLAR DOLLAR', 1, 2, 'v', DoMoney, 0);
  Add('WON', 1, 2, 'v', DoMoney, 1);
  Add('NUMBERSTRING', 1, 2, 'v', DoNumberString);

  Add('DATE', 3, 3, 'v', DoDate);
  Add('TIME', 3, 3, 'v', DoTime);
  Add('NOW TODAY', 0, 0, 'v', DoNow);
  Add('YEAR MONTH DAY HOUR MINUTE SECOND', 1, 1, 'v', DoDatePart);
  Add('WEEKDAY', 1, 2, 'v', DoWeekday);
  Add('WEEKNUM', 1, 2, 'v', DoWeekNumber);
  Add('ISOWEEKNUM', 1, 1, 'v', DoWeekNumber, 1);
  Add('EDATE EOMONTH', 2, 2, 'v', DoMonthStep);
  Add('DAYS', 2, 2, 'v', DoBetween, 0);
  Add('DATEDIF', 3, 3, 'v', DoBetween, 1);
  Add('DAYS360 YEARFRAC', 2, 3, 'v', DoBetween, 2);
  Add('NETWORKDAYS', 2, 3, 'vvr', DoWorkdays, 0);
  Add('NETWORKDAYS.INTL', 2, 4, 'vvvr', DoWorkdays, 1);
  Add('WORKDAY', 2, 3, 'vvr', DoWorkdays, 2);
  Add('WORKDAY.INTL', 2, 4, 'vvvr', DoWorkdays, 3);
  Add('DATEVALUE TIMEVALUE', 1, 1, 'v', DoDateValue);

  Add('VLOOKUP HLOOKUP', 3, 4, 'vrvv', DoTableLookup);
  Add('LOOKUP', 2, 3, 'va', DoLookup);
  Add('MATCH', 2, 3, 'vrv', DoMatch);
  Add('XMATCH', 2, 4, 'vrvv', DoMatch, 1);
  Add('XLOOKUP', 3, 6, 'vrrrvv', DoXLookup);
  Add('INDEX', 2, 3, 'rvv', DoIndex);
  Add('ROW COLUMN', 0, 1, 'r', DoPlace);
  Add('ROWS COLUMNS', 1, 1, 'r', DoPlace, 2);
  Add('INDIRECT', 1, 2, 'v', DoIndirect);
  Add('OFFSET', 3, 5, 'rv', DoOffset);
  Add('ADDRESS', 2, 5, 'v', DoAddress);

  Add('PMT', 3, 5, 'v', DoLoan, 0);
  Add('FV PV', 3, 5, 'v', DoLoan, 1);
  Add('NPER', 3, 5, 'v', DoLoan, 3);
  Add('IPMT PPMT', 4, 6, 'v', DoLoanPart);
  Add('CUMIPMT CUMPRINC', 6, 6, 'v', DoLoanPart, 2);
  Add('RATE', 3, 6, 'v', DoRate);
  Add('NPV', 2, 255, 'vr', DoFlow);
  Add('IRR', 1, 2, 'rv', DoFlow, 1);
  Add('MIRR', 3, 3, 'rv', DoMirr);
  Add('SLN', 3, 3, 'v', DoWear);
  Add('SYD', 4, 4, 'v', DoWear, 1);
  Add('DB DDB', 4, 5, 'v', DoWear, 2);
  Add('EFFECT NOMINAL', 2, 2, 'v', DoWear, 4);

  Mark('IF IFERROR IFNA IFS SWITCH CHOOSE', 0);
  Mark('RAND RANDBETWEEN NOW TODAY INDIRECT OFFSET', 1);
  Mark('STDEV.S STDEV.P VAR.S VAR.P MODE.SNGL RANK.EQ RANK.AVG PERCENTILE.INC PERCENTILE.EXC QUARTILE.INC QUARTILE.EXC ' +
    'FORECAST.LINEAR AGGREGATE MAXIFS MINIFS IFNA IFS SWITCH XOR ISFORMULA CONCAT TEXTJOIN UNICODE UNICHAR DAYS ' +
    'ISOWEEKNUM XMATCH XLOOKUP CEILING.MATH FLOOR.MATH', 2);
  TArray.Sort<string>(Names);
  Table := Made;
end;

function FindSheetFunction(const AName: string): PSheetFunctionInfo;
begin
  if Table = nil then
    FillTable;
  if not Table.TryGetValue(AName, Result) then
    Result := nil;
end;

function SheetFunctionNames: TArray<string>;
begin
  if Table = nil then
    FillTable;
  Result := Names;
end;

finalization
  if Table <> nil then
  begin
    for var Info in Table.Values do
      Dispose(Info);
    FreeAndNil(Table);
  end;
end.
