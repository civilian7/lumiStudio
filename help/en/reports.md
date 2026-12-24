# Reports

`TReport` makes pages from a template and datasets, to preview, print or save as PDF. The layout is worked out once, so lines break and stand at the same places on the screen, on paper and in the PDF.

## Getting started

1. Put a `TReport` on the form from the palette's Report page.
2. Add an item to `DataSets` and set its `DataSet` and `TableName`. `TableName` is the table's name in the template; when empty, the dataset's name is used.
3. Double-click the component to open the designer.

```pascal
Report1.Parameters['from'] := EncodeDate(2026, 12, 1);
Report1.Preview;
Report1.Print;
Report1.ExportPdf('C:\work\ledger.pdf');
```

Data that is not a dataset goes into `JsonData` as JSON, or is added in `OnGetData`. To keep the template in a file, leave `Template` empty and put the `.lumireport` file's name in `FileName`. A relative path starts at the program's folder.

A program without a screen uses `Reporting.Engine` and `Reporting.Pdf` instead of `Vcl.Report`. Barcodes are drawn only when `Vcl.Report` is in the program.

## A viewer on a form

`TReportViewer` shows a report in a part of a form. Set `Report` to a `TReport` and call `LoadReport`; call it again when the data has changed. The open page and the zoom stay.

```pascal
ReportViewer1.Report := Report1;
ReportViewer1.LoadReport;
ReportViewer1.Find('Total');
```

The toolbar prints, exports, turns pages, zooms and searches. For a toolbar of your own, turn `ShowToolBar` off and use `PageNumber`, `Zoom`, `ZoomMode`, `Find`, `Print` and `ExportPdf`. Pages made elsewhere are given with `LoadPages`; the viewer then frees them.

| To | Do this |
|---|---|
| Move | Drag, the wheel, the arrow keys, Page Up, Page Down |
| Go to the start or the end | Home, End |
| Zoom | Ctrl+wheel, Ctrl++, Ctrl+- |
| Find the next or the one before | Enter or Shift+Enter in the search box |

## The designer

An application can open the designer for its own users: call `DesignReport(Report1)` from `Vcl.ReportDesigner`. It returns `True` when they press OK.

| To | Do this |
|---|---|
| Add an item | Choose its kind on the toolbar and drag on a band |
| Add a field | Double-click it in the data list |
| Edit a text | Double-click the item, or press Enter or F2 |
| Move | Drag, or the arrow keys; Ctrl+arrow moves 0.1 mm |
| Resize | Drag the points on the border, or Shift+arrow |
| Select several | Click with Shift or Ctrl, or drag from an empty place |
| Drag off the grid | Hold Alt |
| Change a band's height | Drag its lower edge |
| Zoom | Ctrl+wheel |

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

## Expressions

Write `[expression]` or `[expression|format]` in a text.

```text
[product]
[amount * qty|#,##0]
[SUM(amount)|#,##0]
[IF(amount < 0, 'Refund', '')]
[Page] / [Pages]
```

| Functions | |
|---|---|
| Conditions | `IF` `IIF` `ISNULL` `NVL` |
| Numbers | `ABS` `ROUND` `TRUNC` `KOREAN` |
| Texts | `UPPER` `LOWER` `TRIM` `LENGTH` `SUBSTR` `REPLACE` `CONTAINS` `FORMAT` |
| Dates | `DATE` `YEAR` `MONTH` `DAY` `ADDDAYS` |
| Totals | `SUM` `AVG` `MIN` `MAX` `COUNT` |

The band a total stands on decides its range: the group in a group footer, the page in a page footer. A second argument changes it: `page`, `running`, `group` or `all`. Totals work in headers too.

## The template file

A `.lumireport` file is JSON. Lengths are in millimetres, font sizes in points, colors `#RRGGBB`. The keys are the property names the inspector shows, starting with a lower-case letter. `sampleData` is used by the designer only. The [Korean page](../reports.md) has a whole template.

An unknown property or a wrong value is reported with its place (`bands[1].items[0].text`). **Check template** in the designer checks the field names as well.

## Limits

- A band that does not fit in the space left goes to the next page. A band taller than a page, or one with `canSplit` on, is divided between the lines of its texts.
- Templates of other report tools (`.fr3`, `.frx`, `.rpt` and so on) are not read.
