"""Generate a local API reference from the same outline and comments as F1."""
import argparse
from collections import defaultdict
from hashlib import sha256
from html import escape as esc
import json
from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
WORK = ROOT / "out/reference"
SITE = WORK / "site"
SOURCE = ROOT / "source"
LABELS = dict(method="메서드", property="속성", event="이벤트", field="필드",
              routine="함수와 프로시저", variable="변수", constant="상수",
              resource="리소스 문자열", value="열거형 값", alias="타입",
              callback="프로시저 타입", record="레코드", interface="인터페이스",
              enum="열거형", **{"class": "클래스"})
TYPES = {"class", "interface", "record", "enum"}


def extract(paths):
    scratch = ROOT / "out/scratch/rtl-vcl-reference"
    scratch.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=scratch) as temp:
        folder = Path(temp)
        batch = folder / "files.txt"
        batch.write_text("\n".join(map(str, paths)), encoding="utf-8")
        subprocess.run([WORK / "tools/ExtractReference.exe", batch, folder], check=True)
        for i, path in enumerate(paths):
            doc = json.loads((folder / f"{i}.json").read_bytes())
            if doc["kind"].lower() != "unit" or not doc.get("symbols"):
                continue
            yield path, doc


def sources():
    return sorted(p for group in ("rtl", "system", "vcl", "data", "report")
                  for p in (SOURCE / group).rglob("*.pas")
                  if not {"linux", "tools"}.intersection(p.relative_to(SOURCE).parts))


def key(value):
    return re.sub(r"[^a-z0-9_.-]", lambda m: f"~{ord(m[0]):x}~", value.casefold())


def full(row):
    return ".".join(filter(None, (row["owner"], row["name"])))


def signature(row):
    name, detail, kind = row["name"], row["detail"], row["kind"]
    if not detail:
        return name
    sep = " = " if kind in TYPES | {"alias", "callback"} else (
        ": " if kind in {"event", "property", "field", "variable", "constant", "resource"} else "")
    return ("class " if row.get("static") else "") + name + sep + detail


def collect(paths):
    units = {}
    names = defaultdict(set)
    for path, doc in extract(paths):
        unit = doc["unit"]
        if not unit or key(unit) in units:
            raise ValueError(f"Missing or duplicate unit: {unit} in {path}")
        groups = defaultdict(lambda: defaultdict(list))
        for row in doc["symbols"]:
            groups[key(row["owner"])][key(full(row))].append(row)
            if row["kind"] in TYPES:
                names[key(full(row))].add(key(unit))
        units[key(unit)] = (unit, path.relative_to(SOURCE).as_posix(), groups)
    return units, names


def parents(unit, row, units, names):
    seen = {(unit, key(full(row)))}
    while row["kind"] in {"class", "interface"}:
        match = re.match(r"(?:class|interface)\s*(?:abstract\s*)?\(\s*([\w.]+)", row["detail"], re.I)
        if not match:
            return
        parent = key(match[1])
        candidates = names.get(parent, set())
        namespace, _, short_name = parent.rpartition(".")
        if namespace in units and namespace in names.get(short_name, ()):
            unit, parent = namespace, short_name
        elif unit not in candidates:
            if len(candidates) != 1:
                return
            unit = next(iter(candidates))
        if (unit, parent) in seen:
            return
        seen.add((unit, parent))
        group = units[unit][2]
        rows = group.get("", {}).get(parent)
        if not rows:
            return
        row = rows[-1]
        yield unit, parent, row, group.get(parent, {})


def link(unit, anchor, label):
    return f'<a href="u-{unit}.html#{anchor}">{esc(label)}</a>'


def summary(row):
    return row["comment"].split("\n", 1)[0].strip()[:240]


def render(unit, units, names, index, bases):
    title, path, groups = units[unit]
    body = ['<article id="unit-page"><p>상위 문서　<a href="index.html">유닛 인덱스</a></p>',
            f'<p>소스　<code>{esc(path)}</code></p>']
    top = defaultdict(list)
    for anchor, rows in groups.get("", {}).items():
        top[rows[-1]["kind"]].append((anchor, rows[-1]))
    for kind, items in sorted(top.items()):
        body.append(f'<h2>{LABELS[kind]}</h2><table><tbody>')
        for anchor, item in sorted(items):
            body.append('<tr><td>' + link(unit, anchor, item["name"]) +
                        '</td><td>' + esc(summary(item)) + '</td></tr>')
        body.append('</tbody></table>')
    body.append('</article>')

    def section(owner):
        for anchor, rows in sorted(groups.get(owner, {}).items()):
            item = rows[-1]
            index[owner].append((item["name"], anchor, item["kind"], item["access"], summary(item)))
            parent = link(unit, owner or "top", item["owner"] or title)
            body.append(f'<article hidden id="{anchor}" data-title="{esc(title + "." + full(item))}">'
                        f'<nav>상위 문서 {parent}</nav>')
            if item["kind"] in TYPES:
                inherited = list(parents(unit, item, units, names))
                if inherited:
                    base_unit, base_id, base_row, _ = inherited[0]
                    bases[anchor] = (base_unit, base_id, base_row["name"])
                    body.append('<div class="hierarchy">상속 계층　' + ' → '.join(
                        link(u, a, r["name"]) for u, a, r, _ in reversed(inherited))
                        + ' → ' + esc(item["name"]) + '</div>')
            for row in rows:
                body.append('<strong>lumiPascal</strong>'
                            f'<pre>{esc(signature(row))}</pre>'
                            '<table class="meta"><thead><tr><th>종류</th><th>접근 수준</th>'
                            '<th>소스</th><th>유닛</th><th>상위 항목</th></tr></thead><tbody><tr>'
                            f'<td>{LABELS[row["kind"]]}</td><td>{esc(row["access"] or ("public" if not owner else "—"))}</td>'
                            f'<td>{esc(Path(path).name)} · {row["line"]}</td>'
                            f'<td>{link(unit, "top", title)}</td><td>{parent}</td></tr></tbody></table>')
                if row["comment"]:
                    body.append(f'<h2>설명</h2><p class="doc">{esc(row["comment"])}</p>')
            body.append('</article>')
            if item["kind"] in TYPES:
                section(anchor)
    section("")
    return page(title, "".join(body))


def page(title, body):
    return ('<!doctype html><html lang="ko"><meta charset="utf-8">'
            '<meta name="viewport" content="width=device-width,initial-scale=1">'
            f'<title>{esc(title)}</title><link rel="stylesheet" href="reference.css">'
            '<header><button id="toggle" aria-controls="sidebar">☰ 목차</button>'
            '<a href="index.html">RTL/VCL 레퍼런스</a><a href="#top">맨 위로 ↑</a></header>'
            '<aside id="sidebar" aria-label="API 목차">'
            '<input id="query" type="search" placeholder="유닛, 타입, 멤버 검색" aria-label="API 검색">'
            '<div id="tree"></div><div id="results" hidden></div></aside>'
            f'<main id="top"><h1>{esc(title)}</h1>{body}</main>'
            '<script src="symbols.js"></script><script src="search.js"></script></html>\n')


def documents(units, names):
    if not units:
        raise ValueError("No units found")
    index = {}
    namespaces = defaultdict(list)
    for unit in sorted(units):
        title = units[unit][0]
        namespace = title.split(".")[0] if "." in title else "기타"
        namespaces[namespace].append(unit)
        entries = defaultdict(list)
        bases = {}
        index[unit] = (title, namespace, entries, bases)
        yield f"u-{unit}.html", render(unit, units, names, entries, bases)
    order = sorted(namespaces, key=lambda n: ({"System": 0, "Vcl": 1, "Data": 2}.get(n, 3), n))
    home = ['<p>목차에서 네임스페이스를 펼치거나 검색창에 이름을 입력하세요.</p>']
    for ns in order:
        members = namespaces[ns]
        home.append(f'<details><summary>{esc(ns)} · {len(members)}개 유닛</summary><nav>')
        home.extend(link(u, "top", units[u][0]) for u in members)
        home.append('</nav></details>')
    home.append('<p><small>소스 선언 요약과 원문 주석을 표시합니다. 조건부 컴파일에 따라 설치 버전과 다를 수 있습니다.</small></p>')
    yield "index.html", page("유닛 인덱스", "".join(home))
    ordered = {u: index[u] for ns in order for u in namespaces[ns]}
    yield "symbols.js", "const [namespaces, units, labels] = " + json.dumps(
        [order, ordered, LABELS], ensure_ascii=False, separators=(",", ":")) + ";\n"
    for asset in ("reference.css", "search.js"):
        yield asset, (HERE / asset).read_text(encoding="utf-8")


def update(site, pages, check=False):
    manifest = site / "generated.json"
    old = json.loads(manifest.read_bytes()) if manifest.exists() else {}
    new = {}
    changed = []
    scratch = ROOT / "out/scratch/rtl-vcl-reference"
    scratch.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=scratch) as temp:
        stage = Path(temp)
        for name, text in pages:
            if not re.fullmatch(r"u-[a-z0-9_.~-]+\.html|index\.html|reference\.css|(?:search|symbols)\.js", name):
                raise ValueError(name)
            data = text.encode("utf-8")
            new[name] = sha256(data).hexdigest()
            target = site / name
            current = sha256(target.read_bytes()).hexdigest() if target.exists() else None
            if current == new[name]:
                continue
            if current and current != old.get(name):
                raise ValueError(f"Local changes in {target}. Save a copy before regenerating.")
            changed.append(name)
            if not check:
                (stage / name).write_bytes(data)
        stale = set(old) - set(new)
        for name in stale:
            if not re.fullmatch(r"u-[a-z0-9_.~-]+\.html", name):
                raise ValueError(f"Unexpected manifest entry: {name}")
            target = site / name
            if target.exists() and sha256(target.read_bytes()).hexdigest() != old[name]:
                raise ValueError(f"Local changes in {target}. Save a copy before regenerating.")
        print(f"reference: {len(new)} files, {len(changed)} changed, {len(stale)} obsolete")
        if check:
            return not changed and old == new
        site.mkdir(parents=True, exist_ok=True)
        for name in changed:
            (stage / name).replace(site / name)
        for name in stale:
            (site / name).unlink(missing_ok=True)
        if new != old:
            record = stage / manifest.name
            record.write_text(json.dumps(new, indent=2), encoding="utf-8")
            record.replace(manifest)
        return True


def snapshot():
    return {p: p.stat().st_mtime_ns for p in sources()}


def build(check, watch):
    previous = None
    while True:
        current = snapshot()
        if current != previous:
            units, names = collect(current)
            print(f"reference: {len(current)} sources, {len(units)} units")
            if not update(SITE, documents(units, names), check):
                raise SystemExit(1)
            print(SITE / "index.html", flush=True)
            previous = current
        if not watch:
            return
        time.sleep(3)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--check", action="store_true")
    mode.add_argument("--watch", action="store_true")
    args = parser.parse_args()
    try:
        build(args.check, args.watch)
    except KeyboardInterrupt:
        raise SystemExit(130)
