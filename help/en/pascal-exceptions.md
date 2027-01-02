# Raising, handling and reraising exceptions

Validate a quantity and run cleanup even on failure. Trace control between the routine raising the exception and the caller handling it.

## Exception constructs

| Syntax | Meaning |
|---|---|
| `raise EArgumentException.Create(...)` | Constructs and raises an exception, interrupting the current path. |
| `try … finally … end` | Runs cleanup on normal and exceptional exits. |
| `try … except … end` | Handles matching exceptions. Unhandled exceptions propagate up the call stack. |
| `raise;` | Reraises the current exception inside a handler. |

## Runnable example

Replace the program source in a [console project](lumipascal.md) with this code.

```pascal
program Validation;
uses System.SysUtils;

procedure Check(Qty: Integer);
begin
  try
    if Qty <= 0 then
      raise EArgumentException.Create('invalid quantity');
    WriteLn('accepted');
  finally
    WriteLn('finished');
  end;
end;

begin
  try
    Check(0);
  except
    on E: EArgumentException do WriteLn(E.Message);
  end;
  Check(1);
end.
```

**Output**

```text
finished
invalid quantity
accepted
finished
```

## Why finished appears first

`Check(0)` raises before printing `accepted`. The function’s `finally` prints `finished`, then the caller’s on E handler prints the message. `Check(1)` follows the normal path and prints `accepted` followed by `finished`.

Change the first call to `Check(2)`. Both calls print `accepted` and `finished`. To handle errors after cleanup within one routine, wrap an inner `try … finally` in an outer `try … except`.

Catch only exceptions you can handle. If logging is the only local action and the caller must observe failure, execute `raise;` in the handler. A new exception raised during cleanup may obscure the original error.

**Related topics**　[Exception filters and caller details](pascal-failures.md) · [lumiPascal contents](lumipascal.md)
