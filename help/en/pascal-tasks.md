# Start a task and await its result

Start work on a separate thread and distinguish argument values from later changes.

## Compare the two forms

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

[Full comparison](syntax-comparison.md)

## Program

Use a [practice console project](lumipascal.md). Replace its program source with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 101 tokens**

```pascal
program Tasks;
uses System.Threading;

function Square(N: Integer): Integer;
begin
  Result := N * N;
end;

var
  N, Input: Integer;
  Job: IFuture<Integer>;
begin
  N := 6;
  Input := N;
  Job := TTask.Future<Integer>(
    function: Integer
    begin
      Result := Square(Input);
    end);
  N := 7;
  WriteLn(Job.Value);
  WriteLn(Square(N));
end.
```

**lumiPascal · 53 tokens**

```pascal
program Tasks;
function Square(N: Integer): Integer => N * N;

begin
  var N := 6;
  var Job := async Square(N);
  N := 7;
  WriteLn(await Job);
  WriteLn(Square(N));
end.
```

**What changes**　Both submit 6. The Delphi version saves it in Input. The async call evaluates the argument at submission. Thread pool and dedicated thread costs differ.

**Output**

```text
36
49
```

The call captures 6 before the caller sets N to 7. Await blocks until the result is available. The block form captures locals by reference. Do not block a UI thread that a worker needs for synchronized UI updates. Handle worker errors around await. Each async starts a thread. For many small tasks consider a [parallel loop](pascal-workers.md). This example targets Windows.

[All lumiPascal topics](lumipascal.md)
