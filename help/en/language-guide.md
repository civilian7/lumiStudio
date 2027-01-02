# lumiPascal workshop • Orders and delivery

[Compare existing Pascal idioms and trade-offs](syntax-comparison.md)

Use a new console project with lumi’s default lumiPascal settings. Keep the project settings and omit per-file mode directives. Replace the practice program with this example and choose **Run > Run Without Debugging**.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 432 tokens**

```pascal
program Delivery;
uses System.SysUtils, System.Generics.Collections;

function Total(Price, Qty: Integer): Integer;
begin
  Result := Price * Qty;
end;

procedure OrderInfo(out Price, Qty: Integer);
begin
  Price := 1200;
  Qty := 3;
end;

procedure Run;
var
  Price, Qty, Sum, Fee, I, N: Integer;
  HasFee: Boolean;
  Band: string;
  Ids: TList<Integer>;
  All, Middle: TArray<Integer>;
begin
  OrderInfo(Price, Qty);
  Sum := Total(Price, Qty);
  WriteLn('total=', Sum);
  HasFee := False;
  Fee := 0;
  if HasFee then WriteLn(Fee) else WriteLn(500);
  if not HasFee then
  begin
    Fee := 0;
    HasFee := True;
  end;
  if HasFee then WriteLn(Fee) else WriteLn(500);
  case Sum of
    0..2999: Band := 'small';
    3000..4999: Band := 'medium';
    else Band := 'large';
  end;
  WriteLn(Band);
  Ids := TList<Integer>.Create;
  try
    Ids.Add(10);
    Ids.Add(20);
    Ids.Add(30);
    SetLength(All, Ids.Count + 2);
    All[0] := 0;
    for I := 0 to Ids.Count - 1 do
      All[I + 1] := Ids[I];
    All[High(All)] := 99;
    Middle := Copy(All, 1, Length(All) - 2);
    WriteLn(All[High(All)], ' ', Length(Middle), ' ', Middle[0]);
    if TryStrToInt('42', N) then
      if N > 0 then WriteLn('positive') else WriteLn('other');
  finally
    Ids.Free;
  end;
end;

begin
  Run;
end.
```

**lumiPascal · 269 tokens**

```pascal
program Delivery;
uses SysUtils, Generics.Collections;

function Total(Price, Qty: Integer): Integer => Price * Qty;

function OrderInfo: (Integer, Integer);
begin
  Result := (1200, 3);
end;

procedure Run;
begin
  var (Price, Qty) := OrderInfo;
  var Sum := Total(Qty := Qty, Price := Price);
  WriteLn($'total={Sum}');
  var Fee: Integer? := nil;
  WriteLn(Fee ?? 500);
  Fee ??= 0;
  WriteLn(Fee ?? 500);
  var Band := match Sum of
    0..2999: 'small';
    3000..4999: 'medium';
    else 'large';
  WriteLn(Band);
  var Ids: TList<Integer> := autofree [10, 20, 30];
  var All: TArray<Integer> := [0, ..Ids, 99];
  var Middle := All[1..^2];
  WriteLn(All[^1], ' ', Length(Middle), ' ', Middle[0]);
  if TryStrToInt('42', var N) then
    WriteLn(N > 0 ? 'positive' : 'other');
end;

begin
  Run;
end.
```

**What changes**　Compare the separate fee flag, array copy loop and list cleanup. Both programs print the same output. Edit the lumiPascal version for the remaining steps.

Expected output

```text
total=3600
500
0
medium
99 3 10
positive
```

## Read the order

OrderInfo returns a tuple. The declaration var (Price, Qty) unpacks it by position. Both fields are integers, so exchanging them can silently change their meaning. The compiler infers the type of Sum from the result of Total.

The expression after => in Total replaces a body assigning Price * Qty to Result. In Qty := Qty the left side names a parameter and the right side reads a local variable. Naming both parameters lets you reverse their order. Give generic routines explicit type arguments when naming parameters. The dollar sign before the string evaluates {Sum} inside the text.

## Distinguish free delivery from an unknown fee

Integer? holds an integer or nil. The first ?? supplies 500 for this output only. The ??= operator stores zero only if Fee is still nil. Zero is a value. Start with 200 instead of nil and both lines print 200. Check HasValue before reading Value.

Order?.Customer?.Name ?? '(unknown)' skips access if either object is missing. An existing empty name stays empty. A numeric chain alone can return zero if interrupted. Use an explicit fallback to distinguish missing data.

## Choose a branch

The first matching branch wins. Both endpoints count. Try (1200, 5) to get 6000 and large. A type pattern can bind properties, as in TCircle (Radius: var R) when R > 50. The guard runs after the type and property match.

## Expand and slice

The declared type selects a list for Ids. autofree releases it when Run exits. Do not free it again. Spreading ..Ids produces [0, 10, 20, 30, 99]. The last element is ^1. The inclusive slice 1..^2 gives [10, 20, 30] indexed from zero. Check for an empty array before reading its last item. Strings start at one.

## Parse input

TryStrToInt declares N at the call site. The conditional expression chooses positive or other only on successful conversion. Try '0' for other and 'abc' to skip the last line entirely.

## Apply the syntax elsewhere

See [Shorter syntax](language.md) for the following examples.

- A with initializer updates the same object but returns a modified copy of a record. Transfer ownership only after initialization succeeds. An exception can release a newly created object.
- Assigning a lambda to OnClick defers the action until the click. Braces immediately after the arrow enclose executable statements.
- Each request for another item resumes an iterator up to the next yield. Catch file errors around the loop. Breaking early runs the iterator’s cleanup. Put yield in the try part of try..finally, outside finally and try..except.
- A comma-separated exception list shares a handler. A false when guard continues the search for a handler.
- CallerMemberName, CallerLineNumber and CallerFileName supply omitted arguments from the call site. Check paths before sharing logs.
- Ordinary records compare field by field. Define an equality operator for variant records.


## Inline variables in an event

[![The event body uses an inline variable. Edit1.Text supplies the text used in the form caption.](assets/handler.png)](assets/handler.png)

*The event body uses an inline variable. Edit1.Text supplies the text used in the form caption.*

[Run the example](button-event.md)
