# Read rows on demand with yield

Consume two values from a sequence that can produce four.

## Compare the two forms

### Generating rows

**Delphi-compatible syntax**

```pascal
for I := 1 to 4 do List.Add(I * 10);
```

**lumiPascal**

```pascal
for I := 1 to 4 do yield I * 10;
```

Early exit skips unused values. Errors and side effects move to iteration time.

[Full comparison](syntax-comparison.md)

## Program

Use a [practice console project](lumipascal.md). Replace its program source with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 148 tokens**

```pascal
program LazyRows;
type
  TCodes = record
    Index: Integer;
    function MoveNext: Boolean;
    function Current: Integer;
  end;

function TCodes.MoveNext: Boolean;
begin
  Inc(Index);
  Result := Index <= 4;
end;

function TCodes.Current: Integer;
begin
  Result := Index * 10;
end;

var
  Codes: TCodes;
  Code: Integer;
begin
  Codes.Index := 0;
  try
    while Codes.MoveNext do
    begin
      Code := Codes.Current;
      WriteLn(Code);
      if Code = 20 then Break;
    end;
  finally
    WriteLn('closed');
  end;
end.
```

**lumiPascal · 87 tokens**

```pascal
program LazyRows;
uses System.Generics.Collections;

function Codes: IEnumerable<Integer>;
begin
  try
    for var I := 1 to 4 do
      yield I * 10;
  finally
    WriteLn('closed');
  end;
end;

begin
  for var Code in Codes do
  begin
    WriteLn(Code);
    if Code = 20 then Break;
  end;
end.
```

**What changes**　Both stop at 20. yield preserves the resume point without a handwritten Index and MoveNext.

**Output**

```text
10
20
closed
```

The body starts when the consumer requests a value. Each yield suspends until the next request. Breaking after 20 runs finally and closes the sequence. Remove the break to include 30 and 40. Handle delayed errors around the consuming loop. Keep yield inside the try part of try..finally and outside exception handlers, nested routines and lambdas.

[All lumiPascal topics](lumipascal.md)
