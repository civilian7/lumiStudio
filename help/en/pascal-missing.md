# Missing values and safe navigation

Distinguish an absent order from an existing order with a zero fee.

## Compare the two forms

### Tracking a missing value

**Delphi-compatible syntax**

```pascal
Fee: Integer; HasFee: Boolean;
```

**lumiPascal**

```pascal
Fee: Integer?;
```

Keep absence and value together so zero remains a valid amount.

### Safe member access

**Delphi-compatible syntax**

```pascal
if Order = nil then N := 500 else N := Order.Fee;
```

**lumiPascal**

```pascal
N := Order?.Fee ?? 500;
```

Avoid repeated access and preserve a valid zero fee.

### Reading a fallback

**Delphi-compatible syntax**

```pascal
if HasFee then N := Fee else N := 500;
```

**lumiPascal**

```pascal
N := Fee ?? 500;
```

Evaluate the fallback only when needed without changing Fee.

### Assigning a fallback

**Delphi-compatible syntax**

```pascal
if not HasFee then begin Fee := 500; HasFee := True; end;
```

**lumiPascal**

```pascal
Fee ??= 500;
```

Update both value and state only when missing.

[Full comparison](syntax-comparison.md)

## Program

Use a [practice console project](lumipascal.md). Replace its program source with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 177 tokens**

```pascal
program Missing;
type
  TOrder = class
  private
    FFee: Integer;
  public
    property Fee: Integer read FFee write FFee;
  end;
var
  Order: TOrder;
  Cost: Integer;
  HasCost: Boolean;
begin
  Order := nil;
  HasCost := Assigned(Order);
  if HasCost then Cost := Order.Fee;
  if HasCost then WriteLn(Cost) else WriteLn(500);

  Order := TOrder.Create;
  try
    Order.Fee := 0;
    HasCost := Assigned(Order);
    if HasCost then Cost := Order.Fee;
    if not HasCost then
    begin
      Cost := 500;
      HasCost := True;
    end;
    WriteLn(Cost);
  finally
    Order.Free;
  end;
end.
```

**lumiPascal · 92 tokens**

```pascal
program Missing;
type
  TOrder = class
    property Fee: Integer;
  end;

begin
  var Order: TOrder := nil;
  var Cost: Integer? := Order?.Fee;
  WriteLn(Cost ?? 500);
  var FreeOrder := autofree TOrder.Create with (Fee := 0);
  Cost := FreeOrder?.Fee;
  Cost ??= 500;
  WriteLn(Cost.Value);
end.
```

**What changes**　Separate HasCost and Cost updates can drift apart. Integer? keeps presence and amount together, so a zero fee stays zero.

**Output**

```text
500
0
```

The Integer? target preserves an interrupted access. Assigning directly to Integer can lose that information as zero. The ?? operator supplies a fallback for an expression, while ??= stores it only when missing. Zero is present. Read Value after checking HasValue or providing a default. Classes already accept nil, so TOrder? is invalid. Guard each possibly missing object in a chain.

[All lumiPascal topics](lumipascal.md)
