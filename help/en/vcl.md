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
