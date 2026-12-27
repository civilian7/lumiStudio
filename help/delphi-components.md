# Delphi's components and lumi's

What `lumi migrate` makes of the components on a Delphi form.

- **automatic**: written to the form as the class in the second column, its properties by the rules.
- **by hand**: left in the form as a comment and reported. The second column is the class to use.
- **none**: left as a comment and reported. There is no counterpart.
- **not needed**: left out.

## Components of others

Most applications have more of these than of Delphi's own. `lumi migrate` finds what it can and asks you for the rest:

1. Name the folders with the sources of your components, bought or your own. They are never changed:

   ```console
   lumi migrate C:\Orders --check --lib=C:\Lib\Shop;C:\Lib\Vendor --table=C:\Orders-map.json
   ```

   A component whose source is there keeps its name and is treated as what it descends from: a `TShopLabel` on a
   `TCustomLabel` by the rules of `TLabel`. The properties it adds stay in the form, and the report lists them once: the
   converted unit has to have them.

2. Open the table. `components` lists every component with its count and state. `classes` has the ones to decide, the most
   frequent first, each with a suggestion and the properties your forms set. Fill in `to`:

   ```json
   "classes": { "TVendorTextEdit": { "to": "TEdit" }, "TVendorSkin": "drop" },
   "props":   { "TVendorTextEdit": { "Frame": "drop", "MaxLen": { "to": "MaxLength" } } }
   ```

3. Run the same command again, with `--out=<new folder>` in place of `--check`. What you wrote in the table stays; new
   components are added to it.

A whole unit may be a copy under another name, of a unit of Delphi's or of one that `--adapters` brings. Say so under
`units`, and the copy is neither converted nor brought along; who used it uses the other:

```json
"units": { "MyGdiPlus": "Winapi.GDIPOBJ", "MySockets": "DelphiWSocket" }
```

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

Without `--adapters`, or when the table gives `TStringGrid` a class, the grid becomes that class (`TGrid` by itself),
and the report lists the places to change.

## Delphi's rich edit

lumi has no rich text control of its own. With `--adapters`, a project that uses `TRichEdit` gets the unit
`DelphiRichEdit.pas`: Windows' own rich edit window on a control of lumi. `SelAttributes`, `DefAttributes`, `Paragraph`,
`FindText`, `Lines`, the RTF in files and streams, and messages to its `Handle` work as before.

- Its window lies over what the form draws. A control that overlaps it is behind it.
- The style sheet does not reach it. `Font` and `Color` do.
- It does not print. `OnProtectChange` is not called.

`TDBRichEdit` is not covered: its text has no formats here (`TDbMemo`).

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

`Vcl.Menus` has the functions that make items in code: `NewItem`, `NewLine`, `NewSubMenu`, `NewMenu` and `NewPopupMenu`, with
Delphi's parameters. `Menu.Items.Add(NewItem('Open', TextToShortCut('Ctrl+O'), False, True, OpenClick, 0, 'OpenItem'))` works
as before. `NewMenu` returns a `TMenuBar`, already on the form it is given. `NewPopupMenu` takes only `paLeft` with
`AutoPopup` on, and raises an `EArgumentException` for anything else.

## Combo boxes that the application draws

`Style` takes `csOwnerDrawFixed` and `csOwnerDrawVariable`. In a form file they are written `cbsOwnerDrawFixed` and
`cbsOwnerDrawVariable`. The handler draws on `Canvas` in `Rect`, as in Delphi:

- **The event:** on `TComboBox` and `TDbComboBox` Delphi's `OnDrawItem` is called `OnOwnerDrawItem`. `OnDrawItem` there is
  lumi's, which draws with Direct2D and comes first when both are set. A class of your own on `TCustomComboBox` has
  `OnDrawItem` with Delphi's parameters, and overrides `DrawItem`, `MeasureItem`, `SetStyle`, `DropDown` and
  `AdjustDropDown`.
- **`State`:** the closed box has `odComboBoxEdit`, and with the focus `odSelected` and `odFocused` too. The current line of
  the open list has `odSelected` and `odFocused`. A disabled box has `odDisabled`, and so does an item that cannot be chosen.
- **Colors and focus:** `Canvas` comes with the font and the background of the box, or with `clHighlight` and
  `clHighlightText` for a selected item. The dotted focus rectangle is drawn over the item afterwards.
- **Heights:** `OnMeasureItem` is called for each item every time the list of a `csOwnerDrawVariable` box opens. The height of
  the closed box is the control's `Height`. `ItemHeight` does not change it.
- **Display scale:** `Rect` stays in units of 96 DPI and the canvas scales. Text and lines stay sharp. Code that asks the
  device context for pixels has to take the scale into account.
- `csSimple`, the list that is always open, is not there: use a `TListBox`.

## Names that are words of the language

`Match`, `Operator`, `Defer`, `Otherwise`, `BitPacked`, `ConstRef` and `AutoFree` are words of the language here. Where your code
has one as a name, it is written with `&`: `&Match`. It is the same name, and behind a dot it needs none.

## ICS's TWSocket

With `--adapters`, a project that uses `TWSocket` of the ICS library gets the unit `DelphiWSocket.pas`: a TCP socket with
the same names, whose events come as window messages on the thread that made it. The library's own units
(`OverbyteIcsWSocket`, `OverbyteIcsWndControl`) stay away, also when `--lib` has them, and a class of the project's or of
another library that stands on `TWSocket` stands on this one.

It has `Connect`, `Listen`, `Accept`, `Dup`, `HSocket`, `Send`, `SendStr`, `Receive`, `ReceiveStr`, `Close`,
`CloseDelayed`, `Abort`, the options for keep-alive and lingering, and the events for the session, the data, the state and
errors. A connection that fails says so in `OnSessionConnected`, and `OnSessionClosed` follows.

It does not have UDP, proxies, TLS, `LineMode`, multicast, sockets on threads of their own or `TWSocketServer`. Host names
are looked up while the program waits. New code has `Net.TcpClient`.

## Indy's TIdHTTP and Delphi's JSON classes

With `--adapters`, a project that uses `TIdHTTP` gets the unit `DelphiIndy.pas`: the same names on lumi's own HTTP client.
`Get`, `Post`, `Put`, `Delete`, `Request`, `Response`, forms with files and `EIdHTTPProtocolException` work as before. It needs
no OpenSSL files.

- **The certificate of a server is checked.** Indy did not check it unless told to. For a server with a certificate of its
  own, set `VerifyCertificate := False` before the first request.
- The version of TLS is the client's choice. `SSLOptions` has no effect.
- `ReadTimeout` is the time without an answer; without one it is two minutes. `ConnectTimeout` has no effect.
- `OnWork` comes at the beginning and at the end of a body, not in between.

The rest of Indy (`TIdTCPClient`, `TIdFTP`, `TIdSMTP`, the servers) is not covered.

A project that uses `DBXJSON` or `System.JSON` gets `DelphiJson.pas`: `TJSONObject`, `TJSONArray`, `TJSONPair` and the values, with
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

## Libraries with a source

With `--lib` and `--adapters` together, the units of those folders that your project uses come along, in the folder
`lib` of the new project. The ones nobody uses stay behind. Each is compiled:

- One that compiles here is converted like a unit of your own, and does its work.
- Where the compiler stops at something with only one way out, that is changed and the unit keeps its own code: a
  property shown again that the platform's class does not have is left out, and a method that overrides nothing here
  stays without `override`. The report names both. Nothing calls such a method by itself: if it draws or sizes the
  control, call it from the event or method lumi has for that.
- Of any other you get a **stand-in**: a unit of the same name with the same classes, types and functions, so that the
  units using it compile. Its properties hold their values, its routines do nothing yet. Components that draw
  themselves with Delphi's own means mostly end here.

The report has a line for each stand-in, with the number of declarations that had to be left out. Which of them to
write anew, or to replace by a class of lumi in the table, is yours to decide.

## Libraries without a source

The `.dcu` and `.bpl` files of a library are Delphi's own and cannot be linked here. They still know what the library
declares, and the Delphi that has the library installed can write it down:

1. `lumi migrate C:\Orders --ask-delphi=C:\Orders-ask` looks for the units your project uses without a source, and
   writes a small Delphi program, `AskDelphi.dpr`.
2. Open it in that Delphi (XE2 or later) and run it. If Delphi does not find a unit, take its line out of the program.
   The folder `interfaces` then has a unit for each unit of the library, with its classes, properties, events, methods
   and types.
3. Give that folder to `--lib`: `lumi migrate C:\Orders --adapters --lib=C:\Orders-ask\interfaces --out=C:\Orders-lumi`.

You get stand-ins, as for a library whose code does not compile here: the real names, types and ancestors, with nothing
behind them. Properties begin with the library's default values. Three things cannot be asked for: functions outside of
classes, constants, and the default values of parameters. Add those your application uses to the units in `interfaces`,
before you convert. The methods of an interface are only there if the library was compiled to keep them.

`--ask-delphi` needs no other option. With `--lib` it leaves out the units whose sources are in those folders.

Calculations, encryption or communication can stay in the library's own code: put them into a DLL written with Delphi,
with plain numbers and texts as parameters, and call that. It takes a 64-bit version of the library, and a licence that
lets you do so.

Without that Delphi there are two ways for the library's components:

- Replace one with a class of lumi: `"to"` in the table, as above.
- Keep its name with an **adapter**: `"TVendorTextEdit": { "adapter": "TEdit" }`. `lumi migrate` writes the unit
  `Adapters.pas` with a class `TVendorTextEdit` on `TEdit`. It has the properties and events your forms set and the
  members your code uses. Properties hold their values, methods do nothing yet: you fill in what you need.

`--adapters` makes an adapter for every component that is neither decided nor known. With `--table` the table shows the
class each one is made on, and you can change it there.

The types are read from your forms and the units beside them. An enumeration has the names that were used, not all there
were. An event has the parameters of its handler. A type that nothing shows is declared as a number and reported.

What only the code shows is a guess by its use: `Grid.AddRow('tea', 1)` makes `procedure AddRow(const A1: string;
A2: Integer)`, `if Grid.IsFull then` a Boolean. Where the use says nothing, it is a `Variant`. A form that descends
from a library's form gets an adapter on `TForm`, with the methods your forms override.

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
| TApplicationEvents | Vcl.Base.Forms.TApplication | by hand | Application's own events: Application.OnIdle, OnMessage |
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
| TClientDataSet | TMemTable | automatic | its columns are FieldDefs; no Delta, ApplyUpdates or aggregates |
| TDataSetProvider |  | none | no provider: the data set edits its query itself |

## Data Controls

| Delphi | lumi | | |
|---|---|---|---|
| TDBGrid | TDbGrid | automatic |  |
| TDBNavigator | TDbNavigator | automatic |  |
| TDBText | TDbText | automatic |  |
| TDBEdit | TDbEdit | automatic |  |
| TDBMemo | TDbMemo | automatic |  |
| TDBImage | TDbImage | automatic |  |
| TDBListBox | TDbListBox | automatic |  |
| TDBComboBox | TDbComboBox | automatic |  |
| TDBCheckBox | TDbCheckBox | automatic |  |
| TDBRadioGroup | TDbRadioGroup | automatic |  |
| TDBLookupListBox | Vcl.DbLookupCombo.TDbLookupCombo | by hand | TDbLookupCombo: there is no list of it |
| TDBLookupComboBox | TDbLookupCombo | automatic |  |
| TDBRichEdit | Vcl.DataControls.TDbMemo | by hand | TDbMemo for plain text; there is no rich text |
| TDBLabeledEdit | Vcl.DataControls.TDbEdit | by hand | a TLabel and a TDbEdit |
| TDBCtrlGrid | Vcl.DbListCtrls.TDbCardView | by hand | TDbCardView, made in code |

## FireDAC

| Delphi | lumi | | |
|---|---|---|---|
| TFDConnection | TDatabase | automatic | the connection: Driver, Server, DatabaseName, UserName |
| TFDTransaction | Data.Sql.Components.TDatabase | by hand | TDatabase's transaction methods; its Commit raises an error when a failed statement has made the server roll the transaction back |
| TFDQuery | TQuery | automatic | the SQL is as it was: see its parameters |
| TFDTable | TTable | automatic |  |
| TFDStoredProc | Data.Sql.Components.TQuery | by hand | a TQuery with the statement that calls it |
| TFDCommand | Data.Sql.Components.TQuery | by hand | a TQuery with the statement that calls it |
| TFDMemTable | TMemTable | automatic | its columns are FieldDefs; no Delta, ApplyUpdates or aggregates |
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
| TRDSConnection |  | none | no remote data module: REST (TRestDataSet) |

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
| TClientSocket | Net.TcpClient.TTcpClient | by hand | TTcpClient, made in code |
| TNetHTTPClient | Net.HttpClient.THttpClient | by hand | THttpClient, made in code |
| TNetHTTPRequest | Net.HttpClient.THttpClient | by hand | THttpClient, made in code |
| TRESTClient | Net.RestClient.TRestClient | by hand | TRestClient, made in code |
| TRESTRequest | Net.RestClient.TRestClient | by hand | TRestClient, made in code |
| TRESTResponse | Net.RestClient.TRestClient | by hand | TRestClient, made in code |
| TRESTResponseDataSetAdapter | Data.Rest.DataSet.TRestDataSet | by hand | TRestDataSet with a TRestConnection |
| TIdHTTP | Net.HttpClient.THttpClient | by hand | THttpClient, made in code |

## LiveBindings

| Delphi | lumi | | |
|---|---|---|---|
| TBindingsList |  | none | no LiveBindings: data controls with a TDataSource, or code |
| TBindSourceDB |  | none | no LiveBindings: data controls with a TDataSource, or code |
| TPrototypeBindSource |  | none | no LiveBindings: data controls with a TDataSource, or code |
| TBindNavigator |  | none | no LiveBindings: data controls with a TDataSource, or code |
