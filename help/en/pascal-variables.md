# Variables, inference and lifetime

Declare a variable near its first use and compare local scope with persistent storage.

## Compare the two forms

### Type inference

**Delphi-compatible syntax**

```pascal
var Price: Integer;
```

**lumiPascal**

```pascal
var Price := 1200;
```

Keep initialization close to use. Specify Int64 when width matters.

### Reusing a type

**Delphi-compatible syntax**

```pascal
B: Integer;
```

**lumiPascal**

```pascal
B: Type(A);
```

B follows changes to the static type of A without copying its value.

### Getting an identifier name

**Delphi-compatible syntax**

```pascal
'Price'
```

**lumiPascal**

```pascal
NameOf(Price)
```

The compiler checks the name. Keep translated labels separate.

### Swapping values

**Delphi-compatible syntax**

```pascal
Tmp := A; A := B; B := Tmp;
```

**lumiPascal**

```pascal
SwapValues(A, B);
```

Avoid a temporary and ordering mistakes. Both types must match.

### Persistent local state

**Delphi-compatible syntax**

```pascal
var Ticket: Integer = 100;
```

**lumiPascal**

```pascal
static Ticket := 100;
```

Keep state private to the routine between calls. Threads still share it.

### Thread-local state

**Delphi-compatible syntax**

```pascal
threadvar Ticket: Integer;
```

**lumiPascal**

```pascal
threadstatic Ticket := 0;
```

Keep per-thread state local to a routine. Values are not globally unique.

[Full comparison](syntax-comparison.md)

## Program

Use a [practice console project](lumipascal.md). Replace its program source with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 100 tokens**

```pascal
program Variables;
var
  Ticket: Integer = 100;
  A, B, Temp: Integer;

function NextTicket: Integer;
begin
  Inc(Ticket);
  Result := Ticket;
end;

begin
  A := 7;
  B := 3;
  Temp := A;
  A := B;
  B := Temp;
  WriteLn('A=', A, ' B=', B);
  WriteLn(NextTicket);
  WriteLn(NextTicket);
end.
```

**lumiPascal · 88 tokens**

```pascal
program Variables;
function NextTicket: Integer;
begin
  static Ticket := 100;
  Inc(Ticket);
  Result := Ticket;
end;

begin
  var A := 7;
  var B: Type(A) := 3;
  SwapValues(A, B);
  WriteLn(NameOf(A), '=', A, ' B=', B);
  WriteLn(NextTicket);
  WriteLn(NextTicket);
end.
```

**What changes**　Moving Ticket inside the function keeps other routines from changing it. SwapValues removes the temporary and NameOf checks the identifier at compile time.

**Output**

```text
A=3 B=7
101
102
```

Type(A) uses the static type without copying A. NameOf(A) checks the declaration and returns its name. SwapValues exchanges two writable variables of the same type. Replace static with var to get 101 twice. A static local retains its value between calls and is shared. A threadstatic local retains a separate value per thread, so it cannot guarantee unique global ticket numbers. Use explicit Int64 for wide products.

[All lumiPascal topics](lumipascal.md)
