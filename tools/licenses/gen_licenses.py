r"""The open-source licenses of what lumiStudio ships: docs\licenses\ (each license's text, copied from its original -
never written by hand) and the tables docs\open-source-licenses.md (Korean) and .en.md (English) that About's
Open Source Licenses shows (build-studio.ps1 copies them into bin\data).

  python tools\licenses\gen_licenses.py [--crates <dll>=<cargo metadata json> ...]

What it reads
  * FIXED below: the native libraries in third_party\win64 (C/C++) and the code built into the IDE from source -
    each row points at the original license (a file, or the license block of a source file's header).
  * The Rust crates in a Rust DLL: `cargo metadata --format-version 1 --filter-platform x86_64-pc-windows-msvc`
    of its crate (run it in a copy of the crate), given as --crates <dll>=<json> (--merge: the other DLLs' rows kept): lumimermaid.dll
    (third_party\src\mermaid), lumishell.dll (third_party\src\shell). Only the
    normal dependencies reachable from it, no build or dev ones, no proc-macros (they do not reach the DLL).
    Without --crates the crates' part of the last run (licenses\rust-crates.json) is kept.
  * tools\licenses\upstream: texts fetched from a project's repository where its crate carries none (named in
    UPSTREAM; fetched, not written).

A license whose original is not found is listed under "to check" - no text is made up for it.
This script owns docs\licenses\: it removes the files it did not write.
"""
import argparse
import json
import os
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'docs' / 'licenses'
# where the originals are, on the machine that regenerates (environment variables; a missing one lists its rows under "to check"):
#   LUMI_MD_LICENSES        the markdown editor's licenses folder (verbatim copies made from the originals)
LUMIMD = Path(os.environ.get('LUMI_MD_LICENSES', 'missing-LUMI_MD_LICENSES'))
MOON = ROOT.parent / 'MoonCompiler'   # the checkout beside this one
DB = ROOT / 'third_party' / 'src' / 'db'   # the database drivers' sources, the license texts beside them
NATIVE = ROOT / 'third_party' / 'src'   # the other native libraries' sources (build.ps1 there)
PORT = NATIVE / 'mermaid'
RATASHELL = NATIVE / 'shell'

# (name, version, license, where it is, file under docs\licenses, homepage, original: a path, or (path, first line
#  regex, last line regex) for the license block of a source file)
# what ships with its license text where it is installed (the text not copied into docs\licenses): (name, its words in
#  each language, version, license, where it is, where the text is, homepage) - the table's first rows
SHIPPED = [
    ('MoonCompiler', {'ko': '컴파일러', 'en': 'the compiler'}, 'toolchain', 'GPL-2.0-or-later', 'toolchain\\bin\\*.exe',
     'toolchain\\share\\doc\\mooncompiler\\COMPILER-GPL-2.0.txt', 'https://github.com/civilian7/MoonCompiler'),
    # lumi package's installer compiler (tools\installer\innosetup.lock); its makers ask a commercial user to buy a
    # license (https://jrsoftware.org/isorder.php), its license does not require it
    ('Inno Setup', {'ko': '설치 프로그램 컴파일러', 'en': 'the installer compiler'}, '7.1.1', 'Inno Setup License',
     'tools\\innosetup\\*', 'tools\\innosetup\\license.txt', 'https://jrsoftware.org/isinfo.php'),
    ('GNU Binutils', {'ko': 'Linux 프로그램의 링커, strip, objcopy', 'en': 'the linker, strip and objcopy for Linux programs'}, '2.47',
     'GPL-3.0-or-later', 'toolchain\\bin\\x86_64-win64\\x86_64-linux-*.exe', 'toolchain\\share\\doc\\mooncompiler\\BINUTILS-GPL3.txt',
     'https://www.gnu.org/software/binutils/'),
    # not open source: the files of Visual Studio's VC\Redist, which its license lets a program carry (third_party\src\
    # VisualStudio.ps1's Get-VcRuntime), for libssl, libcrypto, libpq and lumisqlite
    ('Microsoft Visual C++ Runtime', {'ko': '오픈소스 아님, 재배포 가능 파일', 'en': 'not open source, redistributable files'},
     '14.5x', 'Microsoft Software License Terms (Visual Studio)', 'vcruntime140.dll, vcruntime140_1.dll, msvcp140.dll',
     'https://learn.microsoft.com/visualstudio/releases/2026/redistribution', 'https://learn.microsoft.com/cpp/windows/latest-supported-vc-redist'),
]

FIXED = [
    # --- the IDE and the platform's packages: built from source ---
    ('Free Pascal Run-Time Library', 'MoonCompiler toolchain', 'LGPL-2.1 with the static linking exception',
     'lumiStudio.exe, *.fpl', 'fpc-rtl.txt', 'https://www.freepascal.org', MOON / 'rtl' / 'COPYING.FPC'),
    ('Free Pascal Run-Time Library (LGPL text)', '', 'LGPL-2.1', 'lumiStudio.exe, *.fpl', 'fpc-rtl-lgpl.txt',
     'https://www.freepascal.org', MOON / 'rtl' / 'COPYING.txt'),
    ('Unicode Character Database (case pairs)', '5.1 (System.RegularExpressionsCore)', 'Unicode-3.0', 'rtl.fpl',
     'unicode.txt', 'https://www.unicode.org/license.txt',
     (MOON / 'doc' / 'LICENSING.md', r'UNICODE LICENSE V3', r'authorization of the copyright holder')),
    ('JsonDataObjects', 'System.Json', 'MIT', 'rtl.fpl', 'jsondataobjects.txt',
     'https://github.com/ahausladen/JsonDataObjects', LUMIMD / 'jsondataobjects.txt'),
    ('TTextEditor', 'fork (Vcl.TextEditor.*)', 'MIT', 'vcleditor*.fpl', 'texteditor.txt',
     'https://github.com/TextEditorPro/TTextEditor', LUMIMD / 'texteditor.txt'),
    ('HashLib4Pascal', '465c0c7 (System.Hash.*)', 'MIT', 'rtl.fpl', 'hashlib4pascal.txt',
     'https://github.com/Xor-el/HashLib4Pascal', ROOT / 'source' / 'system' / 'LICENSE-HashLib4Pascal.txt'),
    # --- lumicompress.dll, lumiwebview.dll ---
    ('brotli', '1.1.0', 'MIT', 'lumicompress.dll', 'brotli.txt', 'https://github.com/google/brotli',
     LUMIMD / 'brotli.txt'),
    ('zstd', '1.5.6', 'BSD-3-Clause OR GPL-2.0 (BSD-3-Clause)', 'lumiwebview.dll, lumicompress.dll', 'zstd.txt',
     'https://github.com/facebook/zstd', LUMIMD / 'zstd.txt'),
    ('zlib-ng', '2.2.2', 'Zlib', 'lumicompress.dll', 'zlib-ng.txt', 'https://github.com/zlib-ng/zlib-ng',
     LUMIMD / 'zlib-ng.txt'),
    # --- lumiwebview.dll (zstd's decoder above) ---
    ('WebView2 SDK (WebView2LoaderStatic)', '1.0.2903.40', 'BSD-3-Clause', 'lumiwebview.dll', 'webview2.txt',
     'https://www.nuget.org/packages/Microsoft.Web.WebView2', NATIVE / 'webview' / 'third_party' / 'WebView2' / 'LICENSE.txt'),
    # --- lumicompress.dll (zstd, brotli and zlib-ng above) ---
    ('LZ4', '1.10.0', 'BSD-2-Clause', 'lumicompress.dll', 'lz4.txt', 'https://github.com/lz4/lz4',
     NATIVE / 'compress' / 'third_party' / 'lz4' / 'lib' / 'LICENSE'),
    ('XZ Utils (liblzma)', '5.6.3', '0BSD', 'lumicompress.dll', 'xz.txt', 'https://tukaani.org/xz/',
     NATIVE / 'compress' / 'third_party' / 'xz' / 'COPYING.0BSD'),
    ('libarchive', '3.7.7', 'BSD-2-Clause', 'lumicompress.dll', 'libarchive.txt', 'https://www.libarchive.org',
     NATIVE / 'compress' / 'third_party' / 'libarchive' / 'COPYING'),
    # --- lumiquickjs.dll ---
    ('QuickJS-ng', '0.18.0', 'MIT', 'lumiquickjs.dll', 'quickjs.txt', 'https://github.com/quickjs-ng/quickjs',
     NATIVE / 'quickjs' / 'LICENSE'),
    # --- lumibarcode.dll (third_party\src\barcode; zint's backend only - its frontends are GPL and not taken) ---
    ('Zint (backend)', '2.16.0', 'BSD-3-Clause', 'lumibarcode.dll', 'zint.txt', 'https://github.com/zint/zint',
     NATIVE / 'barcode' / 'LICENSE'),
    ('zxing-cpp (readers)', '2.3.0', 'Apache-2.0', 'lumibarcode.dll', 'zxing-cpp.txt', 'https://github.com/zxing-cpp/zxing-cpp',
     NATIVE / 'barcode' / 'zxing-cpp' / 'LICENSE'),
    # --- lumithorvg.dll ---
    ('ThorVG', '1.0.7', 'MIT', 'lumithorvg.dll', 'thorvg.txt', 'https://www.thorvg.org', NATIVE / 'thorvg' / 'LICENSE'),
    ('RapidJSON (in ThorVG\'s Lottie loader)', 'ThorVG 1.0.7', 'MIT', 'lumithorvg.dll', 'rapidjson.txt',
     'https://rapidjson.org', NATIVE / 'thorvg' / 'src' / 'loaders' / 'lottie' / 'rapidjson' / 'LICENSE'),
    # --- lumimermaid.dll: the two its crates carry no text of (the crates themselves: --crates) ---
    ('ELK Layered port (merman-elk-layered)', '0.8.0', 'EPL-2.0', 'lumimermaid.dll', 'elk-EPL-2.0.txt',
     'https://github.com/Latias94/merman', PORT / 'licenses' / 'EPL-2.0.txt'),
    ('KaTeX fonts (ratex-katex-fonts)', '0.1.14', 'OFL-1.1', 'lumimermaid.dll', 'katex-fonts-OFL.txt',
     'https://github.com/KaTeX/katex-fonts', LUMIMD / 'katex-fonts-OFL.txt'),
    # --- lumishell.dll: the terminal panel (the owner's RataShell; its crates: --crates) ---
    ('RataShell (rata_shell)', '0.1.0', 'MIT', 'lumishell.dll', 'rata-shell.txt', 'https://github.com/civilian7/SCShell',
     RATASHELL / 'LICENSE'),
    # --- the help's pages (build-help.ps1; tools\help\requirements.txt) ---
    ('Material for MkDocs', '9.8.3', 'MIT', 'bin\\help\\* (도움말 페이지)', 'mkdocs-material.txt',
     'https://github.com/squidfunk/mkdocs-material', ROOT / 'tools' / 'licenses' / 'upstream' / 'mkdocs-material-LICENSE.txt'),
    ('Lunr.js', '2.3.9', 'MIT', 'bin\\help\\* (도움말 페이지)', 'lunr.txt',
     'https://github.com/olivernn/lunr.js', ROOT / 'tools' / 'licenses' / 'upstream' / 'lunr-LICENSE.txt'),
    ('lunr-languages', 'Material for MkDocs 9.8.3', 'MPL-1.1', 'bin\\help\\* (도움말 페이지)', 'lunr-languages.txt',
     'https://github.com/MihaiValentin/lunr-languages', ROOT / 'tools' / 'licenses' / 'upstream' / 'lunr-languages-LICENSE.txt'),
    # --- the database drivers (third_party\src\db, built by its build.ps1) and the client libraries beside them ---
    # a program of its own (third_party\src\upx): nothing of it is linked into lumi
    ('UPX', '5.3.1 (19d7042, unmodified; source: github.com/upx/upx, tag v5.3.1)', 'GPL-2.0-or-later WITH UPX-exception', 'lumiUPX.exe', 'upx.txt',
     'https://upx.github.io', ROOT / 'third_party' / 'src' / 'upx' / 'LICENSE-upx.txt'),
    ('SQLite', '3.53.4', 'Public domain', 'lumisqlite.dll', 'sqlite.txt', 'https://sqlite.org',
     (DB / 'sqlite3' / 'sqlite3.h', r'^\*\* 2001-09-15$', r'^\*{20,}$')),
    # --- Setup (source\setup): lumiStudio's own installer and uninstaller ---
    ('Inno Setup (parts of its source, changed)', '7.2.0-dev (52df957)', 'Inno Setup License', 'lumisetup.exe, unins000.exe', 'innosetup-source.txt',
     'https://jrsoftware.org/isinfo.php', ROOT / 'source' / 'setup' / 'LICENSE-InnoSetup.txt'),
    ('LZMA SDK (decoder)', '26.06', 'public domain', 'lumisetup.exe, unins000.exe', 'lzma-sdk.txt',
     'https://www.7-zip.org/sdk.html', ROOT / 'third_party' / 'src' / 'lzma' / 'lzma-sdk.txt'),
    ('SQLite3 Multiple Ciphers', '2.5.1', 'MIT', 'lumisqlite.dll', 'sqlite3mc.txt',
     'https://github.com/utelle/SQLite3MultipleCiphers', DB / 'sqlite3' / 'LICENSE-sqlite3mc.txt'),
    ('sqlite-vec', '0.1.9', 'MIT OR Apache-2.0 (MIT)', 'lumisqlite.dll', 'sqlite-vec.txt',
     'https://github.com/asg017/sqlite-vec', DB / 'sqlite3' / 'LICENSE-sqlite-vec-MIT.txt'),
    ('MeCab (mecab-ko-msvc)', 'mecab-ko-msvc', 'GPL OR LGPL-2.1 OR BSD-3-Clause (BSD-3-Clause)', 'lumisqlite.dll',
     'mecab.txt', 'https://github.com/Pusnow/mecab-ko-msvc', DB / 'sqlite3' / 'mecab' / 'BSD'),
    ('libpq (PostgreSQL)', '18.4', 'PostgreSQL', 'libpq.dll', 'libpq.txt', 'https://www.postgresql.org',
     DB / 'pgsql' / 'LICENSE-libpq.txt'),
    ('OpenSSL', '3.6.5', 'Apache-2.0', 'libssl-3-x64.dll, libcrypto-3-x64.dll (tlsbase.fpl, nettls.fpl, libpq.dll)', 'openssl.txt',
     'https://www.openssl.org', DB / 'pgsql' / 'LICENSE-openssl.txt'),
    ('MariaDB Connector/C', '3.4.11', 'LGPL-2.1',
     'libmariadb.dll, caching_sha2_password.dll',
     'mariadb-connector-c.txt', 'https://github.com/mariadb-corporation/mariadb-connector-c',
     DB / 'mysql' / 'third_party' / 'mariadb-connector-c' / 'COPYING.LIB'),
]
# crates with no text of their own: their license is in FIXED, or they are lumi's own code (its LICENSE)
COVERED = {'merman-elk-layered', 'genogram-audio'}
# crates whose package carries no text: the text from their repository (tools\licenses\upstream), a prefix of the
# crate's name -> the files
UPSTREAM_DIR = Path(__file__).resolve().parent / 'upstream'
UPSTREAM = {
    'ratex-': ['RaTeX-LICENSE.txt'],             # github.com/erweixin/RaTeX v0.1.14, LICENSE
    'selectors': ['MPL-2.0.txt'],                # servo/stylo has no file: Mozilla's text (mozilla.org/MPL/2.0)
}
# shipped, its origin not known yet
UNKNOWN = []

HEADINGS = {
    'ko': ('# 오픈소스 라이선스', 'lumiStudio 에 들어 있는 오픈소스와 그 라이선스입니다. 라이선스 전문은 이 문서와 같은 licenses 폴더에 있습니다.',
           '| 이름 | 판 | 라이선스 | 들어 있는 곳 | 전문 |', '## Rust 크레이트',
           'Rust 로 만든 DLL(lumimermaid.dll, lumishell.dll, lumiripgrep.dll, lumiaudio.dll)에 들어간 크레이트입니다. 전문은 rust-crates.txt 에 크레이트별로 모았습니다.',
           '| 크레이트 | 판 | 라이선스 | 들어 있는 곳 |', '## 확인 필요', '출처나 라이선스 전문을 아직 찾지 못한 것입니다.'),
    'en': ('# Open Source Licenses', 'The open-source software in lumiStudio and its licenses. The full texts are beside this document, in the licenses folder.',
           '| Name | Version | License | Where | Text |', '## Rust crates',
           'The crates in the DLLs made in Rust (lumimermaid.dll, lumishell.dll, lumiripgrep.dll, lumiaudio.dll). Their texts are in rust-crates.txt, crate by crate.',
           '| Crate | Version | License | Where |', '## To check', 'Not yet found: the origin or the license text.'),
}


def read_original(original):
    if isinstance(original, tuple):
        path, first, last = original
        lines = path.read_text(encoding='utf-8', errors='replace').splitlines()
        start = max(i for i, line in enumerate(lines) if re.search(first, line))
        end = next(i for i in range(start, len(lines)) if re.search(last, lines[i]))
        return '\n'.join(lines[start:end + 1]) + '\n'
    return original.read_text(encoding='utf-8', errors='replace')


def crates(metadata):
    """the crates lumimermaid.dll links: normal dependencies reachable from the root, no proc-macros"""
    packages = {p['id']: p for p in metadata['packages']}
    nodes = {n['id']: n for n in metadata['resolve']['nodes']}
    root = metadata['resolve']['root']
    seen, todo = set(), [root]
    while todo:
        current = todo.pop()
        for dep in nodes[current]['deps']:
            if not any(kind['kind'] is None for kind in dep['dep_kinds']):
                continue
            package = packages[dep['pkg']]
            if any('proc-macro' in target['kind'] for target in package['targets']):
                continue
            if dep['pkg'] not in seen:
                seen.add(dep['pkg'])
                todo.append(dep['pkg'])
    return sorted((packages[i] for i in seen), key=lambda p: (p['name'], p['version']))


def crate_texts(package):
    for prefix, files in UPSTREAM.items():
        if package['name'].startswith(prefix):
            return [f'--- {name} (upstream) ---\n' + (UPSTREAM_DIR / name).read_text(encoding='utf-8') for name in files]
    folder = Path(package['manifest_path']).parent
    names = [package['license_file']] if package.get('license_file') else []
    names += sorted(f.name for f in folder.iterdir() if re.match(r'(LICEN[SC]E|COPYING|NOTICE)', f.name, re.I))
    texts = []
    for name in dict.fromkeys(names):
        path = folder / name
        if path.is_file():
            texts.append(f'--- {name} ---\n' + path.read_text(encoding='utf-8', errors='replace'))
    return texts


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--crates', nargs='*', default=[])
    # the crates of the last run kept, the DLLs given added to them (one DLL's metadata at a time)
    parser.add_argument('--merge', action='store_true')
    args = parser.parse_args()

    OUT.mkdir(parents=True, exist_ok=True)
    written, missing = set(), [(name, where) for name, where in UNKNOWN]
    for name, version, license_, where, file, home, original in FIXED:
        path = original[0] if isinstance(original, tuple) else original
        if not path.exists():
            # the copy made from it on a machine that had it stays (one DLL's crates added here must not take the
            # other texts away); none yet: to check
            if (OUT / file).exists():
                written.add(file)
            else:
                missing.append((name, where))
            continue
        text = read_original(original)
        target = OUT / file
        if file in written:   # one text for two rows (brotli)
            continue
        target.write_text(text, encoding='utf-8', newline='\n')
        written.add(file)

    crate_rows_file = OUT / 'rust-crates.json'
    if args.crates:
        found = {}   # (name, version) -> [license, has text, [dlls], texts]
        if args.merge and crate_rows_file.exists():
            given = {pair.split('=', 1)[0] for pair in args.crates}
            old_texts = {}
            old_blocks = (OUT / 'rust-crates.txt').read_text(encoding='utf-8') if (OUT / 'rust-crates.txt').exists() else ''
            for block in re.split(r'(?m)^(?====== )', old_blocks):
                head = re.match(r'===== (\S+) (\S+) \(.*?\) =====\n\n', block)
                if head:
                    old_texts[(head.group(1), head.group(2))] = [block[head.end():].rstrip('\n')]
            for name, version, license_, has_text, dlls in json.loads(crate_rows_file.read_text(encoding='utf-8')):
                # a DLL given again: its old rows replaced by its new metadata
                kept = [dll for dll in dlls.split(', ') if dll and dll not in given]
                if kept:
                    found[(name, version)] = [license_, has_text, kept, old_texts.get((name, version), [])]
        for pair in args.crates:
            dll, json_path = pair.split('=', 1)
            metadata = json.loads(Path(json_path).read_text(encoding='utf-8'))
            for package in crates(metadata):
                key = (package['name'], package['version'])
                if key not in found:
                    texts = crate_texts(package)
                    found[key] = [package.get('license') or '', bool(texts), [], texts]
                found[key][2].append(dll)
        rows, blocks = [], []
        for (name, version), (license_, has_text, dlls, texts) in sorted(found.items()):
            rows.append([name, version, license_, has_text, ', '.join(dlls)])
            if texts:
                blocks.append(f'===== {name} {version} ({license_}) =====\n\n' + '\n'.join(texts))
        (OUT / 'rust-crates.txt').write_text('\n\n'.join(blocks), encoding='utf-8', newline='\n')
        crate_rows_file.write_text(json.dumps(rows, ensure_ascii=False, indent=1), encoding='utf-8', newline='\n')
    rows = json.loads(crate_rows_file.read_text(encoding='utf-8')) if crate_rows_file.exists() else []
    written |= {'rust-crates.txt', 'rust-crates.json'}
    for name, version, license_, has_text, dlls in rows:
        if not has_text and name not in COVERED:
            missing.append((f'{name} {version} ({license_})', dlls))

    for stale in OUT.iterdir():
        if stale.name not in written:
            stale.unlink()

    for code, suffix in (('ko', ''), ('en', '.en')):
        title, intro, head, crates_title, crates_intro, crates_head, check_title, check_intro = HEADINGS[code]
        lines = [title, '', intro, '', head, '|---|---|---|---|---|']
        for name, words, version, license_, where, file, home in SHIPPED:
            lines.append(f'| [{name}]({home}) ({words[code]}) | {version} | {license_} | {where} | {file} |')
        for name, version, license_, where, file, home, original in FIXED:
            if file in written:
                lines.append(f'| [{name}]({home}) | {version} | {license_} | {where} | {file} |')
        if rows:
            lines += ['', crates_title, '', crates_intro, '', crates_head, '|---|---|---|---|']
            lines += [f'| {name} | {version} | {license_} | {dlls} |' for name, version, license_, has_text, dlls in rows]
        if missing:
            lines += ['', check_title, '', check_intro, '']
            lines += [f'- {name} ({where})' for name, where in missing]
        (ROOT / 'docs' / f'open-source-licenses{suffix}.md').write_text('\n'.join(lines) + '\n', encoding='utf-8',
                                                                         newline='\n')
    print(len(written), 'texts,', len(rows), 'crates,', len(missing), 'to check')


if __name__ == '__main__':
    main()
