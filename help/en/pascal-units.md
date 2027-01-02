# Units, uses, interface and implementation

Move the pricing rule into a unit. The calling program supplies a price and quantity without knowing the discount threshold.

## What a unit exposes

| Syntax | Meaning |
|---|---|
| `unit Pricing;` | `Names` the unit. Save it as Pricing.pas. |
| `interface` | Declares types, constants and routine signatures visible to clients. |
| `implementation` | Contains routine bodies and private declarations. Clients cannot access `Discount`. |
| `uses Pricing;` | Imports public names into scope. Use `Pricing.NetPrice` to disambiguate a name. |

## Runnable example

Create a [console project](lumipascal.md) and save Pricing.pas beside the program source.

```pascal
unit Pricing;

interface
function NetPrice(Price, Qty: Integer): Integer;

implementation
const Discount = 100;

function NetPrice(Price, Qty: Integer): Integer;
begin
  Result := Price * Qty;
  if Qty >= 3 then
    Result := Result - Discount;
end;

end.
```

Replace the program source with this code.

```pascal
program Checkout;
uses Pricing;
begin
  WriteLn(NetPrice(1200, 3));
  WriteLn(NetPrice(1200, 2));
end.
```

**Output**

```text
3500
2400
```

## Change the discount

The first call subtracts 100 once from 1200 × 3. Two items receive no discount. Change `Discount` to 200 and only the first line changes to 3400. The calls stay the same.

Import a unit in the interface if its types occur in a public signature. Put implementation-only dependencies in the implementation uses clause. If two interfaces import each other, extract the shared types into a third unit.

If the unit cannot be found, check the file name and project search path. Match the parameter types, order and return type in both declarations. End the unit with end. and put the program statements in its final begin/end. block.

**Related topics**　[Value, const, var and out parameters](pascal-params.md) · [lumiPascal contents](lumipascal.md)
