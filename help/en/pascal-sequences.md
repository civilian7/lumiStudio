# Lists, dictionaries and slices

Build an array with two sentinel values, then keep only the inner elements.

## Compare the two forms

### List initialization

**Delphi-compatible syntax**

```pascal
L := TList<Integer>.Create; L.Add(1); L.Add(2);
```

**lumiPascal**

```pascal
var L: TList<Integer> := [1, 2];
```

See all initial values together. Both lists need an owner.

### Key and value pairs

**Delphi-compatible syntax**

```pascal
D := TDictionary<string, Integer>.Create; D.Add('http', 80);
```

**lumiPascal**

```pascal
var D: TDictionary<string, Integer> := ['http': 80];
```

Read the mapping directly. Manage dictionary lifetime separately.

### Spreading elements

**Delphi-compatible syntax**

```pascal
SetLength(B, Length(A)+1); B[0] := 0; for I := 0 to High(A) do B[I+1] := A[I];
```

**lumiPascal**

```pascal
var B: TArray<Integer> := [0, ..A];
```

Avoid manual lengths and offsets. A new array still costs a copy.

### Indexing from the end

**Delphi-compatible syntax**

```pascal
A[High(A)]
```

**lumiPascal**

```pascal
A[^1]
```

Express distance from the end. Check empty input first.

### Slicing a range

**Delphi-compatible syntax**

```pascal
Copy(A, 1, 3)
```

**lumiPascal**

```pascal
A[1..3]
```

Specify both inclusive endpoints for a dynamic array.

[Full comparison](syntax-comparison.md)

## Program

Use a [practice console project](lumipascal.md). Replace its program source with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 211 tokens**

```pascal
program Sequences;
uses System.SysUtils, System.Generics.Collections;
var
  Ids: TList<Integer>;
  Items, Core: TArray<Integer>;
  I, Id: Integer;
  FileName: string;
begin
  Ids := TList<Integer>.Create;
  try
    Ids.Add(10);
    Ids.Add(20);
    Ids.Add(30);
    SetLength(Items, Ids.Count + 2);
    Items[0] := 0;
    for I := 0 to Ids.Count - 1 do
      Items[I + 1] := Ids[I];
    Items[High(Items)] := 99;
    Core := Copy(Items, 1, Length(Items) - 2);
    for Id in Core do WriteLn(Id);
    FileName := 'bill.pdf';
    WriteLn(Copy(FileName, Length(FileName) - 3, 4));
  finally
    Ids.Free;
  end;
end.
```

**lumiPascal · 100 tokens**

```pascal
program Sequences;
uses System.SysUtils, System.Generics.Collections;

begin
  var Ids: TList<Integer> := autofree [10, 20, 30];
  var Items: TArray<Integer> := [0, ..Ids, 99];
  var Core := Items[1..^2];
  for var Id in Core do
    WriteLn(Id);
  var FileName := 'bill.pdf';
  WriteLn(FileName[^4..]);
end.
```

**What changes**　Spread and slice expressions replace manual sizing and offsets. Creating new arrays still costs memory and time.

**Output**

```text
10
20
30
.pdf
```

The target type selects a list or array. A dictionary instead accepts key and value pairs such as ['http': 80]. The spread ..Ids inserts each element. The inclusive slice 1..^2 excludes both sentinels. Dynamic arrays start at zero and strings at one. Check lengths before indexing from the end. For variable extension lengths use ExtractFileExt.

[All lumiPascal topics](lumipascal.md)
