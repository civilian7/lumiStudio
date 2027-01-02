# Evaluate and modify a paused value

Pause on the final successful assignment in the [order calculator](order-form.md) after entering 1200 and 3. Open Run > Evaluate/Modify with Ctrl+F7. Evaluate Qty * 2. The result is 6, but Qty is still 3.

[![The example evaluates ACount * 2 as 6. Use Qty in the calculator.](assets/evaluate.png)](assets/evaluate.png)

*The example evaluates ACount * 2 as 6. Use Qty in the calculator.*

## Try a different input in memory

Only modify values in a disposable practice run. Set the expression to Qty rather than a computed expression. Enter 5 as the new value, apply the change and evaluate Qty again. Resume with F9. Expect 6000 even though the edit still shows 3. The next click reads 3 again. If a variable is unavailable, check scope, call stack and [build configuration](project-settings.md).

[![ACount after assigning 5. Compare the result with the new value.](assets/modify.png)](assets/modify.png)

*ACount after assigning 5. Compare the result with the new value.*
