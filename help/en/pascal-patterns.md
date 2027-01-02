# Type patterns, member patterns and when guards

Classify a parcel by presence, type and weight. Test the exact boundary of 20 and the invalid value zero separately.

## Reading a pattern

| Syntax | Meaning |
|---|---|
| `nil` | Matches an absent object, distinct from one weighing zero. |
| `TParcel (Weight: > 20)` | Requires a compatible `TParcel` object and a `Weight` greater than 20. |
| `TParcel (Weight: var W) when W > 0` | Binds the member to W and evaluates the guard. A false guard continues to the next branch. |
| `else` | Handles unrelated object types and unmatched weights. |

## Runnable example

Replace the program source in a [console project](lumipascal.md) with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 198 tokens**

```pascal
program Parcels;
type
  TParcel = class
    Weight: Integer;
  end;

function Rate(Item: TObject): string;
var
  W: Integer;
begin
  if Item = nil then
    Result := 'missing'
  else if Item is TParcel then
  begin
    W := TParcel(Item).Weight;
    if W > 20 then Result := 'heavy'
    else if W > 0 then Result := 'standard'
    else Result := 'check';
  end
  else
    Result := 'check';
end;

var
  P: TParcel;
begin
  P := TParcel.Create;
  try
    WriteLn(Rate(nil));
    P.Weight := 21;
    WriteLn(Rate(P));
    P.Weight := 20;
    WriteLn(Rate(P));
    P.Weight := 0;
    WriteLn(Rate(P));
  finally
    P.Free;
  end;
end.
```

**lumiPascal · 144 tokens**

```pascal
program Parcels;
type
  TParcel = class
    Weight: Integer;
  end;

function Rate(Item: TObject): string;
begin
  Result := match Item of
    nil: 'missing';
    TParcel (Weight: > 20): 'heavy';
    TParcel (Weight: var W) when W > 0: 'standard';
    else 'check';
end;

begin
  var P := autofree TParcel.Create;
  WriteLn(Rate(nil));
  P.Weight := 21;
  WriteLn(Rate(P));
  P.Weight := 20;
  WriteLn(Rate(P));
  P.Weight := 0;
  WriteLn(Rate(P));
end.
```

**What changes**　Combine type and weight in a pattern instead of casting and nesting conditions. The first match wins.

**Output**

```text
missing
heavy
standard
check
```

## Compared with traditional Pascal

Traditional Pascal tests `Item is TParcel` and then reads `TParcel(Item).Weight` through a cast. A member pattern combines the type and value checks without repeating that cast.

Both weight rules accept 21, but the first match wins and returns `heavy`. Exactly 20 returns standard. Zero belongs to an existing object yet fails the positive guard, so it returns check. Reverse the two `TParcel` branches and 21 also becomes standard.

For a single check use `if Item is TParcel (Weight: > 20) var P then`. If a property getter changes data, read the value separately so branch order cannot introduce unwanted side effects.

**Related topics**　[Conditions, match and loop steps](pascal-choices.md) · [lumiPascal contents](lumipascal.md)
