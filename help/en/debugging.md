# Pause at a breakpoint and inspect variables

Close the running [button example](button-event.md). Open its code with F12.

1. Put the caret on the Caption assignment and press F5. Start debugging with F9.
2. Enter Mina and click Hello. Execution pauses before assigning the title. Open Locals with Ctrl+Alt+L and check Who. If unavailable, check debug information and optimization.
3. Add Who with Ctrl+F5. Open Watches with Ctrl+Alt+W and Call Stack with Ctrl+Alt+S.
4. Step over with F8 and resume with F9. Try Jin on the next click. Toggle the breakpoint off with F5 and resume.

[![Execution is paused before Caption changes. Who already holds the input.](assets/paused.png)](assets/paused.png)

*Execution is paused before Caption changes. Who already holds the input.*

F7 steps into a call, Shift+F8 returns and F4 runs to the caret if execution reaches it. Check breakpoints with Ctrl+Alt+B if nothing stops. Resetting with Ctrl+F2 may discard unsaved input.
