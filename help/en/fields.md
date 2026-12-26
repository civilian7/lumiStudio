# Laying out the fields of a form

`TFieldPanel` lays the fields of an input form out in lines and columns. The form file says only what is on the form; the panel decides where and how large.

```
form WasteForm: TWasteForm {
  Width = 400
  Fields: TFieldPanel {
    Align = alTop
    FitForm = true
    ColumnCount = 1
    ProductField: TFieldBox {
      Caption = "&Product"
      ProductCombo: TComboBox { }
    }
    QuantityField: TFieldBox {
      Caption = "&Quantity"
      ReserveText = "0,000 left"
      QuantityEdit: TEdit { }
      LeftLabel: TLabel { }
    }
  }
}
```

The three components are on the **Additional** page of the palette. Drop an input straight on the panel in the designer and a field (`TFieldBox`) is made around it. Drag a field to change the order.

## TFieldPanel

| Property | Meaning |
|---|---|
| `ColumnCount` | The number of columns, 2 by default. When a field would get narrower than the minimum, the panel goes to one column by itself. |
| `LabelWidth` | The width of the labels. 0 fits the longest label among the shown fields. |
| `LabelGroup` | Panels of one form with the same name here get the same label width. |
| `AutoSize` | The height follows the content. True by default. It has no effect where the height comes from outside, as with `alClient`. |
| `FitForm` | The form's height follows the content too. False by default. |

With `FitForm` on, the form keeps the heights of the other parts aligned to its top and bottom (a grid, the strip of buttons) and grows or shrinks around them. It is centered with its final height when it first shows. At the end of the screen's work area it stops growing and the panel scrolls. What the user added to the height stays when fields hide or show. Turn it on for one panel of a form.

## TFieldBox

| Property | Meaning |
|---|---|
| `Caption` | The label. Its `&` key goes to the first input of the field. Left empty, the label's place stays free and the lines still match. |
| `Size` | `fsHalf` (one column), `fsFull` (the whole line), `fsShort` (one column, each input short) |
| `NewRow` | Starts a new line even when there is room beside the field before. |
| `LineCount` | The height of a memo or a grid, in lines. |
| `FillHeight` | Takes the height left in the panel. |
| `ReserveText` | A sample of the text of a label that changes while the program runs. Its width is kept free, so the input before it does not move. Only a longer text gets more. |
| `Before` | Puts the field in front of another. A form that extends another uses it to get between the fields of its base. Without it the added fields follow those of the base, in the written order. |

With several controls in one field, buttons, labels and check boxes take the width of their text and the inputs share the rest equally. An input never gets narrower than it needs to show some text. A field whose controls do not fit into one column takes the whole line; its inputs still end where the column does, with the buttons and labels right behind them. A label with `WordWrap` on takes the whole width and is as high as its lines.

Hide a field and those below move up. Hiding all the controls in it does the same. A field with only an empty label keeps its line, so the form does not jump when the program sets the text; hide the field to drop the line.

```pascal
ReasonField.Visible := IsWaste;
DiscountEdit.Visible := False;   // shares the width again, within its field only
```

However many you change, the panel lays out once, before the next paint. To read a place right after a change, call `Fields.UpdateLayout` first.

## TFieldHeading

The heading of a group of fields. It hides when all the fields up to the next heading are hidden. With an empty `Caption` it is only a gap.

## The common sizes

The margins, the line pitch and the height of an input are in one place, `FieldMetrics`. Change them as the program starts and every form follows; forms already shown are laid out again.

```pascal
FieldMetrics.RowPitch := 30;      // 32 by default
FieldMetrics.InputHeight := 22;   // 24 by default
```

The others are `Padding`, `ButtonHeight`, `GroupGap`, `ColumnGap`, `LabelGap`, `ControlGap`, `ShortWidth` and `MinInputWidth`. The values are those at 100 percent.

An input with `Required` on has an asterisk beside its label. `FieldMetrics.ShowRequiredMark := False` turns it off in every form; only the color of the input's border is left. A screen reader is told that the input is required either way.

## What not to write

`Bounds`, `Left`, `Top`, `Width`, `Height` or `Align` on a control inside the panel or a field gives the build warning `LUMI1022`. They have no effect on the layout, and the designer does not save them.
