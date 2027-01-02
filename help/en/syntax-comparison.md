# Traditional and extended Pascal compared

Compare common Pascal idioms with alternatives available in lumiPascal. Some features also exist in other dialects or versions. These are **fragments**. Use the linked exercises for complete programs.

A free order and an unknown delivery fee need distinct states. A nullable value keeps the amount and its presence together.

[Measurement method and timings](pascal-measurements.md)

## Missing versus free delivery

### Delphi-compatible syntax

```pascal
program ClassicFee;
var
  HasFee: Boolean;
  Fee, Payable: Integer;
begin
  HasFee := False;
  Fee := 0;
  if HasFee then
    Payable := Fee
  else
    Payable := 500;
  WriteLn(Payable);
end.
```

### lumiPascal

```pascal
program OptionalFee;
begin
  var Fee: Integer? := nil;
  WriteLn(Fee ?? 500);
end.
```

Both print 500. Set HasFee to True in the first and replace nil with zero in the second. Both now print zero.

## Local variables and strings

### Declaring an output argument

**Delphi-compatible syntax**

```pascal
var Qty: Integer; … TryStrToInt(S, Qty)
```

**lumiPascal**

```pascal
TryStrToInt(S, var Qty)
```

Declare the output at the call. Read Qty only on success.

### String interpolation

**Delphi-compatible syntax**

```pascal
'Total = ' + IntToStr(Sum)
```

**lumiPascal**

```pascal
$'Total = {Sum}'
```

Read the text in display order. Currency formatting still needs an explicit choice.

[Program structure and first run](pascal-basics.md)

## Type and lifetime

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

[Variables, inference and lifetime](pascal-variables.md)

## Branches and loops

### Conditional assignment

**Delphi-compatible syntax**

```pascal
if Ok then N := 1 else N := 0;
```

**lumiPascal**

```pascal
N := if Ok then 1 else 0;
```

The destination appears once.

### Choosing between two values

**Delphi-compatible syntax**

```pascal
if Ok then N := 1 else N := 0;
```

**lumiPascal**

```pascal
N := Ok ? 1 : 0;
```

Useful for two short values. Prefer if or match for long branches.

### Ranges and guards

**Delphi-compatible syntax**

```pascal
if (N >= 10) and (N <= 19) then S := 'M' else S := '-';
```

**lumiPascal**

```pascal
S := match N of 10..19: 'M'; else '-';
```

Keep bounds together. The first matching branch wins.

### Loop steps

**Delphi-compatible syntax**

```pascal
I := 1; while I <= 7 do begin Add(I); Inc(I, 2); end;
```

**lumiPascal**

```pascal
for I := 1 to 7 step 2 do Add(I);
```

The step cannot be forgotten. Do not rely on the final counter value.

### Accumulation

**Delphi-compatible syntax**

```pascal
Sum := Sum + I;
```

**lumiPascal**

```pascal
Sum += I;
```

Write the target once. This does not make updates atomic.

[Conditions, match and loop steps](pascal-choices.md)

## Missing values

### Tracking a missing value

**Delphi-compatible syntax**

```pascal
Fee: Integer; HasFee: Boolean;
```

**lumiPascal**

```pascal
Fee: Integer?;
```

Keep absence and value together so zero remains a valid amount.

### Safe member access

**Delphi-compatible syntax**

```pascal
if Order = nil then N := 500 else N := Order.Fee;
```

**lumiPascal**

```pascal
N := Order?.Fee ?? 500;
```

Avoid repeated access and preserve a valid zero fee.

### Reading a fallback

**Delphi-compatible syntax**

```pascal
if HasFee then N := Fee else N := 500;
```

**lumiPascal**

```pascal
N := Fee ?? 500;
```

Evaluate the fallback only when needed without changing Fee.

### Assigning a fallback

**Delphi-compatible syntax**

```pascal
if not HasFee then begin Fee := 500; HasFee := True; end;
```

**lumiPascal**

```pascal
Fee ??= 500;
```

Update both value and state only when missing.

[Missing values and safe navigation](pascal-missing.md)

## Collections and ranges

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

[Lists, dictionaries and slices](pascal-sequences.md)

## Routines and arguments

### Returning two values

**Delphi-compatible syntax**

```pascal
ReadPair(P, N);
```

**lumiPascal**

```pascal
var (P, N) := Split;
```

A tuple result groups two outputs. Order still matters.

### Named arguments

**Delphi-compatible syntax**

```pascal
Total(P, N)
```

**lumiPascal**

```pascal
Total(Qty := N, Price := P)
```

Make the roles of same-typed arguments visible.

### Expression-bodied functions

**Delphi-compatible syntax**

```pascal
function Twice(X: Integer): Integer; begin Result := X * 2; end;
```

**lumiPascal**

```pascal
function Twice(X: Integer): Integer => X * 2;
```

Keep a short expression near the signature. Use a full body for validation.

### Anonymous functions

**Delphi-compatible syntax**

```pascal
function(X: Integer): Integer begin Result := X - 100; end
```

**lumiPascal**

```pascal
X => X - 100
```

The target signature supplies parameter and result types.

[Tuples, named arguments and lambdas](pascal-routines.md)

## Records and objects

### Copying a record

**Delphi-compatible syntax**

```pascal
Q := P; Q.X := P.X + 1;
```

**lumiPascal**

```pascal
Q := P with (X := P.X + 1);
```

Make changed fields visible. A class instance is updated in place.

### Object initialization

**Delphi-compatible syntax**

```pascal
Btn := TButton.Create(Self); Btn.Parent := Panel; Btn.Caption := 'Save';
```

**lumiPascal**

```pascal
Btn := TButton.Create(Self) with (Parent := Panel, Caption := 'Save');
```

Group assignments and clean up a newly created instance on initializer failure.

### Automatic properties

**Delphi-compatible syntax**

```pascal
FFee: Integer; property Fee: Integer read FFee write FFee;
```

**lumiPascal**

```pascal
property Fee: Integer;
```

Avoid managing a trivial backing field. Use a setter for validation.

### Record comparison

**Delphi-compatible syntax**

```pascal
(P.X = Q.X) and (P.Y = Q.Y)
```

**lumiPascal**

```pascal
P = Q
```

Field equality includes new fields. Check that all fields should count.

### Type and property tests

**Delphi-compatible syntax**

```pascal
if Sender is TEdit then if TEdit(Sender).Text = '' then TEdit(Sender).SetFocus;
```

**lumiPascal**

```pascal
if Sender is TEdit (Text: '') var E then E.SetFocus;
```

Bind the checked object once instead of repeatedly casting it.

[Records, object initializers and properties](pascal-records.md)

## Resource cleanup

### List lifetime

**Delphi-compatible syntax**

```pascal
L := TStringList.Create; try Use(L); finally L.Free; end;
```

**lumiPascal**

```pascal
var L := autofree TStringList.Create; Use(L);
```

Declare cleanup at acquisition. Lifetime extends to block exit.

### Deferred cleanup

**Delphi-compatible syntax**

```pascal
try Process; finally CloseFile(F); end;
```

**lumiPascal**

```pascal
defer CloseFile(F); Process;
```

Register after opening. Calls run in reverse order and read arguments at exit.

[Resource cleanup with autofree and defer](pascal-cleanup.md)

## Exceptions and diagnostics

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

[Exception filters and caller details](pascal-failures.md)

## Lazy iteration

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

[Read rows on demand with yield](pascal-lazyrows.md)

## Background tasks

### Awaiting a result

**Delphi-compatible syntax**

```pascal
Job := TTask.Future<Integer>(function: Integer begin Result := Square(6); end); N := Job.Value;
```

**lumiPascal**

```pascal
var Job := async Square(6); N := await Job;
```

Separate start and join to overlap useful work. Immediate waiting adds overhead.

[Start a task and await its result](pascal-tasks.md)

## Parallel work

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

[Parallel loops and shared state](pascal-workers.md)
