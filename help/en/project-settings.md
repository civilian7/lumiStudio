# Configure builds and unit paths

Open the target project and press Ctrl+Shift+F11. Check the main program under General. If a unit is missing, compare the full name in uses with its unit declaration. Unit paths locate directories. Unit scope names supply namespace prefixes. Rebuild with Shift+F9.

## Debugging a particular configuration

Choose the debugging configuration before changing values. Editing the base configuration can affect other configurations that inherit its settings. Under Compiler enable debug information and lower optimization if local variables are missing. Check the debugger working directory for relative file lookups. Rebuild and [test a breakpoint](debugging.md). Switch back to your release configuration and test again before distribution.
