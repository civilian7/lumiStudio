# Form File (.form) Syntax

A `.form` file declares a form. Each property is on a line of its own and blocks are in braces. People and AI agents read and write it by the same rules.

## Tools (no need to build the program)

`lumi form check` leaves database connections declared in the form closed, even if the form sets `Connected = true`. A successful check does not verify the server address, credentials or access permissions. Test the connection separately.

| Command | What it does |
|---|---|
| `lumi form schema [TButton ...]` | The classes you can use and their properties (types, enumeration values, events) as JSON. When you name classes, their descriptions and those of their properties (`description`) too. Look here instead of guessing |
| `lumi form check X.form [--json]` | Checks the file the way the designer reads it. Errors in syntax, classes, properties, values and references come with file, line, column and code |
| `lumi form shot X.form [--out=folder] [--size=WxH] [--dark]` | Saves the form as a PNG picture without running the program, a page control as one picture per page. The findings of `form layout` are reported too. What the code fills in is not in the picture |
| `lumi form layout X.form [--json]` | Opens the form in a hidden window and checks the screen: texts cut off (LUMI1101), controls outside their parent (1102), controls over each other (1103), alignment a few pixels off (1104), controls that come out larger than in the file because of their text (1105). It finds and applies the program's CSS (registered with `{$embedstr}`) and reports its errors (LUMI2001 to 2008). You can also pass `.css` files. Values changed by code are not seen |
| `lumi form fmt X.form [--write \| --check]` | Rewrites the file in the one form the designer uses. Run it with `--write` after an edit |

Handler methods and fields are in the program's code, so `lumi check` (the build check) looks at those.

## Example

```
format 1

// order entry screen
form OrderForm: TOrderForm extends TBaseEditForm {
  Caption = "Order Entry"
  ClientSize = (720, 480)

  inherited SaveButton {
    Caption = "Save Order"
  }

  Grid: TDBGrid {
    Align = alClient
    DataSource = OrderSource
  }

  Backend: TRestConnection {
    BaseUrl = "http://127.0.0.1:8080"
  }

  Orders: TRestDataSet {
    Connection = Backend
    SelectEndpoint = {
      Path = "/orders"
    }
  }

  OrderSource: TDataSource {
    DataSet = Orders
  }

  Notice: TLabel {
    Bounds = (8, 50, 400, 60)
    Anchors = [akLeft, akTop, akRight]
    Caption = """
      Orders received by 3 p.m.
      are shipped the same day.
      """
    OnClick = NoticeClick
  }
}
```

## Syntax

```
file        = "format" integer { form }
form        = "form" name ":" type [ "extends" type ] block
block       = "{" { item } "}"
item        = property | component | inherited
component   = name ":" type block                 // a new component (named as the unit's published field)
inherited   = "inherited" name block              // changes a component of the base form
property    = path "=" value                      // path: Caption or Margins.Left
value       = string | number | "true" | "false" | identifier
            | "[" [ value { "," value } ] "]"     // a set [akLeft, akTop]
            | "[" { "{" { property } "}" } "]"    // the items of a collection
            | "(" value { "," value } ")"         // a tuple: Bounds = (x, y, w, h), ClientSize = (w, h)
            | "{" { property } "}"                // an object
            | "file(" string ")"                  // a file (a picture ...), relative to the form file (at run time beside the .fpl with the form, then beside the .exe)
string      = '"' … '"' | '"""' several lines '"""'
comment     = "//" … end of line | "/*" … "*/"
```

## Rules

| Subject | Rule |
|---|---|
| Encoding | UTF-8. Write letters of any language as they are |
| Escapes in strings | Only `\"` `\\` `\n` `\t` `\u{AC00}` |
| Strings of several lines | A `"""` block. The indentation of the closing `"""` is taken off every line |
| Meaning of an identifier | The type of the property decides: an enumeration value (`alClient`), a component (`Orders`), an event handler (`SaveClick`), none (`nil`), or the name of a color, cursor or character set (`clRed`, `clBtnFace`, `clWebOrange`, `crHourGlass`, `HANGEUL_CHARSET`). Colors, cursors and character sets may be numbers too; the designer saves numbers |
| Names | Properties, types and enumeration values as declared in the code (`alClient`, `TButton`) |
| Tuples | A tuple such as `Bounds` or `ClientSize` is not used together with its single properties (`Left` and so on) |
| Inheritance | A form file with `extends` has **only what differs** from the base form. Change the base form's components with `inherited Name { }`. They cannot be removed or renamed; hide one with `Visible = false`. To clear a component reference or an event handler the base form has set, write `DataSource = nil` or `OnClick = nil` |
| Order | Components in the order they were placed, which is the drawing order: a later one is in front. It is the tab order too; where that differs, write `TabOrder`. `lumi form fmt` decides the order of the properties (as declared, events last) |
| Default values | Not written. `fmt` removes them |
| Comments | Kept by `fmt` and by the designer, as belonging to the item right below |

## Diagnostic codes you will see often

| Code | Meaning |
|---|---|
| LUMI1001 | Unknown component class |
| LUMI1002 | The class has no such property |
| LUMI1003 | The value does not fit the type of the property. `true` and `false` are lower case only |
| LUMI1004 | Not a value of the enumeration or set. Delphi's names (`csDropDownList`) are not taken either; the message gives the one to write (`: write cbsDropDownList`). The same for unknown names of colors, cursors and character sets |
| LUMI1005 | No such event handler (build check) |
| LUMI1021 | The parameters of the event handler differ from the event's (build check) |
| LUMI1022 | A control has `Bounds`, `Left`, `Top`, `Width`, `Height` or `Align` inside a container that places its controls itself (`TFieldPanel`, `TFieldBox`) (warning, it builds) |
| LUMI1023 | Two captions shown together have the same `&` letter. Alt+letter goes to only one of them (warning, it builds) |
| LUMI1024 | A label with an `&` letter has no `FocusControl`, so Alt+letter does nothing. To show the character &, write `&&` or set `ShowAccelChar = false` (warning, it builds) |
| LUMI1025 | A `TDBCheckGroup` bound to a field keeps the places of its items as bits while `Sorted` is on. New items would change the meaning of stored values. Set `StoreValues = true` or remove `Sorted` (warning, it builds) |
| LUMI1026 | The class of the form file is not in the unit of the same name: the form class was renamed in only one of them (build check) |
| LUMI1006 | Reference to a component that is not there |
| LUMI1007 | A name used twice |
| LUMI1008 | Syntax error |
| LUMI1009 | The root of the form file (form X: type) does not match the program's form class (build check) |
| LUMI1012 | The unit has no published field for the component (`lumi build --fix` adds it) |
| LUMI1013 | The file of `file("...")` is missing (all the paths searched are listed) or cannot be read by that property |

## Steps for an AI agent changing a form

1. Look up the properties and values with `lumi form schema <class>`.
2. Edit the `.form` file, one property to a line.
3. Run `lumi form check` and correct until there are no errors.
4. Normalize with `lumi form fmt --write`.
5. After adding components, run `lumi build --fix` to add the unit's fields.
