# Build an order calculator

Create an OrderDemo VCL project with two edits (Edit1 for price, Edit2 for quantity), a button captioned Calculate and a result label named Label1. Add Price and Quantity labels last. Include System.SysUtils in uses. Double-click the button and insert this body.

```pascal
  var Price, Qty: Integer;
  if not TryStrToInt(Edit1.Text, Price) or
     not TryStrToInt(Edit2.Text, Qty) then
  begin
    Label1.Caption := 'Enter whole numbers';
    Exit;
  end;
  if (Price < 0) or (Qty < 1) then
  begin
    Label1.Caption := 'Check price and quantity';
    Exit;
  end;
  Label1.Caption := 'Total = ' + IntToStr(Int64(Price) * Qty);
```

Run with Ctrl+Shift+F9. Test 1200 and 3 for 3600, 0 and 1 for zero, 5 and 0 for a range error, and a blank price for a conversion error. Try 100000 in both fields for 10000000000. Conversion to Int64 happens before multiplication. Correct an invalid entry and verify the new result replaces the error. See [debugging](debugging.md).

[![Price 1200 and quantity 3 give Total = 3600.](assets/order.png)](assets/order.png)

*Price 1200 and quantity 3 give Total = 3600.*

[![A quantity of zero replaces the old total with a validation message.](assets/invalid.png)](assets/invalid.png)

*A quantity of zero replaces the old total with a validation message.*
