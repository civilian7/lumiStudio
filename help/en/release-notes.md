# lumiStudio 0.6.0

0.6.0 has 280 standard actions that work as soon as they are put on a button or a menu, and a way to build screens in code without the designer. Some behaviour changes when you upgrade from 0.5.0, so check the points below first.

For what changed in 0.5.0, see the [0.5.0 release notes](https://github.com/civilian7/lumiStudio/releases/tag/v0.5.0).

## Before you upgrade

### Standard actions do run

Up to 0.5.0, a standard action such as `TEditAction` or `TGridAction` on a button or a menu did nothing. It now runs on the control you name or the one with the focus, and is grey when there is none. If you have such actions in place, check what they do when clicked. Cut, paste and delete, and a grid's delete row and import, run only on the control named or with the focus.

### List views, log views and vertical grids have a context menu

A right click on a `TListView`, `TLogViewer` or `TVerticalGrid` without a `PopupMenu` shows a default menu with items such as copy and find. Set `DefaultPopupMenu` to `False` if you do not want it.

### If you write controls, check the event types

Mouse events with `Single` coordinates have the types `TPointEvent`, `TPointMoveEvent` and `TWheelEvent`. Names Delphi has, such as `TMouseEvent`, take integer coordinates as in Delphi, and `TDragObject` and `TMargins` are in `Vcl.Base.Controls`. For `CancelDrag` and `FindVCLWindow`, add `Vcl.ControlDrag` to `uses`.

A form's `Left` and `Top` return the values of the design surface. Packages built with 0.5.0 have to be built again with 0.6.0.

### API client collections may not open in 0.5.0

A collection that uses a new feature, such as checks or environments, is saved in a new format (`lumi-api/2`). If others on your team use 0.5.0, upgrade together.

## New

### 280 standard actions to choose from

**Add Standard Action** in the action list editor lists them by category, finds them by name and adds several at once. Besides Delphi's actions (edit, file, dialogs, text format, lists, tabs, windows, internet) there are actions for data sets, grids, tree lists, band grids, vertical grids, pivot grids and spreadsheets.

### A tool bar that needs only a control

Put a `TControlToolBar` on a form and set `Control` to a grid, list view or log view: what the control can do appears as buttons, with no actions to create. To show the default items in your own `TPopupMenu`, set `DefaultItems`. A control of your own that implements `ICommandProvider` appears in the tool bar and menus the same way.

### Run what a control can do by name and JSON

`ExecuteControlCommand(Grid1, 'Sort', '{"column": "Amount", "descending": true}')` runs a command by name and returns the result as JSON. Overloads take lambdas for the parameters and the result. A control opened with `PublishControl` can be used by an AI (MCP) or another program. Commands that ask the user, print or delete do not run this way.

### Build screens in code

With `Vcl.Fluent` in `uses`, controls are made in chained calls.

```pascal
TUI.MainForm('Address book', 420, 260)
  .Add<TPanel>('Top',
    procedure(P: TPanel)
    begin
      TUI.Wrap<TPanel>(P).Align(alTop).Size(0, 44)
        .Add<TEdit>('NameEdit').Bounds(8, 8, 240, 28).Prop('TextHint', 'Name');
    end);
```

- Every component has `SetProperty` and `GetProperty`. Inner properties such as `'Font.Size'` are read and written by name too, and a wrong name or value raises an exception.
- `SetProperties` takes JSON and sets many properties at once. `GetProperties` returns the current state as JSON; pass it to another control to make it look the same.
- `SetEvent` and `OnClick(...)` take lambdas that use local variables.

For a screen in rows and columns, use `TLayoutForm`: its style sheet does the layout.

### DLL and ActiveX projects

New Items has DLL and ActiveX (OCX) projects. `lumi header` writes the declarations for calling your DLL in Pascal, C and C#. Library projects are built without packages even when `runtimePackages` is on.

### API client: checks, environments and folder runs

The API client on the Tools menu has tabs, environment variables, checks on the response and runs of a whole folder. It also imports collections made with other tools.

### Add missing units, take out unused ones

**Project > Find Missing Units** puts units made outside the IDE into the project. **Remove Unused Units** lists the ones nothing uses, for you to pick. Files that appear in or leave the project's folder show in the project manager at once.

## Changes in the IDE

- Opening a project opens its main form. Turn it off in Tools > Options, "Save and recovery".
- The editor's tool bar follows the kind of document. Markdown documents have buttons for headings, lists, tables and links.
- The New Items window has the kinds at the left and their items at the right.
- The windows that edit a list, such as collections, menus and action lists, all look alike.
- A set of open files is a "workspace", an arrangement of windows a "layout".
- Version information in the project options can raise the build number at every build.
- Locked controls show a padlock on their handles, and labels and empty images have a dotted border in the designer.
- Help opens as pages you can search. F1 shows help for the name at the caret or opens the help window elsewhere.
- **Report Bug** in an error window lets you read and edit the report in the browser before you post it on GitHub. Nothing is sent before you click it.
- The installer is new. An update that fails or is cut off puts the version you had back, and files the new version no longer has are removed. Files in the samples folder are not removed.

## Main fixes

- The tool bar buttons on source, Markdown and model tabs did nothing when clicked.
- Forms with standard actions, `TThumbView`, `TBreadcrumb` or `TMarkdownViewer` opened only as text in the designer, among them the notepad example of 0.5.0.
- Bring to front and send to back are saved in the form file.
- A minimap you had closed came back at the next start.
- Closing a form over another window moved the focus to another program.
- "Merge cells" was offered on a grid with nothing selected.
- `ShowHint`, `ControlStyle`, `Margins` and `DisableAlign` had no effect on a form.
- RTTI's `Invoke` passed a `Variant` and small `const` records wrongly.
- A review of the whole IDE fixed bugs in saving options, recovering files, building, the debugger, the form designer and refactoring.

## Known issues

Problems that are not fixed yet, and how to avoid them, are in [Known issues](known-issues.md).
