# VCL components and events

## Controls

Use `TMemo` for multiline text. Setting `Enabled` to `False` dims the control just as it does for `TEdit`.

TForm.Caption sets the window title. TEdit.Text holds the current input. TButton.OnClick points to an event handler. TLabel.Caption displays instructions or a result. Use the Name in the Object Inspector to identify each instance.

```pascal
procedure TForm1.Button1Click(Sender: TObject);
begin
  Self.Caption := 'Hello ' + Edit1.Text;
end;
```

[![The window title is Hello Mina](assets/hello.png)](assets/hello.png)

*The handler changes the window title while the button caption remains Hello.*

## Ownership and layout

TButton.Create(Self) makes the form its owner when Self is a form. Parent determines its visual container. Do not free the button at the end of a handler if it should remain visible.

See [event binding](button-event.md), [data-aware grids](database.md), [Canvas](canvas-painting.md) and [styles](platform-reference.md#styles-css).

## Put document tabs in the title bar

Place a `TTitleBar` on the form, put a `TTabControl` **inside the title bar** and set **Align** to `alClient`. Tabs fill the space between the window icon and the window buttons. Drag an empty area between controls to move the window.

This [form file](form-syntax.md) example enables reordering, scrolling and buttons for adding and closing tabs. All switches set to `true` here default to `False`.

```text
TitleBar: TTitleBar {
  DocumentTabs: TTabControl {
    Align = alClient
    TabMinWidth = 90
    TabMaxWidth = 220
    AllowTabDrag = true
    AllowTabScroll = true
    ShowAddButton = true
    ShowCloseButton = true
    ShowContextMenu = true
    CloseOnMiddleClick = true
  }
}
```

### Tab widths and scrolling

- `TabMaxWidth` caps the width of long tabs. Hover over a truncated caption to see it in full. The default of 0 sets no limit. A fixed `TabWidth` overrides this limit.
- When space runs out, the widest tabs shrink first, down to `TabMinWidth`. The default of 0 prevents shrinking. Both widths use logical pixels at 96 DPI.
- Enable `AllowTabScroll` if the tabs still do not fit. Scroll with the arrow buttons or mouse wheel. Selecting a tab brings it into view.

### Keep tabs and documents in sync

`TTabControl` displays the tabs. Show the selected document in `OnChange` and use the following events to maintain the document list.

- **Add**. `ShowAddButton` displays a **+** button after the last tab. Create the document and add its tab in `OnAddTabClick`.
- **Move**. Enable `AllowTabDrag` to reorder tabs. Each position crossed raises `OnTabMoved`. Call `Documents.Move(AFromIndex, AToIndex)` to keep the list in order. Avoid adding or deleting tabs in this handler while the drag is underway.
- **Close**. `ShowCloseButton` displays a close button. `CloseOnMiddleClick` lets users middle-click tabs that have this button to close them. Enable `ShowContextMenu` to right-click a tab and close that tab, the others, those to its right or all tabs.
- **Confirm changes**. Ask about saving in `OnBeforeTabClose` for each tab. Set `AAllow := False` to cancel. Otherwise, close the document and call `DocumentTabs.Tabs.Delete(AIndex)` in `OnCloseTab`. If you remove a tab before the selected one, decrement `TabIndex` to keep the same document selected.

## Hide the accent line on the selected tab

Both `TTabControl` and `TPageControl` draw an accent line on the selected tab by default. To hide just the line, select the tab control in the Form Designer and change **ShowActiveAccent** from its default value of `True` to `False` in the Object Inspector.

The selected tab keeps its background in both controls. It also keeps its text color in `TTabControl` and its font weight in `TPageControl`.

## TMenuItem check state and Click

Hovering over an item opens its submenu after the menu delay set in Windows. Clicking the item opens it immediately.

In `Vcl.Bar`, `TMenuItem.AutoCheck` defaults to `False`. To toggle an ordinary menu item named `ShowGrid` without a linked action or command, use the following code.

```pascal
ShowGrid.AutoCheck := True;
ShowGrid.Click;
```

`Click` runs only when the item is enabled. With `GroupIndex` set to zero, `Checked` changes before `OnClick` runs. Avoid toggling it again in the handler. Items with the same positive `GroupIndex` are mutually exclusive. Clicking the selected item again keeps it selected. If an action or command is linked, manage the check state there.

[RTL/VCL Reference](rtl-vcl.md)
