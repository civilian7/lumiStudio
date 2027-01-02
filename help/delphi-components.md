# Delphi's components and lumi's

What `lumi migrate` makes of the components on a Delphi form.

For [FireDAC connections](#firedac), review the converted connection properties and the password task in the [project migration guide](projects.md). The converter leaves passwords out of the generated form.

- **automatic**: written to the form as the class in the second column, its properties by the rules.
- **by hand**: left in the form as a comment and reported. The second column is the class to use.
- **none**: left as a comment and reported. There is no counterpart.
- **not needed**: left out.

## Your own components, and those of other makers

A component whose unit is in your project keeps its name. It is treated as what it descends from: a `TShopLabel` on a
`TCustomLabel` by the rules of `TLabel`, one on `TCustomControl` as a control that draws itself. Its unit is converted
with the others. The properties it adds stay in the form, and the report lists them once.

A component of another maker's has no counterpart. It stays in the form as a comment, the controls on it move to its
parent, and the report has it as a `todo`. Its unit goes out of `uses`.

## Delphi's string grid

`TGrid` has a header and columns that are objects, and its row 0 is the first row of data. In Delphi's `TStringGrid`
row 0 is the titles. Code that fills one compiles on the other, a row off.

With `--adapters`, a project that uses `TStringGrid` or `TDrawGrid` gets the unit `DelphiGrid.pas`: both classes on
`TGrid`, with Delphi's rows and columns. `Cells`, `ColCount`, `RowCount`, `ColWidths`, `RowHeights`, `Rows`, `Cols`,
`Objects`, `Selection`, `MouseToCell`, `CellRect`, `OnSelectCell` and `OnDrawCell` work as before, and your forms and
code keep them. So does a grid that makes its own editor: `CreateEditor`, `TInplaceEdit` with its `KeyDown`,
`KeyPress` and `UpdateContents`, `InplaceEditor`, `EditorMode`, `CanEditShow` and `OnGetEditMask`. A grid that follows
the mouse works too: `FGridState`, `ColumnMoved`, `RowMoved`, `ColWidthsChanged`, `RowHeightsChanged`, `SizeChanged`,
`CalcSizingState`, `FocusCell`, `MoveColRow`, `ScrollBars`, `OnColumnMoved`, `OnRowMoved` and `OnFixedCellClick`. What `TGrid` adds, such as sorting and `Columns`, is there as well. The unit is yours to change.

These things differ:

- `OnDrawCell` is not called for the title row. `TGrid` draws its header itself.
- `OnDrawCell` draws on a picture of the cell: use the `Rect` it gets and the grid's `Canvas`.
- When the user picks a cell that `OnSelectCell` refuses, the selection moves there and back.
- `OnSetEditText` comes once, when the editor closes with another text, not at each key. Esc leaves the cell as it was.
- Columns and rows are sized while the mouse moves, so `ColWidthsChanged` and `RowHeightsChanged` come more than once.
- `FGridState` follows the mouse. Write `gsNormal` into it to drop the drag that goes on; another value starts nothing.
- Rows are not moved while the grid is sorted, filtered or grouped, and the title row is not moved at all.
- The grid does not draw from right to left. `ChangeGridOrientation` is there for code that calls it, and does nothing.
- The wheel scrolls the grid after `DoMouseWheelDown` or `DoMouseWheelUp` returned False; it does not move the current cell.
- `DrawingStyle` and `GetEditStyle` are not there.
- There is no `TInplaceEditList`: give the column a list with `Columns[I].EditorKind` and `PickList`.

Without `--adapters` the grid becomes a `TGrid`, and the report lists the places to change.

## Forms

A form file takes `ShowHint`, `BorderWidth` and `DefaultMonitor` of a form, as Delphi's does.

- **`ShowHint`**: every control on the form with `ParentShowHint` (the usual) shows its `Hint` then, and so does what is in
  a panel. Setting `ShowHint` of a control ends its `ParentShowHint`.
- **`BorderWidth`**: the space around the aligned controls, inside the form's `Width` and `Height`; a caption bar the form draws
  itself stays at the edge. Delphi adds the width around the client area instead, so a control with a place of its own
  (`alNone`) moved with it there, and does not here.
- **`DefaultMonitor`**: `dmActiveForm` (the usual), `dmMainForm` and `dmPrimary` open the form on that monitor when it is
  centered on the screen or Windows chooses the place; `dmDesktop` leaves it where it comes. A form with a place of its own
  (`Left` and `Top`, a remembered place, `poMainFormCenter`, `poOwnerFormCenter`) is not moved.

## Delphi's rich edit

lumi has no rich text control of its own. With `--adapters`, a project that uses `TRichEdit` gets the unit
`DelphiRichEdit.pas`: Windows' own rich edit window on a control of lumi. `SelAttributes`, `DefAttributes`, `Paragraph`,
`FindText`, `Lines`, the RTF in files and streams, and messages to its `Handle` work as before.

- Its window lies over what the form draws. A control that overlaps it is behind it.
- The style sheet does not reach it. `Font` and `Color` do.
- It does not print. `OnProtectChange` is not called.

`TDBRichEdit` is not covered: its text has no formats here (`TDBMemo`).

## Delphi's TImage

lumi's `TImage` shows a picture and nothing more. With `--adapters`, a project that uses `TImage` gets the unit
`DelphiImage.pas` with the class `TDelphiImage`, and your forms and code use that one. `Picture` with its `Bitmap`,
`Graphic` and `Icon`, `Canvas`, `AutoSize`, `Center`, `Stretch`, `Proportional` and `Transparent` work as before.

- JPEG, PNG and GIF pictures are of the class `TImageGraphic`. It writes PNG.

A project that uses `TMetafile` gets the unit `DelphiMetafile.pas` as well, with `TMetafile` and `TMetafileCanvas` on
Windows' enhanced metafiles.

## Delphi's check boxes and radio buttons

lumi's `TCheckBox` and `TRadioButton` call `OnClick` when the user presses them. Delphi's call it at every change of the
value, in code too. With `--adapters`, a project that uses them gets the unit `DelphiCheckBox.pas` with `TDelphiCheckBox`
and `TDelphiRadioButton`, and one that uses `TDBCheckBox` gets `DelphiDBCheckBox.pas` with `TDelphiDBCheckBox`. Your forms
and code use those:

- `Checked := True` or another `State` calls `OnClick`, or executes the action, once, when the value changes.
- A radio button calls it when it goes on. The others in its group are off by then, and do not call theirs.
- An action that changes its `Checked`, and a record that changes, call nothing. Nor does a change while `ClicksDisabled` is on.

One thing differs: nothing is called while a form is loaded. Delphi calls `OnClick` there when a form that inherits has
another `Checked` than its ancestor, before the form is complete. Call the handler in `OnCreate` if you need it.

## Pictures of buttons and image lists

An icon of 16 x 16 points blurs when Windows scales the screen. `lumi migrate` makes the small pictures of a form into
shapes (`.svg` files beside the form), which stay sharp:

- **`TImageList`:** every picture becomes an item. A picture with nothing in it keeps its place, so each `ImageIndex` stays right.
- **`Glyph` of a `TBitBtn` or a `TSpeedButton`:** it goes into an image list of the form, `<form>Glyphs`, and the button names
  it with `Images` and `ImageIndex`. The same picture is there once.
- **What stays a bitmap:** a `Glyph` that the form's unit uses, one larger than 64 points, and the picture of a library's
  button that takes nothing else. `Picture` of a `TImage` stays the picture it is.

Details of one point may look different: open the form and look at the icons. To replace one, put another `.svg` file in
its place.

With `--adapters`, a project that uses `TBitBtn` gets the unit `DelphiButton.pas`: `Glyph`, `Layout`, `Margin`,
`Spacing` and `Kind` work as before. `Kind` sets the caption and the answer, and brings no picture.

## Delphi's dialogs

With `--adapters`, a project that uses `TOpenDialog`, `TSaveDialog`, `TOpenPictureDialog`, `TSavePictureDialog`,
`TColorDialog`, `TFontDialog`, `TPrintDialog` or `TPrinterSetupDialog` gets the unit `DelphiDialogs.pas`. They stay
components of the form, and `Execute` returns a `Boolean` as before. `TPrintDialog` is called `TDelphiPrintDialog`
there, because lumi has a dialog of that name.

- The dialogs for files are lumi's. The others are the ones of Windows.
- `OnCanClose` is asked after the dialog has closed. When it says no, the dialog comes again.
- `TFindDialog`, `TReplaceDialog` and `TPageSetupDialog` are not among them.

## Delphi's tree view

With `--adapters`, a project that uses `TTreeView` gets the unit `DelphiTree.pas` with the class `TDelphiTreeView`, and
your forms and code use that one. It is lumi's `TTreeView` with Delphi's `Items`, `Selected`, `TopItem`, `DropTarget`,
`GetHitTestInfoAt` and events, and with nodes that have `Level`, `Data`, `AbsoluteIndex`, `MoveTo`, `DisplayRect` and the
others. The nodes a form keeps in `Items.NodeData` come along.

- A node has no item of a window behind it: `ItemId` is the node, and messages such as `TVM_GETITEM` do nothing.
- `OnCustomDrawItem` may change the font and the brush of `Canvas`, or draw the row itself and set `DefaultDraw` to
  `False`. What it draws with `DefaultDraw` at `True` is not shown.
- A text is edited with F2 or `EditText`, not with a second click.
- The pictures of `StateImages` are not drawn.

## Menu items

A menu item is an item of its menu here, not a component of the form. Where your code names one, the form's class gets a
function of that name, which finds the item in the menu: `Copy1.Enabled := False` works as before. An item made in code
belongs to nobody until it is added, so `TMenuItem.Create(Self)` becomes `TMenuItem.Create(nil)`.

`TMenuItem.Click` activates an enabled item. With `AutoCheck` enabled, the item updates `Checked`
before calling `OnClick`. Remove any duplicate toggle in the handler. See the [menu example](vcl.md).

`Vcl.Menus` has the functions that make items in code: `NewItem`, `NewLine`, `NewSubMenu`, `NewMenu` and `NewPopupMenu`, with
Delphi's parameters. `Menu.Items.Add(NewItem('Open', TextToShortCut('Ctrl+O'), False, True, OpenClick, 0, 'OpenItem'))` works
as before. `NewMenu` returns a `TMenuBar`, already on the form it is given. `Alignment` of a `TPopupMenu` is Delphi's:
`paRight` and `paCenter` put the right end or the middle of the menu at the point it is given. A `TPopupMenu` with `AutoPopup` off opens by `Popup` only, not by the right button.

`MainMenu1.Items` and `PopupMenu1.Items` are lists here (`TMenuItems`). Where code wants the `TMenuItem` they are in Delphi,
write `MainMenu1.Items.Root`: `Walk(MainMenu1.Items.Root)`, `Item := PopupMenu1.Items.Root`. What is added to the root or
deleted from it is added to the menu or deleted from it. As in Delphi, it is the `Parent` of the items at the top of the menu
(`Item.Parent.IndexOf(Item)`) and has no `Parent` itself; `IsRoot` tells it from an item one can see. `Items.Find('Open')`
finds an item by its caption, without case and `&`; `FindByName` finds it by its name, which a translation does not change.

`Item[0]` is the first item below `Item`. `Break` (`mbBreak`, `mbBarBreak`) starts a new column of an open menu; on
the items of a menu bar it has no effect. There is no `Handle`: a menu here is no `HMENU`.

With `OwnerDraw` of the menu on, your code draws the items that have an `OnDrawItem`, in submenus too; the menu draws the
others. `Width` and `Height` of `OnMeasureItem` are the whole item and come with the usual size. An item of a menu bar has only
its width asked. The menu draws the arrow of a submenu itself.

## Members that do something else than in Delphi

Most members of the standard controls do what Delphi's do. These differ:

- **Rounding of a number that is shown:** `Format`, `FormatFloat`, `FloatToStrF` and `DisplayFormat` round a `Double` as the number
  you see: 1.005 with two decimals is 1.01, and 1.00 in Delphi, which rounds the binary value.
- **Right to left:** there is no layout from the right. `IsRightToLeft` and `UseRightToLeftAlignment` are always `False` for a
  control that was not set, and `Application.BiDiMode` is kept but has no effect.
- **`PixelsPerInch` of a form** is always 96, because the display scale is applied when a form is drawn. Setting it has no effect.
- **`TransparentColor` of a form:** a dot is see-through when it has exactly `TransparentColorValue`. Smoothed edges of texts and
  lines have other colors and stay. Clicks go through where the form is transparent.
- **`BevelOuter` and `BevelInner` of a panel:** the outer bevel is the panel's `Border`, a thin line in the color of the theme.
  A new panel has none (`bvNone`; `bvRaised` in Delphi). `bvRaised` shows it, `bvLowered` darkens its top and left, and `bvSpace`
  leaves the room without a line. The inner bevel is a second line, `BorderWidth` further in.
- **`Style` of a progress bar** is Delphi's, `pbstNormal` or `pbstMarquee`, and not a CSS text. A bar takes its CSS from
  `StyleClass`. It is not kept in the form: `Indeterminate` is.
- **`Thousands` of `TUpDown`** is `False` at first, and `True` in Delphi.
- **`Buttons` of a radio group** are the items of `Items`, with `Caption`, `Enabled`, `Color` and `Tag`. They are not controls.
- **`ItemIndex` of a radio group** set in code does not call `OnClick`; Delphi calls it. Call the handler yourself after setting it.
- **A masked edit:** `Text` has a space for each position that is not filled, as in Delphi, but it is empty when nothing was typed,
  where Delphi gives the literals (`'   -    '`). Compare with `''`. A value without its literals (`'1234567'` for `000-0000;1;_`)
  is put in whole; Delphi loses the characters that meet a literal. `EditText` is what was typed, without literals and blanks, and
  is only read; in Delphi it is the text on the screen.
- **`Lines.Count` of a memo** counts the empty line after a last line break; Delphi's does not.
- **`AutoComplete` of a combo box** is `AutoFilter`: the open list shows the items that fit what is typed. The rest of a text is not
  filled in.
- **`ItemFocused` of a list view:** without `MultiSelect` the focused item is the selected one, so setting it selects.
- **A scroll box:** `Range` does not turn `AutoScroll` off, so controls beyond it stay in reach.
- **`AutoScroll` of a form** is `False` at first, as in Delphi. Turned on, the form scrolls by its bars, the wheel and the
  focus. Menu bar, caption bar, ribbon, status bar and a dialog's buttons stay where they are; `KeepsPlace` does the same
  for another aligned control. While it is off, `HorzScrollBar` and `VertScrollBar` only keep their values. `Increment` of a
  form's bars is kept, not used. The designer and an MDI main form do not scroll.
- **`TabWidth` of a list box** at 0, its first value, does not split the text at tabs.
- **Panels of a status bar:** `pbLowered` is the usual look, a line between the panels.

## Combo boxes that the application draws

`Style` takes `csOwnerDrawFixed` and `csOwnerDrawVariable`. In a form file they are written `cbsOwnerDrawFixed` and
`cbsOwnerDrawVariable`. The handler draws on `Canvas` in `Rect`, as in Delphi:

- **The events:** `OnDrawItem` has Delphi's parameters. `OnPaintItem` is lumi's: it draws with Direct2D, is called with any
  `Style`, and comes first when both are set. A class of your own on `TCustomComboBox` publishes either, and overrides
  `DrawItem`, `MeasureItem`, `SetStyle`, `DropDown` and `AdjustDropDown`.
- **`State`:** the closed box has `odComboBoxEdit`, and with the focus `odSelected` and `odFocused` too. The current line of
  the open list has `odSelected` and `odFocused`. A disabled box has `odDisabled`, and so does an item that cannot be chosen.
- **Colors and focus:** `Canvas` comes with the font and the background of the box, or with `clHighlight` and
  `clHighlightText` for a selected item. The dotted focus rectangle is drawn over the item afterwards.
- **Heights:** `OnMeasureItem` is called for each item every time the list of a `csOwnerDrawVariable` box opens. The height of
  the closed box is the control's `Height`. `ItemHeight` does not change it.
- **Display scale:** `Rect` stays in units of 96 DPI and the canvas scales. Text and lines stay sharp. Code that asks the
  device context for pixels has to take the scale into account.
- **Events of every combo box:** `OnDropDown`, `OnCloseUp`, `OnSelect` and `OnChange` are Delphi's. `OnSelect` comes when the
  user picks an item, and `OnChange` comes before it.
  `OnFillItems` is lumi's: it gets `Items` to fill when the list opens, and again for each letter typed while it is open.
- `csSimple`, the list that is always open, is not there: use a `TListBox`.

## List boxes that the application draws, and virtual ones

`Style` of `TListBox` and `TDBListBox` is Delphi's: `lbStandard`, `lbOwnerDrawFixed`, `lbOwnerDrawVariable`, `lbVirtual`
and `lbVirtualOwnerDraw`. It is not the CSS text that `Style` is on other controls. A list takes its CSS from `StyleClass`.

- **Drawing:** `OnDrawItem` has Delphi's parameters and draws on `Canvas` in `Rect`. The colors, the focus rectangle and
  the display scale are as for a combo box, above. `OnPaintItem` draws with Direct2D, is called with any `Style`, and
  comes first when both are set.
- **`State`:** a selected item has `odSelected`. The current item has `odFocused` while the list has the focus. A disabled
  item, and every item of a disabled list, has `odDisabled`.
- **Check boxes:** with `ShowCheckBoxes` the list draws the box, and `Rect` starts to the right of it.
- **Heights:** `OnMeasureItem` is asked for each item of an `lbOwnerDrawVariable` list, and again when the items change. Call
  `VirtualItemsChanged` when the heights change for another reason.
- **Group headers and separators** are drawn by the list and not by the handler.
- **Virtual styles:** set `Count`, and `OnData` gives the text of a row. `OnDataFind` finds a row for typed letters; without
  it the list asks for the texts one after another. `Strings.Objects[Index]` asks `OnDataObject`. The items of the list are
  not shown, and adding one raises an `EInvalidOperation`. So does setting `Count` of a list that is not virtual.
- **More than a text:** `VirtualCount` and `OnGetItem` do the same with icons, descriptions and group headers.

`Columns` of a list box is Delphi's too: the number of columns seen at once. The items go down to the bottom and on in the next
column, and the list scrolls sideways, by the wheel as well. The left and right arrow keys go to the same line of the column
beside. Every item is `ItemHeight` high then, so a `lbOwnerDrawVariable` list stays in one column.

## Colors of a calendar

`CalColors` of `TMonthCalendar`, and of `TDateTimePicker` for the calendar it opens, has Delphi's six colors: `BackColor`,
`TextColor`, `TitleBackColor`, `TitleTextColor`, `MonthBackColor` and `TrailingTextColor`. Each is `clNone` at first, which is
the theme's color. A color you give stays the same in a dark theme, so give the text one together with its background.
Windows' own calendar shows only `BackColor` when visual styles are on: a form with colors that never showed there shows them
here.

## Labels and tabs that the application draws

A label that overrides `DoDrawText` is drawn and measured by it, with GDI on `Canvas`; it is called twice for a paint (on
black and on white, which tells what is transparent). `GetLabelText` gives another text than `Caption`. A `TTabControl`
and a `TPageControl` with `OwnerDraw` call `OnDrawTab` (or a handler of `CN_DRAWITEM`) for each tab;
`(Control as TPageControl).Pages[TabIndex].Caption` is its text. The event that draws a page's tab with Direct2D is
`OnPaintTab`.

`TabHeight` and `TabWidth` are Delphi's on both, and 0 is the usual size. The designer writes those of a `TPageControl` as
`TabBarHeight`, `TabMinWidth` and `TabMaxWidth`. Where a form file has one of these as well, it wins, in any order.

Both `TTabControl` and `TPageControl` display an accent line on the selected tab by default.
Set `ShowActiveAccent` to `False` to hide the line while keeping the selected tab's background.

Reading `Handle` of any `Canvas` puts its changed font, brush and pen on the device context, so
`DrawText(Canvas.Handle, ...)` draws with them.

`TPageControl.OnChange` comes when the user goes to another tab, not when code sets `ActivePageIndex`, as in Delphi.
`OnTabChange` comes both times.

## KeyPreview and Enter to the next field

`KeyPreview` works as in Delphi: the form's `OnKeyDown`, `OnKeyPress` and `OnKeyUp` come before the control's, and a key they make 0
(`#0`) does not reach it. It is off unless the form file turns it on. A form without a focused control gets the keys either way.

A key goes through these in order, and ends at the first that uses it:

1. shortcuts of actions and menus
2. Tab; Enter for the default button, Esc for the cancel button, and both for the cell being edited in a grid and for `KeyEntry`
3. forms with `KeyPreview`, the outer one before a form inside it
4. the control

- **Enter to the next field:** `if Key = #13 then begin Key := #0; SelectNext(ActiveControl, True, True); end` in `FormKeyPress` moves
  one field, and so does `Perform(WM_NEXTDLGCTL, 0, 0)`. With a default button on the form Enter presses the button only, as in
  Delphi. With `KeyEntry` on, that moves the focus and `FormKeyPress` does not see the Enter.
- **Text that is no value for its field** (`12-5` in a number box, day 0 in a date): `Perform(WM_NEXTDLGCTL, 0, 0)` stays there, as Tab
  does. `SelectNext` moves on, and the field keeps the text and shows the error. Either way the field has its earlier value, and the OK
  button does not run until the text is corrected or the person has been told.
- **Order of the fields:** `SelectNext`, `SelectFirst` and `FindNextControl` go by `TabOrder`.
- **Esc in a modal form:** the form closes when no handler of a form with `KeyPreview` makes Esc 0 (`#0`). Esc that closes an open
  list is not told to the form.
- **Memo, code editor, grid:** Enter that `FormKeyPress` makes `#0` adds no line and moves no row.
- **`OnKeyDown` of a grid** is called once for a key, before the grid uses it: `Row` is still the row the arrow leaves. A key made 0
  ends there: the cell is not opened, the row not changed, the record not inserted or deleted. While a cell of a `TGrid` or a
  `TDBGrid` is edited, the keys are its editor's and the grid's `OnKeyDown` is not called. With Delphi's grids it is, before the
  text is in the cell, so an Enter that saves would save the old one. `TStringGrid` of `--adapters` calls it, as in Delphi.
- **`OnKeyPress` of a grid** gets each character typed into a cell, the one that opens the editor too. A character made `#0` is not
  typed.
- **A disabled control** keeps the focus when code disables it, but takes no keys until it is enabled again.
- **Forms of their own:** a main form does not see the keys of its MDI children, and no form those of a dialog shown in it.
- **Alt:** `FormKeyDown` gets Alt+letter and F10. Made 0, the letter is no access key and the menu does not open. There is no
  `OnKeyPress` with Alt.
- **Korean and emoji:** letters composed in an edit or a memo go straight into it, without `OnKeyPress`. An emoji comes to
  `OnKeyPress` in two halves.
- **Barcode scanner:** what `TBarcodeScanner` takes is not told to the form.

## Clicks and drawing of a TDBGrid, and OnScroll of a scroll bar

`TDBGrid.SelectedField` reads or moves the focused column within the current row. Check for `nil`
before using the field. `ReadOnly` maps to `goReadOnly` in `Options`. See the [grid example](database.md).

`OnCellClick`, `OnTitleClick`, `OnDrawColumnCell`, `DefaultDrawColumnCell` and `DefaultDrawing` of `TDBGrid`, and `OnScroll` of
`TScrollBar`, have Delphi's parameters, so handlers are taken over as they are. `Vcl.DBGrids` has `TColumn` and `TGridDrawState`,
`Vcl.StdCtrls` has `TScrollCode`. The grid's own events with a column and a row number, `OnHeaderClick` and `OnDrawCell`, are
there as well.

- **`TColumn`** in a handler has `Field`, `FieldName` and `Title.Caption` besides what a column of `TGrid` has. `Columns[0]` in code
  is a `TGridColumn`: write `Columns[0].Title` for the title and `Columns[0].DataField`, or `TColumn(Columns[0])` for Delphi's names.
- **`OnCellClick`** comes when the button is released, with the data set on the record of that row. It does not come when the button
  is released on another cell (a range was selected), nor on the blank row below the records, on a group row or for a closed data
  set. With whole rows selected it tells the column under the pointer; Delphi's grid tells the first one.
- **`OnTitleClick`** does not come after the title was dragged to another place. Delphi's grid calls it then.
- **`OnDrawColumnCell`** comes for each cell of a record that is seen. `Column.Field`, `RecNo` and the other fields are the row's,
  also while a record is edited, and the data set does not move. With a data set that is not one of the platform's, the other rows
  are drawn by the grid while a record is edited.
  - What is drawn stays within the cell.
  - `DefaultDrawing = False` leaves the cell empty for the handler. The lines and the frame of the current cell are drawn all the same.
  - Merged cells are drawn by the grid. So is everything in the form designer.
- **`OnScroll`** comes before the position changes and before `OnChange`; the handler may change `ScrollPos`. Setting `Position` in
  code calls `OnChange` only. The wheel calls it with `scPageUp` or `scPageDown`; Delphi's scroll bar does not move with the wheel.

## Classes of your own on a standard control

- **Text and keys:** `GetSelText` of an edit and a memo is what `SelText` reads, and `DoKeyDown` gets each key after the form's
  `KeyPreview`.
- **Border:** `BorderStyle` of an edit is a `TBorderStyle` (`bsNone` or `bsSingle`), as in Delphi. The kind of line, dashed or an
  underline, is `BorderLine`.
- **`ParentColor` and `ParentFont`** are protected members of `TControl`, so a control of your own can publish them. A control
  directly on `TControl` has no color or font of its own and looks as its parent does with either value.
- **`ParentFont` and `ParentColor` set to True** take the parent's font and color, the form's too, and follow them. The controls
  here begin with a font of their own and the theme's colors.
- **Which color holds:** `Color` and `Font.Color`, and the control's own `Style`, go over the application's and the form's
  style sheets, and those over the theme. It is the same for every control, a form included.
  - Of `Color` and a `background-color` in `Style`, and of `Font.Color` and a `color` in it, the one set last holds. A form
    file that gives both shows `Style`, whatever their order in the file; code that sets `Color` later shows that.
  - `Color := clDefault`, `ParentColor := True`, `Font.Color := clWindowText`, and `clWindow` in an edit or a list, give the
    control back what `Style`, the style sheets or the theme say.
  - A style sheet rule for a state (`Edit:disabled`, `Edit:focus`, `CheckBox:checked` and so on) stays over `Color` and
    `Font.Color`, so that the state can be seen. The border of a required field or an error is not affected by either.
- **Reading `Color`** that was not set gives what Delphi gives: `clWindow` for an edit, a memo, a list and a tree, and for the
  others the color of what they are on, a label included. So `Canvas.Brush.Color := Color` in a control that draws itself
  matches its surroundings.
  - A control on a scroll box or a page gets the color that is seen there, the theme's when the box has none of its own.
  - A panel has the theme's background, which is white with the light theme, whatever the form's color is, and a form the color
    it is painted with. Neither is `clBtnFace`: a panel that is to look like Delphi's sets `Color = clBtnFace`.
  - On a `TCanvas` the system colors are those of Windows: `clWindow` is white with a dark theme too. `ThemedColor` in
    `Vcl.Themes` gives the theme's.
- **`Color` of a form and a frame** is its background, in code and in the form file:
  - A form whose `Color` is not set shows what its style sheet and the theme give it, and a frame lets its parent show through.
    Reading `Color` gives that color. The form file has no `Color` then.
  - `Color := clDefault` takes a color away again.
  - A color stays when the theme changes. `clBtnFace`, `clWindow` and the other system colors are the theme's own, so they
    change with it. To follow the theme, use one of these or set nothing.
  - Controls on it follow with `ParentColor` set. The others keep the theme's colors.
- **`Color` of a control** is its background too, in code: of an edit, a memo, a list box, a list view, a scroll box, a check box,
  a radio button, a group box, a radio group, a progress bar (behind the bar), a status bar, a page control, a date picker and a
  grid. The Object Inspector has it for these and for their database controls, except the progress bar and the page control; of
  the grids it has it for `TDBGrid`.
  - In a grid it is the color behind the cells, every second row too. A color in `Colors` goes over it.
  - What is not set stays the theme's. `Color := clDefault` takes a color away again.
  - A color stays when the theme changes and while the control is disabled. The border goes on showing the focus and an error.
  - `clWindow` on an edit, a memo, a list box and a list view is what they have without a color. The other system colors are the
    theme's own.
  - The pages of a page control take its color. A page with a `Color` of its own shows that.
  - A check box and a radio button show it without `Transparent := False`.
- **`Color` of a label** shows only with `Transparent := False`, as in Delphi.
- **`Font` of a form and a frame** is the font of every control on it whose own font was not set, as in Delphi: what is seen
  and what `Font` reads, in the form file and in code, and already in `OnCreate`.
  - A form whose `Font` is not set changes nothing: each control has the font it was made with, and the form file has no `Font`.
    The font of a new form, written out, counts as not set.
  - The color goes over the style sheets, as a control's own `Font.Color` does, and a control's `Style` goes over it.
  - `font-family` and `font-size` in a style sheet go over `Font`, the form's and the control's own.
  - A button takes the font but not its color, as in Delphi. Caption and menu bars, the status bar and the ribbon keep
    Windows' font.
  - A control that sets one part of `Font` keeps the rest it had, and no longer follows the form. `ParentFont := True` makes it
    follow again. `ParentFont` itself reads `False` in a control that follows without having been asked to.
- **`Font.Color` of a label** and of a `TDBText` is the color of its text. `TextColor` is the
  library's own property for it, and the one set last holds. With `clWindowText` the text has the theme's color, and with
  `ParentFont` the color set on the form, if one was. A disabled label is dimmed.
- **`Font.Color` of the other controls** with a caption or a text of their own (an edit, a memo, a button, a check box, a panel,
  a combo box), and of the items of a list box, a list view and a tree view, is the color of that text. `ParentFont`,
  `clWindowText` and a disabled control are as for a label.
- **`Font` of a group box** and of a radio group is its title's, unless `HeaderFont` has been set. With `ParentFont` its color
  is the form's, if one was set there.
- **A scroll box follows the focus**, as in Delphi, when Tab, an arrow key, Enter (`KeyEntry`) or `SetFocus` in code takes it to a
  field that is not fully in view.
  - If a panel or a group box around the field fits in the view, all of it is shown: the outermost one that fits. Of a field
    larger than the view its top is shown.
  - A field pressed with the mouse stays where it is.
  - It scrolls only in the directions that have a scroll bar (`ScrollBarVisible`).
- **`OnCanResize` and `OnConstrainedResize`:**
  - They come for a form and a control when a size is set, and for a form also while the user drags an edge of its window. The
    sizes are `Width` and `Height`. For a form these are its inside, as `Constraints` are.
  - They do not come when a form is minimized, maximized or restored, nor when the alignment of the parent places a control.
- **`Padding` of a form** keeps the aligned controls away from its edges, on top of `BorderWidth`. A caption bar the form draws
  itself stays at the edge.
- **`BorderIcons`** may change while the form is open. A form with a border keeps its close button without `biSystemMenu` too.
- **What the parent paints:** `StyleServices.DrawParentBackground` with the control's `Handle` draws what the controls behind it
  paint, with their pictures. Other controls lying on them are left out.
- **A panel's parts:** `tpPanelBackground` and `tpPanelBevel` have the system colors, as the cells of a grid (`tgCell...`) have. They
  are there with the visual styles off too.
- **`Paint` and `Canvas`:** what an overridden `Paint` draws on `Canvas` or `Canvas.Handle` shows, before and after
  `inherited Paint`. Nothing has to be declared for it; `PaintsWithGdi` is for a class that handles `WM_PAINT` itself. Drawing on
  `Canvas` outside `Paint` stays until the control is invalidated. `help\en\canvas-painting.md` has the rules.
- **Buffered painting:** `BeginBufferedPaint` works on the `Canvas.Handle` of a bitmap and in the `Paint` of a control. In a `pf32bit` bitmap that keeps
  its alpha, call `BufferedPaintMakeOpaque` before `EndBufferedPaint`, as in Delphi.
- **The ground of a `TBitmap`:** as in Delphi a new bitmap is white, or has the color of `Canvas.Brush` when `Canvas` was used before `SetSize`,
  and so has the part that comes with a larger size. For a picture that begins clear, set `Canvas.Brush.Style := bsClear` before `SetSize`: all
  bytes are 0 then. In a `pf32bit` bitmap the white of a new one has the fourth byte 255, and what GDI draws has 0.
- **Brush and pen:** as in Delphi `Brush.Style := bsClear` forgets `Color`, which reads `clWhite` then, and a `Color` set after it makes the
  brush solid again, also when it is the same color. Set `Color` first and `Style` last for a brush that fills nothing; a form file has them in
  that order. Another `Color` or `Style` ends `Brush.Bitmap`, and a bitmap set on the brush makes `Color` white. A pen with `psClear` stays clear
  when `Color` or `Width` is set.
- **`Application.ShowException`** opens the error window for an exception, also from a handler of `OnException`. With `Unattended` set
  it goes to the exception report.
- **`NotifyControls`:** every child gets the message, also after one has answered it. `Broadcast` ends at the first answer.
- **`GetStrProp` and `SetStrProp`:** they keep every letter of a `string` property. The bytes of an `AnsiString` property come with
  `GetAnsiStrProp` and `SetAnsiStrProp`.
- **Speed buttons:** `Margin` is counted from the edge the picture is at and `Spacing` lies between picture and caption. With
  `Margin` at -1 the content begins at the left, where Delphi puts it in the middle. The caption keeps 4 units of its own.
- **`Screen`'s fonts:** `MenuFont`, `HintFont`, `IconFont`, `MessageFont` and `CaptionFont` are Windows' own, at 96 DPI. Writing to
  them changes nothing on the screen.
- **`TStyleColor`:** `Vcl.Styles` has another type of that name. In a unit with both, write `Vcl.Themes.TStyleColor`. The names
  `scEdit`, `scWindow` and so on need nothing.

## Names that are words of the language

`Match`, `Operator`, `Defer`, `Otherwise`, `BitPacked`, `ConstRef` and `AutoFree` are words of the language here. Where your code
has one as a name, it is written with `&`: `&Match`. It is the same name, and behind a dot it needs none.

## Delphi's JSON classes

With `--adapters`, a project that uses `DBXJSON` or `System.JSON` gets `DelphiJson.pas`: `TJSONObject`, `TJSONArray`, `TJSONPair` and the values, with
Delphi's rules about who frees what. `TJSONReader`, `TJSONWriter` and the reflection classes are not covered.

## Delphi's GDI+ units

With `--adapters`, a project that uses `GDIPAPI`, `GDIPOBJ` or `GDIPUTIL` (with or without `Winapi.`) gets units of those names:
the flat functions, the classes (`TGPGraphics`, `TGPBitmap`, `TGPPen` and the others) and the helpers such as `GetEncoderClsid`.
They draw with the GDI+ of Windows, so the result is the same as Delphi's. `Winapi.GDIPOBJ` starts and stops GDI+; an object
that is freed after that does no harm.

- `Clone` gives an object of the class it is called on.
- `GetFamilies` and `MeasureCharacterRanges` look at the length of the array they are given: one that is too short is
  `InvalidParameter`, and nothing is written behind it.
- `TGPMetafile.Create` with a handle alone asks the handle whether it is a metafile or a device context.
- The functions for DirectDraw surfaces are not there, and neither are those that came with GDI+ 1.1 (effects, histograms).

A project that has a unit of one of these names itself keeps its own. New code draws with the platform's `TCanvas`.

<!-- lumi migrate --list -->

## Standard

| Delphi | lumi | | |
|---|---|---|---|
| TFrame | TFrame | automatic |  |
| TMainMenu | TMenuBar | automatic |  |
| TPopupMenu | TPopupMenu | automatic |  |
| TLabel | TLabel | automatic |  |
| TEdit | TEdit | automatic |  |
| TMemo | TMemo | automatic |  |
| TButton | TButton | automatic |  |
| TCheckBox | TCheckBox | automatic |  |
| TRadioButton | TRadioButton | automatic |  |
| TListBox | TListBox | automatic |  |
| TComboBox | TComboBox | automatic |  |
| TScrollBar | TScrollBar | automatic |  |
| TGroupBox | TGroupBox | automatic |  |
| TRadioGroup | TRadioGroup | automatic |  |
| TPanel | TPanel | automatic |  |
| TActionList | TActionList | automatic |  |

## Additional

| Delphi | lumi | | |
|---|---|---|---|
| TBitBtn | TButton | automatic |  |
| TSpeedButton | TSpeedButton | automatic |  |
| TMaskEdit | TMaskEdit | automatic |  |
| TStringGrid | TGrid | automatic | TGrid's columns are objects (Columns), not ColCount: the unit's code changes, or --adapters |
| TDrawGrid | Vcl.Grid.TGrid | by hand | TGrid with OnDrawCell: its columns are objects; or --adapters |
| TImage | TImage | automatic |  |
| TShape | TShape | automatic |  |
| TBevel | TBevel | automatic |  |
| TScrollBox | TScrollBox | automatic |  |
| TCheckListBox | TListBox | automatic |  |
| TSplitter | TSplitter | automatic |  |
| TStaticText | TLabel | automatic |  |
| TControlBar | Vcl.BarContainer.TBarContainer | by hand | TBarContainer with TToolBar |
| TApplicationEvents | Vcl.AppEvnts.TApplicationEvents | by hand | not a component of a form here: create it in the code of the form, and give it its events there |
| TValueListEditor | TValueListEditor | automatic |  |
| TLabeledEdit | Vcl.Edit.TEdit | by hand | a TLabel and a TEdit |
| TButtonedEdit | Vcl.ButtonEdit.TButtonEdit | by hand | TButtonEdit, or a TEdit with Buttons, SearchIcon or ShowClearButton |
| TColorBox | Vcl.ColorButton.TColorButton | by hand | TColorButton, made in code |
| TColorListBox | Vcl.ColorButton.TColorButton | by hand | TColorButton, made in code |
| TCategoryButtons | Vcl.ButtonGroup.TButtonGroup | by hand | TButtonGroup, made in code |
| TButtonGroup | Vcl.ButtonGroup.TButtonGroup | by hand | TButtonGroup, made in code |
| TDockTabSet | TTabSet | automatic |  |
| TTabSet | TTabSet | automatic |  |
| TTrayIcon | Vcl.TrayIcon.TTrayIcon | by hand | TTrayIcon, made in code |
| TFlowPanel | TFlowPanel | automatic |  |
| TGridPanel | TGridPanel | automatic |  |
| TBalloonHint |  | none | there is no such control |
| TCategoryPanelGroup | Vcl.Accordion.TAccordion | by hand | TAccordion, made in code |
| TLinkLabel | TLinkLabel | automatic |  |
| TControlList | Vcl.CardView.TCardView | by hand | TCardView, made in code, or a TListBox with OnDrawItem |
| TVirtualImage | Vcl.Base.StdCtrls.TImage | by hand | TImage: give the picture again |
| TImageCollection | Vcl.ImgList.TImageList | by hand | TImageList: give the pictures again |
| TVirtualImageList | Vcl.ImgList.TImageList | by hand | TImageList: give the pictures again |
| TTitleBarPanel | Vcl.Base.Forms.TTitleBar | by hand | TTitleBar |
| TNumberBox | TNumberEdit | automatic |  |
| TActionManager | Vcl.ActionList.TActionList | by hand | TActionList with TToolBar and TMenuBar |
| TActionMainMenuBar | Vcl.ActionList.TActionList | by hand | TActionList with TToolBar and TMenuBar |
| TActionToolBar | Vcl.ActionList.TActionList | by hand | TActionList with TToolBar and TMenuBar |
| TPopupActionBar | TPopupMenu | automatic |  |

## Win32

| Delphi | lumi | | |
|---|---|---|---|
| TTabControl | TTabControl | automatic |  |
| TPageControl | TPageControl | automatic |  |
| TImageList | TImageList | automatic |  |
| TRichEdit | Vcl.Memo.TMemo | by hand | TMemo for plain text, TTextEditor for code; there is no rich text; or --adapters |
| TTrackBar | TSlider | automatic |  |
| TProgressBar | TProgressBar | automatic |  |
| TUpDown | TUpDown | automatic |  |
| THotKey | Vcl.KeyCaptureEdit.TKeyCaptureEdit | by hand | TKeyCaptureEdit, made in code |
| TAnimate |  | none | there is no such control |
| TDateTimePicker | TDateTimePicker | automatic |  |
| TMonthCalendar | TMonthCalendar | automatic |  |
| TTreeView | TTreeView | automatic |  |
| TListView | TListView | automatic |  |
| THeaderControl |  | none | there is no such control |
| TStatusBar | TStatusBar | automatic |  |
| TToolBar | TToolBar | automatic |  |
| TCoolBar | Vcl.BarContainer.TBarContainer | by hand | TBarContainer with TToolBar |
| TPageScroller |  | none | there is no such control |
| TComboBoxEx | Vcl.ComboBox.TComboBox | by hand | a TComboBox with Images |
| TTaskbar |  | none | there is no such control |
| TJumpList |  | none | there is no such control |

## Windows 10

| Delphi | lumi | | |
|---|---|---|---|
| TActivityIndicator | Vcl.WinXCtrls.TSpinner | by hand | TSpinner, made in code |
| TToggleSwitch | TSwitch | automatic | State is Checked here |
| TSearchBox |  | none | a TAction with an OnExecute |
| TSplitView | Vcl.NavView.TNavView | by hand | TNavView |
| TRelativePanel |  | none | there is no such control |
| TCalendarView | TMonthCalendar | automatic | the date is Date, its event OnDateChange |
| TCalendarPicker | TDateTimePicker | automatic | Date and Time are one DateTime |
| TDatePicker | TDateTimePicker | automatic | Date and Time are one DateTime |
| TTimePicker | TDateTimePicker | automatic | Date and Time are one DateTime |
| TCardPanel | TPageControl | automatic | pages without tabs: ActiveCard is ActivePage |
| TStackPanel | TFlowPanel | automatic |  |
| TNotificationCenter | Vcl.TrayIcon.TTrayIcon | by hand | TTrayIcon, made in code |
| TWindowsStore |  | none | there is no such control |
| TSharingContract |  | none | there is no such control |
| TEdgeBrowser | Vcl.Edge.TWebView | by hand | TWebView (its events are others) |

## System

| Delphi | lumi | | |
|---|---|---|---|
| TTimer | TTimer | automatic |  |
| TPaintBox | TPaintBox | automatic |  |
| TMediaPlayer |  | none | there is no such control |
| TOleContainer |  | none | there is no such control |
| TDdeClientConv |  | none | there is no such control |
| TDdeClientItem |  | none | there is no such control |
| TDdeServerConv |  | none | there is no such control |
| TDdeServerItem |  | none | there is no such control |

## Dialogs

| Delphi | lumi | | |
|---|---|---|---|
| TOpenDialog | Vcl.Dialogs.TOpenDialog | by hand | not a component of a form here: create it where it is used |
| TSaveDialog | Vcl.Dialogs.TSaveDialog | by hand | not a component of a form here: create it where it is used |
| TOpenPictureDialog | Vcl.Dialogs.TOpenDialog | by hand | not a component of a form here: create it where it is used |
| TSavePictureDialog | Vcl.Dialogs.TSaveDialog | by hand | not a component of a form here: create it where it is used |
| TOpenTextFileDialog | Vcl.Dialogs.TOpenDialog | by hand | not a component of a form here: create it where it is used |
| TSaveTextFileDialog | Vcl.Dialogs.TSaveDialog | by hand | not a component of a form here: create it where it is used |
| TFileOpenDialog | Vcl.Base.Dialogs.TFileOpenDialog | by hand | not a component of a form here: create it where it is used |
| TFileSaveDialog | Vcl.Base.Dialogs.TFileSaveDialog | by hand | not a component of a form here: create it where it is used |
| TTaskDialog | Vcl.TaskDialog.TTaskDialog | by hand | not a component of a form here: create it where it is used |
| TFontDialog | Vcl.FontDialog.TFontDialog | by hand | not a component of a form here: create it where it is used |
| TColorDialog | Vcl.ColorDialog.TColorDialog | by hand | not a component of a form here: create it where it is used |
| TPrintDialog | Vcl.PrintDialog.TPrintDialog | by hand | not a component of a form here: create it where it is used |
| TPrinterSetupDialog | Vcl.PrinterSetupDialog.TPrinterSetupDialog | by hand | not a component of a form here: create it where it is used |
| TFindDialog |  | none | there is none: the search is written on the form |
| TReplaceDialog |  | none | there is none: the search is written on the form |
| TPageSetupDialog |  | none | not a component of a form here: create it where it is used |

## Data Access

| Delphi | lumi | | |
|---|---|---|---|
| TDataSource | TDataSource | automatic |  |
| TClientDataSet | TMemoryTable | automatic | its columns are FieldDefs; ApplyUpdates saves its changes through UpdateDataSet, a TQuery with TableName and KeyFields; a .cds file is not read here |
| TDataSetProvider |  | none | no provider: UpdateDataSet of the TMemoryTable is the query; what its events did goes into the query's |

## Data Controls

| Delphi | lumi | | |
|---|---|---|---|
| TDBGrid | TDBGrid | automatic |  |
| TDBNavigator | TDBNavigator | automatic |  |
| TDBText | TDBText | automatic |  |
| TDBEdit | TDBEdit | automatic |  |
| TDBMemo | TDBMemo | automatic |  |
| TDBImage | TDBImage | automatic |  |
| TDBListBox | TDBListBox | automatic |  |
| TDBComboBox | TDBComboBox | automatic |  |
| TDBCheckBox | TDBCheckBox | automatic |  |
| TDBRadioGroup | TDBRadioGroup | automatic |  |
| TDBLookupListBox | Vcl.DbLookupCombo.TDBLookupCombo | by hand | TDBLookupCombo: there is no list of it |
| TDBLookupComboBox | TDBLookupCombo | automatic |  |
| TDBRichEdit | Vcl.DataControls.TDBMemo | by hand | TDBMemo for plain text; there is no rich text |
| TDBLabeledEdit | Vcl.DataControls.TDBEdit | by hand | a TLabel and a TDBEdit |
| TDBCtrlGrid | Vcl.DbListCtrls.TDBCardView | by hand | TDBCardView, made in code |

## FireDAC

| Delphi | lumi | | |
|---|---|---|---|
| TFDConnection | TDatabase | automatic | the connection: Driver, Server, DatabaseName, UserName |
| TFDTransaction | Data.Sql.Components.TDatabase | by hand | TDatabase's transaction methods; its Commit raises an error when a failed statement has made the server roll the transaction back |
| TFDQuery | TQuery | automatic | the SQL is as it was: see its parameters |
| TFDTable | TTable | automatic |  |
| TFDStoredProc | Data.Sql.Components.TQuery | by hand | a TQuery with the statement that calls it |
| TFDCommand | Data.Sql.Components.TQuery | by hand | a TQuery with the statement that calls it |
| TFDMemTable | TMemoryTable | automatic | its columns are FieldDefs; ApplyUpdates saves its changes through UpdateDataSet, a TQuery with TableName and KeyFields |
| TFDUpdateSQL | Data.Sql.Components.TQuery | by hand | the TQuery's own SQLInsert, SQLUpdate, SQLDelete |
| TFDScript | Data.Sql.Components.TQuery | by hand | a TQuery with the statement that calls it |
| TFDManager |  | not needed |  |
| TFDSchemaAdapter |  | none | FireDAC has more than TDatabase and TQuery do |
| TFDEventAlerter |  | none | FireDAC has more than TDatabase and TQuery do |
| TFDPhysMSSQLDriverLink |  | not needed |  |
| TFDPhysOracleDriverLink |  | not needed |  |
| TFDPhysSQLiteDriverLink |  | not needed |  |
| TFDGUIxWaitCursor |  | not needed |  |

## dbGo

| Delphi | lumi | | |
|---|---|---|---|
| TADOConnection | TDatabase | automatic | the connection: Driver, Server, DatabaseName, UserName |
| TADOCommand | Data.Sql.Components.TQuery | by hand | a TQuery with the statement that calls it |
| TADODataSet | TQuery | automatic | the SQL is as it was: see its parameters |
| TADOTable | TTable | automatic |  |
| TADOQuery | TQuery | automatic | the SQL is as it was: see its parameters |
| TADOStoredProc | Data.Sql.Components.TQuery | by hand | a TQuery with the statement that calls it |
| TRDSConnection |  | none | DataSnap: moved as a whole, server and clients together, not class by class |

## dbExpress

| Delphi | lumi | | |
|---|---|---|---|
| TSQLConnection | TDatabase | automatic | the connection: Driver, Server, DatabaseName, UserName |
| TSQLDataSet | TQuery | automatic | the SQL is as it was: see its parameters |
| TSQLQuery | TQuery | automatic | the SQL is as it was: see its parameters |
| TSQLStoredProc | Data.Sql.Components.TQuery | by hand | a TQuery with the statement that calls it |
| TSQLTable | TTable | automatic |  |
| TSimpleDataSet |  | none | no provider: the data set edits its query itself |

## Samples

| Delphi | lumi | | |
|---|---|---|---|
| TGauge | TProgressBar | automatic | Progress is Position |
| TColorGrid | Vcl.ColorButton.TColorButton | by hand | TColorButton, made in code |
| TSpinButton | TUpDown | automatic |  |
| TSpinEdit | TSpinEdit | automatic |  |
| TDirectoryOutline | Vcl.Shell.ShellCtrls.TShellTreeView | by hand | TShellTreeView |
| TCalendar | TMonthCalendar | automatic | the date is Date, its event OnDateChange |
| TShellTreeView | TShellTreeView | automatic |  |
| TShellComboBox | TShellTreeComboBox | automatic |  |
| TShellListView | TShellListView | automatic |  |

## Win 3.1

| Delphi | lumi | | |
|---|---|---|---|
| TTabbedNotebook | Vcl.PageControl.TPageControl | by hand | TPageControl; its pages are binary in the .dfm |
| TOutline | Vcl.Shell.ShellCtrls.TShellTreeView | by hand | TShellTreeView |
| TNotebook | Vcl.PageControl.TPageControl | by hand | TPageControl; its pages are binary in the .dfm |
| THeader |  | none | there is no such control |
| TFileListBox | Vcl.Shell.ShellCtrls.TShellListView | by hand | TShellListView with FileMask |
| TDirectoryListBox | Vcl.Shell.ShellCtrls.TShellTreeView | by hand | TShellTreeView |
| TDriveComboBox | Vcl.Shell.ShellCtrls.TShellTreeView | by hand | TShellTreeView |
| TFilterComboBox | Vcl.Shell.ShellCtrls.TShellListView | by hand | TShellListView with FileMask |

## Internet

| Delphi | lumi | | |
|---|---|---|---|
| TWebBrowser | Vcl.Edge.TWebView | by hand | TWebView (its events are others) |
| TClientSocket | Net.Links.TLinkGroup | by hand | TLinkGroup.Connect, made in code |
| TNetHTTPClient | Net.Http.Client.THttpClient | by hand | THttpClient, made in code |
| TNetHTTPRequest | Net.Http.Client.THttpClient | by hand | THttpClient, made in code |
| TRESTClient | Net.RestClient.TRestClient | by hand | TRestClient, made in code |
| TRESTRequest | Net.RestClient.TRestClient | by hand | TRestClient, made in code |
| TRESTResponse | Net.RestClient.TRestClient | by hand | TRestClient, made in code |
| TRESTResponseDataSetAdapter | Data.Rest.DataSet.TRestDataSet | by hand | TRestDataSet with a TRestConnection |
| TIdHTTP | Net.Http.Client.THttpClient | by hand | THttpClient, made in code |

## LiveBindings

| Delphi | lumi | | |
|---|---|---|---|
| TBindingsList |  | none | no LiveBindings: data controls with a TDataSource, or code |
| TBindSourceDB |  | none | no LiveBindings: data controls with a TDataSource, or code |
| TPrototypeBindSource |  | none | no LiveBindings: data controls with a TDataSource, or code |
| TBindNavigator |  | none | no LiveBindings: data controls with a TDataSource, or code |
