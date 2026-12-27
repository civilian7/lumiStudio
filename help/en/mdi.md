# MDI

MDI shows several child windows inside one main window. It suits business screens where the windows differ in size and several are looked at together. The names and the behavior are Delphi's (Windows MDI), so Delphi MDI code moves over as it is.

## Getting started

1. Set the main form's `FormStyle` to `fsMDIForm`. What is left after the controls aligned to its edges, such as menus and toolbars, is the area the child windows live in.
2. Set `FormStyle` to `fsMDIChild` on each form that is to be a child.
3. A child form is shown as soon as it is created. There is no need to call `Show`.

```pascal
procedure TMainForm.NewOrderClick(Sender: TObject);
begin
  TOrderForm.Create(Application);
end;

procedure TOrderForm.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  Action := caFree;
end;
```

A form made more than once gets the names Delphi gives: `OrderForm`, `OrderForm_1`, `OrderForm_2`.

The close button of a child window, or `Close`, calls `OnCloseQuery` and then `OnClose`. As in Delphi, `Action` starts as `caMinimize`. To free the form when it is closed, set `caFree` as above.

| `Action` | What happens |
|---|---|
| `caMinimize` | The window is minimized. This is the default. |
| `caFree` | The form is freed. |
| `caHide` | The window is hidden. `Show` brings it back. |
| `caNone` | Nothing. |

When the main form is closed, it first asks each child's `OnCloseQuery`. If one of them refuses, the main form stays open.

## On the main form

| Name | What it does |
|---|---|
| `MDIChildCount` | The number of open child windows |
| `MDIChildren[I]` | A child window. `[0]` is the active one; the rest follow in the order they were last active. |
| `ActiveMDIChild` | The active child window, or `nil` |
| `Cascade` | Arranges the windows in steps. |
| `Tile` | Arranges the windows side by side without overlap, in the direction of `TileMode`. |
| `TileMode` | `tbHorizontal` stacks them top to bottom, `tbVertical` puts them left to right |
| `ArrangeIcons` | Lines up the minimized windows along the bottom. |
| `Next`, `Previous` | Go to the next or the previous child window. |
| `WindowMenu` | The list of open windows is added under this menu item. |
| `MDIAreaRect` | The area the child windows sit in, in the form's coordinates and in the unit of `Left` and `Width` |
| `MDIAreaScreenRect` | The same area in screen coordinates (the monitor's pixels) |
| `MdiClient` | The control that is that area, or `nil` when the form is no MDI main form |
| `MDIOptions` | The choices described under "Better than Delphi" |
| `MDIBackground` | The picture behind the child windows |
| `MDIBackgroundStyle` | How that picture is placed |
| `MDIBackgroundSaturation` | The saturation of that picture: 0 is grayscale, 100 its own colors (the default) |
| `MDIBackgroundOpacity` | The opacity of that picture. A smaller number mixes it with the background color, so it looks fainter: 0 is invisible, 100 leaves it as it is (the default) |

Outside the main form, use the same names on `Application.MainForm`, in a unit that uses `Vcl.Forms`. A main form that is no MDI main form answers that it has no children.

```pascal
for var I := Application.MainForm.MDIChildCount - 1 downto 0 do
  Application.MainForm.MDIChildren[I].Close;
```

`ActiveMDIChild` and `MDIChildren[I]` are a `TCustomForm`. To put one in a `TForm` variable, add `as TForm`.

### A background picture

A picture in `MDIBackground` is shown in the area behind the child windows. Choose a file with the `...` button in the inspector and it appears in the designer as well. PNG, JPEG, BMP, GIF, ICO, TIFF and SVG are read. Delphi has no such property.

| `MDIBackgroundStyle` | What it looks like |
|---|---|
| `mdbTile` | Repeated from the top left. This is the default. |
| `mdbStretch` | Stretched over the whole area. The proportions are not kept. |
| `mdbCenter` | In its own size, in the middle. Of a picture larger than the area, the middle part is seen. |

```pascal
MDIBackground.LoadFromFile('logo.png');
MDIBackgroundStyle := mdbCenter;
```

The form file has it like this. Keep the picture in the form's folder or below it, and the build copies it next to the program. A picture from elsewhere is written with its full path and is not copied.

```
MDIBackground = file("images/logo.png")
MDIBackgroundStyle = mdbCenter
```

Where the picture does not reach, and where it is transparent, the usual background color is seen. At a display scale of 150% the picture is 1.5 times as large, as in `TImage`. To keep the picture from distracting, turn its color and strength down, for example `MDIBackgroundSaturation := 30` and `MDIBackgroundOpacity := 25`. Both take 0 to 100; another value raises `ERangeError`.

A picture changed in code is drawn at once, and `MDIBackground.Clear` removes it.

## Child windows

- A new window opens where Windows puts it: one step right and down from the one before. Its size is the size set on the form.
- `WindowState` `wsMaximized` fills the area, `wsMinimized` leaves only the caption at the bottom, and `wsNormal` brings the window back to where it was.
- While a child is maximized, the main window's title is `application title - [child title]` and the child's caption is gone. The child's system menu sits at the start of the main menu bar and its minimize, restore and close buttons at the end. If the main form has no menu bar, the caption stays as one row at the top of the area.
- While a window is maximized, the window you go to becomes the maximized one. Closing the maximized window maximizes the next one. Opening a new window ends the maximized state.
- A minimized window goes behind the others, and the window now on top becomes the active one.
- A double click on the caption maximizes or restores. Drag the caption to move the window and its border to resize it.
- `BorderStyle` and `BorderIcons` decide the border and the buttons of a child window. A window without a maximize button is not maximized.
- `Left` and `Top` are the place within the area. `Width` and `Height` are the size of the form inside the caption and border.
- When another window becomes active, `OnDeactivate` of the old one is called first and `OnActivate` of the new one after it.
- Each window remembers the control that last had the focus and gives it back when you return. Tab stays inside the active window.
- Scroll bars appear when a window reaches outside the area.
- Setting `FormStyle` to `fsMDIChild` at run time shows the form as a child at once; setting another value takes it out of the area and makes it a window of its own.

## Menus

### The window menu

Give a menu item to `WindowMenu`, and a separator and the numbered list of open windows are added under it. The active window has a check mark, and choosing an item goes to that window. Past nine windows, only nine are listed, followed by "More Windows...", which opens a list of all of them.

```pascal
WindowMenu := MenuBar1.FindByName('Window1');
```

In a form file, write the `Name` of the menu item in `WindowMenuName`.

### A child form's menu

A menu bar on a child form is not shown inside the child window. While that window is active, its menus are merged into the main menu by Delphi's rule: a top-level item whose `GroupIndex` equals that of a main menu item replaces it, and other items are inserted where their number falls. When another window becomes active, the main menu is as it was.

### The system menu

A right click on a child's caption, or Alt+-, opens a menu with Restore, Move, Size, Minimize, Maximize, Close and Next. Move and Size work with the arrow keys; Enter keeps the result and Esc goes back.

## Keyboard

| Key | What it does |
|---|---|
| Ctrl+F6, Ctrl+Tab | Next window |
| Ctrl+Shift+F6, Ctrl+Shift+Tab | Previous window |
| Ctrl+F4 | Close the active window |
| Alt+- | The active window's system menu |

## Better than Delphi

These are improvements that do not change what unchanged Delphi code gets. Where the result would differ, a property chooses.

- **The designed size from the start.** A child window has its place and size before it is seen. It does not open at a default size and then change.
- **The place can be set.** In a form file, `StartPosition` `spDesigned` opens the window at `DesignedLeft`, `DesignedTop`, and `spScreenCenter` in the middle of the area. In code, use `Position`: `poDesigned` is the designed place and size, `poDefault` the place and size Windows gives, and the centered values such as `poMainFormCenter` the middle of the area.
- **A child can be created hidden.** With `MDIAutoShow` set to `False`, the window is not shown until `Show` is called. Use it to fill the form before it appears.
- **A child can be hidden.** Delphi raises an exception when an MDI child is hidden. Here `Hide` and `Show` work.
- **`Constraints` hold**, both when the size is set in code and when the border is dragged.
- **`mdoKeepMaximized` in `MDIOptions`** (off by default): a new window opens maximized while another is maximized, without shrinking and growing again.
- **`mdoIconsFollowResize` in `MDIOptions`** (on by default): minimized windows follow the bottom edge when the main window is resized. When it is off they stay where they were, as in Windows.
- Windows stay sharp at any display scale and take the look of the application's theme.

## Differences from Delphi

- A child window has no window handle of its own and is drawn inside the main window. A child form's `Handle` is the main window's handle.
- The area the child windows sit in has no window handle either, so there is no `ClientHandle`. See "Code that used `ClientHandle`" below for what to write.
- Calling `Show` on an `fsMDIChild` form when there is no MDI main form does not raise an exception. The form opens as a window of its own.
- The caption height, border width and cascade step are those of the application's theme, not of Windows. The rule of the cascade is the same.
- Setting `FormStyle` to `fsMDIChild` on a form that is already shown as a window of its own does not move it into the area.
- Controls that have their own window, such as ActiveX controls and web views, show through child windows that overlap them.

## Code that used `ClientHandle`

| Delphi code | Here |
|---|---|
| `GetWindowRect(ClientHandle, R)` | `R := MDIAreaScreenRect` |
| Sizing a child window by what `GetWindowRect` gave | `R.Width` and `R.Height` of `R := MDIAreaRect` |
| `Windows.GetClientRect(ClientHandle, R)` | `R := MdiClient.ClientRect` |
| `InvalidateRect(ClientHandle, nil, True)` | `MdiClient.Invalidate` |
| `LockWindowUpdate(ClientHandle)` and `LockWindowUpdate(0)` | Delete both lines. |
| `SendMessage(ClientHandle, WM_MDICASCADE, 0, 0)` | `Cascade`. `WM_MDITILE` is `Tile`, `WM_MDINEXT` is `Next`, `WM_MDIICONARRANGE` is `ArrangeIcons`. |

- `MDIAreaRect` is in units of 96 DPI, `MDIAreaScreenRect` in the monitor's pixels. At a display scale other than 100% their sizes differ. Use `MDIAreaRect` to size controls and forms, and `MDIAreaScreenRect` for functions of Windows.
- Both are the whole area, also while it shows scroll bars. They are empty when the form is no MDI main form.
- `Width` and `Height` of a child form are its inside, without the border and the caption. To fill the area, set `WindowState := wsMaximized` instead of computing a size.
- `LockWindowUpdate` is not needed because nothing is drawn while a handler makes or moves windows. After it returns, only their final places are shown.

## Moving a Delphi project

`lumi migrate` keeps `fsMDIForm` and `fsMDIChild`. A form's `WindowMenu` becomes `WindowMenuName`. The `GroupIndex` of menu items is kept, so menus merge by the same rule.
