# Shorter syntax

Everything Delphi has works as it does there. This page lists the forms that say the same with less. The machine code is the same as that of the long form, or very close to it.

## Setting properties while creating

```pascal
var Save := TButton.Create(Self) with (
  Parent := Panel,
  Caption := 'Save',
  Font.Size := 12,
  OnClick := Sender => Store);

var Next := Point with (X := Point.X + 1);
```

In the brackets behind `with`, the names on the left are members of the value before it; what is on the right of `:=` means what it means outside. An object is the result itself, a record gives a changed copy.

## Lists and arrays

```pascal
var Ids: TList<Integer> := autofree [1, 2, 3];
var All: TArray<Integer> := [0, ..Ids, 99];
var Ports: TDictionary<string, Integer> := ['http': 80, 'https': 443];

var Last := All[^1];
var Middle := All[1..3];
var Ext := FileName[^4..];
```

- The brackets become the type of the variable they go to. For a `TList<T>` or a `TDictionary<K, V>` they create an object: free it, or write `autofree`.
- `..A` puts all elements of `A` in that place.
- `[1..3]` includes both ends, `[^1]` is the last element. Strings count from 1, arrays from 0.

## Routines of one line

```pascal
function TOrder.Total: Currency => Price * Qty;
procedure TOrder.Add(N: Integer) => Inc(Qty, N);
```

Only in the implementation. The class declares `function Total: Currency;` as always.

## Lambdas

```pascal
List.Sort(TComparer<TPerson>.Construct((A, B) => A.Age - B.Age));
Button.OnClick := () => {
  Save;
  Close;
};
```

A `{` right behind `=>` is a `begin`. Everywhere else `{ }` is a comment.

## Conditions and nil

```pascal
var Text := Count > 1 ? 'many' : 'one';
var Age: Integer? := nil;
Edit1.Text := Order?.Customer?.Name ?? '';
WriteLn(Age ?? 0);
```

`Integer?` is a number or `nil`. Read it with `HasValue` and `Value`, or give a default with `??`.

## Testing a type and its members

```pascal
if Sender is TEdit (Text: '', ReadOnly: False) var Edit then
  Edit.SetFocus;

var Kind := match Shape of
  nil: 'none';
  TCircle (Radius: > 100): 'big circle';
  TCircle (Radius: var R) when R > 50: 'circle';
  else 'other';
```

A member is read only if the tests before it held.

## Functions that give one value at a time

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

Each time the `for` asks for a value the function runs up to the next `yield`. This one reads the file up to the first error only, and `Break` closes it. The body starts with the `for`, so its exceptions come from there.

## Several exceptions in one handler

```pascal
try
  Load;
except
  on EFileNotFoundException, EPathNotFoundException do UseDefaults;
  on E: EDatabaseError when E.Message.Contains('deadlock') do Retry;
end;
```

## Who called

```pascal
procedure Log(const Msg: string; const Who: string = CallerMemberName;
  Line: Integer = CallerLineNumber);
```

The name of the calling routine and its line are filled in where the routine is called. `CallerFileName` is the file.

## And

- `A = B` compares records field by field. A record with a variant part needs an operator of its own.
- `Draw('a', Height := 5)` names the parameter an argument is for.
- If something in `T.Create(...) with (...)` or in the brackets raises an exception, the object created there is freed and the exception goes on. An object that existed before is not freed.

## Handing over a new object

Give a new object to something that keeps and frees it, such as a `TObjectList`, after the `with (...)`.

```pascal
var Foo := TFoo.Create with (Name := 'a', Size := 3);
Items.Add(Foo);
```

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
