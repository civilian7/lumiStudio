# Program structure and first run

lumiPascal is the extended Pascal dialect used in lumiStudio. MoonCompiler compiles it. In a console project, follow the flow from input conversion to a 64-bit total.

## Compare the two forms

### Declaring an output argument

**Delphi-compatible syntax**

```pascal
var Qty: Integer; … TryStrToInt(S, Qty)
```

**lumiPascal**

```pascal
TryStrToInt(S, var Qty)
```

Declare the output at the call. Read Qty only on success.

### String interpolation

**Delphi-compatible syntax**

```pascal
'Total = ' + IntToStr(Sum)
```

**lumiPascal**

```pascal
$'Total = {Sum}'
```

Read the text in display order. Currency formatting still needs an explicit choice.

[Full comparison](syntax-comparison.md)

## Program

Use a [practice console project](lumipascal.md). Replace its program source with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 91 tokens**

```pascal
program Basics;
uses System.SysUtils;

function Amount(Price, Qty: Integer): Int64;
begin
  Result := Int64(Price) * Qty;
end;

var
  Price, Qty: Integer;
begin
  Price := 1200;
  if TryStrToInt('3', Qty) then
    WriteLn('Total = ', Amount(Price, Qty))
  else
    WriteLn('Invalid quantity');
end.
```

**lumiPascal · 86 tokens**

```pascal
program Basics;
uses System.SysUtils;

function Amount(Price, Qty: Integer): Int64;
begin
  Result := Int64(Price) * Qty;
end;

begin
  var Price := 1200;
  if TryStrToInt('3', var Qty) then
    WriteLn($'Total = {Amount(Price, Qty)}')
  else
    WriteLn('Invalid quantity');
end.
```

**What changes**　Declare Qty at the conversion and put the calculation in the output string instead of predeclaring Qty and passing separate output arguments.

**Output**

```text
Total = 3600
```

Execution starts at the final begin. System.SysUtils supplies TryStrToInt. Only a successful conversion calls Amount. The cast occurs before multiplication, and Result returns the product. The interpolated string evaluates the expression in braces. Change '3' to 'three' to reach the fallback. A negative number still parses, so [validate quantities separately](order-form.md). A form unit instead declares its public surface in interface and defines its methods in implementation. Paste only the event body into an existing handler.

[All lumiPascal topics](lumipascal.md)

## Use the calculation on a form

The [calculator](order-form.md) writes to Label1.Caption instead of WriteLn.

[![Price 1200 and quantity 3 give Total = 3600.](assets/order.png)](assets/order.png)

*Price 1200 and quantity 3 give Total = 3600.*
