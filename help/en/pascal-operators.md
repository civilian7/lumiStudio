# Operator precedence and Boolean expressions

Allow paying customers or staff, while excluding blocked accounts. A missing pair of parentheses can let a blocked customer through.

## Precedence from highest to lowest

| Syntax | Meaning |
|---|---|
| `not, unary + and -` | Operate on one value. `not Blocked` reverses the flag. |
| `*, /, div, mod, and, shl, shr` | Multiplicative group. and binds more tightly than or. |
| `+, -, or, xor` | Additive group. Binary operators at this level normally group from the left. |
| `=, <>, <, <=, >, >=, in, is` | Comparisons return `Boolean`. Write a range test as `(N >= 1) and (N <= 9)`. |

## Runnable example

Replace the program source in a [console project](lumipascal.md) with this code.

```pascal
program Eligibility;
var
  Paid, Staff, Blocked: Boolean;
begin
  Paid := True;
  Staff := False;
  Blocked := True;
  WriteLn(Ord(Paid or Staff and not Blocked));
  WriteLn(Ord((Paid or Staff) and not Blocked));
  WriteLn(2 + 3 * 4, ' ', (2 + 3) * 4);
end.
```

**Output**

```text
1
0
14 20
```

## Which users the block applies to

`Ord` maps `False` to 0 and `True` to 1. The first test groups as `Paid or (Staff and not Blocked)`. `Paid` alone makes the result 1 regardless of the block.

The second expression applies the block to both groups. Change `Blocked` to `False` and both print 1. The final 14 and 20 illustrate the same grouping rule for arithmetic.

Parentheses group operations. If two calls must run in a particular order, assign their results in separate statements. For integers, the operators `and` and `or` perform bitwise operations.

**Related topics**　[Conditions, match and loop steps](pascal-choices.md) · [lumiPascal contents](lumipascal.md)
