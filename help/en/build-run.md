# Check, compile, build and run

Save all files and close the running application. Under Project, **Syntax Check** saves and checks the source, Ctrl+F9 compiles and Shift+F9 rebuilds. F9 runs with debugging and Ctrl+Shift+F9 runs without it.

## Find the build output

Starting in 0.7.0, each configuration has its own folder under the project's `out` directory. Building `Shop` in both Debug and Release keeps both executables.

| Target | Debug or no configuration | Release |
|---|---|---|
| Windows | `out\debug\Shop.exe` | `out\release\Shop.exe` |
| Linux | `out\debug\linux64\Shop` | `out\release\linux64\Shop` |

If the project sets `outputDir`, the executable and runtime files go there. Linux appends `linux64`. Intermediate files stay in `dcu` under the default configuration and target path. Builds that need separate debug units use `dcu-debug`.

On the first build after upgrading, lumi checks for the previous build stamp and removes the old executable and intermediate folders such as `out\dcu`. User files outside those intermediate folders stay in place.

Separate commands still generate `out\dist`, `out\installer`, `out\manual` and `out\sdk` directly under `out`. [Linux distribution archives](linux-programs.md) stay in `out\linux64`.

## Configure the linker

Press **Ctrl+Shift+F11** to open **Project Options**. Select **Linking** and check the active configuration.

### Debug map

**Debug map** replaces two checkboxes. The project file keys remain the same.

| Setting | debugFile | stripSymbols | Result |
|---|---|---|---|
| In the output file (compressed) | `false` | `false` | Embeds compressed routine names and line numbers in the executable. |
| In a separate file (.dbg) | `true` | `false` | Writes a matching `.dbg` file beside the executable. |
| None | `false` | `true` | Omits the debug map. |

Keep the separate `.dbg` file for each release. If an exception report contains only addresses, you need the file from that exact build to recover routine names and line numbers.

### RTTI on Windows

The default, **Automatic (only if the program uses it)**, keeps RTTI for public methods only when the program uses a lookup such as `TRttiType.GetMethods`, `TRttiType.GetMethod` or `TypInfo.GetMethodList`. Omitting unused metadata reduces executable size.

**Published members only** sets `"publishedRttiOnly": true` in the project file. Only `published` methods retain method RTTI, even when the program uses those lookups. Keep the automatic setting if your application looks up public methods by name at runtime.

## Fix a compilation error

In a practice copy of the [button example](button-event.md), replace Edit1.Text with EditMissing.Text. Check the syntax and open View > Messages. Inspect the first error. Move between messages with Alt+F8 and Alt+F7 or go to a line with Alt+G. Restore the component name, compile and run again.

If the executable fails on another machine, inspect Project > Runtime Dependencies after building. See [troubleshooting](troubleshooting.md).
