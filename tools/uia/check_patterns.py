"""The UI Automation patterns a control advertises (UIAPatterns) against what it implements: an advertised pattern whose
  method does nothing makes a client believe in a capability that fails.  Static, over source\\**\\*.pas.
  Rules (a method is "empty" when its body is only comments, or Result := nil/False/0/''):
    upText                  never (Vcl.UIAProvider does not serve it)
    upInvoke                UIAInvoke is not empty
    upToggle                UIAToggle is not empty
    upValue                 UIASetValue is not empty, or UIAReadOnly is True
    upRangeValue            UIARange is not empty
    upSelection(Item)       UIAElements is not empty, or UIASelectSelf / UIAElementSelect is not empty
    upGrid, upGridItem      UIAElements is not empty
    upExpandCollapse        UIAExpandSelf or UIAElementExpand is not empty
  The methods are looked up in the class, then up its ancestors; a class whose descendants supply the method passes.
  python -X utf8 tools\\uia\\check_patterns.py"""
import re, sys, pathlib
root = pathlib.Path(__file__).resolve().parents[2] / 'source'
decl = re.compile(r'^\s*(T\w+)\s*=\s*class\s*\(\s*([^)]*)\)', re.M)
parents, methods, texts = {}, {}, {}
for f in root.rglob('*.pas'):
    t = f.read_text(encoding='utf-8-sig', errors='replace')
    for m in decl.finditer(t):
        parents.setdefault(m.group(1), [p.strip().split('.')[-1] for p in m.group(2).split(',')])
    for m in re.finditer(r'^(?:function|procedure)\s+(T\w+)\.(UIA\w+)\b[^;]*;\s*\n(.*?)^end;', t, re.M | re.S):
        body = m.group(3)
        begin = body.find('begin')
        methods[(m.group(1), m.group(2))] = body[begin + 5:] if begin >= 0 else body

def strip_comments(s):
    s = re.sub(r'\{[^}]*\}', '', s)
    s = re.sub(r'\(\*.*?\*\)', '', s, flags=re.S)
    return re.sub(r'//[^\n]*', '', s)

def body_of(cls, name, seen=None):
    seen = seen or set()
    if cls in seen:
        return None
    seen.add(cls)
    if (cls, name) in methods:
        return strip_comments(methods[(cls, name)])
    for p in parents.get(cls, []):
        r = body_of(p, name, seen)
        if r is not None:
            return r
    return None

def descendants_define(cls, name):
    # an abstract base (a drop-down's content) advertises what the classes derived from it supply
    def derives(child, seen=()):
        return child != cls and (cls in parents.get(child, []) or any(
            derives(p, seen + (child,)) for p in parents.get(child, []) if p not in seen))
    return any(m == name and derives(c) for (c, m), b in methods.items() if not empty(strip_comments(b)))

def empty(body):
    if body is None:
        return True
    s = re.sub(r'\s+', '', body)
    return s in ('', 'Result:=nil;', 'Result:=False;', "Result:='';", 'Result:=0;', 'Result:=utOff;')

needs = {'Selection': ['UIAElements'], 'SelectionItem': ['UIAElements'], 'Grid': ['UIAElements'], 'GridItem': ['UIAElements'],
         'ExpandCollapse': ['UIAElementExpand'], 'RangeValue': ['UIARange'], 'Invoke': ['UIAInvoke'], 'Toggle': ['UIAToggle'],
         'Value': ['UIASetValue']}
problems = []
for (cls, name), raw in sorted(methods.items()):
    if name != 'UIAPatterns':
        continue
    advertised = set(re.findall(r'\bup(\w+)\b', strip_comments(raw)))
    def check(pattern, ok, why):
        if pattern in advertised and not ok and not any(descendants_define(cls, n) for n in needs.get(pattern, [])):
            problems.append(f'{cls}: advertises up{pattern}, but {why}')
    check('Text', False, 'Vcl.UIAProvider has no Text pattern')
    check('Invoke', not empty(body_of(cls, 'UIAInvoke')), 'UIAInvoke does nothing')
    check('Toggle', not empty(body_of(cls, 'UIAToggle')), 'UIAToggle does nothing')
    readonly = re.sub(r'\s+', '', body_of(cls, 'UIAReadOnly') or '') == 'Result:=True;'
    check('Value', not empty(body_of(cls, 'UIASetValue')) or readonly, 'UIASetValue does nothing and it is not read-only')
    check('RangeValue', not empty(body_of(cls, 'UIARange')), 'UIARange returns nothing')
    elements = not empty(body_of(cls, 'UIAElements'))
    selecting = elements or not empty(body_of(cls, 'UIASelectSelf')) or not empty(body_of(cls, 'UIAElementSelect'))
    check('Selection', selecting, 'no elements and nothing to select')
    check('SelectionItem', selecting, 'no elements and nothing to select')
    check('Grid', elements, 'UIAElements returns nothing')
    check('GridItem', elements, 'UIAElements returns nothing')
    check('ExpandCollapse', not empty(body_of(cls, 'UIAExpandSelf')) or not empty(body_of(cls, 'UIAElementExpand')),
          'nothing expands')
for line in problems:
    print(line)
print(f'{len([1 for k in methods if k[1] == "UIAPatterns"])} controls advertise patterns, {len(problems)} do not keep them')
sys.exit(1 if problems else 0)
