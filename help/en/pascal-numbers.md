# Numeric types, conversions and division

Both 50,000 and 60,000 fit in an `Integer`. Their product does not. Choose a type for the calculation as well as a destination for the result.

## Choosing a numeric type

| Syntax | Meaning |
|---|---|
| `Integer` | Signed 32-bit integer with a maximum of 2,147,483,647. |
| `Int64` | Signed 64-bit integer for large totals and counters. |
| `Double` | Binary floating point. Decimal fractions such as 0.1 are approximate. |
| `Currency` | Fixed point with four decimal places. Choose explicitly when to round tax calculations. |

## Runnable example

Replace the program source in a [console project](lumipascal.md) with this code.

```pascal
program Totals;
const
  Price = 50000;
  Qty = 60000;
var
  Total: Int64;
  Packs, Spare: Integer;
begin
  Total := Int64(Price) * Qty;
  Packs := 26 div 6;
  Spare := 26 mod 6;
  WriteLn(Total);
  WriteLn(Packs, ' ', Spare);
  WriteLn(5 / 2:0:1);
end.
```

**Output**

```text
3000000000
4 2
2.5
```

## Evaluation and display

`Int64(Price)` converts an operand before multiplication. Converting the product of two runtime integers afterward cannot repair an overflow. The compiler may evaluate constant expressions in advance.

Packing 26 items six at a time gives four full boxes with `div` and two loose items with `mod`. The / operator performs real division. In `WriteLn`, `:0:1` requests a minimum width of zero and one decimal place. It does not change the stored precision.

Replace both occurrences of 26 with 24. The second line becomes `4 0`. Validate a user-supplied box size before dividing. For negative values `div` truncates toward zero, so `-7 div 3` is -2.

**Related topics**　[Operator precedence and Boolean expressions](pascal-operators.md) · [lumiPascal contents](lumipascal.md)
