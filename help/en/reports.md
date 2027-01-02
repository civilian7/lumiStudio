# Reports

`TReport` makes pages from a template and datasets, to preview, print or save as a PDF or an Excel workbook. The layout is worked out once, so lines break and stand at the same places on the screen, on paper and in the PDF.

## Getting started

1. Put a `TReport` on the form from the palette's Report page.
2. Add an item to `DataSets` and set its `DataSet` and `TableName`. `TableName` is the table's name in the template; when empty, the dataset's name is used.
3. Put the template file into `FileName`. Double-click the component for a preview.

### Importing a template in the IDE

To put a template made in the designer on a form, right-click the `TReport` and choose **Import template**. A `TReport` that has no template yet can also be double-clicked.

- The template is kept in the form file, in `Template`. Import it again after changing it in the designer.
- A `DataSets` item is added for each table the bands read. A dataset of the same name on the form is connected at once. No item is added for a table one of the template's own queries gives.
- A template with a script adds `Reporting.Script` to the form unit's uses, one with queries adds `Reporting.Sources`.
- The preview at design time shows the template's sample data (`sampleData`) for a table that has no dataset. The running program does not use the sample data.
- If the template reads picture files or shared templates, the import says so. Put those files beside the program.

```pascal
Report1.Parameters['from'] := EncodeDate(2026, 12, 1);
Report1.Preview;
Report1.Print;
Report1.ExportPdf('C:\work\ledger.pdf');
Report1.ExportExcel('C:\work\ledger.xlsx');
```

Data that is not a dataset goes into `JsonData` as JSON, or is added in `OnGetData`. To keep the template in a file, leave `Template` empty and put the `.lumireport` file's name in `FileName`. A relative path starts at the program's folder.

A program without a screen uses `Reporting.Engine` with `Reporting.Pdf` or `Reporting.Excel` instead of `Vcl.Report`. To draw barcodes, add the unit `Reporting.Barcode` to its uses. The unit is in the package `reportbarcode` and needs `lumibarcode.dll`.

## A viewer on a form

`TReportViewer` shows a report in a part of a form. Set `Report` to a `TReport` and call `LoadReport`; call it again when the data has changed. The open page and the zoom stay.

```pascal
ReportViewer1.Report := Report1;
ReportViewer1.LoadReport;
ReportViewer1.Find('Total');
```

The toolbar prints, exports, turns pages, zooms and searches. For a toolbar of your own, turn `ShowToolBar` off and use `PageNumber`, `Zoom`, `ZoomMode`, `Find`, `Print`, `ExportPdf` and `ExportExcel`. Pages made elsewhere are given with `LoadPages`; the viewer then frees them.

| To | Do this |
|---|---|
| Move | Drag, the wheel, the arrow keys, Page Up, Page Down |
| Go to the start or the end | Home, End |
| Zoom | Ctrl+wheel, Ctrl++, Ctrl+- |
| Find the next or the one before | Enter or Shift+Enter in the search box |
| Select text | Drag with Shift held. With Select text on in the toolbar, a plain drag |
| Select all the text of the page, copy, let go | Ctrl+A, Ctrl+C, Esc |

Selected text is copied a line for each line, with texts that stand side by side parted by tabs, so it falls into the cells of an Excel sheet. In code, use `SelectText`, `View.SelectedText` and `View.CopySelection`. A selection stays within one page.

Set `SidePane` to `spOutline` or `spThumbnails` for an outline or thumbnails on the left; the toolbar turns them on and off too. A press goes to the place. The outline comes from the group headers and becomes the bookmarks of a PDF. To change its text, or to add other bands, write a band's `outline`, such as `[dept] ([COUNT()] rows)`.

### Opening details with a press

Write `order:[OrderNo]` in the `target` of an item or a table cell. A press on it in the viewer calls `OnLinkClick` with the text, its expressions evaluated (`order:1024`). A target that starts with `https://`, `http://` or `mailto:` is a link in a PDF as well.

```pascal
procedure TMainForm.ReportViewer1LinkClick(ASender: TObject; const ATarget: string);
begin
  if ATarget.StartsWith('order:') then
    ShowOrder(ATarget.Substring(6).ToInteger);
end;
```

## The template

A template (`.lumireport`) is an XML file. lumiStudio has no designer to draw one with the mouse: write it in an editor as "The template file" below says, or make it in code. An application loads that file through `FileName` and gives it its data. Double-click a `TReport` on a form to preview it with the form's data.


## Bands

| Type | Printed |
|---|---|
| `title` | Once, at the start |
| `pageHeader`, `pageFooter` | On each page |
| `data` | For each row of `table` |
| `dataHeader`, `dataFooter` | Before and after a `data` band |
| `groupHeader`, `groupFooter` | When the value of `expression` changes |
| `summary` | Once, at the end |
| `background` | On each page, behind the rest |

Headers, footers, groups and detail `data` bands go into a `data` band's `bands`. A detail band is joined to the row above it by `link` (`"OrderNo=No"`).

### Columns

A `data` band with a `columnCount` of 2 or more places its rows in columns. `columnGap` is the space between them in mm, and the places of the items are measured within one column. `columnOrder` says how they fill:

| `columnOrder` | Order |
|---|---|
| `across` (default) | Left to right, then the next line. For forms that only repeat a row, such as labels |
| `down` | Down one column to the end of the page, then the next column, and after the last one the next page. For lists read from top to bottom, such as directories and price lists |

```xml
<band type="data" table="members" height="7" columnCount="3" columnGap="5" columnOrder="down">
```

`down` is for a top-level `data` band. What is in its `bands` (`dataHeader`, `dataFooter`, group headers and footers, detail `data` bands) is printed in the columns too, as wide as a column.

- A header with `repeatOnPage` comes again at the top of each column. Make column titles with a `dataHeader` that has it.
- The rules of [where pages end](#where-pages-end) hold at the end of a column too: no header is left there alone, and a footer is in the column of the last row.
- A group header's `newPage` starts a new page, not a new column.
- The columns of the last page are not balanced; they fill from the first one.
- The `summary` band and what follows are printed across the page under the longest column. A `summary` with no room there goes to the next page with the last row.
- `fillPage` fills the remaining columns with empty rows as well.

### Master and detail

To print orders under each customer and items under each order, the rows below have to be tied to the row above. There are three ways, and with any of them a row above has only its own rows under it.

- JSON that is nested already (`items` inside `orders`) needs nothing.
- A query of the data module has `master` and `link`. Written once, every detail band, table, chart and cross table of that query follows it.
- Data from the application is tied by the `link` of the band or the item. If the query has a `link` too, the band's or item's own goes first.

```text
"queries": [
  {"name": "orders", "connection": "db", "sql": ["select no, buyer from orders"]},
  {"name": "items", "connection": "db", "sql": ["select order_no, item, qty, price from items"],
   "master": "orders", "link": "order_no=no"}]
```

- `link` is `column below=column above`; separate several with commas. A row without a value there is under none.
- In a row above, `SUM(qty * price)` and `COUNT(items)` total that row's own rows, also when a table or a chart prints them rather than a band. A table that is tied only by its `link` and has a `filter` cannot be totalled this way.
- A detail query is not run again for each row: it is read once and divided. If the master has a condition, it is faster to give the detail's SQL the same one.
- A detail band with no `link`, no `filter` and no relation prints every row under each row above. `Validate` warns about it.

- For a new page with each customer or employee, turn on `newPage` of a `groupHeader`. `newPage` of a `data` band goes to a new page once, before its rows begin.
- Where a table or a text grows with its data, the items below it in the band move down by as much. Lay them out for its height before it grows.

## Tables

A `table` item is made of columns and rows. `columns` has the widths, `rows` the rows. A cell is a text alone, or a text with its spans and look.

```json
{"type": "table", "table": "sales", "width": 120, "columns": [60, 30, 30], "rows": [
  {"kind": "header", "bold": true, "fill": "#EEF3F8", "cells": ["Product", {"text": "Quantity and amount", "columnSpan": 2}]},
  {"cells": [{"text": "[product]", "mergeSame": true}, "[qty]", {"text": "[amount]", "format": "#,##0", "horzAlign": "right"}]},
  {"kind": "footer", "cells": [{"text": "Total", "columnSpan": 2}, {"text": "[SUM(amount)]", "format": "#,##0", "horzAlign": "right"}]}
]}
```

| Property | |
|---|---|
| `table` | The data whose rows are repeated. Empty: the rows as written |
| `kind` | `header` is repeated on the next pages, `data` comes for each row of the data, `footer` once at the end |
| `columnSpan`, `rowSpan` | Merged cells. The covered places have no cell of their own |
| `mergeSame` | Joins cells above each other that have equal values, within equal values of the column to the left |
| `mergeBy` | An expression compared as well. `"mergeBy": "buyer_code"` keeps two buyers of one name apart |
| `overflow` | A text too long for a row that does not grow (`"canGrow": false`): `cut` leaves its last lines out, `shrink` makes the letters smaller, down to 60%, and `narrow` makes them narrower, down to 60%, and leaves their height. Excel has no narrow letters: they are smaller there |
| `minRows` | Fills up with empty rows when there is less data |
| `frame`, `frameWidth` | Lines of the table, a row or a cell. A cell that says nothing has all four. With `frameWidth` `0` there are none. `frameStyle` is `solid`, `dash`, `dot` or `double` |
| `borders` | Sides of a cell that differ: `["top:double 0.4 #000", "left,right:none"]` - the sides, a style, a width, a colour. Where two cells that touch differ the thicker line is drawn, and of two as thick the lower or the right cell's |
| `diagonal` | A line across the cell: `down` from the upper left, `up` from the lower left, `both` |
| `horzAlign` | `left`, `center`, `right`, `justify`. `distribute` spreads the letters of each line over the whole width |
| `vertical` | `true` writes the letters under one another. A new line starts a column to the left |
| `digits` | Divides the cell into so many places and prints a character in each, from the right, without commas. With too few places it is printed as usual text, and `Warnings` says so |
| `groups` | Expressions to subtotal by, the widest first. Bring the data into the same order with `sort` |
| `keepTogether` | Pages do not end within one of the first groups. A group longer than a page is split |
| `rowsPerPage` | How many rows of the data go on a page |
| `fillPage` | Empty rows on the last page, so that the total stands at its end. With `rowsPerPage`, up to that many |
| `html` | The cell's text has HTML tags, as in an `html` item. The cell's `tagsInData` takes the tags of values too |

A table of detail data can have its master's fields too: `[buyer]` in a table of items is that of the order the item is under.

A text that is cut is in the result's `Warnings`, with the name of its item. `text` and `html` items have `overflow` as well.

### Items in cells, and columns

A cell's `item` is one `image`, `barcode`, `check` or `stamp`. It moves with its cell when rows grow or go to the next page. A look that every row has is written in the column.

```json
{"type": "table", "table": "items", "columns": [45, {"width": 60}, {"width": 30, "format": "#,##0", "visibleIf": "showPrice"}, 15], "rows": [
  {"height": 12, "cells": [
    {"item": {"type": "barcode", "text": "{{code}}"}},
    "{{name}}",
    {"text": "{{price}}", "horzAlign": "right"},
    {"horzAlign": "center", "item": {"type": "check", "value": "checked"}}
  ]}
]}
```

| Item | Where in the cell |
|---|---|
| `image`, `barcode` | Fills the cell. With `width` and `height` it has that size |
| `check` | Before the cell's text. Without a text, where the cell's alignment puts it |
| `stamp` | Over the end of the cell's text. With an empty `text` (whose seal it is) there is no seal |

- An item's `left` and `top` move it from there.
- A column has `width`, `visibleIf`, `format`, `style`, and a font, colours and lines. What a row or a cell says goes before it.
- A column whose `visibleIf` is false is left out, and the others share the table's width in proportion. The expression is calculated once, where the table begins.
- In Excel and Hangul a check box is the letter ☑ or ☐.

### A column for each value

With `repeatBy` a column comes once for each value in the data, so that a table has fixed columns and one for each month.

```json
{"type": "table", "table": "sales", "rowBy": "name", "sort": "name",
 "columns": [40, {"width": 20, "repeatBy": "MONTH(day)", "format": "#,##0"}, {"width": 25, "format": "#,##0"}], "rows": [
  {"kind": "header", "height": 7, "cells": ["Name", "{{MONTH(day)}}", "Total"]},
  {"height": 7, "cells": ["{{name}}", "{{SUM(amount)}}", "{{SUM(amount)}}"]},
  {"kind": "footer", "height": 7, "cells": ["Total", "{{SUM(amount)}}", "{{SUM(amount)}}"]}
]}
```

- Data with the same `rowBy` are one row of the table, wherever they stand in the data.
- A total in a repeated column is of the data of its value alone, and one in another column of the whole row. A cell without data is empty.
- The columns stand in the order of their values. `repeatSort` is an expression for another order.
- Columns side by side with the same `repeatBy` come together for each value (a quantity and an amount).
- With `mergeSame` a header cell is one with those beside it that say the same: the year over its months.
- Columns that are too many for the width go on under the table. The fixed columns before them come again, and those after them only once, at the end.

### Subtotals and page totals

A group's and a page's rows are told by `kind`. Rows go in this order.

| `kind` | Where it is printed |
|---|---|
| `header` | At the start of the table and of each next page |
| `pageHeader` | From the second page on, under the header: what is carried over |
| `groupHeader` | Where a group begins |
| `data` | For each row of the data |
| `groupFooter` | Where a group ends: a subtotal |
| `pageFooter` | On each page, under the rows that are on it: the page's total |
| `footer` | Once at the end: the total |

```json
{"type": "table", "table": "payroll", "columns": [30, 30, 30], "groups": ["dept"], "fillPage": true, "rows": [
  {"kind": "header", "cells": ["Department", "Name", "Pay"]},
  {"kind": "pageHeader", "cells": [{"text": "Carried over", "columnSpan": 2}, "{{SUM(pay, running)|#,##0}}"]},
  {"cells": [{"text": "{{dept}}", "mergeSame": true}, "{{name}}", "{{pay|#,##0}}"]},
  {"kind": "groupFooter", "cells": [{"text": "{{dept}} total", "columnSpan": 2}, "{{SUM(pay)|#,##0}}"]},
  {"kind": "pageFooter", "cells": [{"text": "Page total", "columnSpan": 2}, "{{SUM(pay)|#,##0}}"]},
  {"kind": "footer", "cells": [{"text": "Total", "columnSpan": 2}, "{{SUM(pay)|#,##0}}"]}
]}
```

- `SUM(pay)` is of the group, of the page or of all, as its row is. `SUM(pay, running)` is from the start up to there; in a `pageHeader`, of the pages before.
- With more than one group, a group's row says which with `group`. `1` is the first of `groups`.
- `pageHeader` and `pageFooter` rows keep the height they were given. Fit long texts with `overflow`.
- A table with `fillPage` takes the page to its end: the band after it is on the next page.
- An Excel file saved as one sheet has no `pageHeader` and `pageFooter` rows.

A table that does not fit is split between its rows. A merged cell that is split shows its text on both parts.

## Charts

A `chart` item draws the rows of the data. Rows of one `category` are put together as `total` says.

```json
{"type": "chart", "kind": "column", "width": 120, "height": 60, "table": "sales", "title": "Sales by month",
  "category": "month", "values": ["amount|Sales", "cost|Cost"], "format": "#,##0"}
```

| Property | |
|---|---|
| `kind` | `column`, `bar` (horizontal), `line`, `area`, `pie`, `donut` |
| `category` | An expression: the places on the axis, the slices of a pie |
| `values` | A line for each series: `expression` or `expression\|name`. A pie draws the first |
| `seriesBy` | An expression: a series for each of its values. Only the first line of `values` is used |
| `total` | `sum`, `avg`, `min`, `max`, `count` |
| `link`, `filter`, `sort` | As on a `data` band. With `link`, only the rows that belong to the row of the chart's band are drawn |
| `stacked` | Puts columns, bars and areas on top of one another |
| `showValues`, `showLegend` | The values on columns and bars; the legend |
| `colors` | Colors in the order of the series, for a pie of the slices |

A chart draws all of its data, so it usually goes on the `title` or `summary` band; on a `data` band it comes once for each row. Print, PDF and Excel get it as a 300 dpi picture; a very large chart gets a lower resolution.

## HTML text

An `html` item is a text item whose text may have the basic tags of HTML. It grows, takes styles and conditions as any text does.

```text
{"type": "html", "width": 90, "height": 20, "canGrow": true,
 "text": "Dear <b>[name]</b>, <font color=\"#C00000\">[amount|#,##0]</font> is due.<ul><li>by [due]</li></ul>"}
```

| Tag | |
|---|---|
| `b` `strong` `i` `em` `u` `ins` `s` `strike` `del` | Bold, italic, underlined, struck out |
| `sub` `sup` `small` `big` `mark` `code` | Lowered, raised, smaller, larger, highlighted, fixed width |
| `font` | `color`, `size` (1 to 7, or `14pt`), `face` |
| `span`, and `style` on any tag | `color`, `background-color`, `font-size`, `font-family`, `font-weight`, `font-style`, `text-decoration`, `text-align` |
| `br` `p` `div` `center` `h1` to `h6` `hr` | Lines and paragraphs, placed by `align` |
| `ul` `ol` `li` | Lists |
| `a href` | A link, in a PDF too |

- A line break in the text is one in print.
- `<` in a value of the data is printed as it is. `tagsInData` set to `true` takes the tags of values too.
- A tag that is not known is left out, its content stays, and the check of the template tells of it. For tables and pictures there are the `table` and `image` items.
- Text turned by an angle that is not a quarter has no background colours, `hr` or links.

## Seals

A `stamp` item presses a seal on a name. The text under the ink shows, the ink is not quite even, and the seal is turned a little. It looks the same on the screen, on paper, in a PDF and in Excel.

```text
{"type": "text", "name": "signer", "left": 0, "width": 60, "height": 8, "text": "대표 [ceo] (인)"},
{"type": "stamp", "over": "signer", "left": 24, "top": -4, "width": 15, "height": 15, "text": "[ceo]"}
```

| Property | |
|---|---|
| `kind` | `round` and `oval` (a person's), `square` (an office's), `company` (the name around, a title in the middle) |
| `text` | What is cut into it; empty, there is no seal. Hangul one or two letters short gets 인 or 의인 at its end (not `oval`) |
| `title` | The middle of a company's seal; 대표이사의인 to begin with |
| `over` | The name of a text item of the same band. The seal keeps its distance from the end of that text, and is left out when it is empty |
| `value`, `data` | A scanned seal: an expression that gives the picture, or the picture as base64. The paper is taken out |
| `color` | The ink. Empty: red, or a scan's own |
| `tilt` | Degrees, a little different for each name; 0 is straight |
| `wear` | How uneven the ink is, 0 to 100 |

## Signed codes

Values such as a number, a name or an amount go into a QR code or a PDF417 with the issuer's signature, and whoever has the public key can tell that they are as issued. Turn on `signed` of the text items and table cells to be signed, and choose the code with the report's `signatureCode`. The code takes its place at the foot of the page by itself and is there on paper only.

```json
{"report": 1, "signatureCode": "qrCode", "signaturePlace": "bottomLeft",
 "bands": [{"type": "data", "table": "doc", "height": 40, "items": [
   {"type": "text", "width": 80, "height": 8, "text": "No. [no]", "signAs": "No."},
   {"type": "text", "top": 10, "width": 80, "height": 8, "text": "[amount|#,##0]", "signAs": "Amount"}]}]}
```

| Property of the report | Meaning |
|---|---|
| `signatureCode` | `none`, `qrCode`, or `pdf417`: a strip at the very foot of the page, as wide as the margins leave |
| `signaturePlace` | Of the QR code: `bottomLeft`, `bottomCenter`, `bottomRight`, `topLeft`, `topCenter`, `topRight`, `custom` |
| `signatureLeft`, `signatureTop` | With `custom`: from the paper's corner, in mm. No room is kept free for it then |
| `signatureSize` | The side of a QR code, the height of a PDF417, in mm. 0: 30 and 14 |
| `signatureAddress` | The address of the web page that checks. May be empty |
| `signatureOn` | Where the code is seen: `["print"]` unless set. For documents issued as PDF write `["print", "export"]` |

A preview or a PDF without the code leaves its room free, so the pages end where the printed ones do.

`signAs` is the name of a value. Without one it is the text of the cell to its left in a table (`Name`), elsewhere the name of the field in the text. An item with `signAs` is in the code even when `signed` is off.

The code holds the text just as that page printed it. When certificates of many people are printed at once, each page signs its own. Different texts under one name on a page get numbers, such as `Amount 2`; a page with nothing to sign has no code. The body is shorter by the room of the code.

The key that signs is not in the template: the program gives it. Make the key files with `TReportSigningKey.Create` and `ToPem(Password)`.

```pascal
uses Reporting.Signature;

FKey := TReportSigningKey.CreateFromFile('C:\keys\company.key.pem', Password);
Report1.SigningKey := FKey;
Report1.Print;
```

The report does not free the key; the program does. Without a key, or when the values do not fit in the code, an exception is raised and no report is made, so that a document never goes out unsigned. A code whose modules are smaller than 0.25 mm is noted in `Pages.Warnings`: make `signatureSize` larger or sign fewer values. Leave more than four modules of empty paper around the code.

PDF417 is a code for scanners. The camera of a telephone mostly reads QR codes only, so use one where telephones are to check. A PDF417 placed as a barcode item becomes a strip too when the item is drawn wide.

The receiver checks the text of the code with the public key.

```pascal
var Found := TReportSignature.Check(CodeText, [TReportPublicKey.FromFile('company.pub.pem')]);
if Found.State = ssGenuine then
  for var Field in Found.Fields do
    Memo1.Lines.Add(Field.Name + ': ' + Field.Value);
```

`State` is `ssGenuine`, `ssAltered` (the values were changed), `ssUnknownKey` (no public key for it) or `ssUnreadable` (not a signed code). `Fields` has values only when the signature is valid. Show them, and let a person compare them with the paper. A copy of the whole document, or a change in what was not signed, is not found out. Give the document number, the name and the date of issue a `signAs`, so that a code moved to another document shows when they are compared.

The code holds a standard JWS (RFC 7515, ES256) and the keys are PEM files like OpenSSL's, so other languages and web pages can check it too. With an address in the report's `signatureAddress` the code becomes `address#signed values`, and a telephone opens that address.

The unit `Reporting.SignaturePage` makes the page that checks: one HTML file with the public keys in it. The browser checks the signature itself, so no server program is needed, and the values stay behind the `#`, which is not sent to a server.

```pascal
SaveReportSignaturePage('check.html', 'Hanbit certificates', [PublicKey, OldPublicKey]);
```

Put the file at an https address; at an http one browsers block the check. The code on a forged paper may lead to a forged page, so say on your web site which address checks your documents. After an update of lumi, make the page again and upload it.

## Number barcode

Prints the document's number as a barcode at the top of each page. No item is placed: the report's properties are enough.

```json
{"report": 1, "serialCode": "code128", "serialNumber": "[no]", "bands": []}
```

| Property of the report | Meaning |
|---|---|
| `serialCode` | `none`, `code128`, `code39`, `qrCode`, `dataMatrix` |
| `serialNumber` | The number. It may have expressions, such as `No-[no]` |
| `serialPlace` | `left`, `center`, `right` (the default) |
| `serialSize` | The height of the bars or the side of a square code, in mm. 0: 8 and 15 |
| `serialText` | The number in letters under the code. On unless set |

The body begins under the code, so nothing is over it. The number is read from the row the page begins with. `code39` and `code128` hold no Korean letters: a number a code can not hold is printed in letters only and noted in `Pages.Warnings`.

## Darkness

The printer dialog's **Darkness** goes from 50% (lighter) to 150% (darker). `InkLevel` is where it begins, and the preview shows it too.

```pascal
Report1.InkLevel := 130;
Report1.Print;
```

It applies to text, lines and pictures; white stays white. Text that is black already gets no darker: grey text, pale colours, photographs and seals do. Lighter turns black text grey and uses less toner. Bar codes and QR codes get lighter too, so try whether they still read. Files (PDF, Excel) are not changed. What is no report, such as a grid, takes `TPrintOptions.InkLevel`.

## Toner spread in bar codes

The toner of a laser printer spreads a little and fills the light squares of a code. On paper the edges of a bar code are put on the printer's dots, and its dark parts are printed narrower by `BarcodeTrim` at the right and below. It is in thousandths of a millimetre and begins at 40 (one dot at 600 dpi). It is rounded to whole dots and never takes more than a third of a module. The resolution is what the printer driver says: with a 300 dpi driver a dot is 85, so 40 rounds to none and nothing is taken. For small codes use a driver that prints at 600 dpi.

```pascal
Report1.BarcodeTrim := 80;
Report1.Print;
```

Raise it for a printer whose small codes come out filled in; set it to 0 for one with thin lines. Of one-dimensional codes only the width of the bars changes. The preview and files (PDF, Excel) have the code as it is. The report viewer has the same property.

## Where an item is shown

`showOn` of an item names where it is drawn: `preview`, `print` and `export` (PDF, Excel, picture files). Without it, everywhere. Its room stays where it is not drawn, so the pages are the same everywhere.

```text
{"type": "image", "data": "...", "showOn": ["preview", "export"]}
```

With the picture of a preprinted form set like this, only the values go on the paper. A picture that is not for `export` is not in the PDF at all.

PNG, JPEG, GIF and BMP pictures are used as they are. Others that Windows can read, such as WebP, TIFF and icons, become PNG. One that cannot be read is left out, and the result's `Warnings` names the item and the kind of the picture.

An SVG is drawn for the size it is printed at, 600 dots an inch, so a large one is not coarse. It needs a program that uses `Vcl.Report`. `Warnings` names the elements that can not be drawn, such as `filter` and `textPath`. See [SVG](svg.md) for what is drawn.

## Shared forms

A `form` item draws one band of another template in its place. A company heading or an approval box is kept in one file and many reports use it.

```text
{"type": "form", "left": 120, "top": 0, "width": 60, "source": "common.lumireport", "band": "approval",
  "values": ["drafter=[writer]"]}
```

| Property | |
|---|---|
| `source` | The template file that holds the form. It is looked for in this template's folder |
| `band` | The `name` of the band to draw. Empty means the first band |
| `values` | Values handed to the form, one `name=expression` a line |

Expressions inside the form read this report's fields and parameters. A name given in `values` comes first. Styles are looked for in the form's template first, and image files in the form template's folder. The item takes the height of the form's band. The events of the form's items call functions of the form template's own `script`. A function an expression calls is looked for in the form's `script` first, then in this report's.

A `TReport` that keeps its template in the form looks for forms in the program's folder. Where forms are not files, `OnLoadForm` gives the template's text.

```pascal
procedure TMainForm.Report1LoadForm(ASender: TObject; const ASource: string; var AText: string;
  var AHandled: Boolean);
begin
  AText := Forms.TemplateOf(ASource);
  AHandled := True;
end;
```

## Several reports as one

`TReportBundle` joins several reports into one document to preview, print and save. A cover may come first.

```pascal
ReportBundle1.Title := 'Papers of December 2026';
ReportBundle1.Cover := CoverReport;
ReportBundle1.Reports.Add(QuoteReport);
ReportBundle1.Reports.Add(LedgerReport, 'Statement');
ReportBundle1.Reports.Add('C:\work\terms.lumireport');
ReportBundle1.Print;
ReportBundle1.ExportPdf('C:\work\december.pdf');
```

| Property | |
|---|---|
| `Reports` | The reports to join, each a `Report` or a `FileName`. `Title` is what the cover's list and the outline say; empty, the template's title. With `Enabled` off a report is left out |
| `Cover`, `CoverFile` | The report or the template's file for the cover. Empty: no cover |
| `Numbering` | `bnEach`: every report begins with page 1. `bnThrough`: `Page` and `TotalPages` go through all of them |
| `NewSheet` | For both sides of the paper: every report begins on a new sheet, after an empty page where the one before has an odd number of pages |

A cover is a template like any other. The bundle fills its table `contents` with the reports, so one data band makes the table of contents. The columns are `number`, `title`, `page` (where the report begins) and `pages` (how many it has). The cover is not counted.

In any of the templates `[BundleTitle]` is the bundle's title, and `[BundlePage]` and `[BundlePages]` are the page and the number of pages in the whole. In a report that stands alone they are the report's own.

- The reports may have papers of different sizes and directions. On a printer a page of the other direction is turned.
- `Preview` and `Print` ask what the templates ask, one after another. A parameter several have by the same name is asked once. In code, `Parameters` gives a value to every report.
- The bookmarks of a PDF have a line for each report, with the report's own outline under it. An Excel workbook has a sheet and a Hangul document a section for each.
- `OnLoadReport` gives data to a report that is read from a file.
- For a viewer on a form call `ReportViewer1.LoadPages(ReportBundle1.Prepare)`.
- `LoadFromFile` and `SaveToFile` keep the bundle in a `.lumibundle` file.

A program without a screen uses `TReportBundleMaker` in `Reporting.Bundle`.

## Asking the reader

A parameter with `prompt` is asked in a dialog before the report is shown or printed. If the reader cancels, nothing is printed.

```text
"parameters": [
  {"name": "from", "caption": "From", "kind": "date", "prompt": true, "required": true},
  {"name": "dept", "caption": "Department", "kind": "choice", "prompt": true,
   "table": "depts", "valueField": "code", "captionField": "title"},
  {"name": "withTotal", "caption": "With totals", "kind": "check", "prompt": true, "value": "true"}
]
```

| Property | |
|---|---|
| `kind` | `text`, `number`, `date`, `check`, `choice` (one of a list) |
| `prompt` | Asked in the dialog |
| `required` | The dialog does not close while it is empty |
| `value` | The value it starts with |
| `choices` | The values to choose from, one `value` or `value\|text shown` a line |
| `table`, `valueField`, `captionField` | The values are read from a table of the data. Each value appears once |

The answers go into `TReport.Parameters`, so expressions read them as `[from]`, and so does a band's `filter`. When the dialog is shown again it holds the last answers. `Preview`, `Print` and a viewer's `LoadReport` ask; `Prepare`, `ExportPdf` and `ExportExcel` do not. To ask from code, call `AskParameters`.

```pascal
if Report1.AskParameters then
  Report1.ExportPdf('ledger.pdf');
```

For a dialog of your own, take the values in `OnAskParameters`, put them into `Parameters` and set `AHandled`. Clear `AAccepted` when the reader closed it.

### Designing the dialog

To lay the dialog out yourself, write controls into the template's `dialog`. When the dialog has a control, it is shown in place of the one made from `prompt`, and each control's `parameter` names the parameter that takes the answer. The kind of value, the first value and the list to choose from are the parameter's.

```text
<dialog caption="Period" width="360" height="170">
  <controls>
    <control name="period" kind="group" left="12" top="8" width="336" height="112" caption="Period and amount" />
    <control name="fromLabel" left="28" top="36" width="80" caption="From" />
    <control name="fromEdit" kind="date" left="112" top="36" width="140" parameter="from" />
    <control name="withTotal" kind="check" left="12" top="130" width="188" caption="Print the total" parameter="withTotal" />
  </controls>
</dialog>
```

Several dialogs are `<dialog name="..">` elements inside `<dialogs>`. They are shown one after another in that order; closing any of them gives the report up. A parameter is asked by one dialog only.

Script functions can be tied to a dialog and its controls.

| Property | Of | Called |
|---|---|---|
| `onShow` | `dialog` | before the dialog is shown |
| `onAccept` | `dialog` | after OK, when the answers were read |
| `onChange` | an input | when its answer changed |
| `onClick` | `button` | when the button is pressed |

The function takes one object: the parameters the dialog asks are its properties, and `sender` is the name of the control (or the dialog). A value written into a property is shown in its control. When `onAccept` or `onClick` returns `false` or a text, the dialog stays open, and the text is shown as a message.

```text
function periodAccept(dialog) {
  if (dialog.from > dialog.to) return "Check the period";
}
```

| `kind` | |
|---|---|
| `label` | A text |
| `edit` | An edit box; when the parameter is a number, OK checks that it is one |
| `date` | A date |
| `check` | A check box |
| `choice` | A list to choose from, taken from the parameter's `choices` or `table` |
| `radio` | Radio buttons in a frame: the list of `choice`, all shown; `caption` is the frame's title |
| `list` | A list box: the list of `choice`, open |
| `group` | A frame around other controls |
| `button` | A button that ends the dialog: with `role` `ok` the answers are read and the report goes on, with `cancel` it is given up. Without a `caption` it says OK or Cancel |

Places and sizes are pixels at 96 DPI and grow with the screen's scale. Without any `button`, OK and Cancel are added under the dialog; with one, nothing is added, and `height` includes the room of the buttons.

## The data module

A template can fetch its own data. Connections and queries written in the template are run when the report is prepared, and each query's rows become a table with the query's name, for a band's `table`.

```text
<connections>
  <connection name="main" driver="postgresql" server="db.example.com" database="shop"
    userName="report" password="${dbPassword}" />
  <connection name="api" kind="rest" baseUrl="https://api.example.com" auth="bearer" token="${apiToken}" />
</connections>
<queries>
  <query name="sales" connection="main">
    <sql><![CDATA[select product, amount from sales
where day >= :from
order by amount desc]]></sql>
  </query>
  <query name="orders" connection="api" path="/orders?from=${from}" rowsPath="data.items" />
</queries>
```

The program adds `Reporting.Sources` to its uses (package `reportdata`). Without it, preparing a template that has queries is an error. A query's rows take the place of a table of the same name given through `DataSets`.

| Of a connection | |
|---|---|
| `kind` | `database` (default), `rest` |
| `driver` | `sqlite` (default), `postgresql`, `mysql`, `oracle`, `sqlserver`, `odbc`, `firebird` |
| `server`, `port`, `database`, `userName`, `password` | Where the database is. For SQLite `database` is the file; a relative path is looked for in the template's folder |
| `options` | `name=value` for the driver, one a line. For MySQL and MariaDB, `sslmode` sets the encryption (the table below). For SQL Server the driver used is the ODBC Driver 18 when it is installed, else 17, else the old one that comes with Windows; with only the old one, `date` and `datetime2` columns arrive as text. Oracle's `INTEGER` has 38 digits and arrives as a floating number: give the digits (`NUMBER(10)`) for a whole number |
| `onServer` | On: the connection of this name on the report server; no address and no password is saved |
| `baseUrl` | The REST service's address; a query's `path` follows it |
| `auth` | `none`, `bearer` (`token`), `apiKey` (`apiKeyHeader` and `token`), `basic` (`userName` and `password`) |
| `headers` | Headers to send, `Name: value`, one a line |
| `timeout` | Seconds to wait; 30 by default |

A MySQL or MariaDB connection's encryption (TLS) is set by `sslmode` in `options`. An address (`mysql://…?sslmode=require`) and `TDatabase.Params` take it the same way.

| `sslmode` | Encryption | The server's certificate | A server without TLS |
|---|---|---|---|
| `disable` | None | | Connects unencrypted |
| `prefer` | When the server has it | Not checked | Connects unencrypted |
| `require` | Always | Not checked | Fails |
| `verify-full` | Always | The certificate and the host name are checked | Fails |
| not given | Always | The certificate and the host name are checked | Fails |

- Not given is the same as `verify-full`. With either, and with `require`, a server that does not do TLS is hung up on before the account name and the password answer are sent, and the error is "TLS is required but the server does not offer it". The connection never falls back to an unencrypted one.
- Over a network you do not trust, use `verify-full`; for a server with a self-signed certificate add `sslca=a PEM file` with its CA. `require` keeps out someone who listens, not someone who answers in the server's place.
- **For a server with TLS off**, turn TLS on at the server or put `sslmode=disable`. Up to 0.4.0 a connection without `sslmode` reached such a server unencrypted.
- When a connection with `prefer` reaches a server with TLS off unencrypted, the log gets a warning, once for a server (host and port).
- Whether a connection is in fact encrypted: `Encrypted` and `CipherName` of `TMySQLDatabase`.
- For a server at `localhost` or `127.0.0.1` the certificate is not checked unless `sslca` is given.
- There is no `verify-ca` (the CA checked, the host name not): it is an error.
- The older spellings still work: `sslverify=0` is `require`, `ssl=1` and `sslca=a PEM file` are `verify-full`. Together with a `sslmode` that says otherwise they are an error.

A SQL Server connection's encryption is set by `encrypt` and `trustservercertificate`.

- With neither, it is the same as `encrypt=yes`: the connection is encrypted and the server's certificate checked.
- For a server with a self-signed certificate put `trustservercertificate=yes`. A SQL Server that was installed without giving it a certificate usually has one. This keeps out someone who listens, not someone who answers in the server's place.
- To connect without encryption put `encrypt=no`. Up to 0.4.0 this is how a connection without `encrypt` was made.
- The old driver that comes with Windows (`SQL Server`) does not know `trustservercertificate`. For a server with a self-signed certificate, install Microsoft ODBC Driver 18.
- With a `dsn`, or another database's ODBC driver, only the options you wrote are passed on. The encryption is what that DSN and driver are set to.

| Of a query | |
|---|---|
| `connection` | The connection's name |
| `left`, `top` | Where it stands in the designer's data module. A connection has them too; a report does not use them |
| `sql` | The statement. `:name` is bound to the parameter of that name |
| `method`, `path`, `body` | The REST call. With no `method`, GET without a `body` and POST with one; the `body` is sent as JSON |
| `rowsPath` | Where the array of rows is in the JSON answered (`data.items`). Empty: the answer itself when it is an array, the first array of an object, and an object without one is a single row |
| `maxRows` | The most rows to read; 0 reads all |

In a REST `path`, `body` and headers, and in every text of a connection, `${name}` is replaced by the parameter's value; a value that goes into an address is URL-encoded. Keep passwords and tokens out of the file: leave them as parameters (`${dbPassword}`) that the program sets in `Parameters`, since a template is a text anyone can open.

A report that asks its reader runs the queries after the answers, so the period chosen is what `:from` gets. When a choice parameter's `table` is a query's name, that query alone is run before the dialog is shown.

## Saving to Excel

Cells get values, not texts: numbers and dates are kept with their format, so Excel can calculate with them. All pages go on one sheet, with the headers that every page repeats written once. Pass `xsPages` for a sheet for each page.

```pascal
Report1.ExportExcel('C:\work\ledger.xlsx', xsPages);
```

A row with several lines of text may come out a little higher than in the report, so that nothing is cut off when Excel prints it. Bold, colours and subscripts of an HTML text are kept; the colour behind its letters is left out, since an Excel cell cannot have it.

Ellipses, slanted lines, the background and the watermark are left out. A text that lies wholly over another one is left out too, and named in `Pages.Warnings`.

## Saving as a Hangul document

The report is saved as an HWPX file that can be opened and changed in Hangul. The computer that saves it does not need Hangul.

```pascal
Report1.ExportHwpx('C:\work\ledger.hwpx');
```

Texts with a frame or a fill become tables and a text alone on its line becomes a paragraph, so what follows moves down when you add to them. A new page of the report begins a new page there. Pictures, seals, charts, barcodes and lines are placed at the same position on the paper. A text that overlaps another is kept as a floating table at its place.

Texts turned by 90 or 270 degrees become vertical text; at other angles they are not turned. Links and watermarks are left out. A new section begins where the size or the direction of the paper changes.

## PDF passwords

Ask for a password to open the file, or do not allow printing, copying or changing. The file is encrypted with AES-256.

```pascal
var Protection := TReportPdfProtection.WithPassword('1234');
Protection.AllowCopy := False;
Report1.ExportPdf('C:\work\ledger.pdf', Protection);
```

The limits on printing and copying are kept by the PDF reader. To keep the contents from being read, set a password to open the file. When you export a PDF from the toolbar or the preview, a dialog asks for the password, what is allowed, PDF/A and attachments after you choose the file name.

## PDF/A and attachments

PDF/A is the format for documents that are kept for a long time. Fonts and colour information are all in the file, so it looks the same on another computer years later.

```pascal
var Options := TReportPdfOptions.Default;
Options.Archive := True;
Options.Attachments := [TReportPdfAttachment.FromFile('C:\work\invoice.xml')];
Report1.ExportPdf('C:\work\invoice.pdf', Options);
```

The file is PDF/A-2b without attachments and PDF/A-3b with them. PDF/A allows no password or restrictions: together with `Options.Protection` it raises `EReportPdf`.

A PDF that is not PDF/A can have attachments too. Use `TReportPdfAttachment.FromBytes('data.csv', Bytes)` for contents in memory, `Description` for a description and `Relation` for what the file is to the document. In a PDF with a password the attachments are encrypted as well.

## Saving a grid or a control as PDF

`SavePrintableToPdf` saves anything that prints (a control such as a grid, a report) as a PDF file without a dialog. No printer is involved, so a computer without one writes the same file.

```pascal
var Options := TPrintOptions.Default;
Options.Title := 'Transactions';
Options.MarginMM := 10;
if not SavePrintableToPdf(Grid1, 'C:\work\ledger.pdf', Options, True) then   // True: landscape
  ShowMessage('Could not save');
```

The paper is A4. For another size give the width and height in mm in the arguments that follow. `Options.FromPage` and `Options.ToPage` choose the pages.

The pages go in as they are drawn on the screen. Text goes in as text, so it can be found and copied in the PDF, and lines and fills stay sharp at any zoom. A font goes in cut down to the letters used, and a picture goes into the file once however often it is drawn. Line breaks and page breaks are the preview's.

What a PDF cannot express goes in as a picture of that part alone: a fill with a picture brush, a colour glyph such as an emoji, and the text of a variable or OpenType (CFF) font (it goes in as shapes, and is not found or copied). The last argument (150 dpi by default) is the resolution of such pictures. After saving, `TPrintPdf.LastResult` (`Vcl.PrintPdf`) lists what was replaced in `Notes`, with the page number; the log has it under the `PRINT` tag.

```pascal
if not TPrintPdf.LastResult.IsVector then
  ShowMessage(string.Join(#13#10, TPrintPdf.LastResult.Notes));
```

To put every page in as one picture (so that the text cannot be selected), set `Options.ExportOptions := [peoRasterPages]`; the last argument is then the resolution of the page pictures. Saving as PDF from the preview window writes text and lines the same way.

For a password or an author use `TPrintPdf.SaveToFile`.

```pascal
var Settings := TPrintPdfSettings.Default;
Settings.Protection := TReportPdfProtection.WithPassword('1234');
Settings.Author := 'Hanbit Trading';
if TPrintPdf.SaveToFile(Grid1, 'C:\work\ledger.pdf', Options, Settings).Pages = 0 then
  ShowMessage('Could not save');
```

With a time set in `Settings.Created` the same content gives the same file whenever it is saved (a file with a password differs each time).

For other formats such as PNG use `TPrintExport.SaveToFile` (`Vcl.PrintExport`); the file's extension chooses the format.

## Expressions

Write `{{field}}` or `{{expression|format}}` in a text, an HTML text or a table's cell. A name may have spaces: `{{order number}}`. Square brackets do the same: `[expression]`, `[expression|format]`; there a name with spaces is `[{order number}]`. The letter `[` is written `[[`.

```text
[product]
[amount * qty|#,##0]
[SUM(amount)|#,##0]
[IF(amount < 0, 'Refund', '')]
[Page] / [TotalPages]
```

| Functions | |
|---|---|
| Conditions | `IF` `IIF` `ISNULL` `NVL` `COALESCE` `NULLIF` `CHOOSE` `SWITCH` `DECODE` `BETWEEN` `INLIST` `ISEMPTY` `ISNUMBER` `ISDATE` `ALLOF` `ANYOF` |
| Numbers | `ABS` `ROUND` `ROUNDUP` `ROUNDDOWN` `TRUNC` `INT` `CEILING` `FLOOR` `SIGN` `MOD` `DIV` `SAFEDIV` `PERCENT` `POWER` `SQRT` `EXP` `LN` `LOG` `LOG10` `PI` `SIN` `COS` `TAN` `ASIN` `ACOS` `ATAN` `DEGREES` `RADIANS` `MAXIMUM` `MINIMUM` |
| Texts | `UPPER` `LOWER` `PROPER` `TRIM` `LTRIM` `RTRIM` `LENGTH` `SUBSTR` `LEFT` `RIGHT` `MID` `INSTR` `CONTAINS` `STARTSWITH` `ENDSWITH` `OCCURS` `WORD` `REPLACE` `INSERT` `REMOVE` `MASK` `LPAD` `RPAD` `REPEAT` `SPACE` `CONCAT` `JOIN` `REVERSE` `ASC` `CHR` `NEWLINE` |
| Dates | `DATE` `TIME` `YEAR` `MONTH` `DAY` `HOUR` `MINUTE` `SECOND` `QUARTER` `WEEK` `DAYOFWEEK` `DAYOFYEAR` `DAYSINMONTH` `ISLEAPYEAR` `MONTHNAME` `DAYNAME` `KOREANDAY` `ADDDAYS` `ADDWEEKS` `ADDMONTHS` `ADDYEARS` `ADDHOURS` `ADDMINUTES` `ADDSECONDS` `DATEDIFF` `DAYSBETWEEN` `MONTHSBETWEEN` `YEARSBETWEEN` `AGE` `FIRSTDAY` `LASTDAY` `EOMONTH` `FIRSTDAYOFYEAR` `LASTDAYOFYEAR` `DATEONLY` `TIMEONLY` |
| Formats | `FORMAT` `FORMATNUMBER` `FORMATCURRENCY` `FORMATPERCENT` `FORMATDATE` |
| Conversions | `TONUMBER` `TOINT` `TOTEXT` `TOBOOL` `TODATE` `TOROMAN` `TOLETTERS` `TOWORDS` `HEX` `KOREAN` `HANJA` `KOREANWON` `KOREANMONEY` `HANJAMONEY` `KOREANUNIT` `WON` `WONSIGN` `MONEYWORDS` |
| Totals | `SUM` `AVG` `MIN` `MAX` `COUNT` |
```text
[SWITCH(amount >= 1000, 'good', amount >= 0, 'fair', 'refund')]
[SAFEDIV(amount, qty, 0)|#,##0.0]
[MASK(resident_no, 9)]
[JOIN(' ', city, district, street)]
[AGE(birthday)]
[TOWORDS(total)]
```

- A null argument gives null, except in the functions that are there for nulls: `NVL`, `COALESCE`, `ISEMPTY`, `SAFEDIV`.
- `MOD`, `DIV` and `PERCENT` give null instead of an error when dividing by zero; `SAFEDIV` gives its third argument.
- The second argument of `CEILING`, `FLOOR`, `ROUNDUP` and `ROUNDDOWN` is the number of decimals; `-2` rounds to hundreds.
- The unit of `DATEDIFF(from, to, unit)` is `y` `m` `w` `d` `h` `n` `s`, days without one. Months and years go by the calendar: the 24th to the next 24th is a month.
- `DAYOFWEEK` counts Sunday as 1. `WEEK` is the ISO 8601 week. `MONTHNAME` and `DAYNAME` are in the language of Windows.
- `MASK(text, first, count, letter)` hides the letters from that place on, to the end without a count.
- Amounts: `KOREANMONEY(12000)` is `일금일만이천원정`, `HANJAMONEY` `金壹萬貳阡원整`, `KOREANUNIT(123456789)` `1억2345만6789`, `WON(12000)` `12,000원`, `WONSIGN(1230000)` `₩1,230,000.-`, and `MONEYWORDS(12.5)` `twelve dollars and fifty cents`. The words around the amount and the units of money are arguments. The Korean amounts are written without gaps, so that no figure can be written in.
- `TOWORDS` writes a number in English, `KOREAN` in Korean, `HANJA` in the formal numerals 壹貳參.
- `MAXIMUM` and `MINIMUM` choose among their arguments; `MAX` and `MIN` are totals over rows.
- Code reads the list of functions, and how each is called (`ROUND(number, digits)`), from `ReportFunctions`.

### Function libraries

What the functions do, and functions of your own, are written in an XML file and read with `LoadReportFunctionLibraryFile` (`Reporting.FunctionLibrary`); `LoadReportFunctionLibraries` reads every `*.xml` of a folder.

```text
<functions xmlns="https://lumistudio.dev/schema/report-functions/1" version="1">
  <function name="ROUND">
    <description lang="ko">소수 자릿수에서 반올림</description>
    <description lang="en">Rounds at a number of decimals</description>
  </function>
  <function name="VAT" kind="number" parameters="amount, rate" expression="ROUND(amount * NVL(rate, 0.1), 0)">
    <description lang="en">Value added tax</description>
  </function>
</functions>
```

- An entry without `expression` describes a function that is already there. The line comes out as `Description` in `ReportFunctions`; when there is none in the application's language, the English one is used.
- With a `<script>` element in place of `expression` it is a function written in JavaScript. Write what stands between its braces, as in `<script>return amount &lt; 0 ? "refund" : "sale";</script>`, and give the result back with `return`. It runs in the report's script, so `row` and `params` are there too. If the template's script has a function of that name, that one is called.
- With `expression` it is a new function: the names in `parameters` are used inside the expression, and it is called as `[VAT(amount)]`. An argument left out is null.
- `kind` is one of `logic`, `number`, `text`, `date`, `format`, `convert`, `other`; it decides where the function is listed.
- Registering a name again replaces the earlier one. An expression that cannot be read is an error that names the function.
- Code changes a file through `TReportFunctionLibrary`: `LoadFromFile`, change `Functions`, `SaveToFile`; `Register` and `Unregister` put its functions in and take them away. One function says what is wrong with it in `Problem`, and `EvaluateText('200, 150')` runs it before it is registered.

The band a total stands on decides its range: the group in a group footer, the page in a page footer. A second argument changes it: `page`, `running`, `group` or `all`. Totals work in headers too.

## Scripts

What an expression cannot work out goes into the template's `script` as a JavaScript function, and an expression calls it.

```text
"script": [
  "function grade(amount) {",
  "  return amount >= 1000 ? 'good' : amount >= 0 ? 'fair' : 'refund';",
  "}"
]
```

```text
[name] [grade(amount)]
```

- `value("expression")` reads a value of the report: `value("amount")`, `value("SUM(amount)")`, `value("Page")` - anything an expression may say.
- `row.amount` is a field of the row being printed, `params.closing` a parameter. A name with a space is `row["unit price"]`. Both are read-only, and a name that does not exist is an error.
- Calculate money with an expression: `value("price * qty")`. A script's number is exact to 15 digits; when a script reads a longer one, the preview warns.
- Group digits with `FORMAT(n, "#,##0")`. `toLocaleString()` adds no commas.
- `rows("sales")` is every row of a table, as an array of objects: `rows("sales").filter(r => r.amount < 0).length`. It is read-only, and a table or a field that does not exist is an error. The whole table is copied to the script, so for a total alone `value("SUM(amount)")` is faster.
- `log(value, ...)` writes a line for debugging. An application gets it from `TReport.OnScriptLog`.
- Text for an HTML item goes through `escapeHtml(text)`.
- Scripts run in strict mode: setting a variable that was not declared is an error.
- A function `onBand(name, kind)` is called before a band is printed; returning `false` leaves that band out. `kind` is the name a template uses: `title`, `data`, `groupHeader`.
- The functions of expressions are a script's too, by their upper-case names: `KOREANMONEY(ABS(n))`, `ROUND(n / 7, 1)`. Totals are read with `value("SUM(amount)")`. A function of the same name written in the script is the one the script calls.
- A date is a `Date` on the script's side.
- A script has no files, no network and no timers. A function that takes more than five seconds is stopped and is an error (`ReportScriptTimeLimit`). A server that prints templates others made sets `ReportScriptTotalLimit`, the milliseconds all the scripts of one report may take together; 0 is no limit.
- For breakpoints and stepping in a program of your own, make a `TReportScriptDebugger` (`Reporting.ScriptDebug`) from the script's text, set `Breakpoints` and `OnPause`, and keep it in `ReportScriptDebugger` while the report is made.
- Set `TReport.RunScripts` to `False` to refuse templates that have a script. `TReport.Cancel` stops a report that is being made: it ends at the next band with `EReportCancelled`.

### Events

An item's and a band's `onBeforePrint`, a band's `onAfterPrint`, and the report's `onStart` and `onStartPage`, name a function of the script. The engine calls it each time.

```text
"script": [
  "function amountBeforePrint(item) {",
  "  if (item.value < 0) { item.color = '#C00000'; item.bold = true; }",
  "}"
],
"bands": [{"type": "data", "table": "sales", "items": [
  {"type": "text", "name": "amount", "text": "[amount]", "onBeforePrint": "amountBeforePrint"}
]}]
```

- An item's function gets `item`: `name`, `type` and `visible`, and for a text item also `text`, `value`, `format`, `color`, `fill`, `bold`, `italic`, `underline`, `strikeout`, `fontSize`, `fontName` and `horzAlign` (`left` `center` `right` `justify` `distribute`). What the function sets is what is printed.
- `name`, `type`, `kind`, `page`, `repeated` and `sender` are read-only. Setting one is an error, and so is setting a property that does not exist, such as `item.colour`, or a value that does not fit, such as `red` for `color` or `1` for `bold`.
- A new `value` alone is printed with the item's format and goes to an Excel file as the value. A new `text` alone goes to Excel as that text. With both, the paper has `text` and Excel has `value`.
- Other items have properties of their own: a barcode `text`, a check box `checked`, a line `color` and `lineWidth`, a shape `color`, `lineWidth` and `fill`.
- A table's cells have `onBeforePrint` too. Its function gets what a text item's does and the place of the cell, `row` and `column` (from 1); `name` is the table's. A field of the row being printed is `row.amount`, not `item.row`.
- A cross table's `onCellPrint` is called for every cell. `kind` is `corner`, `column`, `row`, `value` or `total`, and `row` and `column` are the headings of the row and the column the cell is in.
- A band's `onBeforePrint` function gets `name`, `kind` and `visible`.
- Returning `false`, or setting `visible` to `false`, leaves the item or the band out.
- `onStart` is called without arguments before the first band, `onStartPage` with `page` (the page's number) as a page begins.
- `onAfterPrint` is called once each time the band is put on paper, with `name`, `kind`, `page` and `repeated`, which is `true` for a header that comes again on the next page. The band is printed by then, so nothing can be set.
- Count and add up in `onAfterPrint`. `onBeforePrint` is called once for a row, and again when something it read has changed, such as the page number, or when `onStartPage` or `onAfterPrint` ran in between.
- `Math.random()` gives the same numbers when a report is made twice to count its pages.
- A function an event names and the script does not have is an error.
- A query of the data module has `onBeforeQuery`. Its function gets the parameters and `sender`, the query's name. A parameter it sets is used by that query alone. Returning `false` leaves the query out, and its table is empty. No rows are read yet, so `row`, `rows()` and `value()` are errors.
- A dialog's functions read parameters only. There are no rows yet, so `row` and `value()` are errors.

A script error is an `EReportScript`. `FunctionName`, `Line`, `BandName`, `ItemName`, `Row` and `Page` say where, and so does the message: `script line 3, band rows, item amount, row 12`. `Validate` loads the script before anything is printed and finds functions and fields that do not exist.

A script runs only in an application that uses the unit `Reporting.Script`. It is in the package `reportscript` and needs `lumiquickjs.dll`. An application without it does not print a template that has a script, and says so.

Look at the data module first in a template from someone you do not know. A script has no files and no network, but the connections and queries of the data module run with the application's rights.

```pascal
uses
  Reporting.Script;
```

## The template file

A `.lumireport` file is one XML document. Paper and bands, styles, parameters, the script, the dialog, the data module and the sample data are all in it, so a report is one file to carry. Lengths are in millimetres, font sizes in points, colors `#RRGGBB`. The [Korean page](../reports.md) has a whole template.

```text
<?xml version="1.0" encoding="UTF-8"?>
<report xmlns="https://lumistudio.dev/schema/report/1" version="1" paper="A4">
  <meta>
    <title>Sales</title>
    <author>Hong Gildong</author>
    <created>2026-12-25T10:00:00+09:00</created>
    <modified>2026-12-25T15:30:00+09:00</modified>
    <generator>MyApp 1.0</generator>
    <revision>3</revision>
  </meta>
  <bands>
    <band type="data" table="sales" height="7">
      <items>
        <item type="text" width="80" height="7" text="[product]" frame="bottom" />
      </items>
    </band>
  </bands>
</report>
```

- A property is an XML attribute, named as the inspector shows it, starting with a lower-case letter.
- Lists are elements inside a wrapping element: `parameters`/`parameter`, `connections`/`connection`, `queries`/`query`, `styles`/`style`, `bands`/`band`, `items`/`item`, `rows`/`row`, `cells`/`cell`, `controls`/`control`.
- Texts of several lines (`script`, `sql`, `body`, `choices`, `conditions`, ...) are child elements with a CDATA section.
- A property of several values, such as `frame` and a table's `columns`, is one attribute with spaces between them (`frame="left bottom"`).
- `meta` is the document's information: `title`, `author`, `company`, `description`, `keywords`, `created`, `modified`, `generator`, `revision`. `created` and `modified` are ISO 8601 moments with their zone, `generator` is the program that made the file, `revision` how often it was changed. It does not change what is printed; a PDF takes `title`, `author`, `description` and `keywords` as its title, author, subject and keywords.
- `sampleData` is the designer's sample, kept as JSON.

`ReportXmlSchema` (unit `Reporting.Model`) returns the document's schema (XSD); written to a file, it lets an XML editor or another tool validate a template.

```pascal
TFile.WriteAllText('lumireport.xsd', ReportXmlSchema, TEncoding.UTF8);
```

The examples elsewhere on this page are the same content written as JSON: the keys are the names of the XML attributes and elements, and a template in JSON is still read. A file whose name ends in `.json` is saved as JSON.

An unknown property or a wrong value is reported with its place (`bands[1].items[0].text`). **Check template** in the designer checks the field names as well.

## Saving finished pages

`TReportPageFile` writes a finished report as one file (`.lumipages`). It is shown, printed and saved as PDF again without its data and its template.

```pascal
uses
  Reporting.PageFile;

TReportPageFile.SaveToFile(Report.Pages, 'invoice.lumipages');

var Pages := autofree TReportPageFile.LoadFromFile('invoice.lumipages');
```

Streams (`SaveToStream`, `LoadFromStream`) and bytes (`ToBytes`, `FromBytes`) work as well. A file that cannot be read raises `EReportPageFile`. `ReportPagePng(Pages, 0, 150)` of `Vcl.Report` makes one page a PNG.

Before loading a template somebody else sent, set `Document.ReadsFiles := False`: pictures and forms at paths written in the template are then not read.

## Reports in several threads

Reports may be made in several threads at once. Give each thread a `TReportDocument`, a `TReportData` and a `TReportEngine` of its own. Making one needs no window and never waits for the main thread. The `TReport` component, the preview and the print dialogs belong to the main thread.

## Reports from a report server

A report server keeps the templates and the database connections, and sends the finished pages over REST. The application needs neither a database driver nor the template. `TReportServer` of `Reporting.Server` is its client.

```pascal
uses
  Reporting.Server;

var Server := autofree TReportServer.Create('https://reports.example.com', ApiKey);
Server.Parameters['orderNo'] := 1024;

var Pages := autofree Server.LoadPages('invoice');
TFile.WriteAllBytes('invoice.pdf', Server.LoadFile('invoice', 'pdf'));
```

`LoadFile` takes the formats `pages`, `pdf`, `png` (one page), `xlsx` and `hwpx`. When the template asks its reader for values, `LoadQuestions` brings them for the same dialog.

```pascal
var Questions := autofree Server.LoadQuestions('invoice');
if AskReportParameters(Questions, nil, Server.Values) then
  Pages := Server.LoadPages('invoice');
```

A refusal raises `EReportServer`, whose `Status` is the HTTP status; 0 means that the server was not reached. The calls wait for the answer: use a thread where a window must not stop. Do not write the API key into the source.

A connection with `onServer` on is the server's connection of the same name: the template has neither its address nor its password. `UploadTemplate` turns every connection into one of these before it sends the template. To make such a template in the application itself, give it a database with `TReportSources.OnConnect`, or call `UseReportServer(address, key)` once with a key that may design. A key that may only print cannot send queries: use `LoadPages` there.

## Where pages end

These are not parted at the end of a page, without anything to set:

- The headers of the data and of a group are on the page of the first row. A row with rows below it is with the first of those.
- The footers of a group and of the data and the `summary` band are on the page of the last row: no page has a total alone.
- A text of several lines leaves two lines or more on either side. One of up to three lines is not divided.
- Letters, pictures and barcodes are not cut through. Only those higher than a page are.
- No line begins with a closing bracket or a full stop, or ends with an opening bracket or a currency sign. A number that fits on a line is not divided.

What does not fit on one page together is kept together as far as it does. To keep a whole group on one page turn on its header's `keepTogether`. `newPage` comes before these rules.

## Checking a template

```
lumi report check ledger.lumireport [--json]
lumi report shot ledger.lumireport --out=shots
```

`check` tells the errors and warnings of a template. `shot` writes a PNG picture of each page. Neither builds a program or runs the queries of the data module; the tables have the rows of `sampleData`. An AI agent does the same with `lumi_report_check` and `lumi_report_shot` of `lumi mcp`.

## Limits

- A title band that fills a page is a cover: the rest begins on the next page.
- A band that does not fit in the space left goes to the next page. A band taller than a page, or one with `canSplit` on, is divided between the lines of its texts.
- Templates of other report tools (`.fr3`, `.frx`, `.rpt` and so on) are not read.
