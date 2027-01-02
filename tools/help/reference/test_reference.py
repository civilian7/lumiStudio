"""Regression checks for the compiled extractor and the generated site."""
from pathlib import Path
from tempfile import TemporaryDirectory
import re
import unittest

import generate as g


class ReferenceTests(unittest.TestCase):
    def test_round_trip(self):
        scratch = g.ROOT / "out/scratch/rtl-vcl-reference"
        scratch.mkdir(parents=True, exist_ok=True)
        with TemporaryDirectory(dir=scratch) as tmp:
            folder = Path(tmp)
            site = folder / "site"
            unit = folder / "Demo.pas"
            other = folder / "Second.pas"
            other.write_text("unit Second; interface type TFlag = (Off, OnState); implementation end.")
            original = """unit Demo;
interface
type
  TExample = class
  private
    Secret: Integer;
  public
    /// Visible <script> text.
    procedure Run(N: Integer); overload;
    procedure Run(S: string); overload;
  end;
implementation
type THidden = class end;
end."""
            unit.write_text(original)
            old = g.SOURCE
            self.addCleanup(setattr, g, "SOURCE", old)
            g.SOURCE = folder

            def build(check=False):
                return g.update(site, g.documents(*g.collect(sorted(folder.glob("*.pas")))), check)

            self.assertTrue(build())
            page = site / "u-demo.html"
            text = page.read_text(encoding="utf-8")
            self.assertNotIn("Secret", text)
            self.assertNotIn("THidden", text)
            self.assertIn("Visible", text)
            self.assertNotIn("<script>", text)
            self.assertEqual(text.count("<pre>Run("), 2)
            self.assertTrue(build(True))
            other_page = site / "u-second.html"
            stamp = other_page.stat().st_mtime_ns
            unit.write_text(original.replace("Visible", "Changed"))
            self.assertFalse(build(True))
            self.assertEqual(page.read_text(encoding="utf-8"), text)
            self.assertTrue(build())
            self.assertIn("Changed", page.read_text(encoding="utf-8"))
            self.assertEqual(stamp, other_page.stat().st_mtime_ns)
            other.unlink()
            self.assertTrue(build())
            self.assertFalse(other_page.exists())
            page.write_text("Local edits")
            with self.assertRaises(ValueError):
                build()
            self.assertEqual(page.read_text(), "Local edits")

    def test_site(self):
        ids = {}
        links = set()
        for path in g.SITE.glob("*.html"):
            html = path.read_text(encoding="utf-8")
            anchors = re.findall(' id="([^"]+)"', html)
            ids[path.name] = set(anchors)
            self.assertEqual(len(anchors), len(ids[path.name]), path)
            links.update(re.findall('href="([^"#]+)#([^"]+)"', html))
        self.assertIn(("u-vcl.buttons.html", "tbuttoncontrol.onclick"), links)
        self.assertIn(("u-system.classes.html", "tstrings.add"), links)
        self.assertIn(("u-system.sysutils.html", "trystrtoint"), links)
        for filename, anchor in links:
            self.assertIn(anchor, ids[filename], filename)


if __name__ == "__main__":
    unittest.main()
