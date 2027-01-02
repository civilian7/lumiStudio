# Generic types and functions

Read the first element of either an integer or a string array. Supply a fallback for empty input and reuse the same implementation for both types.

## Following the type parameter

| Syntax | Meaning |
|---|---|
| `TBox<T>` | Declares the type parameter T. The chosen argument determines the type of Value. |
| `TBox<Integer>` | A concrete record with an `Integer` field. |
| `First<T>` | Uses the same T for array elements, the fallback and the return value. |
| `First<string>(Names, 'unknown')` | Accepts a string array and a string fallback and returns a string. |

## Runnable example

Replace the program source in a [console project](lumipascal.md) with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 181 tokens**

```pascal
program Containers;
type
  TBox<T> = record
    Value: T;
  end;

type
  TLookup = class
    class function First<T>(const A: TArray<T>; Fallback: T): T; static;
  end;

class function TLookup.First<T>(const A: TArray<T>; Fallback: T): T;
begin
  if Length(A) = 0 then
    Result := Fallback
  else
    Result := A[0];
end;

var
  Box: TBox<Integer>;
  Ids: TArray<Integer>;
  Names: TArray<string>;
begin
  Ids := TArray<Integer>.Create(42, 55);
  Box.Value := TLookup.First<Integer>(Ids, -1);
  WriteLn(Box.Value);
  WriteLn(TLookup.First<string>(Names, 'unknown'));
end.
```

**lumiPascal · 137 tokens**

```pascal
program Containers;
type
  TBox<T> = record
    Value: T;
  end;

function First<T>(const A: TArray<T>; Fallback: T): T;
begin
  if Length(A) = 0 then
    Result := Fallback
  else
    Result := A[0];
end;

var
  Box: TBox<Integer>;
  Ids: TArray<Integer>;
  Names: TArray<string>;
begin
  Ids := [42, 55];
  Box.Value := First<Integer>(Ids, -1);
  WriteLn(Box.Value);
  WriteLn(First<string>(Names, 'unknown'));
end.
```

**What changes**　The Delphi version declares a generic class method. A standalone generic function removes the need for a holder class.

**Output**

```text
42
unknown
```

## Handling empty arrays

Ids has two elements and returns 42. `Names` is a global dynamic array with initial length zero. The length check returns `unknown` without attempting to read an element.

Insert `Names := ['Mina'];` before the final call to print Mina. A string fallback for `First<Integer>` is a type mismatch. Check the argument for T before changing the destination variable.

An unconstrained T does not guarantee class-specific methods. This function uses only length, indexing and assignment. Specify the type explicitly for named arguments, as in `First<Integer>(Ids, Fallback := -1)`.

**Related topics**　[Static arrays, dynamic arrays and copying](pascal-arrays.md) · [lumiPascal contents](lumipascal.md)
