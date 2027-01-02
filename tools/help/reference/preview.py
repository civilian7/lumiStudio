"""Build a standalone reference prototype from the installed lumi API."""
from collections import defaultdict
import json
from pathlib import Path
import subprocess

from jinja2 import Environment, FileSystemLoader

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
OUTPUT = ROOT / "out/scratch/rtl-vcl-reference/index.html"
GROUPS = {"methods": "메서드", "properties": "속성", "events": "이벤트", "fields": "필드"}


def api(query):
    return json.loads(subprocess.check_output(
        [ROOT / "bin/lumi.exe", "api", query, "--json", "--examples=0"], cwd=ROOT))


def model():
    units = defaultdict(list)
    types = {}
    for name in ("TStrings", "TButtonControl", "TButton"):
        item = api(name)
        types[name] = item
        units[item["unit"]].append(item)
    for item in types.values():
        groups = defaultdict(list)
        for owner in [item["name"], *item.get("ancestors", [])]:
            if owner not in types:
                continue
            for key, label in GROUPS.items():
                for member in types[owner].get(key, []):
                    groups[label].append(dict(member, owner=owner))
        item["groups"] = {key: sorted(rows, key=lambda row: row["name"].lower())
                          for key, rows in groups.items() if rows}
    details = {}
    for query in ("TStrings.Add", "TButton.OnClick", "TryStrToInt"):
        result = api(query)
        for row in result.get("members", result.get("declarations", [])):
            owner = row.get("class")
            if owner and owner not in types:
                continue
            unit = types[owner]["unit"] if owner else row["unit"]
            key = (owner or unit) + "." + row["name"]
            details.setdefault(key, []).append(dict(row, source=Path(row["file"]).name))
            units.setdefault(unit, [])
    return dict(units=sorted(units.items()), types=types, details=details)


if __name__ == "__main__":
    env = Environment(loader=FileSystemLoader(HERE), autoescape=True)
    html = env.get_template("preview.html.j2").render(**model())
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(html, encoding="utf-8")
    print(OUTPUT)
