# Value, const, var and out parameters

Return success from a reservation function and report remaining inventory through an out parameter. Use `var` to update the caller’s stock.

## Parameter modes

| Syntax | Meaning |
|---|---|
| `Qty: Integer` | Passes a value. Assigning to `Qty` does not change the caller’s integer. |
| `const Qty: Integer` | Prevents assignment to `Qty`. For an object, this does not freeze its internal state. |
| `var Stock: Integer` | Reads and updates the caller’s variable. A literal or calculated value cannot be passed. |
| `out Remaining: Integer` | Do not rely on the previous value. Assign a result on every normal return path. |

## Runnable example

Replace the program source in a [console project](lumipascal.md) with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 127 tokens**

```pascal
program Inventory;
function Reserve(var Stock: Integer; const Qty: Integer;
  out Remaining: Integer): Boolean;
begin
  Result := (Qty > 0) and (Qty <= Stock);
  if Result then Stock := Stock - Qty;
  Remaining := Stock;
end;

var
  Count, Left, Rest: Integer;
begin
  Count := 5;
  if Reserve(Count, 3, Left) then
    WriteLn('OK ', Left);
  if not Reserve(Count, 4, Rest) then
    WriteLn('NO ', Rest);
  WriteLn(Count);
end.
```

**lumiPascal · 117 tokens**

```pascal
program Inventory;
function Reserve(var Stock: Integer; const Qty: Integer;
  out Remaining: Integer): Boolean;
begin
  Result := (Qty > 0) and (Qty <= Stock);
  if Result then Stock -= Qty;
  Remaining := Stock;
end;

begin
  var Count := 5;
  if Reserve(Count, 3, var Left) then
    WriteLn('OK ', Left);
  if not Reserve(Count, 4, var Rest) then
    WriteLn('NO ', Rest);
  WriteLn(Count);
end.
```

**What changes**　The Delphi version declares both outputs up front. Inline var infers their types from the out parameters at the calls.

**Output**

```text
OK 2
NO 2
2
```

## Two meanings of var

In the declaration, `var Stock` selects a passing mode. At the call site, `var Left` declares a result variable. Traditional Pascal declares `Left: Integer` first and calls `Reserve(Count, 3, Left)`. Inline declarations avoid repeating the type.

The first call reserves three of five items and leaves `Count` at 2. The next request for four fails. This function assigns `Remaining` even on failure, so `Rest` can be printed. Check that guarantee before reading other functions’ outputs.

Remove `var` from `Stock`. The first call now changes a copy and the second starts with five items again. Verify that the final line changes to 5.

**Related topics**　[Tuples, named arguments and lambdas](pascal-routines.md) · [lumiPascal contents](lumipascal.md)
