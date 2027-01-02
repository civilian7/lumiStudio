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

## Enable build events by configuration

To run a deployment script only after a Release build in a project with Debug and Release configurations:

1. Open **Project Options > Build Events** and select **Debug**.
2. Clear **Enable** for **Post-build commands**. The commands stay in the project.
3. Select **Release**, enter the deployment script under **Post-build commands**, and select **Enable**.

Both the IDE and `lumi build` use the selected configuration. **Pre-build commands** and **Post-build commands** have separate switches. Each switch controls the entire list.

When you clear **Enable**, the IDE writes `"preBuildDisabled": true` or `"postBuildDisabled": true` to the `.lumiproj` file. Enabling the event removes the key and restores the saved commands for the next build.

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

### Compress executable (UPX)

To reduce the size of a Win64 executable, select a build configuration under **Project Options > Linking** and set **Compress executable (UPX)**. For example, set `"compressProgram": "normal"` only in Release to leave other configurations at their defaults.

| IDE setting | `compressProgram` value in .lumiproj |
|---|---|
| Off (default) | Omit the key |
| Fast | `"fast"` |
| Normal | `"normal"` |
| Maximum (slower start) | `"best"` |

After the build checks, `bin\lumiUPX.exe` packs the Win64 `.exe` immediately before `postBuild`. Packages, libraries, Linux targets, tests and builds using `--debug` skip this step. Selecting the **Debug configuration** alone does not pass the `--debug` flag.

**Before deployment**, archive the matching `.dbg` beside the executable for each release. Packing moves debug information into this separate file regardless of `debugFile`. With `"stripSymbols": true`, no `.dbg` is generated. Recovering line numbers from an exception report requires the file from that exact build.

In a Debug build of the customer management sample, **Normal** reduced the executable from 12.0 MB to 3.3 MB. Memory use increased by about 12 MB and the first window appeared about 20 ms later. **Maximum** increased startup time further. The LZMA-compressed installer barely changed in size. Results vary by application and environment. Test before deployment because antivirus software may flag packed executables.

| Diagnostic | Action |
|---|---|
| `LUMI0013` error | Check the value against the table above. Omit the key to disable packing. |
| `LUMI0023` error | Check for `bin\lumiUPX.exe`. A missing tool stops the build. |
| `LUMI0023` warning | Read the message for the reason UPX could not pack the program. The executable remains uncompressed. |

### RTTI on Windows

The default, **Automatic (only if the program uses it)**, keeps RTTI for public methods only when the program uses a lookup such as `TRttiType.GetMethods`, `TRttiType.GetMethod` or `TypInfo.GetMethodList`. Omitting unused metadata reduces executable size.

**Published members only** sets `"publishedRttiOnly": true` in the project file. Only `published` methods retain method RTTI, even when the program uses those lookups. Keep the automatic setting if your application looks up public methods by name at runtime.

## Fix a compilation error

In a practice copy of the [button example](button-event.md), replace Edit1.Text with EditMissing.Text. Check the syntax and open View > Messages. Inspect the first error. Move between messages with Alt+F8 and Alt+F7 or go to a line with Alt+G. Restore the component name, compile and run again.

If the executable fails on another machine, inspect Project > Runtime Dependencies after building. See [troubleshooting](troubleshooting.md).
