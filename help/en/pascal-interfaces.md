# Implementing interfaces and reference counting

The billing routine needs only a total for a given quantity. Put that operation in an interface so the pricing implementation can change independently.

## Reading the declaration

| Syntax | Meaning |
|---|---|
| `IPricing = interface` | Defines callable methods and signatures. This use differs from the public section of a unit. |
| `class(TInterfacedObject, IPricing)` | The ancestor comes first, followed by the interface to implement. |
| `const Price: IPricing` | Accepts the interface without depending on the implementing class. |
| `Rate := nil` | Releases the interface reference held by this variable. |

## Runnable example

Replace the program source in a [console project](lumipascal.md) with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 134 tokens**

```pascal
program Payment;
type
  IPricing = interface
    function Total(Qty: Integer): Integer;
  end;
  TStandard = class(TInterfacedObject, IPricing)
  public
    function Total(Qty: Integer): Integer;
  end;

function TStandard.Total(Qty: Integer): Integer;
begin
  Result := Qty * 1200;
end;

procedure PrintBill(const Price: IPricing);
begin
  WriteLn(Price.Total(3));
end;

var
  Rate: IPricing;
begin
  Rate := TStandard.Create;
  PrintBill(Rate);
  Rate := nil;
end.
```

**lumiPascal · 127 tokens**

```pascal
program Payment;
type
  IPricing = interface
    function Total(Qty: Integer): Integer;
  end;
  TStandard = class(TInterfacedObject, IPricing)
  public
    function Total(Qty: Integer): Integer;
  end;

function TStandard.Total(Qty: Integer): Integer => Qty * 1200;

procedure PrintBill(const Price: IPricing);
begin
  WriteLn(Price.Total(3));
end;

var
  Rate: IPricing;
begin
  Rate := TStandard.Create;
  PrintBill(Rate);
  Rate := nil;
end.
```

**What changes**　Place the calculation beside the Total signature without changing the interface or reference counting.

**Output**

```text
3600
```

## When the last reference disappears

Assign the interface of a `TStandard` object to `Rate`. `PrintBill` calls `Total(3)` and prints 3600. Change the unit price to 1500 to print 4500 without editing `PrintBill`.

`TInterfacedObject` uses reference counting here. If a second `IPricing` variable holds a copy of `Rate`, clearing `Rate` leaves the object alive until that reference is released. Do not call `Free` manually.

Not every implementation uses the same lifetime policy. Two objects holding interface references to one another may never reach a zero reference count. Decide which side breaks the cycle at shutdown.

**Related topics**　[Resource cleanup with autofree and defer](pascal-cleanup.md) · [lumiPascal contents](lumipascal.md)
