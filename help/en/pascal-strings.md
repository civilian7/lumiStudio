# String literals, interpolation and multiline text

Print a product name, a calculated total and a multiline SQL string. This program does not connect to a database or execute a query.

## Writing string literals

| Syntax | Meaning |
|---|---|
| `'Lee''s book'` | Two consecutive quotes inside an ordinary literal represent one quote. |
| `$'{Qty * 1200}'` | Evaluates the expression in braces and inserts its value. |
| `'''` | Delimits multiline text on separate lines. Keep single quotes inside the text as written. |
| `#13#10` | Specifies carriage return and line feed as character codes. |

## Runnable example

Replace the program source in a [console project](lumipascal.md) with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 71 tokens**

```pascal
program Receipt;
const
  Query = 'SELECT ''book'''#13#10'FROM goods';
var
  Title: string;
  Qty: Integer;
begin
  Title := 'Lee''s book';
  Qty := 3;
  WriteLn(Title, ': ', Qty * 1200);
  WriteLn(Query);
end.
```

**lumiPascal · 61 tokens**

```pascal
program Receipt;
const
  Query = '''
    SELECT 'book'
    FROM goods
    ''';
begin
  var Title := 'Lee''s book';
  var Qty := 3;
  WriteLn($'{Title}: {Qty * 1200}');
  WriteLn(Query);
end.
```

**What changes**　Multiline text preserves the SQL layout with fewer escapes. Interpolation shows exactly where the calculation appears.

**Output**

```text
Lee's book: 3600
SELECT 'book'
FROM goods
```

## What to check in the output

The first line contains one apostrophe. Set `Qty` to 4 and the amount becomes 4800. Interpolation keeps the display order visible where traditional Pascal uses `Title + ': ' + IntToStr(Qty * 1200)`.

The closing delimiter sets the indentation baseline. Add two spaces before FROM and those two spaces remain. Print markers around the string to inspect leading spaces and trailing line breaks.

Use interpolation for display text. Pass user input to SQL through query parameters. Format dates and amounts explicitly before inserting them when the output requires a particular format.

## Displaying a Variant and Null

When `X` is a `Variant`, `$'{X}'` inserts the value it holds. If `X` is `Null`, it inserts no characters. The brackets below make the empty result visible.

**Delphi-compatible syntax**

```pascal
program ShowValue;
uses System.Variants;
var
  X: Variant;
begin
  X := 5;
  WriteLn('[', VarToStr(X), ']');
  X := Null;
  WriteLn('[', VarToStr(X), ']');
end.
```

**lumiPascal**

```pascal
program ShowValue;
uses System.Variants;
var
  X: Variant;
begin
  X := 5;
  WriteLn($'[{X}]');
  X := Null;
  WriteLn($'[{X}]');
end.
```

**Output from both programs**

```text
[5]
[]
```

Interpolation handles both values without an explicit `VarToStr` call. Direct output also differs between compilers. When `X` holds `Null`, Delphi raises an exception for `WriteLn(X)`. In lumiPascal, `WriteLn(X)` writes only a line break.

**Related topics**　[Lists, dictionaries and slices](pascal-sequences.md) · [lumiPascal contents](lumipascal.md)
