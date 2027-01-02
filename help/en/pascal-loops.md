# Loops, Break and Continue

Ignore negative readings and stop at zero. Compare a loop that needs only values with one that also records the stopping index.

## Choosing a loop

| Syntax | Meaning |
|---|---|
| `for I := Low(A) to High(A) do` | Use an index to read or replace elements. Use `downto` for reverse order. |
| `for var N in Values do` | Reads elements in order without tracking an index. |
| `while condition do` | Tests before entering the loop and may run zero times. |
| `repeat … until condition` | Executes the body once before testing and stops when the condition is true. |

## Runnable example

Replace the program source in a [console project](lumipascal.md) with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 139 tokens**

```pascal
program Batch;
var
  Values: TArray<Integer>;
  I, Sum, N: Integer;
begin
  Values := TArray<Integer>.Create(3, -1, 4, 0, 9);
  Sum := 0;
  for N in Values do
  begin
    if N = 0 then Break;
    if N < 0 then Continue;
    Sum := Sum + N;
  end;
  I := 0;
  while I < Length(Values) do
  begin
    if Values[I] = 0 then Break;
    Inc(I);
  end;
  WriteLn(Sum, ' ', I);
end.
```

**lumiPascal · 131 tokens**

```pascal
program Batch;
var
  Values: TArray<Integer>;
  I, Sum: Integer;
begin
  Values := [3, -1, 4, 0, 9];
  Sum := 0;
  for var N in Values do
  begin
    if N = 0 then Break;
    if N < 0 then Continue;
    Sum += N;
  end;
  I := 0;
  while I < Length(Values) do
  begin
    if Values[I] = 0 then Break;
    Inc(I);
  end;
  WriteLn(Sum, ' ', I);
end.
```

**What changes**　Declare N at the loop and write the accumulator once. Break and Continue behave the same.

**Output**

```text
7 3
```

## Tracing the exit

The loop adds 3, skips -1 with `Continue` and adds 4. `Break` stops at zero, so 9 never contributes. `Break` exits only the innermost loop.

The second loop tracks index I. Zero is the fourth element, at index 3. Remove zero and the sum is 16 while I is 4. I now equals the length, so `Values[I]` is out of bounds.

In a while loop, ensure `Continue` cannot skip the index update. For a fixed stride, replace a manual `Inc(I, 2)` with `for var I := 0 to High(Values) step 2 do` to keep the stride in the loop header.

**Related topics**　[Conditions, match and loop steps](pascal-choices.md) · [lumiPascal contents](lumipascal.md)
