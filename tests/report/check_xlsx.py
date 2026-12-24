"""Reads the workbooks that ReportCheck wrote with another program's eyes (openpyxl). python check_xlsx.py <folder>"""
import datetime
import pathlib
import sys

try:
    import openpyxl
except ImportError:
    print("skip: openpyxl is not installed")
    sys.exit(0)

folder = pathlib.Path(sys.argv[1])
failures = 0


def check(caption, passed, detail=""):
    global failures
    failures += not passed
    print(("ok   " if passed else "FAIL ") + caption + ("" if passed else f": {detail}"))


book = openpyxl.load_workbook(folder / "one.xlsx")
sheet = book.active
rows = [[cell for cell in row if cell.value is not None] for row in sheet.iter_rows()]
rows = [row for row in rows if row]
values = [[cell.value for cell in row] for row in rows]
check("one sheet, a name Excel takes", book.sheetnames == ["매출대장"], book.sheetnames)
check("the page's header once", values.count(["대장"]) == 1, values[:3])
check("the table's header once", values.count(["품명", "수량과 날"]) == 1, values[:3])
data = [row for row in rows if str(row[0].value).startswith("품목")]
check("every row in order", [row[1].value for row in data] == [n * 1000 for n in range(1, 61)], len(data))
check("letters XML has its own use for", data[0][0].value == "품목 1 <&>", data[0][0].value)
check("a date", data[0][2].value == datetime.datetime(2026, 12, 24), data[0][2].value)
check("the formats", (data[0][1].number_format, data[0][2].number_format) == ("#,##0", "yyyy\\-mm\\-dd"),
      data[0][1].number_format)
total = next(row for row in rows if row[0].value == "합계")
check("the total a number", total[1].value == 1830000, total[1].value)
check("the footer at the end", values[-1] == ["2 / 2"], values[-1])
header = next(row for row in rows if row[0].value == "품명")
check("bold on its color", header[0].font.b and header[0].fill.fgColor.rgb == "FFDDEEFF", header[0].fill.fgColor.rgb)
check("frames", data[5][0].border.left.style == data[5][0].border.bottom.style == "thin", data[5][0].border.left.style)
merged = [area for area in sheet.merged_cells.ranges if header[1].coordinate in area]
check("a cell over two columns", len(merged) == 1 and merged[0].size["columns"] >= 2, merged)
areas = list(sheet.merged_cells.ranges)
check("merged areas lie apart", all(a.isdisjoint(b) for i, a in enumerate(areas) for b in areas[:i]))
width = sum(sheet.column_dimensions[openpyxl.utils.get_column_letter(n + 1)].width for n in range(sheet.max_column))
check("as wide as the report", abs(width * 7 / 96 * 25.4 - 190) < 2, width * 7 / 96 * 25.4)

pages = openpyxl.load_workbook(folder / "pages.xlsx")
check("a sheet for each page", pages.sheetnames == ["1", "2"], pages.sheetnames)
second = [cell.value for row in pages["2"].iter_rows() for cell in row if cell.value is not None]
check("each with its header", second[:3] == ["대장", "품명", "수량과 날"], second[:3])
only = openpyxl.load_workbook(folder / "second.xlsx").active
found = [cell.value for row in only.iter_rows() for cell in row if cell.value is not None]
check("one page of them", found == second, found[:5])
sys.exit(failures)
