# Entry screens

Parts that screens for entering vouchers and lists use often: an amount box, combo and list boxes filled from JSON, a grid combo that commits when you pick, grid checks that survive a reload, and validation when OK is pressed.

## The number box

`TNumberEdit` takes whole numbers, reals and currency. It is on the **Additional** page of the palette. A comma appears every three digits while you type, and the caret stays behind the same digit. The value is held as decimal digits, so a whole number of 19 digits is exact and so is 0.1 added many times.

```pascal
edtPrice.NumberKind := nkCurrency;
edtPrice.MinValue := '0';                // empty is no limit; '0' is a limit of 0
edtPrice.Value := 1234567;               // 1,234,567
if not edtPrice.IsEmpty then             // an empty box is not a box with 0
  Total := Total + edtPrice.AsCurrency * Count;
```

| `NumberKind` | Takes |
|---|---|
| `nkInteger` | whole numbers, all of `Int64` (19 digits); the default |
| `nkFloat` | reals, up to 15 significant digits |
| `nkCurrency` | up to four decimals, all of `Currency` |
| `nkDecimal` | up to 64 digits before and after the point together |

**Reading the value.** `Value` is a `TDecimal`. For another type there are `AsInteger`, `AsFloat`, `AsCurrency` and `AsVariant` (`Null` when empty). A value that the type cannot hold raises an exception; it is never cut. `ValueOr(…)` gives what an empty box should count as.

**Decimals.** `1234.5` in a box for whole numbers, or more decimals than `DecimalPlaces`, is neither rounded nor cut: it stays as typed. The box says why at once, and Tab and Enter do not leave it until it is corrected. Meanwhile `Value` is the last number that fitted and `ValidateInput` returns False. Zeros at the end do not count, so `1234.00` is 1,234. A pasted number is treated alike. Only what an expression or the calculator has worked out is rounded, as `Rounding` says. Missing decimals are filled with zeros when you leave, unless `PadDecimals` is off. A value from code or data is not rounded: if it has more decimals than are shown, the box shows it shortened and `HasHiddenDecimals` is True. A box that the user only passes through keeps its value.

**Signs in the wrong place.** What is no number, such as `1,5`, `12-5` or `1.2.5`, also stays as typed, and you are told when you leave. You may type the commas yourself, but they have to be three digits apart. A number too long for the box is shown as an error; its last digits are not dropped.

**Negative numbers.** Each `-` turns the sign around; with the whole text selected it starts anew. With `AllowNegative` off, a negative number can neither be typed nor pasted. `NegativeStyle` shows `(1,234)` once you leave, and `UseNegativeColor` shows it in the error colour; `TNumberEdit::negative` in a style sheet sets another.

**Range.** Nothing is stopped while you type. On leaving, a value outside the range stays and is shown as an error. `RangeAction := raClamp` moves it to the nearer end.

**Text before and after.** `Prefix` and `Suffix` (`₩`, `$`, `%`, `kg`) are only shown: the caret does not enter them, and neither the value nor a copy contains them. `UseCurrencySymbol` takes the symbol of the locale. The same goes for `%`: a box where you type 10 shows `10%` and its value is 10, not 0.1.

**Pasting and copying.** `₩1,234,500원`, `(1,234.50)`, full-width digits and white space around the number are understood. What is not a number leaves the box as it was and says why. A copy has no commas, so it is a number when pasted into Excel; `CopyFormat := ncAsShown` copies what is shown.

**Expressions.** Start with `=` in an empty box, or with the whole text selected, to type an expression: `=1200*3+500` becomes 4,100 on Enter, Tab or leaving the box. `TMathExpression` calculates in decimals; the result is rounded to `DecimalPlaces` and then meets the range as a typed number does. Until then `Value` is the one before and `OnChange` stays silent. A wrong expression leaves the value alone, keeps you in the box and shows the reason. The mouse can still leave, but the expression and its error remain and `ValidateInput` returns False. Esc drops the expression. On a form without `KeyEntry` the first Enter shows the value and the next one presses the default button. Turn `AllowExpression` off to refuse expressions.

**Calculator.** Its button, F4 or Alt+Down opens it. With `ShowCalculator` off only the button goes; the two keys still open it. Turn `AllowCalculator` off to have no calculator at all. It starts with the value of the box; `=` or Enter puts the result in, Esc leaves the old value. `%` has no button but can be typed: `1200+10%=` is 1320.

**Keys.** Ctrl+Up and Ctrl+Down change the value by `Increment`. Without Ctrl, the arrows, Page Up and Page Down leave the value alone and go to the form, so that a hand on its way to the next box does not change an amount. In a box with the up and down buttons (`ShowSpinButtons`) the arrows change it by `Increment`, Page Up and Page Down by `PageIncrement`. An empty box counts from 0: the first Ctrl+Up gives 1, the first Ctrl+Down -1, or 0 with `AllowNegative` off; a range is kept to. The buttons and the mouse wheel (`UseMouseWheel`) are off by default. `UnitKeys` lets `1.5` and `k` give 1,500.

**The amount in words.** A label set as `ReadingLabel` shows the amount read in Korean; `ReadingHint` shows it as a hint.

`TDBNumberEdit` is the same box bound to a field, on the **Data Controls** page. It takes the kind, the decimals and the range from the field; what is set on the box comes first. NULL is an empty box.

There are several boxes for numbers. Use `TNumberEdit` on a new screen.

| Control | What is different |
|---|---|
| `TNumberEdit` | Whole numbers, reals and currency. Tells empty from 0 and shows a value out of range as an error. |
| `TSpinEdit` | A small number with up and down buttons. Empty becomes 0, and a value out of range is moved to its end. As in Delphi there is no range while `Min` and `Max` are the same, and both are 0 at first. When only one is set the other is 0, except that a `Min` above 0 on its own leaves no upper limit (Delphi makes every value 0). To stop at 0, set `Max` as well, such as `Max = 100`. More decimals than `DecimalPlaces` are held back on leaving, as in `TNumberEdit`. The value is a `Double`. |
| `TCalcEdit` | The older box with a calculator; the compiler suggests `TNumberEdit`. It is never empty and has no commas while you type. The value is a `Double`. |
| `TEdit` with `NumbersOnly` | A number nobody calculates with, such as a postcode or a telephone number. It is text. A pasted `010-1234-5678` loses its separators; what would become another number, such as `1234.50` or `-5`, is refused and the reason shown. |

## Boxes for IP addresses

`TIPEdit` takes an IPv4 address in four parts. It is on the palette's **Additional** page.

**Typing.** A dot or a space goes on to the next part and selects it. Three digits, or a number that cannot grow such as `26`, go on by themselves; a dot typed out of habit after that does not skip another part. The arrows, Backspace and Delete cross from one part to the next. Home, End, Ctrl+Left and Ctrl+Right go to either end of the address, and Tab to the next control. Digits go in with a Korean input method switched on too.

**Numbers above 255.** They are not turned into 255. The number stays as typed and is shown as an error at once, and Tab and Enter do not leave until it is corrected.

**Half an address.** You may leave the box, but it is shown as an error, `ValidateInput` returns False and the form's default button is held back. `Text` keeps the dots, as in `192.168..`, so nothing reads it as an address. With all four parts empty, `Text` is an empty string.

**Leading zeros.** `010` becomes `10`, because some programs read a number that starts with 0 as octal.

**Pasting and copying.** A whole address such as `192.168.0.1` replaces all four parts; white space around it is ignored. A number of up to three digits goes into the current part only. What is no address, such as one with a port or `/24`, is refused and the reason shown. Copy and Cut take the whole address unless you have selected a part of it yourself.

```pascal
if IPEdit1.IsEmpty then                    // all four parts are empty; 0.0.0.0 is not
  UseDefault
else if IPEdit1.TryGetAddress(Address) then  // a Cardinal: 192.168.0.1 is $C0A80001
  Connect(TIpAddress.FromUInt32(Address));   // Net.IpUtils

IPEdit1.Text := '10.0.0.1';
IPEdit1.Octets[3] := 20;                   // 10.0.0.20
```

`Address` is the same value, but reading it raises `EConvertError` while the address is not complete. So does setting `Text` to something that is no address, and the old value stays. IPv6 addresses are not taken.

## Filling a combo box and a list box from JSON

`LoadFromJson` puts in a list of codes a server gave. `TComboBox`, `TListBox` and their data-aware versions follow the same rules.

```pascal
Combo1.LoadFromJson('["Seoul","Busan"]');
Combo1.LoadFromJson('[{"name":"Seoul","value":"02"},{"name":"Busan","value":"051","icon":"star"}]');
Combo1.LoadFromJson(Response, 'codeName', 'id');        // the name's key and the value's; the fourth is the icon's
ListBox1.LoadFromJson(Reply.A['codes'], 'codeName', 'id');  // a TJsonArray already read

Combo1.SelectedValue := '051';                          // choose by value
Code := Combo1.SelectedValue;
```

| JSON | What goes in |
|---|---|
| an item that is a string | the string is both the name and the value |
| the name | a string or a number. A missing key or `null` raises an exception that says which item it is |
| the value | a string, a number, `true` or `false`. `null` is an empty string |
| an item without the value's key | the name is the value. With a value key other than `value` it is an exception |
| the icon | a registered icon's name. Missing or `null` means no icon |

Keys are case-sensitive, and other keys are passed over. A number in JSON text goes in as it is written (`1.50`, twenty digits). A `TJsonArray` no longer has what was written: `1.50` becomes `1.5`, and a number too large to be held exactly is an exception.

When the JSON is wrong or has another shape, an `EJsonException` is raised and the list and the selection stay as they were.

After the list is replaced, the chosen item is still chosen when its **value** is in the new list; otherwise nothing is. The items chosen in a multiple selection and the checked ones are found again by their values too. `OnChange`, `OnSelect` and `OnCheckClick` are not raised. Text typed into a `csDropDown` combo box stays.

Setting `SelectedValue` to a value that is not in the list clears the selection and the combo box's text. To keep the selection use `SelectByValue` and look at its result. In a data-aware combo box a value chosen by code is not written to the field.

A form file holds only the names of a combo box's items. Put the values in from code.

## Enter and Esc

The field gets Enter and Esc first. When it has no use for them, they go to the form's default and cancel buttons.

| In | Enter | Esc |
|---|---|---|
| a date box | puts the typed digits into the value and goes on to the default button. A date that does not exist or a year of fewer than four digits beeps and brings the old value back, and the button is not pressed | the cancel button |
| a grid cell being edited (dates and check boxes too) | commits | drops that cell's edit only |
| a search box | searches, when there is text and `OnSearch` or `OnSearchKeyDown` is set | the cancel button; without one, clears the text (`EscClears`) |
| a tag box | makes the text a tag. So does leaving the box | the cancel button |
| a memo | a new line. With `WantReturns` off it goes to the default button, and Ctrl+Enter makes the line | the cancel button |
| a combo box with its list open | takes the line chosen with the arrow keys. In a combo box you can type into, the text stays as typed when no arrow key was used; text that is exactly an item is that item | closes the list |

When Enter or Alt+letter presses the default button, the field being typed into is finished before `OnClick`: blanks are trimmed, `raClamp` brings a number into its range, and a data control writes to its field. The focus stays, so there is no `OnExit`. Commands of a toolbar, a menu or a shortcut finish the field before they run too ([Commands that take no focus](#commands-that-take-no-focus)). To check the other fields of the form, call `FinishInputs` and do not save when it returns False ([Save buttons](#save-buttons)). `FinishFocusedEdit` only finishes the field.

Tab, Shift+Tab or Alt+letter while a combo box's list, a calendar or a calculator is open takes what was chosen, as Enter does, closes it and goes on to that field. A calendar that was not moved and a calculator in which nothing was pressed do not change the value. When the result does not fit the box, the calculator stays open.

Holding Enter down does not press a button again and again.

## Save buttons

Text that cannot be read as a value may be left in a field: `1234.5` where whole numbers go, `12-5` in a number box, a date that does not exist, a mask filled halfway. The field's `Value` is then the last one that was right. What keeps it from being saved depends on the button.

| Button | What happens |
|---|---|
| The default button, and those with `ModalResult` `mrOk`, `mrYes`, `mrAll`, `mrYesToAll` or `mrContinue` | Held back by itself, whether pressed by Enter, Alt+letter, the mouse or `Click` in code. `OnClick` does not run; the focus goes to the field and the reason is shown. A field on another tab has its tab opened. |
| One that is to check `Required` and the rules (`Rule`, `OnValidate`) too | Turn the button's `Validates` on. |
| Any other way to save (an ordinary button, a toolbar, a menu, an action) | Call `FinishInputs` before saving. |
| Cancel, Close, No, Abort, Ignore | Never held back. |

```pascal
procedure TOrderForm.SaveClick(Sender: TObject);
begin
  if not FinishInputs then
    Exit;

  Orders.Post;
end;
```

- `FinishInputs` finishes the field being typed into and looks at every field of the form. For one panel or frame use `FinishInputsIn(Panel)` of `Vcl.Validator`. With MDI, call the child form's.
- Fields that are hidden, disabled or read only are passed over.
- A modal form makes the same check when code closes it with `ModalResult := mrOk`.
- Data controls and grid cells are looked at once more by `Post`. With unread text left it raises `EDatabaseError` and the record stays in edit. `Post` and `ApplyUpdates` do not know of text typed into a cell while the record is not in edit yet, so call `FinishInputs` first.
- The same goes for a value that `OnValidate` or `CustomConstraint` of the field did not take: `FinishInputs` shows the field and the reason and is False. When it can be taken by now, because another field was corrected, it passes.
- A form that deals with such text in its own `OnClick` turns `AllowsUnreadInput` on. Neither the buttons nor `ModalResult` hold it back then.

### Cancelling and closing

A button that cancels (`Cancel` is on, or its `ModalResult` is `mrCancel`, `mrClose` or `mrAbort`) and the X of the window neither check the data control being typed into nor write it to its field. They work also when the field does not take the value.

| When | The field being typed into |
|---|---|
| The form closes | Dropped. A `Post` after that does not find it. |
| It does not close (`OnCloseQuery` says False, or the handler does not close the form) | The text and the focus stay. The field still has the value before, and a save button is held back as always. |
| The handler calls `DataSet.Cancel` | Shows the field's value again. A grid cell being edited is closed. |
| The handler or `OnCloseQuery` calls `Post` (Yes to "Save changes?") | What was typed is written. When the field does not take it, `Post` raises. |

- Pressed with the mouse, such a button leaves the focus in the data control. Do not count on its `OnExit` having run before `OnClick`.
- The record stays in edit. Call `DataSet.Cancel` in the button's handler.

### Commands that take no focus

`TSpeedButton`, `TToolButton`, a button with `TabStop` off, the items of a toolbar, a menu or a ribbon, and a shortcut do not leave the field being typed into. `OnClick` still sees the value on the screen: the field is written first, and when the text is no value or the field refuses it, the reason is shown and the command does not run. In Delphi the field still holds the old value.

- The focus, the selection and the caret stay, and `OnExit` does not run. A grid cell being edited is written and stays open. On a form with `KeyEntry` the cell is closed.
- Nothing happens when nothing was changed. The record does not go into edit.
- Buttons that cancel (`Cancel`, `mrCancel`), Cancel and Delete of `TDBNavigator`, and the cut, copy, paste, undo, find, scroll and zoom actions do not finish the field.
- Turn `FinishesEdit` off on a cancel button or item of your own, such as a `TSpeedButton` that calls `DataSet.Cancel`. The library cannot tell that it cancels, so otherwise it does not run while a refused value is being typed. Actions and commands have `FinishesEdit` too.
- When a refused value kept a command from running, Esc puts the value before back into the field, and the command runs again. The first Esc is the field's even on a form without `KeyEntry` and on one with a `Cancel` button. The reason shown says so. An `OnException` that shows a window of its own gets the same text from `RefusalHint(E)` of `Vcl.Base.Forms`. A refused value does not keep X, Alt+F4 or `Close` from closing the form.
- `Application.FinishBeforeCommands := False` turns this off for the whole program.
- A `Click` made by a timer does not finish the field. The person is still typing.
- `TDBTextEditor` does not write its field then. It does when it is left and on `Post`.

## Forms filled in by the keyboard

With `KeyEntry` a form is filled in without the mouse. Turn it on for the whole program with `Application.KeyEntry := True`, or for one form with its `KeyEntry` (`keOn`, `keOff`, or `keApplication` to follow the program). It is on in projects newly made by the IDE and off in programs that exist already.

| Key | What it does |
|---|---|
| Enter | Finishes what is being typed and goes to the next field. Stays when it cannot be a value. Passes buttons, tabs and links; a radio group counts as one field. |
| Enter in the last field | Only moves the focus to the default button. Press it once more to press the button. |
| Shift+Enter | Goes to the field before. |
| Ctrl+Enter | Presses the default button from any field. In a memo with `WantReturns` off it starts a new line. |
| Up, Down | Goes to the field placed right above or below; stays when there is none. Combo boxes, dates, memos, lists, grids and numbers with spin buttons keep these keys. |
| F4, Alt+Down | Presses the first button in the field, or opens its list, calendar, calculator or palette. In a grid it opens the list or calendar of the current cell. Works without `KeyEntry` too. |
| Ctrl+Tab | Leaves a grid, or a memo that takes tab characters, for the next field; with Shift for the one before. Works without `KeyEntry` too. |
| Esc | Puts back what was changed in this field. With nothing changed it goes to the cancel button. A search box with `EscClears` clears its text first. |

- `EnterAction` makes one field different. `eaButton` presses the default button at once (a code typed to look something up); `eaNext` goes to the next field even on a form without `KeyEntry`.
- In a field with `eskReturn` in `SpecialKeys`, `OnKeyDown` gets Enter first. If the handler sets `Key := 0` or moves the focus, that is the end of it; if it does neither, Enter goes to the next field as usual. Set `Key := 0` to stay on a wrong code. `eskEscape` works the same way.
- `KeyEntry = keOn` in the `.form` of a base form also holds for the forms that extend it. One of them can set it back with `keOff`.
- Enter passes hidden and disabled fields, fields in such a `TFieldBox`, and fields with `TabStop` off, as Tab does.
- A changed value in a data control is put into its field when the control is left. Saving the record (`Post`) is separate.
- Commands of shortcuts, toolbars, menus and the ribbon run after the field being typed into is finished, and do not run when it holds no value. Forms without `KeyEntry` do the same ([Commands that take no focus](#commands-that-take-no-focus)).
- A barcode scanner that ends with Enter presses no button when it reads into the last field or onto the default button. An Enter within one second after a run of characters, and one within a tenth of a second after Enter arrived at the button, are dropped.
- Dialogs made from `TReadyDialog` (asking for a text, fonts, printing) do not follow `KeyEntry`: Enter confirms them.
- Give the other buttons of a `TButtonEdit` a key with `Buttons[I].ShortCut`. F4 does not press the button that shows a password.
- `TDateRangePicker`: F4 opens the calendar; go to the first day and press Enter, go to the last day and press Enter. Extending with Shift+arrows and pressing Enter once works too. Esc drops the change.
- Tab in the last cell of a grid goes to the next field, Shift+Tab in the first cell to the field before.
- The earlier `EnterMovesFocus` is another name for turning `KeyEntry` on and off.
- A form with `KeyPreview` sees a key after `KeyEntry` and before the field, so code in its `FormKeyPress` that goes to the next field
  moves one field, not two. In a field with text that is no value, `Perform(WM_NEXTDLGCTL, 0, 0)` stays, as Tab does. `SelectNext` moves,
  and the text and its error stay. Either way the [save button](#save-buttons) does not run.

### Dates in a few keys

A date box on a form with `KeyEntry` on takes these, when its format starts with a four-digit year. An empty box counts from today.

| Typed | Gives |
|---|---|
| `5` Enter | the 5th of the month shown |
| `0315`, `3-15` | March 15 of the year shown |
| `260315` | March 15, 2026. Up to 20 years ahead is 20xx, later than that 19xx. |
| `+`, `-` | the next day, the day before |
| `T`, Ctrl+; | today |

A date that does not exist beeps and the value before comes back.

### Boxes that start in Korean or in English

`ImeMode` sets the input method's state when a box gets the focus: a name can start in Korean and a code in English. Every control that takes text has it, such as `TEdit`, `TMemo`, `TComboBox` and `TTextEditor`.

| Value | On getting the focus |
|---|---|
| `imDontCare` | left as it is (the default) |
| `imHanguel` | Korean |
| `imAlpha` | English letters |
| `imDisable` | the input method is off, its language key too |

```pascal
EditName.ImeMode := imHanguel;
EditCode.ImeMode := imAlpha;
```

The user can still switch with the language key. Use `imDisable` for a box that must take English only. The state is not put back when the box is left. A password box (`PasswordChar`), one with `NumbersOnly` and one on a field of numbers have the input method off without being told.

With a Japanese input method `imHira`, `imKata`, `imSKata` and `imAlpha` are hiragana, full and half width katakana and full width letters, and `imClose` turns it off.

In a grid that can be edited it follows the cell. In a text cell Korean, Japanese and Chinese start the edit from their first letter. On a cell of numbers, a date or a check the input method is off, so that the digits and Space come as they are, and it is back as it was on the next text cell.

A grid sets it for each column. To start names in Korean and codes in English:

```pascal
Grid1.Columns[0].ImeMode := imHanguel;
Grid1.Columns[1].ImeMode := imSAlpha;
```

A column that does not say (`imDontCare`) follows the `ImeMode` of a `TDBGrid`. A column that cannot be edited leaves the state alone. What the user switches to with the language key stays while that cell is edited.

Text typed with an input method goes through `OnKeyPress` and the form's `KeyPreview` a character at a time when it is finished. Set `Key` to `#0` to refuse one.

### Finding in a combo box

The list of a combo box you type into is also filtered by Korean initials. One that only picks goes to an item by the letters typed and by the initials. Backspace takes back a letter typed wrong. `FindByValue` finds by the stored value (the code) too: type the whole code, leave with Enter or Tab, and the item is picked. An item with that very name comes first, and when two items have the code, the text stays as typed.

### On when full

With `AutoTab` on, a field goes on to the next one without Enter when `MaxLength` is reached, when the mask is filled, or when the last part of a date is typed. It is off at first. Correcting in the middle and pasting do not move on. Leave it off in fields for Korean text and in those read with a scanner that sends Enter.

### The next cell of a grid

A grid's `OnNextCell` comes just before Tab, or the Enter that ends an edit, moves on. Change `ACol` and `ARow` to go elsewhere; -1 leaves the grid for the next field. For Tab it comes only in a grid where Tab moves between cells (`TabNavigatesOut = False`).

```pascal
procedure TEntryForm.GridNextCell(Sender: TObject; AFromCol, AFromRow: Integer; ABackwards: Boolean;
  var ACol, ARow: Integer);
begin
  if not ABackwards and (ACol = COL_AMOUNT) then
    ACol := COL_NOTE;                    // the amount is calculated
end;
```

## Keys of your own

Keys that mean something in your program, such as looking up a code or copying the line above, are written once in `Application.FieldKeys` instead of in the `OnKeyDown` of every screen. Those of one form go into its `FieldKeys`, which come first. They work on forms without `KeyEntry` too.

```pascal
Application.FieldKeys.Add(ShortCut(VK_F2, []), 'Find customer',
  procedure(AField: TControl; var AHandled: Boolean)
  begin
    PickCustomer(AField as TEdit);
  end,
  function(AField: TControl): Boolean          // the fields with this key; leave it out for all
  begin
    Result := AField.Name.StartsWith('CustomerCode');
  end);

Application.FieldKeys.Add(ShortCut(VK_F8, []), 'Copy from above',
  procedure(AField: TControl; var AHandled: Boolean)
  begin
    AHandled := (AField is TCustomGrid) and TCustomGrid(AField).CopyFromAbove;
  end);
```

- They come before the field and before an action with the same key. `AHandled := False` passes the key on.
- `AField` is the field being filled in; while a cell of a grid is edited, it is the grid.
- They do not run on a button or while a list or menu is open. Keys that edit text (Delete, Ctrl+C) belong to the field.

With `ShowFieldKeys` on, a status bar shows the keys of the current field while it has no message (`F2 Find customer   F4 List`). The words come from the names in `FieldKeys`, the `Hint` of the buttons in a field, and what F4 opens. To show them elsewhere, call `FieldKeyHints(AControl)` or `FieldKeyHintText(AControl)`.

The build checks the letters after `&`. Two captions seen together with the same letter give `LUMI1023`, a label without a `FocusControl` gives `LUMI1024`; both are warnings. Only what is surely seen together counts: the entries of a menu are compared within one list, and an action counts where a button or a menu entry shows it. Controls on different tabs, controls that overlap to be shown in turns, and those with `Visible = False` are left out.

## Lists, radio groups and check groups on a field

`TDBListBox`, `TDBRadioGroup` and `TDBComboBox` compare the field with the stored value (`Value`) of their items and show the one that has it. For an item without a stored value its text is the value.

Give an item that means "no value" an empty text as its stored value. A NULL field shows it as chosen; without such an item nothing is chosen. The choice is also seen again with a database that returns an empty text as NULL (Oracle).

```pascal
cboGrade.AddItem('None', '');
cboGrade.AddItem('Excellent', 'A');
```

Choosing it writes an empty text to a text field and NULL to a number or a date. Showing it does not change the field. A combo box you type into (`cbsDropDown`) is empty on NULL.

### What a check group stores

`TDBCheckGroup` writes the places of the checked items to an integer field as bits: 1 for the first item, 2 for the next, then 4. Add new items **only at the end**. An item put in between, moved or sorted makes the values already stored mean other items. With `Sorted` on as well in the form file, the build warns with `LUMI1025`.

With `StoreValues` on, it writes the stored values of the checked items to a text field (`A,C`). They keep their meaning wherever the items are.

- `Delimiter` is the character between them. Checking an item whose stored value has that character, or is empty, gives an error on saving.
- With nothing checked it writes NULL.
- A value in the field that no item has is not shown, and saving does not remove it.
- A list longer than the field gives an error; it is not cut. Make the field long enough for all the items.
- Bits already stored are not converted. Convert the data first when the field is in use.

## A grid combo that commits when you pick

In a combo cell (`ekCombo`, `ekDropDown`) the line picked from the list waits for one more Enter. With the column's `CommitOnPick` on, picking ends the edit.

```pascal
Grid1.Columns[2].EditorKind := ekCombo;
Grid1.Columns[2].CommitOnPick := True;
```

- Clicking a line of the list commits that value and stays on the cell.
- Enter with the list open closes the list, commits and moves to the next cell. Type a name and press Enter once.

Stepping through the values with the arrow keys while the list is closed does not commit.

## The control that edits a column

Put the class name of a control in `EditorName` of a column and the cells are edited with it. In the designer pick it from the list in the property window.

```pascal
Grid1.Columns[0].EditorName := 'TComboBox';     // its list is PickList
Grid1.Columns[1].EditorName := 'TCheckBox';
Grid1.Columns[2].EditorName := 'TFileEdit';
Grid1.Columns[3].ReadOnly := True;              // a column that cannot be edited
```

- Names that work as they are: `TEdit`, `TMaskEdit`, `TMemo`, `TComboBox`, `TCheckBox`, `TSpinEdit`, `TNumberEdit`, `TDateTimePicker`, `TButtonEdit`, `TFileEdit`, `TDirectoryEdit`, `TIPEdit`, `TColorButton`, `TFontComboBox`, `TFontSizeComboBox`. `GridEditorNames` gives the list in code.
- A control of your own works after `RegisterClass`. For an unknown name `EditorKind` is used.
- Set the control up in the grid's `OnPrepareEditor`, called each time an editor opens. Columns with the same control share one.

```pascal
procedure TForm1.Grid1PrepareEditor(Sender: TObject; ACol, ARow: Integer; AEditor: TControl);
begin
  if AEditor is TFileEdit then
    TFileEdit(AEditor).Filter := 'PDF|*.pdf';
end;
```

`Columns[I].Editable` tells whether the column can be edited now. It is False when the grid or the column is read-only. In a `TDBGrid` it is False for a read-only, a calculated and a lookup field too, and no editor opens in such a cell.

## Number cells of a grid

With `EditorName` of a column set to `'TNumberEdit'` the column is edited with a `TNumberEdit`: separators appear while you type, an expression such as `=1200*3` is accepted, and F4 opens the calculator. Enter, Tab, Esc and the arrows do what they do in a text cell.

```pascal
Grid1.Columns[3].EditorName := 'TNumberEdit';
Grid1.Columns[3].DisplayFormat := '#,##0.00';   // up to two decimals
```

- The decimals follow `DisplayFormat`; when it is empty they are not limited.
- The cell is written without separators, as `1234.5`. A cell that is no number opens empty and stays as it is unless you change it.
- A wrong expression or a number with too many decimals stays open and says why, even when another cell is clicked. Esc drops it.
- `MinValue` and `MaxValue` are not used; check a range in `OnValidateEdit`.

A column of a whole-number field is edited in a cell with up and down buttons (`ekSpin`). `MinValue` and `MaxValue` of the column, or else of the field, hold only when they were set: a number beyond them stays open and says why, and the buttons stop there. The same holds for values pasted without opening a cell: a number beyond them and text that is no number are not put in, the rest is, and one message lists the cells that were left and why. Nothing is limited otherwise, although `MaxValue` reads 100 when it was not set. The rows of `TDBVerticalGrid` do the same.

The sum, average, maximum and minimum of the footer and of groups count a text such as `1,234` as 1,234; so do sorting, conditional formats and progress cells. The footer is that of all rows, with groups collapsed too. Text in a number column that is no number is left out of these, and sorts after the numbers. `FooterUnreadCount` is the number of cells left out; empty cells are not counted.

```pascal
if Grid1.FooterUnreadCount(3) > 0 then
  ShowMessage('The amount column has values that are no numbers.');
```

### Pasting over several rows of a data grid

When pasted values change two or more rows of a `TDBGrid` or `TDBBandGrid`, the user is asked "Rows to change and save: 12. Continue?". The same message lists the cells that cannot take their value and the lines there is no row for. The button chosen at first is No, and nothing changes when the user stops there.

- All the rows are saved in one transaction. If one row fails, all of them are taken back and the message says which row failed and why.
- Inside a transaction your program has already started, a savepoint is used and committing is left to the program. On an ODBC connection, several rows are not saved in that case.
- A query with `CachedUpdates` on, and a table in memory, change only the rows in memory. If one fails, all are taken back too.
- A data set that cannot take rows back, such as `TRestDataSet`, does not change several rows and says why.
- No rows are added. A row that was being edited is saved first, after the question, so it stays saved even if the other rows fail.
- When only one row changes, nothing is asked and nothing is saved yet. The row is saved when it is left, as after typing.

The same holds for cutting cells of several rows and for the check box in a column header that changes every row.

`PasteFromClipboard` called from code shows no message. For several rows it asks `OnConfirmSaveRows`; without a handler it changes nothing and raises `EGridRowsNotSaved`. With a handler, the handler is asked instead of the user when the user pastes, too.

```pascal
procedure TForm1.DBGrid1ConfirmSaveRows(ASender: TObject; ARowCount: Integer;
  const ARefused: TArray<TGridRefusedCell>; ADroppedLines: Integer; var ASave: Boolean);
begin
  ASave := (ARefused = nil) and (ADroppedLines = 0);
end;
```

Handlers such as `BeforePost` and `AfterPost` are called for each row while the rows are saved. Calling `Commit` or `Refresh` there raises an exception, and all rows are taken back. What a handler does outside the database, such as a request it sends or a file it writes, cannot be taken back, nor can tables without transactions, such as MyISAM in MySQL.

## Grid checks remembered by key

A check in a check column (`ekCheckBox`) is the cell's value, so it is gone after a reload. Give the column's `CheckKeyColumn` the index of the column that holds the key, and the check is remembered by the row's key. Fill all the rows again and the rows with the same keys come back checked.

```pascal
var Check := Grid1.Columns[0];
Check.EditorKind := ekCheckBox;
Check.CheckMode := cmAlways;          // checks in a read-only grid too
Check.ShowHeaderCheckBox := True;     // check all in the header
Check.CheckKeyColumn := 1;            // column 1 holds the key
Check.CheckOnSpace := True;           // Space checks from any cell

for var Key in Check.CheckedKeys do   // the keys of the checked rows
  DeleteEntry(Key);
Check.ClearCheckedKeys;
```

| Property or method of the column | Meaning |
|---|---|
| `CheckKeyColumn` | The index of the column that holds the key. -1 by default (not remembered). |
| `CheckOnSpace` | Space checks the row while the focus is on another column. False by default. |
| `CheckedKeys` | The keys of the checked rows: only rows that are in the grid now, in the rows' order. |
| `SetCheckedKeys(AKeys)` | Makes these keys the checked ones. |
| `ClearCheckedKeys` | Removes every check. |
| `KeyChecked[AKey]` | Reads or sets the check of one key. |
| `ForgetAbsentCheckedKeys` | Forgets the checks of keys that are not in the grid now. |

A row with an empty key cannot be checked. Leave the key of a sum row empty and the header's check-all skips it too. To keep a row that has a key from being checked, use the grid's `OnCanCheck`.

The check of a row that another query left out of the list is remembered, but it is not in `CheckedKeys`. When the row comes back, so does its check. If that is not wanted, call `ForgetAbsentCheckedKeys` after the query.

When the user changes a check the grid's `OnCheckChange` comes once, also when the header changes all of them. Use it to show how many are chosen or to enable buttons. Changes made by code are not reported.

Checks remembered by key are not recorded for undo or change tracking.

## A date that may be missing

`ShowCheckbox` of a `TDateTimePicker` puts a check box before the date. A box that is off means no value: `Checked` is always the opposite of `IsEmpty`.

```pascal
dtpDue.ShowCheckbox := True;
dtpDue.Checked := False;                // no date: dtpDue.IsEmpty is True
```

A click or Space turns the box on and off. While it is off the date is dimmed, and the keys, the wheel and the up/down buttons do not change it. Picking a day in the calendar, or setting the date in code, turns it on. `OnChange` comes for what the user changes, not for what code changes.

In a `TDBDateTimePicker` a box that is off is NULL in the field. On a record with NULL the box is off and the fields show dashes.

With `DateMode` set to `dmUpDown`, up/down buttons take the place of the calendar button and step the selected field (year, month, day). A picker with `Kind` set to `dtkTime` has no calendar, so `DateMode` changes nothing there.

## Validating before OK

Rules written in a modal form's `OnValidate` are asked just before the form closes with OK or Yes. Fill `AError` and the form stays open: the text is shown in a balloon at the `AFocus` control, which gets the focus. Without `AFocus` a warning box shows it.

```pascal
procedure TEntryDialog.FormValidate(Sender: TObject; var AError: string; var AFocus: TWinControl);
begin
  if edtAmount.IsEmpty then
  begin
    AError := 'Enter the amount';
    AFocus := edtAmount;
  end;
end;
```

The OK button of a `TDialogFooter`, Enter on the default button and `ModalResult := mrOk` in code all go through it. Cancel, the close button and Esc do not ask.

The rules of each field (`Required`, `Rule`, the field's `OnValidate`) come first; the form's `OnValidate` is asked when all of them pass. With field rules only, leave `OnValidate` out and turn the button's `Validates` on.

A field with `Required` on (`TEdit`, `TComboBox`, `TMemo`, `TDateTimePicker` and the like) has its border in the required color (the theme token `required.border`). It stays with a value in the field and while the field is focused; a field that failed the check shows the error color instead, and a disabled field shows neither. A date field fails the required rule when it has been emptied (`IsEmpty`).

```pascal
Footer.BtnOK.Validates := True;
```

A button that saves without closing calls `ValidateAccept` itself. It runs the same checks and returns True when they pass.

## Why an amount is one won off

Amounts that are off by one usually have one of these five causes. `TDecimal` (`System.Decimals`) loses no digits, but
where to round is still for the business to say. The rates below only show the arithmetic.

**The rate was kept in a `Currency`.** A `Currency` has four decimals. The rate 0.12345 becomes 0.1235, and ten million
times it gives 1,235,000 instead of 1,234,500. Keep rates in a `TDecimal`, and in the database in a column with enough
decimals.

**Divided first, multiplied later.** A quotient may have no end and is cut there. Multiply first and divide once, last.

```pascal
Amount := Base * Days / 31;          // not Base / 31 * Days
```

**Rounded at every step.** Round only where the law or the business says so. Give the rule a name and keep it in one place
instead of a `Round(…)` here and there. For an amount that can be negative, such as a refund, also decide whether cutting
goes toward 0 (`drDown`) or to the smaller number (`drFloor`).

```pascal
const
  // the one place that says how
  TaxRuleText = '10 Down';           // below 10 won is cut, toward 0
...
TaxRule := TRoundingRule.Parse(TaxRuleText);
Tax := (Base * Rate).Round(TaxRule);
```

**The sum of the rounded items was compared with the rounded sum.** 1,000 won in three, cut to whole won, is 333 each and
999 together. Where the sum has to agree, share the amount out; which share gets the rest can be chosen.

```pascal
Shares := Total.Allocate([1, 1, 1], TRoundingRule.WonDown);           // 334, 333, 333
Shares := Total.Allocate([1, 1, 1], TRoundingRule.WonDown, arLast);   // 333, 333, 334
Total.SplitVat(Supply, Tax);                                          // Supply + Tax = Total
```

**What was shown was not what was held.** When a format shows 1,234.4 as 1,234, the numbers on the screen add up to
something else than the stored ones. If the work has to go by the shown amount, `Round` first and store that. A database
also rounds to the decimals of its column without a word: ask `Value.Fits(15, 2)` whether `NUMERIC(15,2)` holds the value
as it is, or stop with `CheckFits`.

## How many rows `ExecSQL` has changed

`RowsAffected` is the number of rows the last `ExecSQL` has changed. `TMyBatis.Execute` returns the same.

| Statement | Value |
|---|---|
| One `INSERT`, `UPDATE`, `DELETE` or `MERGE` | The rows that statement has changed, with a `RETURNING` too |
| One that only reads rows (`SELECT`, `WITH … SELECT`, `VALUES`, `SHOW`, `FETCH`, `EXPLAIN` and the like) | -1 with every database |
| `SELECT … INTO new_table`, `CREATE TABLE … AS SELECT` | What the server tells: with PostgreSQL the rows put in the new table, with SQLite 0 |
| Several statements, a procedure | What the server tells. What it counts depends on the database and the statements |

A PostgreSQL statement that changes rows inside `WITH` and ends in a `SELECT` is -1 as well. To have the count, make the
outer statement the `INSERT` or `UPDATE`. For the number of rows read, `Open` the query and use `RecordCount`.

## Amounts that change on the way to the database

A database rounds a value with more decimals than its column, and reports no error. What was stored is no longer what the
program worked out, and the next total made from it is one off.

| Database | Too many decimals | Too many whole digits |
|---|---|---|
| SQL Server, PostgreSQL, Oracle | rounded without a word: 0.125 in a `numeric(12,2)` becomes 0.13 | an error |
| MySQL, MariaDB | rounded without a word | an error; with an empty `sql_mode` the column's largest value is stored |
| SQLite | stored as it is, whatever the column declares | stored as it is |

They do not round alike either. A database takes a 5 away from 0, Pascal's `Round` function takes it to the even number. The
`Round` of a `TDecimal` does as the databases do unless told otherwise.

| Value | Database, `Value.Round` | Function `Round(Value)` |
|---|---|---|
| 0.5 | 1 | 0 |
| 1.5 | 2 | 2 |
| 2.5 | 3 | 2 |
| -2.5 | -3 | -2 |

### An exception instead of a loss

A value with more decimals than its column raises an `EDecimalLoss` as it is written to the field, with the name of the field,
the value and the decimals. Turn `TDatabase.RaiseOnDecimalLoss` off to leave the rounding to the server. Up to 0.6.0 it was off
at first. Set to `True` by you, it also raises on reading a number that does not fit into its field; a `TDatabase` newly put on a
form in the designer starts that way.

```pascal
...
Query.Edit;
Query.FieldByName('tax').AsDecimal := Amount * Rate;              // 12.345: raises for a numeric(12,2) column
Query.FieldByName('tax').AsDecimal := (Amount * Rate).Round(2);   // the code says where it was rounded
```

- Checked are writes to a field and what `ApplyUpdates` stores. A fraction in a whole number column raises too.
- Zeros at the end do not count: 12.500 has one decimal. A `Double` counts with 15 digits: `0.1 + 0.2` is 0.3.
- The error of computing with a `Double` or `Single` does not raise: 0.1 added a thousand times, 99.9999999999986, goes into a
  `numeric(12,2)` column as 100. A third decimal larger than that error raises. A `TDecimal`, a `Currency` and a text are taken as
  written.
- A column whose decimals are not known is not checked: a real number, a `NUMERIC` without a size, an expression such as
  `amount * 1.1`. `Field.ColumnDecimals` tells what the column keeps (-1: not known). It is 3 for `cast(amount as number(12,3))`
  of Oracle: an expression, but the server tells its decimals.
- `numeric(5,-2)` of PostgreSQL and `number(5,-2)` of Oracle store 1234 as 1200. That raises too. `Field.ColumnRoundedDigits` is 2
  there, and `ColumnDecimals` 0.
- Reading is checked too. When the digits of a `DECIMAL` or `NUMERIC` value do not fit its field, `Open` raises, with the name of
  the field and the value. With `EnableBCD`, below, it does not. For a column or an expression whose digits are not known, only a
  difference within four decimals raises: `1/3` never ends, and going by its last digit would raise for every query that divides.
- For a memory data set without a `TDatabase`, turn on `DataSet.RaiseOnDecimalLoss`. It goes by the `Size` of a `TBCDField` and a
  `TFMTBCDField`.
- When a value typed in a box raises, the text stays, and the box gets the focus back with all of it selected.
  In a cell of a `TDBGrid` the edit is cancelled and the cell shows the value it had.

The column a parameter of `ExecSQL` ends in is not known. Only one with a scale is checked.

```pascal
Query.SQL.Text := 'update pay set tax = :tax where id = :id';
Query.ParamByName('tax').NumericScale := 2;
Query.ParamByName('tax').AsDecimal := Tax;      // with a third decimal ExecSQL raises
```

**What the server works out is not checked.** In `update pay set tax = amount * 0.033` the server both calculates and rounds. Say
in the SQL where to round. To cut, use `trunc` (`round(x, 0, 1)` in SQL Server, `truncate(x, 0)` in MySQL).

```sql
update pay set tax = round(amount * 0.033, 0) where id = :id
```

### Reading and writing every digit

`AsDecimal` reads and writes a `TDecimal` in fields and parameters. A parameter set with `AsCurrency` or `AsBCD` is rounded to four
decimals first and may be rounded again by the server. `AsFloat` is off in the last digits from about the 16th on.

```pascal
Query.ParamByName('rate').AsDecimal := TDecimal.Parse('0.12345');
Rate := Query.FieldByName('rate').AsDecimal;
```

A field that cannot hold the value as it is raises, whatever the setting: a whole number field a fraction, a `TBCDField` a fifth
decimal.

`TQuery` makes a `TFloatField` of a `NUMERIC` column. Values within a `Currency` (15 whole digits, four decimals) are read as they
are. Longer ones are read to the last digit with `TDatabase.EnableBCD` on.

```pascal
Database.EnableBCD := True;
Query.Open;
Total := Query.FieldByName('total').AsDecimal;   // sum(amount): 123456789012345678.91
```

| Column | Off | On |
|---|---|---|
| up to 15 digits, such as `numeric(12,2)` | `TFloatField` | `TFloatField` |
| 16 digits and more, such as `numeric(20,2)` | `TFloatField` | `TFMTBCDField` |
| `numeric` without a size, an expression whose digits are not known (`sum`, `avg`) | `TFloatField` | `TFMTBCDField` |
| `real`, `double` | `TFloatField` | `TFloatField` |
| a field made in the fields editor or in code | that field | that field |

- It is off at first, so that programs that exist do not change. A `TDatabase` newly put on a form in the designer starts with it
  on, written to the form file as `EnableBCD = true`.
- With it on, code that casts to `TFloatField(Field)` has to be changed. Read values with `AsDecimal`, `AsFloat` or `AsString`.
- The designer's field list and its form maker go by it too.
- Oracle does not tell the digits of `count(*)` and of a `number` column: they become a `TFMTBCDField`. Read them with `AsInteger`.
- The name is that of `EnableBCD` in Delphi's ADO data sets. There it is on from the start and makes a `TBCDField`, which has four
  decimals.
- With an older driver DLL the digits are not known, and short columns become a `TFMTBCDField` too. The values are exact.

To change one column only, add a `TFMTBCDField` in the fields editor. A `BIGINT UNSIGNED` of MySQL with a value above
9223372036854775807, the largest `Int64`, raises an error that says so too; with a `TFMTBCDField` for the column it is read.

SQLite has no decimal type. A whole number that fits 64 bits is stored as it is; a fraction with more than 15 digits becomes a
real number and loses its last ones. `RaiseOnDecimalLoss` tells that too. Store such values with `AsString` in a `TEXT` column.

### Calculating with the value of a decimal field

The `Value` of a `TFMTBCDField` is a `Variant` with a decimal in it. Calculating with it loses no digits. `AsDecimal` is the better
way when the type should be plain in the code.

```pascal
Query['total'] := 2 * Query['total'] + 1;
Total := Query.FieldByName('total').AsDecimal * 2 + 1;   // TDecimal
```

| Expression | Result |
|---|---|
| `+` `-` `*` `/` with a whole number, a `Currency`, a `Double` or a text that is a number, on either side | decimal |
| with `Null` | `Null` |
| with a date | date |
| `div` `mod` `and` `or` `xor` `not` `shl` `shr` | `Int64` |
| `-Value` | decimal |
| with a `TDecimal` | does not compile: read the field with `AsDecimal` |

- A `Double` counts as it is shown, with 15 digits: 1.1 is 1.1.
- A division goes to 64 digits and is rounded there. Dividing by 0 raises an `EBCDException`; it is not infinity, as with a
  `Double`.
- Assigned to a whole number variable it is rounded as a `Double` is, a half to the even number: 1.5 is 2, 2.5 is 2 as well, -1.5
  is -2. Use `AsDecimal.Round` to round a half up. A number that does not fit the `Integer` or `Int64` raises.
- `VarIsNumeric` is True, `VarIsFloat` False.

### Making a whole number of a `Variant`

`VarAsType` and `VarCast` raise an `EVariantOverflowError` for a value the type cannot hold, as in Delphi.

```pascal
Level := VarAsType(Query['level'], varByte);   // 256 or -1 raises
Level := Query['level'];                       // 256 becomes 0, -1 becomes 255
```

**Assigned to a short whole number variable, only the low bits are kept.** That goes for a `Byte`, `ShortInt`, `Word` and `SmallInt`
variable, for a parameter of these types and for `Byte(Value)`. Delphi does the same. When the value may be too long, use
`VarAsType` as above, or take it into an `Integer` and compare.

| Type | A value that does not fit |
|---|---|
| `Byte` `ShortInt` `Word` `SmallInt` | `VarAsType` and `VarCast` raise; assigned, the low bits are kept |
| `Integer` | raises |
| `Cardinal` | more than 32 bits raises; a negative number in the range of an `Integer` keeps its bits: -1 is 4294967295 |
| `Int64` | a `Double` that is too long raises; a `UInt64` keeps its bits |
| `UInt64` | a negative number raises |

- A `Cardinal` takes negative numbers because OLE hands colors and an `HRESULT` over as an `Integer`. Delphi takes them when
  assigned and raises in `VarAsType`. A value of more than 32 bits, such as 5000000000, is cut when assigned in Delphi; here it
  raises.
- A fraction is rounded first: 255.4 fits a `Byte`, 255.5 becomes 256 and does not.
- `True` has all bits set: 255 as a `Byte`, -1 as an `Integer`.
- Changing the type of a parameter, as in `Param.DataType := ftSmallint`, raises too when the value is too long. A text that is no
  number still becomes `Null`.

### Display formats of long numbers

`DisplayFormat` of a field, `FormatBCD`, `FormatCurr` and `TDecimal.Format` write the formats of `FormatFloat` to the last
digit.

```pascal
Text := Total.Format('"USD" #,##0.00');          // USD 12,345,678,901,234,567,890.12
Text := Total.Format('#,##0.00;(#,##0.00);-');   // above zero;below;zero
```

- Halves go away from zero: 1.005 with `0.00` is 1.01, with `FormatFloat` and its `Double` too.
- The section is that of the number before it is rounded: -0.004 with `0.00;(0.00)` is (0.00).
- Without a section for it a negative number that rounds to nothing has no sign: -0.004 is 0.00, with `FormatFloat` too.
- An empty section is as none, and the first is used. An empty format writes every digit and never an exponent.

### How a floating point number is rounded for display

A `Double` or a `Single` written with a given number of digits is rounded as the number you see, a half away from zero.
`FloatToStrF`, `Format`, `FormatFloat`, `ToString(ffFixed, ...)` and the `DisplayFormat` of a floating point field all do the same.

| Value | With two decimals | Delphi |
|---|---|---|
| 1.005 | 1.01 | 1.00 |
| -1.005 | -1.01 | -1.00 |
| 50.894999999999996 | 50.89 | 50.89 |

Delphi rounds the binary value that is stored: 1.005 is kept as 1.00499999999999989... and becomes 1.00.

- With 15 digits or more the digits are those of the stored value: `Format('%.17g', [0.1])` is 0.10000000000000001. After 17 digits
  come zeros.
- A `Single` given to `Format` or `FormatFloat` becomes a `Double` first: 1.005 is 1.00499999523... then, and is shown as 1.00.
  `FloatToStrF` and `ToString` take the `Single` itself and write 1.01.
- Only the text is rounded. The value stays, and `Round`, `RoundTo` and `SimpleRoundTo` give what they gave before. Calculate amounts
  with a decimal type.

### Totals and formats in a grid

The footers of a grid and of its groups add decimal numbers, to the last digit. `TDBGrid` adds the values of the field, not the
texts shown, and shows the total with the `DisplayFormat` of the column: two of 1.4 with the format `#,##0` show 1 and 1, and the
total is 2.8, shown as 3. Without a format a total has up to two decimals. A grid whose `OnGetCellText` gives texts of its own adds
those.

A floating point field (`TFloatField`) is added as `Double`, and what each addition drops is kept and put back. The error does not
grow with the number of rows, but the values themselves have 15 digits. Use a decimal field for amounts.

`TDBGrid` and `TDBTreeList` also sort, filter and test conditional formats by the values of the fields. Copies, CSV and Excel get
the values without a format: a cell that shows `1,234,567` is copied as `1234567`, and a date as `2026-12-28`. HTML gets the texts
shown. A column whose field gives its text in `OnGetText` is sorted and exported by that text.

In a memory dataset the average (`akAvg`) of a currency or decimal field is a decimal number, not a `Double`. It keeps 15
digits, or the decimals of the sum when those are more.

### Digits in Excel and in a pivot

A number cell of Excel is a `Double` and shows 15 digits. Of a number of 20 digits typed into it the last five become 0. So
`TXLReport` writes a decimal or whole number with more than 15 digits as a **text cell**. Every digit shows, but `SUM` leaves text
cells out: when a total is needed, put it in from the data. Up to 15 digits it is a number cell. The Excel export of `TDataExport`
does the same.

The pivot grid works out sums, least and most values and running totals of a `TFMTBCDField` to the last digit. An average has 15
digits, or as many decimals as the values have when that is more. Sums, least and most values and running totals of whole number
fields are right to the last digit too. A sum that does not fit an `Int64` (about 9.2E18) has 15 digits.
