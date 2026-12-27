"""Similarity gate for the network-layer rewrite.

How much of a new unit's code also stands in a set of reference sources (the old units, the upstream library)?
Lines are normalised first, so that renaming a file, re-indenting it or rewriting its comments changes nothing:

  - comments ({ }, (* *), //) and string contents are removed
  - case and all whitespace are dropped
  - lines that say nothing on their own are not counted: begin/end/else/try/finally..., a lone identifier,
    anything shorter than MIN_CHARS after normalising

A single line proves little ("Result := False;" is in every unit), so what is looked up is a run of RUN counted
lines in a row; a line counts as shared when it belongs to at least one run that the references also have.
With --run 1 single lines are looked up (the noise of unrelated code is then 10 to 20 percent).

    python -I tools/netsim/netsim.py --new <file-or-folder>... --ref <file-or-folder>... [--limit 10] [--run 3] [--show 20]

Prints, for each new file, the share of its counted lines that are found in the references, and exits 1 if any file
is over --limit percent.  docs\\design\\net-rewrite\\00-overview.md, section 8.
"""
import argparse
import os
import re
import sys

MIN_CHARS = 12
TRIVIAL = re.compile(
    r'^(begin|end|else|try|finally|except|repeat|then|do|var|const|type|interface|implementation|initialization|'
    r'finalization|public|private|protected|published|strictprivate|strictprotected|inherited|exit|break|continue|'
    r'uses|of|record|class)?[;.,]?$')


def strip_comments(text):
    out = []
    i = 0
    n = len(text)
    while i < n:
        c = text[i]
        if c == "'":
            j = i + 1
            while j < n:
                if text[j] == "'":
                    if j + 1 < n and text[j + 1] == "'":
                        j += 2
                        continue
                    break
                if text[j] == '\n':
                    break
                j += 1
            out.append("''")
            i = j + 1
        elif c == '{':
            j = text.find('}', i + 1)
            j = n if j < 0 else j
            out.append('\n' * text.count('\n', i, j))
            i = j + 1
        elif text.startswith('(*', i):
            j = text.find('*)', i + 2)
            j = n if j < 0 else j
            out.append('\n' * text.count('\n', i, j))
            i = j + 2
        elif text.startswith('//', i):
            j = text.find('\n', i)
            i = n if j < 0 else j
        else:
            out.append(c)
            i += 1
    return ''.join(out)


def counted_lines(path):
    with open(path, encoding='utf-8', errors='replace') as handle:
        text = strip_comments(handle.read())
    lines = []
    for number, raw in enumerate(text.split('\n'), 1):
        line = re.sub(r'\s+', '', raw).lower()
        if len(line) < MIN_CHARS or TRIVIAL.match(line):
            continue
        lines.append((number, line))
    return lines


def sources(paths):
    for path in paths:
        if os.path.isdir(path):
            for folder, _, names in os.walk(path):
                for name in names:
                    if name.lower().endswith(('.pas', '.inc', '.fpr', '.pp')):
                        yield os.path.join(folder, name)
        else:
            yield path


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--new', nargs='+', required=True)
    parser.add_argument('--ref', nargs='+', required=True)
    parser.add_argument('--limit', type=float, default=10.0)
    parser.add_argument('--run', type=int, default=3, help='lines in a row that must be found together')
    parser.add_argument('--show', type=int, default=0, help='print this many matching lines of each file')
    args = parser.parse_args()

    new_files = sorted(set(os.path.abspath(p) for p in sources(args.new)))
    reference = set()
    for path in sources(args.ref):
        if os.path.abspath(path) in new_files:
            continue
        texts = [line for _, line in counted_lines(path)]
        for start in range(len(texts) - args.run + 1):
            reference.add('\n'.join(texts[start:start + args.run]))

    over = False
    total_lines = 0
    total_hits = 0
    for path in new_files:
        lines = counted_lines(path)
        shared = [False] * len(lines)
        for start in range(len(lines) - args.run + 1):
            if '\n'.join(line for _, line in lines[start:start + args.run]) in reference:
                for offset in range(args.run):
                    shared[start + offset] = True
        hits = [pair for pair, is_shared in zip(lines, shared) if is_shared]
        share = 100.0 * len(hits) / len(lines) if lines else 0.0
        total_lines += len(lines)
        total_hits += len(hits)
        mark = ''
        if share > args.limit:
            over = True
            mark = '  OVER'
        print('%6.1f%%  %5d/%-5d  %s%s' % (share, len(hits), len(lines), os.path.basename(path), mark))
        for number, line in hits[:args.show]:
            print('          %5d  %s' % (number, line[:100]))

    if total_lines:
        print('%6.1f%%  %5d/%-5d  all' % (100.0 * total_hits / total_lines, total_hits, total_lines))
    return 1 if over else 0


if __name__ == '__main__':
    sys.exit(main())
