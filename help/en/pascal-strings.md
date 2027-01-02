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

## Find a byte position with Pos

When you search a `UTF8String`, `RawByteString` or `AnsiString` for Unicode text, lumiPascal counts bytes from 1 for both the result and the optional `Offset` argument. A missing match returns 0.

```pascal
program FindByte;
var
  Data: UTF8String;
  Needle: UnicodeString;
  P: Integer;
begin
  Data := '가한A가';
  Needle := 'A';
  P := Pos(Needle, Data);
  WriteLn(P);
  if P > 0 then
    WriteLn(Copy(Data, P, 1));
end.
```

**lumiPascal** prints `7` and then `A`. Each Korean character before `A` occupies three UTF-8 bytes. You can pass the result directly to `Copy` or `Delete` on the same byte string.

**Delphi** converts the searched string to UTF-16 for this combination of types, so `Pos` returns `3`. Using 3 as a byte index would split the first character. For a UTF-16 index in lumiPascal, use `Pos(Needle, UnicodeString(Data))` and slice the converted string.

## Read a UTF-8 line with ReadLn

Save a line such as `Café 한글` in a UTF-8 file named `message.txt` in the working directory. Set the file's code page after `Assign` and before `Reset`.

```pascal
program ReadMessage;
var
  F: Text;
  Line: string;
begin
  Assign(F, 'message.txt');
  SetTextCodePage(F, CP_UTF8);
  Reset(F);
  try
    if not Eof(F) then
    begin
      ReadLn(F, Line);
      WriteLn(Line);
    end;
  finally
    Close(F);
  end;
end.
```

`ReadLn(F, Line)` decodes the text using the file's code page. Characters outside the system code page survive in the Unicode string. For a different file encoding, specify its code page instead of `CP_UTF8`.

**Related topics**　[Lists, dictionaries and slices](pascal-sequences.md) · [lumiPascal contents](lumipascal.md)
