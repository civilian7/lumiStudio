# Unit tests

A test project is a console program that runs classes of tests. Make one with **File > New > Test Project**. A test unit names one unit, `LumiTests`, in its `uses`: the attributes and `Check` come with it.

```pascal
unit PriceTests;

interface

uses
  LumiTests, Prices;

type
  [Tests]
  TPriceTests = class
  public
    [TestData(10000, 10, 9000)]
    [TestData(10000, 0, 10000)]
    procedure Discounts(AAmount, ARate, AExpected: Integer);

    [Test('a rate over 100 is refused')]
    procedure RefusesRateOver100;
  end;

implementation

procedure TPriceTests.Discounts(AAmount, ARate, AExpected: Integer);
begin
  Check.Equal(AExpected, Discounted(AAmount, ARate));
end;

procedure TPriceTests.RefusesRateOver100;
begin
  Check.Raises<EPriceError>(
    procedure
    begin
      Discounted(10000, 110);
    end);
end;

initialization
  RegisterTests([TPriceTests]);
end.
```

The program uses the test units and calls `RunTests`.

```pascal
program PriceTest;

{$APPTYPE CONSOLE}

uses
  LumiTests, PriceTests;

begin
  RunTests;
end.
```

`lumi tests <project folder>` builds and runs it. In the IDE, run them from the editor or the Test Explorer.

## In the IDE

Each test has a mark in the margin at the left of the editor. An empty triangle has not run; a run turns it into passed or failed. Click the mark to run that test, the one on the class line to run the whole class, the one on a `[TestData]` line to run that row. Right-click it to debug.

The line that failed ends with the expected and the actual value. Click them to compare the two side by side, or to put the actual value in place of the expected one. When you edit the code, earlier results fade. Run again for the results of the code you have now.

| Command (`Run > Tests`) | Key |
|---|---|
| Run Tests | `Ctrl+Alt+F9` |
| Run Test at Cursor | `Ctrl+Alt+F10` |
| Repeat Last Tests | `Ctrl+Alt+F8` |
| Run Failed Tests | `Ctrl+Alt+F7` |
| Go to or Make Test | `Ctrl+Alt+F6` |

Test projects are looked for in the project group and in the project's folder, two levels down. Several run side by side. You can go on editing while they run, and `Stop` in the Test Explorer ends them. With `Run on Save` on, the projects that use a unit run again when you save it.

### Making a test

`Ctrl+Alt+F6` inside a routine goes to its test. When there is none it makes one and selects the expected value for you to fill in. Inside a test it goes back to the routine.

The expected value of a new test is `ToDo`. Such a test neither passes nor fails: it is `not written`, and tells the value it got. Put that value in only when it is right.

```pascal
Check.Equal(ToDo, Discounted(10000, 10));
```

In a `[TestData]` row `Tab` goes to the next value, and `Enter` at the end of the line makes a new row, its expected value `'ToDo'`. There are code templates as well: `test`, `tdata`, `traises` and `tsetup`.

## Attributes

| Attribute | On | What it does |
|---|---|---|
| `[Tests]` | a class | A class of tests. It runs once `RegisterTests` has it. |
| `[Test]`, `[Test('title')]` | a `public` method | A test. |
| `[TestData(...)]` | a `public` method | One row of values for the parameters. Each row is a test. |
| `[TestDataFrom('Name')]` | a `public` method | A `class function` that returns `TArray<string>` gives the rows. |
| `[TestDataFile('file')]` | a `public` method | The lines of a text file. Empty lines and lines that begin with `#` are skipped. |
| `[Setup]`, `[TearDown]` | a `public` method | Called before and after each test. |
| `[SetupAll]`, `[TearDownAll]` | a `class procedure` | Called once, before the class's first test and after its last. |
| `[Ignore('reason')]` | a class, a method | Not run, and counted as ignored. |
| `[MayLeak('reason')]` | a class, a method | Memory it leaves is not reported. |

Each test runs on a new object, freed after it. What one test leaves in a field is not there for the next.

A test that left memory runs once more after all the others. That tells a leak from something made once and kept. Put `[MayLeak]` on a test that must not run twice.

### Rows of data

`[TestData]` takes up to eight constants. Up to four may mix whole numbers, fractions, texts and `Boolean`; from five on they are all of one kind. Write a longer or mixed row as one text with commas.

```pascal
[TestData('shMiddle, 12.34, 2026-12-27, "a, b", true, 7')]
```

Rows from a file or a function look the same. An enumeration is written by its name, a date as `2026-12-27` or `2026-12-27 13:30`. A row with too few or too many values, or with a value that does not fit its parameter's type, fails. 300 is not cut down to a `Byte` and a fraction is not rounded.

## Check

| Method | Checks |
|---|---|
| `Equal(expected, actual)`, `NotEqual` | Whole numbers, texts, `Boolean`, fractions, `Currency` |
| `Equal<T>(expected, actual)` | Any other type: arrays item by item, records field by field |
| `Near(expected, actual, delta)` | A calculated fraction |
| `IsTrue`, `IsFalse`, `IsNil`, `NotNil` | Conditions and objects |
| `Contains(part, text)` | That the text has the part |
| `Raises<E>(action)`, `Raises<E>(action, 'part of the message')` | That the exception is raised |
| `NoError(action)` | That it ends without an exception |
| `Fail('message')` | Always fails |
| `All(action)` | Looks at every check inside, also after one that failed, and reports all of them |

Each takes a message as its last argument. When texts of several lines differ, you see them from the first line that does.

`Test.Run` splits a test into parts. A part that fails does not stop the next.

```pascal
for var Name in ['a.xml', 'b.xml'] do
  Test.Run(Name,
    procedure
    begin
      Check.IsTrue(CanRead(Name));
    end);
```

`Test.Skip('reason')` ends the running test as ignored.

Tests that descend from `TTestCase` run in the same program as they are. Inside them `Check` is DUnit's method, so write `TCheck.Equal`.

## Tests that do not run

`lumi tests` reports tests that look as if they passed but checked nothing.

| What | Result |
|---|---|
| A test class that is not registered, a `[Test]` that is not `public`, a `TestXxx` without `[Test]` | Warning `LUMI4021` |
| A `[TestData]` row whose values do not fit the parameters in number or type | Warning `LUMI4022` |
| A test that made no check | Warning `LUMI0097` |
| A test that leaves memory each time it runs | Warning `LUMI0098` |
| A test unit in the folder that the program does not use | Warning `LUMI0099` |
| A registered class without a test, a row of data that does not fit | Failure |
| No test ran, `--only` names one that is not there | Failure |
| The program ends abnormally during its tests or after them | Failure |
| A failed `Check` whose exception the code swallowed | Failure |

To make the warnings errors, name the codes in the project file: `"warningsAsErrors": ["LUMI0097", "LUMI0099"]`, and for `LUMI4021` `"lint": {"errors": ["testNotRun"]}`. A project that hides its hints and warnings still shows these four. For a class that another unit registers, put `// lumi:ignore LUMI4021 reason` on its line.

## Test a form with JavaScript

Use a `*.test.js` file to enter a quantity, click a button and check the total. When only a script changes, the next run reuses the compiled test program.

### Write and run tests in the Test Scripts window

Open a project and choose **Run > Tests > Test Scripts**. Browse the tree for scripts and their individual tests. Check the component list for the names and classes of controls on the form, then use code completion in the editor to enter their names.

| Shortcut in this window | Action |
|---|---|
| Ctrl+N | Choose a form and create a script. |
| Ctrl+S | Save the current script. |
| F9 | Run all tests in the current script. |
| Ctrl+Alt+F10 | Run only the test at the cursor. |
| F5 | Refresh the project's script list. |

In the example below, place the cursor inside `save order` and press **Ctrl+Alt+F10** to check saving alone. After editing, press **F9** to check the other tests in the same file too.

### Create a script from the command line

1. If the form unit is in another folder, include that folder in `paths` in the LumiTests project's `.lumiproj` file.
2. Run `lumi add testscript OrderForm` in the test project folder. The command also searches the folders in `paths` for the form, then creates and registers `OrderForm.test.js`.
3. Open the file under **Test Scripts** in the IDE project tree. You can also open a test's script from the Test Explorer.
4. Adapt the form class and component names below to your form. Save the file and run `lumi tests .` in the test project folder.

```javascript
useForm('TOrderForm');

test('order total', () => {
  edtQty.Text = '3';
  btnAdd.click();
  Check.Equal('3,000', lblSum.Caption);
});

test('save order', () => {
  btnSave.click();
  Eventually(() => lblState.Caption === 'saved');
});

test('cancel order');
```

Pass the form class name to `useForm`. Each test gets a newly created, visible form and a fresh copy of the script. Neither input values nor variables carry over. Access the form and its components only inside the test function.

- `Check.Equal` takes the expected value first and the actual value second. The number `3` differs from the string `'3'`.
- If the save status takes time to appear, use `Eventually`. It processes messages while checking the condition for up to five seconds by default. The second argument sets the timeout in milliseconds. Tests declared with `async` are unsupported.
- A declaration without a body such as `test('cancel order')` marks a test as unwritten. The runner reports it as ignored.

### Automate form tests with IDE commands

With the project open, use these IDE commands. The argument examples use JSON.

| Command | Example arguments and results |
|---|---|
| `test.scripts` | With no arguments, returns scripts grouped by test project in `projects` and available forms in `forms`. |
| `test.addScript` | `{"form":"OrderForm"}` creates and registers a script, creating a test project if needed. Use `project` to choose a test project folder when several exist. |
| `test.formParts` | `{"form":"TOrderForm"}` reads the saved form file and returns component names and classes in `parts`. |
| `test.run` | `{"only":"OrderForm"}` runs the whole file. `{"only":"OrderForm.save order"}` runs one test. To locate a failure, read `script` and `line` on the corresponding entry in the `tests` array. |

### Register existing scripts

List files or folders in the test project's `.lumiproj` file, for example `"testScripts": ["OrderForm.test.js", "more"]`. Use a pattern such as `"testScripts": ["*.test.js"]` to include all matching scripts in the folder.

| Message | What to check |
|---|---|
| `LUMI0103` error | Check that the registered file exists and that the project declaring `testScripts` is a test project. |
| `LUMI0104` warning | An unregistered script was found. Add it to `testScripts` if it should run. |

## Answer modal windows automatically

Register each answer **before clicking the button that opens the window**. In a separate file, `Desk.test.js`, these tests confirm a deletion and fill in a customer dialog.

```javascript
useForm('TDeskForm');

test('delete order', () => {
  Modal.Answer('Delete the order?', 'yes');
  btnDelete.click();
  Check.Equal('deleted', lblState.Caption);
});

test('enter customer', () => {
  Modal.Answer('TCustomerDialog', dialog => {
    dialog.edtName.Text = 'Kim';
    dialog.btnOk.click();
  });
  btnCustomer.click();
  Check.Equal('Kim', lblState.Caption);
});
```

`Modal.Answer` matches a form class name, an entire window caption or part of the text displayed in the window. Each answer applies once to the first matching window. Register answers for nested windows in advance too. For a file picker, use `Modal.AnswerFile('C:\\orders\\1.csv')`.

### Use Testing.Modal in Pascal

Add `Testing.Modal` to the test unit's `uses` clause and run on the main thread. This example confirms a deletion and selects a file for import.

```pascal
Modal.Answer('Delete the order?', mrYes);
Form.btnDelete.Click;
Modal.AnswerFile(['C:\orders\1.csv']);
Form.btnImport.Click;
```

Use `Modal.AnswerFile([])` to cancel file selection. In Pascal, monitoring starts with the first answer and lasts until the test ends. Call `Modal.Watch` first if no window should open.

**The test fails** if a window has no matching answer, a window remains open five seconds after its answer, or an answer remains unused at the end of the test. Legacy `TTestCase` tests do not report unused answers.

Supported dialogs include `ShowModal`, `MessageDlg`, `ShowMessage`, `InputQuery`, `Application.MessageBox`, `TInlineDialog` and file dialogs. Direct Windows API calls such as `MessageBoxW` bypass this mechanism.

## Tests that open windows

An exception that a form's event does not handle opens no error window: it is an error of the running test. Modal forms close and the next test runs. If the test has set `Application.OnException`, that event is called. To test the error window itself, call `Test.ExpectErrorWindow` first.

`--hidden` puts the tests' windows on a desktop of their own. They do not cover your screen or take the keys you type. It is off unless you ask for it, because:

- Nothing is painted on a desktop that is not shown. A test that captures the screen and compares pixels gets an empty picture.
- Real mouse and keyboard input (`SendInput`) does not reach it.
- When no desktop can be made the run ends with an error. It does not fall back to your screen.

## Several projects, quickly

Give a folder to run every test project below it, side by side.

```console
lumi tests tests
lumi tests tests --changed
lumi tests tests --failed
lumi tests tests --watch
```

| Option | What it does |
|---|---|
| `--changed` | Runs the projects that use a unit changed since the last commit. `--changed=main` looks at what changed since the branch left `main`. |
| `--failed` | Runs the tests that failed last time. A project that never ran, or did not run to its end, runs whole. |
| `--watch` | Runs once, then runs the projects that use a file each time it is saved. `Ctrl+C` ends it. |
| `--jobs=4` | How many projects run at once. By default half the processors, at most 4. |
| `--only=TPriceTests.Discounts` | Runs the classes and tests you name. For one project only. |
| `--shuffle`, `--shuffle=7` | Runs in another order, to find tests that depend on others. Give the number it prints to get the same order again. |

Write `"parallel": false` in the project file of tests that share a window, a port or a file with others. They run one at a time after the rest. So do projects with packages of their own.

`--changed` follows the `uses` clauses and tells why it chose each project. It runs all of them when `uses` cannot tell:

- a file that is not a unit changed, such as a form, a resource or data
- a unit was deleted or renamed
- there is no Git repository

A project whose `paths` name a folder outside the repository always runs. When a test starts another program, a change in that program is not seen. Run everything, without options, before a release. `lumi ci run` and GitHub Actions always do.

## Tests that start a server

While tests run, a server that listens on `0.0.0.0` or `::` listens on this PC only (`127.0.0.1`, `::1`). The Windows firewall does not ask for permission, so the run does not stop. Programs started by a test follow the same rule.

For a program you start yourself, set the environment variable `LUMI_LOCAL_ONLY` to `1`. Set it to `0` to turn this off for tests. An address written out, such as `192.168.0.10`, is not changed.
