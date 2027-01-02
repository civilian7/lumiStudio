# Conditions, match and loop steps

Sum every other integer, classify the result, then use a conditional expression for parity.

## Compare the two forms

### Conditional assignment

**Delphi-compatible syntax**

```pascal
if Ok then N := 1 else N := 0;
```

**lumiPascal**

```pascal
N := if Ok then 1 else 0;
```

The destination appears once.

### Choosing between two values

**Delphi-compatible syntax**

```pascal
if Ok then N := 1 else N := 0;
```

**lumiPascal**

```pascal
N := Ok ? 1 : 0;
```

Useful for two short values. Prefer if or match for long branches.

### Ranges and guards

**Delphi-compatible syntax**

```pascal
if (N >= 10) and (N <= 19) then S := 'M' else S := '-';
```

**lumiPascal**

```pascal
S := match N of 10..19: 'M'; else '-';
```

Keep bounds together. The first matching branch wins.

### Loop steps

**Delphi-compatible syntax**

```pascal
I := 1; while I <= 7 do begin Add(I); Inc(I, 2); end;
```

**lumiPascal**

```pascal
for I := 1 to 7 step 2 do Add(I);
```

The step cannot be forgotten. Do not rely on the final counter value.

### Accumulation

**Delphi-compatible syntax**

```pascal
Sum := Sum + I;
```

**lumiPascal**

```pascal
Sum += I;
```

Write the target once. This does not make updates atomic.

[Full comparison](syntax-comparison.md)

## Program

Use a [practice console project](lumipascal.md). Replace its program source with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 134 tokens**

```pascal
program Choices;
var
  Sum, I: Integer;
  Band: string;
begin
  Sum := 0;
  I := 1;
  while I <= 7 do
  begin
    Sum := Sum + I;
    Inc(I, 2);
  end;
  case Sum of
    0..9: Band := 'small';
    10..19: Band := 'medium';
    else Band := 'large';
  end;
  WriteLn(Sum, ' ', Band);
  if Sum mod 2 = 0 then
    WriteLn('even')
  else
    WriteLn('odd');
end.
```

**lumiPascal · 94 tokens**

```pascal
program Choices;
begin
  var Sum := 0;
  for var I := 1 to 7 step 2 do
    Sum += I;
  var Band := match Sum of
    0..9: 'small';
    10..19: 'medium';
    else 'large';
  WriteLn(Sum, ' ', Band);
  WriteLn(if Sum mod 2 = 0 then 'even' else 'odd');
end.
```

**What changes**　step keeps the stride in the loop header. match returns a value instead of repeating the assignment to Band. See the benchmark for the cost of the two branching styles.

**Output**

```text
16 medium
even
```

The loop visits 1, 3, 5 and 7. Use a positive step even for downto. The interval is evaluated once. += accumulates the sum. Match takes the first matching inclusive range, so put narrower ranges first. Only the selected if expression is evaluated. Reduce the upper bound to 5 for 9 small and odd. See [type guards](language-guide.md) for matching properties.

[All lumiPascal topics](lumipascal.md)
