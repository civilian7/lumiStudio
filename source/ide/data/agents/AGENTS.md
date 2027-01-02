# $(Name)

A lumiStudio project: Delphi's Object Pascal and VCL names, built with the `lumi` command.

## Commands

Run them in this folder. Add `--json` to read a result.

- `lumi build` - compile; `lumi build --fix` also puts the `uses` clauses right.
<!-- only: test -->
- `lumi tests .` - build and run the tests.
<!-- end -->
<!-- not: test -->
- `lumi tests tests --hidden` - build and run the tests in `tests\`, their windows not on the screen.
<!-- end -->
<!-- not: test library package -->
- `lumi run` - build and start the program; `lumi run --shot` saves a picture of its windows and ends it.
<!-- end -->
- `lumi lint` - code that compiles but is likely wrong.
<!-- not: test -->
- `lumi add form OrderForm` - a new form into the program (also `frame`, `datamodule`, `dialog`, `unit`, `test <Unit>`, `testscript <Form>`). Use it rather than writing the files and the `uses` by hand.
- `lumi rename OrderForm SalesForm`, `lumi remove SalesForm [--delete]` - a unit or a form named anew or taken out, in all sources.
<!-- end -->
- `lumi info --json` - kind, main file, configurations, units and forms.
<!-- not: library package -->
- `lumi debug --break=MainUnit.pas:20 --eval=Total` - run under the debugger: call stack, locals and values at each stop; an exception's class, message and place.
<!-- end -->
- `lumi doctor` - what is missing or old, when a build fails for no reason in the code.
- `lumi api TButton.OnClick` - the declaration and comment of a type, a member or a routine. Look it up instead of guessing.
  `--brief` shortens a type's answer; `lumi api --search data folder` finds names by words.
- `lumi hierarchy TOrderBase.Save` - before changing a class others come from: the types below it that override or hide the
  member, and whether they call `inherited`. `lumi hierarchy TOrderBase` - all the types below; of an interface, the classes that implement it.
<!-- only: app -->
- `lumi form check *.form` - classes, properties and values of the form files.
- `lumi form layout *.form` - texts that do not fit, controls outside their parent or over each other, and wrong CSS.
- `lumi form shot MainUnit.form --out=out\shots` - pictures of a form, every page, without running the program.
- `lumi form schema TButton` - the properties and events a form file may set (`--brief`, `TButton.Default`).
<!-- end -->

`lumi mcp` offers these as tools (`lumi_build`, `lumi_run_shot`, ...); with the IDE open, also `verify.run`, `run.capture` and `app.*`.

## Language

Delphi's Object Pascal, and these shorter forms. Prefer them: less to write, the same machine code.

```pascal
var Names: TList<string> := autofree ['Kim', 'Lee'];            // a list, freed at the end of the block
var Ports: TDictionary<string, Integer> := ['http': 80];        // the variable owns it: Free it
var All: TArray<Integer> := [0, ..First, ..Second];             // .. puts all elements in
var Last := Names[^1];                                          // from the end
var Middle := Values[1..3];                                     // a copy; both ends belong to it
var Save := TButton.Create(Self) with (Parent := Panel, Caption := 'Save', OnClick := Sender => Store);
var Moved := Point with (X := 5);                               // a changed copy of a record
var Text := Count > 1 ? $'{Count} items' : 'one item';
var Age: Integer? := nil;                                       // Age ?? 0, Age.HasValue, Age.Value
Result := Order?.Customer?.Name ?? 'none';
Items.Sort((A, B) => A.Age - B.Age);
Button.OnClick := () => { Save; Close; };
Draw(Title, Height := 5);                                       // a named argument
if Sender is TEdit (Text: '', ReadOnly: False) var Edit then Edit.SetFocus;
var Kind := match Shape of TCircle (Radius: > 100): 'big'; TCircle: 'circle'; nil: 'none'; else 'other';
try Load except on EFileNotFoundException, EPathNotFoundException do UseDefaults; on E: EDatabaseError when E.Code = 1205 do Retry; end;
function TOrder.Total: Currency => Price * Qty;                 // the class declares it as always
```

- An exception in `T.Create(...) with (...)` or in `[...]` frees the object created there; no `try` is needed for it.
- Hand a new object to an owner (`Items.Add(Foo)`) after its `with (...)`, not inside it: if a later entry raises, the owner keeps a freed object.
- Compile errors, with what to write instead: `[1, 2] with (...)` and `GetList()[^1]` (use a variable first); `yield` in `try..except`, `finally`, a lambda or a nested routine (yield behind the block); `=` for a record with a variant part (declare `operator =`); `Twice(Value := 5)` of a generic routine (`Twice<Integer>(Value := 5)`).
- `yield Value;` in a function that returns `IEnumerable<T>` gives the elements one by one; its body runs while a `for ... in` reads.
- `A = B` compares two records field by field.
- `procedure Log(const Msg: string; const Who: string = CallerMemberName)`: also `CallerFileName`, `CallerLineNumber`.
- `{` right behind `=>` is a `begin`; everywhere else `{ }` is a comment.
- Each pass of a loop has its own inline variables, also for lambdas that outlive the loop.

## Rules

- Sources are UTF-8. No `{$MODE}` directive.
<!-- only: app -->
- A form is a `.form` file beside its unit (`{$R *.form}`), not a `.dfm`. Its controls are published fields of the form class.
- Looks come from `app.css` and form style sheets, not from color properties in code.
- A form is one window: a control has no window handle to send messages to.
- After changing a form or a style sheet, run `lumi form layout` and look at the pictures.
<!-- end -->
- After a change, `lumi build` and `lumi lint` must pass.
<!-- only: app -->
- `Application.KeyEntry` is on: in a form Enter goes to the next field, not to the default button.

## Form files

```
format 1

form MainForm: TMainForm {
  Caption = "Orders"
  ClientSize = (720, 480)
  Grid: TListView {
    Align = alClient
    ViewStyle = lvsReport
    Columns = [ { Caption = "Name"  Width = 200 } { Caption = "Phone" } ]
  }
  SaveButton: TButton {
    Bounds = (8, 8, 90, 28)
    Anchors = [akLeft, akTop]
    Caption = "Save"
    Default = true
    OnClick = SaveButtonClick
  }
}
```

One property a line, except in a collection item. `true` and `false` are written in lower case.
`lumi form fmt File.form --write` puts a file in order.

## Tests

Logic that needs no screen goes in its own unit, with a test project. If this folder has `tests\`, that is it.
Otherwise: `lumi new $(Name)Tests --kind=test` beside this folder, and add this folder to `paths` in its `.lumiproj`.
<!-- end -->
<!-- only: test -->

## Writing tests

`SampleTests.pas` shows the form: a class marked `[Tests]`, its public methods marked `[Test]`, registered with
`RegisterTests` in `initialization`, and the unit named in the program's `uses`. `uses LumiTests` alone gives the
attributes (`[Test]`, `[TestData(...)]`, `[Setup]`, `[TearDown]`) and `Check.Equal`, `Check.IsTrue`, `Check.Raises<E>`.
`lumi tests . --only=TClass.Method` runs one.

A form can be tested in JavaScript, which needs no build when the script changes: `OrderForm.test.js`, listed in the
test project's `"testScripts"` (`lumi add testscript OrderForm` writes both). In the IDE `test.formParts` names the form's
components, `test.addScript` makes the script and `test.run` runs it.

```javascript
useForm('TOrderForm');

test('a line is added up', () => {
  edtQty.Text = '3';
  btnAdd.click();
  Check.Equal('3,000', lblSum.Caption);       // expected first; also IsTrue, IsFalse, Near, Contains, Raises
  Eventually(() => lblState.Caption === 'saved');
});
```

## Testing forms

A test can drive the real forms of an application (its folder in `paths`): set `Application.Unattended := True`,
create the form, `Show` it, call `Button.Click` and read the controls. `ShowModal` and message boxes wait for somebody:
say the answer before the click (`uses Testing.Modal`; a script has the same `Modal`). Do not use a timer for it.

```pascal
Modal.Answer('Delete the order?', mrYes);                // a part of its text, its caption or its class name
Modal.Answer<TCustomerDialog>(D => { D.edtName.Text := 'Kim'; D.btnOk.Click; });
Modal.AnswerFile(['C:\orders\1.csv']);                   // file dialogs; [] cancels
Form.btnImport.Click;
```

```javascript
Modal.Answer('Delete the order?', 'yes');
Modal.Answer('TCustomerDialog', dialog => { dialog.edtName.Text = 'Kim'; dialog.btnOk.click(); });
```

From then on a window without an answer, and an answer no window came for, fail the test. Any other test that hangs is
stopped after `testTimeout` seconds (`.lumiproj`, or `--timeout=`), and the message names the windows that were open.
<!-- end -->
