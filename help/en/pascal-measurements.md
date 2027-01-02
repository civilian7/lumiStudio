# Code tokens and execution time

Across 22 pairs of console programs, lumiPascal used **24.5% fewer code tokens**. In a separate three-way integer classification test, `match` took **about 27% longer** than `case`. Code length and execution time measure different things.

## AI-generated code tokens

| Example | Delphi-compatible | lumiPascal | Saved |
|---|---:|---:|---:|
| [Program structure and first run](pascal-basics.md) | 91 | 86 | 5 |
| [Variables, inference and lifetime](pascal-variables.md) | 100 | 88 | 12 |
| [Conditions, match and loop steps](pascal-choices.md) | 134 | 94 | 40 |
| [Missing values and safe navigation](pascal-missing.md) | 177 | 92 | 85 |
| [Lists, dictionaries and slices](pascal-sequences.md) | 211 | 100 | 111 |
| [Tuples, named arguments and lambdas](pascal-routines.md) | 127 | 94 | 33 |
| [Records, object initializers and properties](pascal-records.md) | 105 | 90 | 15 |
| [Resource cleanup with autofree and defer](pascal-cleanup.md) | 91 | 66 | 25 |
| [Exception filters and caller details](pascal-failures.md) | 97 | 92 | 5 |
| [Read rows on demand with yield](pascal-lazyrows.md) | 148 | 87 | 61 |
| [Start a task and await its result](pascal-tasks.md) | 101 | 53 | 48 |
| [Parallel loops and shared state](pascal-workers.md) | 95 | 77 | 18 |
| [String literals, interpolation and multiline text](pascal-strings.md) | 71 | 61 | 10 |
| [Loops, Break and Continue](pascal-loops.md) | 139 | 131 | 8 |
| [Value, const, var and out parameters](pascal-params.md) | 127 | 117 | 10 |
| [Overloads, defaults and named arguments](pascal-overloads.md) | 104 | 96 | 8 |
| [Class inheritance and virtual methods](pascal-classes.md) | 135 | 128 | 7 |
| [Implementing interfaces and reference counting](pascal-interfaces.md) | 134 | 127 | 7 |
| [Type patterns, member patterns and when guards](pascal-patterns.md) | 198 | 144 | 54 |
| [Static arrays, dynamic arrays and copying](pascal-arrays.md) | 155 | 150 | 5 |
| [Generic types and functions](pascal-generics.md) | 181 | 137 | 44 |
| [lumiPascal workshop • Orders and delivery](language-guide.md) | 432 | 269 | 163 |
| **Total** | **3,153** | **2,379** | **774** |

Changing a single array initializer saves five tokens. In the order workshop, replacing a copy loop, fee flag and cleanup code saves 163. Open an example to compare the two sources.

Count each program separately with LF line endings and surrounding whitespace removed. Exclude prose and Markdown fences. In Python use `len(tiktoken.get_encoding("o200k_base").encode(source.strip()))`. Results depend on the model, tokenizer and coding style.

**Cost estimate**　At a price P per million output tokens, generating each program once saves `774 × P / 1,000,000` on code output. This excludes prompts, reasoning, explanations, retries and caching. Use actual model usage records for billing.

## Timing case and match

Both functions classify integers into 0–9, 10–19 and all other values, returning 1, 2 and 3 respectively. The timed region excludes formatting and console I/O. MoonCompiler compiled both forms. This does not compare compiler vendors.

| Function | Mean per five million iterations | Mean per iteration |
|---|---:|---:|
| ClassicBand · case | 12.11 ms | 2.422 ns |
| LumiBand · match | 15.36 ms | 3.073 ns |

- Windows x64, AMD Ryzen Threadripper PRO 5945WX, lumi 0.7.0, MoonCompiler 3.3.1. The default console project ran with `lumi run`.
- Compare both results for every input from 0 through 29. Warm up twice, then alternate the execution order for 20 measured rounds. Each function runs 100 million measured times.
- The checksum is 9,999,990 per round. The test stops on a mismatch. Each row reports round, case ticks, match ticks and checksum. The last lines report timer frequency and means.
- Divide total ticks by timer frequency and iteration count. Times include loop overhead, modulo and accumulation. Other patterns, processors and compiler versions may produce different results.

## Reproduce the measurement

Paste this source into a [console project](lumipascal.md) and run without debugging. Minimize background work and keep build settings identical. If you change the ranges, update both functions and adjust the input checks.

```pascal
program CompareBands;
uses System.Diagnostics;

const
  Calls = 5000000;
  Rounds = 20;

function ClassicBand(N: Integer): Integer;
begin
  case N of
    0..9: Result := 1;
    10..19: Result := 2;
    else Result := 3;
  end;
end;

function LumiBand(N: Integer): Integer;
begin
  Result := match N of
    0..9: 1;
    10..19: 2;
    else 3;
end;

function Measure(UseLumi: Boolean; out Check: Integer): Int64;
var
  Watch: TStopwatch;
  I, Sum: Integer;
begin
  Sum := 0;
  Watch := TStopwatch.StartNew;
  if UseLumi then
    for I := 0 to Calls - 1 do
      Sum := Sum + LumiBand(I mod 30)
  else
    for I := 0 to Calls - 1 do
      Sum := Sum + ClassicBand(I mod 30);
  Watch.Stop;
  Check := Sum;
  Result := Watch.ElapsedTicks;
end;

var
  I, A, B: Integer;
  T1, T2, Total1, Total2: Int64;
begin
  for I := 0 to 29 do
    if ClassicBand(I) <> LumiBand(I) then Halt(1);
  Total1 := 0;
  Total2 := 0;
  for I := -1 to Rounds do
  begin
    if Odd(I) then
    begin
      T1 := Measure(False, A);
      T2 := Measure(True, B);
    end
    else
    begin
      T2 := Measure(True, B);
      T1 := Measure(False, A);
    end;
    if A <> B then Halt(2);
    if I > 0 then
    begin
      Inc(Total1, T1);
      Inc(Total2, T2);
      WriteLn(I, ' ', T1, ' ', T2, ' ', A);
    end;
  end;
  WriteLn('Hz ', TStopwatch.Frequency);
  WriteLn('case ns ', Total1 * 1.0E9 / TStopwatch.Frequency / Rounds / Calls:0:3);
  WriteLn('match ns ', Total2 * 1.0E9 / TStopwatch.Frequency / Rounds / Calls:0:3);
end.
```
