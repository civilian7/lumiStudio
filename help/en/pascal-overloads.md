# Overloads, defaults and named arguments

Use one function name for product `IDs` and labels. Follow the compiler’s choice by argument type and count.

## How calls resolve

| Syntax | Meaning |
|---|---|
| `LabelOf(7)` | Calls the first `overload` taking one integer. |
| `LabelOf('Pen')` | Selects the string `overload` with the default quantity of 1. |
| `LabelOf('Pen', 3)` | The second positional argument supplies `Qty`. |
| `LabelOf('Pen', Qty := 3)` | `Names` the quantity at the call site. The name must match the declaration. |

## Runnable example

Replace the program source in a [console project](lumipascal.md) with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 104 tokens**

```pascal
program Labels;
uses System.SysUtils;
function LabelOf(N: Integer): string; overload;
begin
  Result := 'ID ' + IntToStr(N);
end;

function LabelOf(const S: string; Qty: Integer = 1): string; overload;
begin
  Result := S + ' x ' + IntToStr(Qty);
end;

begin
  WriteLn(LabelOf(7));
  WriteLn(LabelOf('Pen'));
  WriteLn(LabelOf('Pen', 3));
end.
```

**lumiPascal · 96 tokens**

```pascal
program Labels;
function LabelOf(N: Integer): string; overload;
begin
  Result := $'ID {N}';
end;

function LabelOf(const S: string; Qty: Integer = 1): string; overload;
begin
  Result := $'{S} x {Qty}';
end;

begin
  WriteLn(LabelOf(7));
  WriteLn(LabelOf('Pen'));
  WriteLn(LabelOf('Pen', Qty := 3));
end.
```

**What changes**　Interpolation replaces explicit integer conversion and concatenation. Qty explains the final 3. Overload selection stays the same.

**Output**

```text
ID 7
Pen x 1
Pen x 3
```

## Resolving ambiguous calls

Use `overload` for several signatures sharing one name. A return type alone cannot distinguish calls. Pass 7 and `'007'` to print ID 7 and 007 x 1 respectively.

Positional calls are short, but multiple numbers can be hard to interpret. Named arguments distinguish unit price from quantity. Renaming a public parameter also affects callers that use its name.

Before adding a one-string `overload`, check calls that omit the default argument. Use explicit conversions or separate names if the intended `overload` is unclear.

**Related topics**　[Generic types and functions](pascal-generics.md) · [lumiPascal contents](lumipascal.md)
