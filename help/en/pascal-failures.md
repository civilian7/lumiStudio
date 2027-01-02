# Exception filters and caller details

Use two handlers for one exception type and distinguish empty from malformed input.

## Compare the two forms

### Shared exception handlers

**Delphi-compatible syntax**

```pascal
on EFirst do Recover; on ESecond do Recover;
```

**lumiPascal**

```pascal
on EFirst, ESecond do Recover;
```

Maintain one recovery action.

### Exception filters

**Delphi-compatible syntax**

```pascal
on E: EConvertError do if Text = '' then EmptyInput else raise;
```

**lumiPascal**

```pascal
on E: EConvertError when Text = '' do EmptyInput;
```

A false guard tries the next handler. A re-raise leaves the block.

### Caller information

**Delphi-compatible syntax**

```pascal
Trace('saved', 'Store', 42);
```

**lumiPascal**

```pascal
Trace('saved');
```

CallerMemberName and CallerLineNumber defaults track source changes.

[Full comparison](syntax-comparison.md)

## Program

Use a [practice console project](lumipascal.md). Replace its program source with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 97 tokens**

```pascal
program Failures;
uses System.SysUtils;

procedure ReadNumber(const Text: string);
var
  N: Integer;
begin
  try
    N := StrToInt(Text);
    WriteLn(N);
  except
    on E: EConvertError do
      if Text = '' then WriteLn('empty')
      else WriteLn('invalid');
  end;
end;

begin
  ReadNumber('');
  ReadNumber('ABC');
  ReadNumber('42');
end.
```

**lumiPascal · 92 tokens**

```pascal
program Failures;
uses System.SysUtils;

procedure ReadNumber(const Text: string);
begin
  try
    var N := StrToInt(Text);
    WriteLn(N);
  except
    on E: EConvertError when Text = '' do WriteLn('empty');
    on EConvertError do WriteLn('invalid');
  end;
end;

begin
  ReadNumber('');
  ReadNumber('ABC');
  ReadNumber('42');
end.
```

**What changes**　Delphi branches inside one handler. A false when guard lets the next handler run, keeping the two error cases separate.

**Output**

```text
empty
invalid
42
```

A false guard continues to the next handler. Place specific guards before general ones. Other exceptions propagate. For ordinary validation prefer TryStrToInt. Defaults such as CallerMemberName and CallerLineNumber capture the call site when the caller omits the corresponding arguments. Check file paths before sharing logs. See [debugging](debugging.md).

[All lumiPascal topics](lumipascal.md)
