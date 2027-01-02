# Parallel loops and shared state

Use two workers to fill four independent array slots.

## Compare the two forms

### Parallel iterations

**Delphi-compatible syntax**

```pascal
TParallel.&For(1, 4, procedure(I: Integer) begin Slots[I] := I * I; end);
```

**lumiPascal**

```pascal
for parallel (2) var I := 1 to 4 do Slots[I] := I * I;
```

Distribute independent work. Order is unspecified and small loops can be slower.

### Lock scope

**Delphi-compatible syntax**

```pascal
EnterCriticalSection(CS); try Inc(N); finally LeaveCriticalSection(CS); end;
```

**lumiPascal**

```pascal
lock(CS) do Inc(N);
```

Pair entry and exit automatically. Initialize and finalize the explicit critical section separately.

[Full comparison](syntax-comparison.md)

## Program

Use a [practice console project](lumipascal.md). Replace its program source with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 95 tokens**

```pascal
program Workers;
uses System.Threading;
var
  Slots: array[1..4] of Integer;
  Sum, I: Integer;
begin
  TParallel.&For(1, 4,
    procedure(Index: Integer)
    begin
      Slots[Index] := Index * Index;
    end);
  Sum := 0;
  for I := 1 to 4 do
    Sum := Sum + Slots[I];
  WriteLn(Sum);
end.
```

**lumiPascal · 77 tokens**

```pascal
program Workers;
var
  Slots: array[1..4] of Integer;
begin
  for parallel (2) var I := 1 to 4 do
    Slots[I] := I * I;
  var Sum := 0;
  for var I := 1 to 4 do
    Sum += Slots[I];
  WriteLn(Sum);
end.
```

**What changes**　The loop expresses parallelism and the worker count without a callback to TParallel.For. Scheduling can differ. Four iterations illustrate syntax, not throughput.

**Output**

```text
30
```

The loop does not guarantee iteration order. Each worker writes to a distinct slot and all iterations finish before the sequential sum starts. A shared read-modify-write operation such as Sum += I * I needs synchronization. Use a common lock or independent storage. For dependent iterations or tiny workloads a sequential loop can be simpler and faster.

[All lumiPascal topics](lumipascal.md)
