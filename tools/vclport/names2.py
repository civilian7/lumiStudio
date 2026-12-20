r"""Step 1, the rest (2026-12-05, "vcl 폴더내의 파일들이 sc*로 시작함. 유닛명 모두 변경해"): every unit still named
SC* or UI.* gets its own name now - the merges (merge_units.py) come later, by these names.

- SCPlatformControls, Forms, StdCtrls, ExtCtrls are what Vcl.WinControls ... were (the compiler's -Ua aliases): those
  names, and no aliases;
- UI.X: Vcl.X where that is free, else Vcl.Base.X (the windowless base under Delphi's unit of that name);
- SCX: Vcl.X, a few by hand where Vcl.X is taken or says too little;
- source\net's SC units (the rtl package's): System.* or Net.* by what they are.

    python -I tools\vclport\names2.py           the table, and names that would clash
"""
import sys
from pathlib import Path
SOURCE = Path(__file__).resolve().parents[2] / 'source'

BY_HAND = {
    'SCProperty': 'Vcl.PropertyTypes',
    'SCPlatformControls': 'Vcl.WinControls', 'SCPlatformForms': 'Vcl.Forms', 'SCPlatformStdCtrls': 'Vcl.StdCtrls',
    'SCPlatformExtCtrls': 'Vcl.ExtCtrls',
    'SCBase': 'Vcl.Controls', 'SCDialogs': 'Vcl.CommonDialogs', 'SCEvents': 'Vcl.ControlEvents',
    'UI.Icons': 'Vcl.Icons', 'UI.Reg': 'Vcl.Reg', 'SCDbCtrls': 'Vcl.DataControls',
    # source\net (the rtl package)
    'SCBase64': 'System.Base64', 'SCDllLoader': 'System.DllLoader', 'SCEncoding': 'System.EncodingDetect',
    'SCJson': 'System.Json', 'SCJsonMapper': 'System.JsonMapper', 'SCLog': 'System.Log',
    'SCUtils': 'System.Utils', 'SCHttp.Api': 'Net.Http.Api', 'SCHttp.Client': 'Net.Http.Fluent',
    'SCHttpServer.Api': 'Net.HttpServer.Api', 'SCHttpServer': 'Net.HttpServer',
}


def table():
    stems = {p.stem for p in SOURCE.rglob('*.pas')}
    old = sorted(s for s in stems if s.startswith(('SC', 'UI.')) and (s[2:3].isupper() or s.startswith('UI.')))
    taken = {s.lower() for s in stems} - {s.lower() for s in old}
    names = {}
    for name in old:
        if name in BY_HAND:
            new = BY_HAND[name]
        elif name.startswith('UI.'):
            new = 'Vcl.' + name[3:]
            if new.lower() in taken or new.lower() in {v.lower() for v in BY_HAND.values()}:
                new = 'Vcl.Base.' + name[3:]
        else:
            new = 'Vcl.' + name[2:]
        names[name] = new
    return names, taken


if __name__ == '__main__':
    names, taken = table()
    news = [v.lower() for v in names.values()]
    for k, v in names.items():
        flag = ' CLASH' if v.lower() in taken or news.count(v.lower()) > 1 else ''
        if flag or '-v' in sys.argv:
            print('%-24s %s%s' % (k, v, flag))
    print(len(names), 'units')
    if '--apply' in sys.argv:
        import io, subprocess
        sys.path.insert(0, str(Path(__file__).parent))
        import rename_units
        changed = 0
        files = list(rename_units.files()) + [str(Path(__file__).parent / 'plan.py')]
        for path in files:
            text, enc = rename_units.read(path)
            if text is None:
                continue
            result, count = rename_units.convert(path, text, names)
            if result != text:
                changed += 1
                with io.open(path, 'w', encoding=enc, newline='') as f:
                    f.write(result)
        moves = []
        for p in SOURCE.rglob('*'):
            if p.is_file():
                for ext in ('.pas', '.dfm', '.res', '.rc', '.inc'):
                    if p.name.endswith(ext) and p.name[:-len(ext)] in names:
                        moves.append((p, p.with_name(names[p.name[:-len(ext)]] + ext)))
        for a, b in moves:
            subprocess.run(['git', 'mv', str(a), str(b)], cwd=SOURCE.parent, check=True)
        print('files changed', changed, 'renamed', len(moves))
