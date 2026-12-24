"""Reads the PDF that ReportCheck wrote with another program's eyes (PyMuPDF): opens without repair, says what the
pages say, embeds its fonts. python check_pdf.py <folder> [png folder]"""
import sys, pathlib

try:
    import pymupdf
except ImportError:
    print("skip: pymupdf is not installed")
    sys.exit(0)

folder = pathlib.Path(sys.argv[1])
document = pymupdf.open(folder / "ledger.pdf")
expected = (folder / "ledger.txt").read_text("utf-8-sig").split("\f")
failures = 0


def check(caption, passed, detail=""):
    global failures
    failures += not passed
    print(("ok   " if passed else "FAIL ") + caption + ("" if passed else f": {detail}"))


def words(text):
    return sorted("".join(text.split()))


check("opens as it is", not document.is_repaired)
check("pages", len(document) == len(expected), f"{len(document)} / {len(expected)}")
bad = [i + 1 for i, page in enumerate(document) if words(page.get_text()) != words(expected[i])]
check("the same words", not bad, f"pages {bad[:5]}")
fonts = {font[3] for page in document for font in page.get_fonts()}
check("fonts are embedded subsets", fonts and all("+" in name for name in fonts), fonts)
check("title", document.metadata["title"] == "매출 대장", document.metadata["title"])
if len(sys.argv) > 2:
    for number in (0, 1):
        document[number].get_pixmap(dpi=100).save(str(pathlib.Path(sys.argv[2]) / f"ledger{number + 1}.png"))
warnings = pymupdf.TOOLS.mupdf_warnings()
check("no warnings", not warnings, warnings[:300])
sys.exit(failures)
