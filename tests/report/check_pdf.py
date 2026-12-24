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
# with a password, and with limits alone
locked = pymupdf.open(folder / "ledger-locked.pdf")
check("asks for its password", locked.needs_pass and not locked.authenticate("wrong"))
check("opens with it", locked.authenticate("열기 1") == 2)
check("the same words inside", words(locked[1].get_text()) == words(expected[1]))
check("its title too", locked.metadata["title"] == "매출 대장", locked.metadata["title"])
check("AES-256", "AES" in locked.metadata["encryption"] and "256" in locked.metadata["encryption"],
      locked.metadata["encryption"])
allowed = locked.permissions
check("no printing, copying, changing",
      not allowed & (pymupdf.PDF_PERM_PRINT | pymupdf.PDF_PERM_COPY | pymupdf.PDF_PERM_MODIFY), allowed)
owner = pymupdf.open(folder / "ledger-locked.pdf")
check("the owner's password", owner.authenticate("owner") == 4)
free = pymupdf.open(folder / "ledger-nocopy.pdf")
check("opens without one", not free.needs_pass and words(free[0].get_text()) == words(expected[0]))
check("prints, does not copy",
      bool(free.permissions & pymupdf.PDF_PERM_PRINT) and not free.permissions & pymupdf.PDF_PERM_COPY, free.permissions)
check("none of them repaired", not (locked.is_repaired or owner.is_repaired or free.is_repaired))
# the bookmarks
lines = [line.split("|") for line in (folder / "outline.txt").read_text("utf-8-sig").splitlines()]
marked, marked_locked = pymupdf.open(folder / "outline.pdf"), pymupdf.open(folder / "outline-locked.pdf")
marked_locked.authenticate("x")
for caption, file in (("bookmarks", marked), ("bookmarks behind a password", marked_locked)):
    found = [[str(level), title, str(page)] for level, title, page in file.get_toc()]
    check(caption, found == lines, found)
    check(caption + " are not repaired", not file.is_repaired)
# addresses open, the application's own targets do not
links = pymupdf.open(folder / "links.pdf")[0].get_links()
check("links", [link["uri"] for link in links] == ["https://example.com/%EA%B0%80%20%EB%82%98"], links)
warnings = pymupdf.TOOLS.mupdf_warnings()
check("no warnings", not warnings, warnings[:300])
sys.exit(failures)
