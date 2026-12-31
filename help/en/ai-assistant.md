# AI Assistant

View > AI Assistant starts an agent CLI in the AI Assistant panel of the bottom dock. The default is Claude Code
(`claude`), installed and signed in separately. The agent runs in the project folder and reaches this IDE through
`lumi mcp`. When it has ended, choose the menu again to start it.

## Send to AI Assistant

Send to AI Assistant in a popup menu puts one line that names the place into the agent's input. It does not press Enter:
check it, add to it and send it yourself. The agent is started first if it is not running, and an unsaved file is saved.

| Where | What goes into the input |
|---|---|
| Editor | `@src/Unit1.pas#L10-24` |
| The error list in Messages | `@src/Unit1.pas#L31 Error LUMI1002: …` |
| Form designer | `@src/Unit1.form: Button1, Edit2` |
| Call Stack, Local Variables (while stopped) | `Stopped at @src/Unit1.pas#L42 (debug_locals, debug_callStack)` |

`@file#Lline` is Claude Code's notation.

## Another command

Tools > Options > IDE > External Programs and AI, Command: the command line that is run. The default is
`claude --mcp-config "{mcp}"`; `{mcp}` is replaced by this IDE's MCP configuration file. The command is changed in the
dialog only and is not part of exported settings. A new command applies the next time the agent is started.

## Confirmation and data

- Claude Code asks before every commit the agent makes, also when its tools are set to be allowed. With the rights of
  outside programs set to always ask, the IDE asks as well.
- What you send to the agent, and the files, messages and debugger values it reads, go to the company that provides the
  agent. For Claude Code see [Data usage](https://code.claude.com/docs/en/data-usage).
