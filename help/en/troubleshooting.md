# Resolve errors and unexpected behavior

Record the first file, line number and message. Fix one cause and compile again.

- Invalid project name: try OrderDemo2, avoiding reserved words and spaces. If the target exists, select a new name. For an invalid location choose a writable parent on an available drive.
- Unknown identifier: check spelling, the component Name rather than Caption, and the uses clause.
- Disabled compilation: open the project and close running instances. F9 resumes a paused debugger.
- Missed breakpoint: confirm the event ran and [check the debugger](debugging.md).
- Failure on another PC: inspect runtime dependencies and [packages](app-packages.md).
- Empty grid: verify the [query and bindings](database.md). Closing an in-memory connection loses its data.

Check [known issues](known-issues.md). Record the IDE version, shortest reproduction, expected result and observed result. Remove credentials and personal paths before sharing logs.
