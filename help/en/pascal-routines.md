# Tuples, named arguments and lambdas

Return a pair, call a function with named arguments, and pass its result to an anonymous function.

## Compare the two forms

### Returning two values

**Delphi-compatible syntax**

```pascal
ReadPair(P, N);
```

**lumiPascal**

```pascal
var (P, N) := Split;
```

A tuple result groups two outputs. Order still matters.

### Named arguments

**Delphi-compatible syntax**

```pascal
Total(P, N)
```

**lumiPascal**

```pascal
Total(Qty := N, Price := P)
```

Make the roles of same-typed arguments visible.

### Expression-bodied functions

**Delphi-compatible syntax**

```pascal
function Twice(X: Integer): Integer; begin Result := X * 2; end;
```

**lumiPascal**

```pascal
function Twice(X: Integer): Integer => X * 2;
```

Keep a short expression near the signature. Use a full body for validation.

### Anonymous functions

**Delphi-compatible syntax**

```pascal
function(X: Integer): Integer begin Result := X - 100; end
```

**lumiPascal**

```pascal
X => X - 100
```

The target signature supplies parameter and result types.

[Full comparison](syntax-comparison.md)

## Program

Use a [practice console project](lumipascal.md). Replace its program source with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 127 tokens**

```pascal
program Routines;
type
  TAdjust = reference to function(X: Integer): Integer;

procedure Split(out Price, Qty: Integer);
begin
  Price := 1200;
  Qty := 3;
end;

function Total(Price, Qty: Integer): Integer;
begin
  Result := Price * Qty;
end;

var
  P, N: Integer;
  Discount: TAdjust;
begin
  Split(P, N);
  Discount := function(X: Integer): Integer
    begin
      Result := X - 100;
    end;
  WriteLn(Discount(Total(P, N)));
end.
```

**lumiPascal · 94 tokens**

```pascal
program Routines;
type
  TAdjust = reference to function(X: Integer): Integer;

function Split: (Integer, Integer) => (1200, 3);
function Total(Price, Qty: Integer): Integer => Price * Qty;

begin
  var (P, N) := Split;
  var Discount: TAdjust := X => X - 100;
  WriteLn(Discount(Total(Qty := N, Price := P)));
end.
```

**What changes**　A tuple replaces two out parameters. Named arguments identify the two integers, and the lambda reuses the declared function type.

**Output**

```text
3500
```

Tuple unpacking follows position. A named argument uses the parameter name on the left and a caller expression on the right. An expression body replaces a simple implementation. TAdjust describes the function signature. Replace the lambda body with X - X div 10 to obtain 3240. For an event, the lambda runs when invoked. Braces immediately after an arrow can group several statements.

[All lumiPascal topics](lumipascal.md)
