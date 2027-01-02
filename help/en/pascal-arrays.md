# Static arrays, dynamic arrays and copying

Keep a snapshot before editing inventory. Compare what happens when you assign an array to a second variable and edit one element.

## Bounds and storage

| Syntax | Meaning |
|---|---|
| `array[1..3] of Integer` | A fixed array with indices 1, 2 and 3. |
| `TArray<Integer>` | A dynamic array with a variable length and a lower bound of zero. |
| `Low(A), High(A)` | Return the first and last index. `Length` counts elements. |
| `Copy(Live, 0, Length(Live))` | Copies all elements to a new array. The third argument is a count. |

## Runnable example

Replace the program source in a [console project](lumipascal.md) with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 155 tokens**

```pascal
program Snapshots;
type
  TWeek = array[1..3] of Integer;
var
  A, B: TWeek;
  Live, AliasData, Snapshot: TArray<Integer>;
begin
  A[1] := 10;
  B := A;
  B[1] := 20;
  Live := TArray<Integer>.Create(10, 11, 12);
  AliasData := Live;
  Snapshot := Copy(Live, 0, Length(Live));
  AliasData[0] := 30;
  WriteLn(A[1], ' ', B[1]);
  WriteLn(Live[0], ' ', Snapshot[0]);
  WriteLn(Low(A), ' ', Low(Live));
end.
```

**lumiPascal · 150 tokens**

```pascal
program Snapshots;
type
  TWeek = array[1..3] of Integer;
var
  A, B: TWeek;
  Live, AliasData, Snapshot: TArray<Integer>;
begin
  A[1] := 10;
  B := A;
  B[1] := 20;
  Live := [10, 11, 12];
  AliasData := Live;
  Snapshot := Copy(Live, 0, Length(Live));
  AliasData[0] := 30;
  WriteLn(A[1], ' ', B[1]);
  WriteLn(Live[0], ' ', Snapshot[0]);
  WriteLn(Low(A), ' ', Low(Live));
end.
```

**What changes**　The literal infers the element type from its destination. Assignment still shares dynamic array storage.

**Output**

```text
10 20
30 10
1 0
```

## When edits affect the original

`B := A` copies the static array elements. `A[1]` remains 10 after editing `B[1]`. `AliasData := Live` shares the dynamic array, so editing `AliasData[0]` changes `Live[0]` to 30.

`Snapshot` retains 10 because `Copy` created separate storage. Replace it with `Snapshot := Live` and the second line becomes `30 30`. For objects, `Copy` duplicates references only. Clone each object to preserve its internal state.

`High` is -1 for an empty dynamic array. Check that `Length` is positive before reading the last item. The inclusive slice `Live[0..1]` selects the same two items as `Copy(Live, 0, 2)`.

**Related topics**　[Lists, dictionaries and slices](pascal-sequences.md) · [lumiPascal contents](lumipascal.md)
