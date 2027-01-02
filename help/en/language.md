# lumiPascal syntax quick reference

[Compare existing Pascal idioms and trade-offs](syntax-comparison.md)

[lumiPascal workshop • Orders and delivery](language-guide.md)

A quick guide to extensions for Delphi readers. See [lumiPascal](lumipascal.md) for runnable examples.

[String literals, interpolation and multiline text](pascal-strings.md) · [Value, const, var and out parameters](pascal-params.md) · [Type patterns, member patterns and when guards](pascal-patterns.md)

These are fragments. The Delphi examples assume variables and form methods have already been declared.

## Setting properties while creating

**Delphi-compatible syntax**

```pascal
Save := TButton.Create(Self);
try
  Save.Parent := Panel;
  Save.Caption := 'Save';
  Save.Font.Size := 12;
  Save.OnClick := StoreClick;
except
  Save.Free;
  raise;
end;
Next := Point;
Next.X := Point.X + 1;
```

**lumiPascal**

```pascal
var Save := TButton.Create(Self) with (
  Parent := Panel,
  Caption := 'Save',
  Font.Size := 12,
  OnClick := Sender => Store);

var Next := Point with (X := Point.X + 1);
```

StoreClick is a method that calls Store. The initializer handles cleanup on failure and the lambda removes the separate handler.

In the brackets behind `with`, the names on the left are members of the value before it; what is on the right of `:=` means what it means outside. An object is the result itself, a record gives a changed copy.

## Lists and arrays

**Delphi-compatible syntax**

```pascal
Ids := TList<Integer>.Create;
try
  Ids.Add(1);
  Ids.Add(2);
  Ids.Add(3);
  SetLength(All, Ids.Count + 2);
  All[0] := 0;
  for I := 0 to Ids.Count - 1 do
    All[I + 1] := Ids[I];
  All[High(All)] := 99;
finally
  Ids.Free;
end;
Ports := TDictionary<string, Integer>.Create;
Ports.Add('http', 80);
Ports.Add('https', 443);
Last := All[High(All)];
Middle := Copy(All, 1, 3);
Ext := Copy(FileName, Length(FileName) - 3, 4);
```

**lumiPascal**

```pascal
var Ids: TList<Integer> := autofree [1, 2, 3];
var All: TArray<Integer> := [0, ..Ids, 99];
var Ports: TDictionary<string, Integer> := ['http': 80, 'https': 443];

var Last := All[^1];
var Middle := All[1..3];
var Ext := FileName[^4..];
```

Spreading avoids manual sizing and offsets. Free Ports after use in both versions. The file name must have at least four characters.

- The brackets become the type of the variable they go to. For a `TList<T>` or a `TDictionary<K, V>` they create an object: free it, or write `autofree`.
- `..A` puts all elements of `A` in that place.
- `[1..3]` includes both ends, `[^1]` is the last element. Strings count from 1, arrays from 0.

## Routines of one line

**Delphi-compatible syntax**

```pascal
function TOrder.Total: Currency;
begin
  Result := Price * Qty;
end;

procedure TOrder.Add(N: Integer);
begin
  Inc(Qty, N);
end;
```

**lumiPascal**

```pascal
function TOrder.Total: Currency => Price * Qty;
procedure TOrder.Add(N: Integer) => Inc(Qty, N);
```

A single expression or call can replace the method body.

Only in the implementation. The class declares `function Total: Currency;` as always.

## Lambdas

**Delphi-compatible syntax**

```pascal
procedure TForm1.SaveClick(Sender: TObject);
begin
  Save;
  Close;
end;

procedure TForm1.Setup;
begin
  List.Sort(TComparer<TPerson>.Construct(
    function(const A, B: TPerson): Integer
    begin
      Result := A.Age - B.Age;
    end));
  Button.OnClick := SaveClick;
end;
```

**lumiPascal**

```pascal
List.Sort(TComparer<TPerson>.Construct((A, B) => A.Age - B.Age));
Button.OnClick := () => {
  Save;
  Close;
};
```

Declare SaveClick as a method on the Delphi form. A lambda keeps the handler body at the assignment site.

A `{` right behind `=>` is a `begin`. Everywhere else `{ }` is a comment.

## Conditions and nil

**Delphi-compatible syntax**

```pascal
if Count > 1 then Text := 'many'
else Text := 'one';
HasAge := False;
Edit1.Text := '';
if Assigned(Order) then
  if Assigned(Order.Customer) then
    Edit1.Text := Order.Customer.Name;
if HasAge then WriteLn(Age)
else WriteLn(0);
```

**lumiPascal**

```pascal
var Text := Count > 1 ? 'many' : 'one';
var Age: Integer? := nil;
Edit1.Text := Order?.Customer?.Name ?? '';
WriteLn(Age ?? 0);
```

Safe navigation replaces nested nil checks. The nullable age removes a separate flag.

`Integer?` is a number or `nil`. Read it with `HasValue` and `Value`, or give a default with `??`.

## Testing a type and its members

**Delphi-compatible syntax**

```pascal
if Sender is TEdit then
begin
  Edit := TEdit(Sender);
  if (Edit.Text = '') and not Edit.ReadOnly then
    Edit.SetFocus;
end;

Kind := 'other';
if Shape = nil then Kind := 'none'
else if Shape is TCircle then
begin
  R := TCircle(Shape).Radius;
  if R > 100 then Kind := 'big circle'
  else if R > 50 then Kind := 'circle';
end;
```

**lumiPascal**

```pascal
if Sender is TEdit (Text: '', ReadOnly: False) var Edit then
  Edit.SetFocus;

var Kind := match Shape of
  nil: 'none';
  TCircle (Radius: > 100): 'big circle';
  TCircle (Radius: var R) when R > 50: 'circle';
  else 'other';
```

Group type and member checks to reduce casts. Cache a property first if successive reads can differ.

A member is read only if the tests before it held.

## Functions that give one value at a time

**Delphi-compatible syntax**

```pascal
Reader := TStreamReader.Create('big.log');
try
  while not Reader.EndOfStream do
  begin
    Line := Reader.ReadLine;
    if Line.Contains('ERROR') then Break;
  end;
finally
  Reader.Free;
end;
```

**lumiPascal**

```pascal
function Lines(const FileName: string): IEnumerable<string>;
begin
  var Reader := TStreamReader.Create(FileName);
  try
    while not Reader.EndOfStream do
      yield Reader.ReadLine;
  finally
    Reader.Free;
  end;
end;

for var Line in Lines('big.log') do
  if Line.Contains('ERROR') then
    Break;
```

Both stop at the first error. An iterator separates the file reader from the stopping rule so other searches can reuse it.

Each time the `for` asks for a value the function runs up to the next `yield`. This one reads the file up to the first error only, and `Break` closes it. The body starts with the `for`, so its exceptions come from there.

## Several exceptions in one handler

**Delphi-compatible syntax**

```pascal
try
  Load;
except
  on EFileNotFoundException do UseDefaults;
  on EPathNotFoundException do UseDefaults;
  on E: EDatabaseError do
    if E.Message.Contains('deadlock') then
      Retry
    else
      raise;
end;
```

**lumiPascal**

```pascal
try
  Load;
except
  on EFileNotFoundException, EPathNotFoundException do UseDefaults;
  on E: EDatabaseError when E.Message.Contains('deadlock') do Retry;
end;
```

Share one handler for two exceptions. A false guard continues to the next handler, while raise leaves the current handler list.

## Who called

**Delphi-compatible syntax**

```pascal
procedure Log(const Msg, Who: string;
  Line: Integer);

// In Store, at line 42:
Log('saved', 'Store', 42);
```

**lumiPascal**

```pascal
procedure Log(const Msg: string; const Who: string = CallerMemberName;
  Line: Integer = CallerLineNumber);

// In Store:
Log('saved');
```

Moving the call no longer requires editing the routine name and line number.

The name of the calling routine and its line are filled in where the routine is called. `CallerFileName` is the file.

## Other extensions

- `A = B` compares records field by field. A record with a variant part needs an operator of its own.
- `Draw('a', Height := 5)` names the parameter an argument is for.
- If something in `T.Create(...) with (...)` or in the brackets raises an exception, the object created there is freed and the exception goes on. An object that existed before is not freed.

## Handing over a new object

Give a new object to something that keeps and frees it, such as a `TObjectList`, after the `with (...)`.

**Delphi-compatible syntax**

```pascal
Foo := TFoo.Create;
try
  Foo.Name := 'a';
  Foo.Size := 3;
except
  Foo.Free;
  raise;
end;
Items.Add(Foo);
```

**lumiPascal**

```pascal
var Foo := TFoo.Create with (Name := 'a', Size := 3);
Items.Add(Foo);
```

The initializer frees a new object on failure. Transfer ownership with Add only after initialization succeeds.

If a method in the brackets puts the object into a list, as in `with (Register(Items), Size := 3)`, and a later entry raises an exception, the object is freed and the list still has it. The compiler does not report this.

## Not possible yet

Each of these is a compile error.

| Not possible | Instead |
|---|---|
| `[1, 2] with (Add(3))` | Put the list into a variable, then `L.Add(3)` |
| `GetList()[^1]` | `var A := GetList;`, then `A[^1]` |
| `yield` inside `try..except`, a `finally` part, a lambda or a nested routine | Put the value into a variable and `yield` it outside the block. The `try` part of `try..finally` is fine. |
| `=` for records with a variant part | Declare `operator =` |
| Naming a parameter of a generic routine without its type: `Twice(Value := 5)` | `Twice<Integer>(Value := 5)` |
