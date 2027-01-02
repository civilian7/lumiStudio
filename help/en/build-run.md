# Check, compile, build and run

Save all files and close the running application. Under Project, **Syntax Check** saves and checks the source, Ctrl+F9 compiles and Shift+F9 rebuilds. F9 runs with debugging and Ctrl+Shift+F9 runs without it.

In a practice copy of the [button example](button-event.md), replace Edit1.Text with EditMissing.Text. Check the syntax and open View > Messages. Inspect the first error. Move between messages with Alt+F8 and Alt+F7 or go to a line with Alt+G. Restore the component name, compile and run again.

If the executable fails on another machine, inspect Project > Runtime Dependencies after building. See [troubleshooting](troubleshooting.md).
