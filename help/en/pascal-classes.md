# Class inheritance and virtual methods

Delivery costs 500 plus 300 for express service. Follow a method call through a base class variable that refers to an express object.

## Declarations and calls

| Syntax | Meaning |
|---|---|
| `class(TDelivery)` | Inherits members from `TDelivery` and allows the subclass to extend behavior. |
| `virtual` | Enables dispatch based on the actual class of the object. |
| `override` | Overrides an inherited virtual method with a matching signature. |
| `inherited Fee` | Calls the inherited implementation instead of recursing into the current method. |

## Runnable example

Replace the program source in a [console project](lumipascal.md) with this code.

Run **one program at a time**. [Measurement method and timings](pascal-measurements.md)

**Delphi-compatible syntax · 135 tokens**

```pascal
program Shipping;
type
  TDelivery = class
  public
    function Fee: Integer; virtual;
  end;
  TExpress = class(TDelivery)
  public
    function Fee: Integer; override;
  end;

function TDelivery.Fee: Integer;
begin
  Result := 500;
end;

function TExpress.Fee: Integer;
begin
  Result := inherited Fee + 300;
end;

var
  Service: TDelivery;
begin
  Service := TExpress.Create;
  try
    WriteLn(Service.Fee);
    WriteLn(Ord(Service is TExpress));
  finally
    Service.Free;
  end;
end.
```

**lumiPascal · 128 tokens**

```pascal
program Shipping;
type
  TDelivery = class
  public
    function Fee: Integer; virtual;
  end;
  TExpress = class(TDelivery)
  public
    function Fee: Integer; override;
  end;

function TDelivery.Fee: Integer => 500;

function TExpress.Fee: Integer;
begin
  Result := inherited Fee + 300;
end;

var
  Service: TDelivery;
begin
  Service := TExpress.Create;
  try
    WriteLn(Service.Fee);
    WriteLn(Ord(Service is TExpress));
  finally
    Service.Free;
  end;
end.
```

**What changes**　Only the base fee body becomes an expression. Virtual dispatch and the express surcharge are unchanged.

**Output**

```text
800
1
```

## Declared type and actual object

`Service` is declared as `TDelivery` but refers to an object created by `TExpress.Create`. `Service.Fee` dispatches to `TExpress.Fee`, which adds 300 to the inherited 500.

Switch to `TDelivery.Create` to print 500 and 0. The `is` operator tests compatibility. Check the type before accessing subclass-only members. Ordinary virtual dispatch needs no cast.

Enter the try block after successful construction and call `Service.Free` once in `finally`. Assigning `Service` to another variable does not create another object. Do not free both references.

**Related topics**　[Implementing interfaces and reference counting](pascal-interfaces.md) · [lumiPascal contents](lumipascal.md)
