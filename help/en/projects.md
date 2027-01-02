# Save, reopen and group projects

1. Save all changes with Ctrl+Shift+S. Ctrl+S saves only the current file.
2. With tabs open, choose **File > Workspace > Save Workspace** and name it OrderEntry. This saves a file set, not a backup.
3. Close all, then use Ctrl+F11 to reopen the .lumiproj file. Check the project tree and open the saved workspace.

Use Shift+F11 for existing files and File > New > Unit for new ones. Check the target before changing Project Options (Ctrl+Shift+F11). Under **Project > Project Group**, add an existing project, select the desired target in the tree and activate it. Set dependencies before building the group. If the wrong app starts, check the active project.

## Migrate a Delphi project

Preview the conversion with `--check`, then choose a new or empty output folder.

```text
lumi migrate Orders.dproj --check
lumi migrate Orders.dproj --out=OrdersLumi
```

When the project explicitly references a unit outside its folder, the converter includes that unit and its associated form. For example, a reference from `apps\one` to `..\..\shared\Base.pas` preserves both `apps\one` and `shared` under the output folder. Check the `folders` entry in the migration report for the new `.lumiproj` location.

For a recognized FireDAC driver, `TFDConnection.Params` entries `DriverID`, `Server`, `Port`, `Database` and `User_Name` map to `TDatabase` properties `Driver`, `Server`, `Port`, `DatabaseName` and `UserName`, respectively.

For PostgreSQL, `lumi migrate` writes `Driver = "PostgreSQL"`. Existing forms with `Driver = dbPostgreSQL` still load. Saving the form writes the quoted name. Pascal code can keep using the [driver constants](database.md#choose-a-driver-by-name).

**The converted form omits the password.** Review the `Password` todo in `migrate-report.md`. Retrieve the password from your application's secure storage and set it in code before opening the connection. [Form validation](form-syntax.md) leaves database connections closed, so test connectivity separately.
