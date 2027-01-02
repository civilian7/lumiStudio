# Records, object initializers and properties

Copy a coordinate, update one field and compare the two values.

## Compare the two forms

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

[Full comparison](syntax-comparison.md)

## Program

Use a [practice console project](lumipascal.md). Replace its program source with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 105 tokens**

```pascal
program Records;
type
  TPoint2D = record
    X, Y: Integer;
  end;

var
  P, Q: TPoint2D;
begin
  P.X := 3;
  P.Y := 4;
  Q := P;
  Q.X := P.X + 1;
  WriteLn(P.X, ' ', Q.X);
  if (P.X <> Q.X) or (P.Y <> Q.Y) then
    WriteLn('moved');
end.
```

**lumiPascal · 90 tokens**

```pascal
program Records;
type
  TPoint2D = record
    X, Y: Integer;
  end;

begin
  var P: TPoint2D;
  P.X := 3;
  P.Y := 4;
  var Q := P with (X := P.X + 1);
  WriteLn(P.X, ' ', Q.X);
  if P <> Q then
    WriteLn('moved');
end.
```

**What changes**　Copy and update in one expression. For this ordinary record, automatic comparison includes new fields that a handwritten condition would need to add.

**Output**

```text
3 4
moved
```

The left X selects a field on the copy. P.X reads the original. Ordinary records compare field by field. Variant records need an explicit comparison operator. An object initializer instead updates the same object. A property with a type and no accessors receives backing storage. Use a setter for validation. Transfer ownership only after initialization has succeeded.

[All lumiPascal topics](lumipascal.md)
