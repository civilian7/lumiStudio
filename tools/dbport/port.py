r"""SC's database units (SC_SOURCE\Component\db\src) into the platform as source\data\Data.Sql.* (2026-12-10:
"SC의 데이터베이스 지원 컴포넌트 이식 - TDatabase TQuery TTable"). The core only: the provider and connection
layer, the dialects, the drivers (SQLite, PostgreSQL, MySQL, Oracle, SQL Server over ODBC, ODBC), the memory
dataset and the components. The tools (ERD, query builder, REST, import/export ...) stay for later.

  python -I tools\dbport\port.py            copy, rename the units and the names, write source\data\Data.Sql.*
  python -I tools\dbport\port.py --plan     the unit and name tables only, with the names that would clash

SC's sources are only read. The unit names: SCX of the core -> the platform's (System.*, as tools\vclport\names2.py
did), the database units -> Data.Sql.*. The names: SC dropped (TSCFoo -> TFoo) as tools\screname did, by hand where
that clashes.
"""
import io
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'source'
SC = Path(os.environ.get('SC_SOURCE', 'SC')) / 'Component'   # SC_SOURCE: SC's checkout
SC_DB = SC / 'db' / 'src'
OUT = SOURCE / 'data'

# the database units ported, by their new names
DB_UNITS = {
    'SCDatabaseProvider': 'Data.Sql.Provider',
    'SCBaseProvider': 'Data.Sql.BaseProvider',
    'SCBlobLazyHelper': 'Data.Sql.BlobLazy',
    'SCConnection.Base': 'Data.Sql.Connection.Base',
    'SCConnection.Common': 'Data.Sql.Connection.Common',
    'SCConnection.Pool': 'Data.Sql.Connection.Pool',
    'SCDatabaseManager': 'Data.Sql.Manager',
    'SCDb.Components': 'Data.Sql.Components',
    'SCDialectVersionPolicy': 'Data.Sql.DialectVersion',
    'SCGenericDialect': 'Data.Sql.Dialect.Generic',
    'SCMemoryDataSet': 'Data.Sql.MemoryDataSet',
    'SCMyBatis': 'Data.Sql.MyBatis',
    'SCQueryResult': 'Data.Sql.QueryResult',
    'SCSchemaCache': 'Data.Sql.SchemaCache',
    'SCSQLUpsertBuilder': 'Data.Sql.UpsertBuilder',
}
for driver, new in (('SQLite3', 'SQLite'), ('PostgreSQL', 'PostgreSQL'), ('MySQL', 'MySQL'), ('Oracle', 'Oracle'),
                    ('Mssql', 'SQLServer'), ('Odbc', 'Odbc')):
    for part in ('Api', 'Types', 'Connection', 'Database', 'Dialect', 'Provider', 'Query', 'Export', 'Meta'):
        if (SC_DB / f'SC{driver}.{part}.pas').exists():
            DB_UNITS[f'SC{driver}.{part}'] = f'Data.Sql.{new}.{part}'

# SC's core units: the platform has them (source\system)
CORE_UNITS = {
    'SCBase64': 'System.Base64', 'SCDllLoader': 'System.DllLoader', 'SCEncoding': 'System.EncodingDetect',
    'SCJson': 'System.Json', 'SCJsonMapper': 'System.JsonMapper', 'SCLog': 'System.Log',
    'SCUtils': 'System.Utils', 'SCDictionary': 'System.DictionaryExt', 'SCValue': 'System.Value',
    'SCGlobal': 'System.Global', 'SCCompactStore': 'System.CompactStore', 'SCSettings': 'System.Settings',
    'SCSyncObjs': 'System.SyncObjsExt', 'SCLang': 'System.Lang', 'SCEventBus': 'System.EventBus',
    'SCShellContext': 'System.ShellContext', 'SCRouter': 'System.Router', 'SCCrashHooks': 'System.CrashHooks',
    'SCXml.Api': 'System.Xml.Api', 'SCXml.Dom': 'System.Xml.Dom', 'SCYaml': 'System.Yaml',
}

# names by hand: where dropping SC clashes or says too little
BY_HAND = {
    'TSCDataSource': None,          # an empty subclass of Data.DB's TDataSource: gone, TDataSource itself
    # Data.DB has these names (Delphi's too)
    'TSCMasterDataLink': 'TQueryMasterLink',
    'TSCBlobData': 'TSqlBlobData',
    'TSCUpdateStatus': 'TRowUpdateStatus',
    'TSCUpdateStatusSet': 'TRowUpdateStatusSet',
    # the memory dataset under its own name (Data.DB's TDataSet is the base)
    'TSCCustomDataSet': 'TCustomMemoryDataSet',
    'TSCDataSet': 'TMemoryDataSet',
    # names other units of the platform have
    'TSCChangeKind': 'TRowChangeKind',
    'TSCSortKey': 'TDataSetSortKey',
    'TSCFilterNode': 'TDataSetFilterNode',
    'TSCFilterNodeKind': 'TDataSetFilterNodeKind',
    'TSCRow': 'TMemoryRow',
    # generic ones (the declaration pattern does not read 'Name<T> =')
    'TSCRouter': 'TRouter',
    'TSCSchemaLoader': 'TSchemaLoader',
    # Delphi's BDE name (Bde.DBTables): Data.DB's FPC TDatabase family is taken out for it
    'TSCDatabase': 'TDatabase',
}

DECL = re.compile(r'^\s*([TIEP]\w+)\s*=\s*(?:packed\s+)?(class|interface|record|\(|set\b|type\b|array|procedure|'
                  r'function|reference|\^|[\w.<>, ]+\s*;)', re.I | re.M)
SC_NAME = re.compile(r'(?<![A-Za-z0-9_])([TIEP]SC[A-Z][A-Za-z0-9_]*)(?![A-Za-z0-9_])')


def read(path):
    return io.open(path, encoding='utf-8-sig', errors='replace').read()


def declared(folders):
    names = {}
    for folder in folders:
        for base, dirs, files in os.walk(folder):
            dirs[:] = [d for d in dirs if d.lower() not in ('lang', 'highlighters', 'res', '__history')]
            for f in files:
                if f.lower().endswith(('.pas', '.inc')):
                    for m in DECL.finditer(read(os.path.join(base, f))):
                        names.setdefault(m.group(1).lower(), os.path.join(base, f))
    return names


def rename_maps():
    result = {}
    for name in ('rename-map.txt', 'rename-step3.txt'):
        path = ROOT / 'tools' / 'screname' / name
        for line in read(path).splitlines():
            if line.startswith('#') or '\t' not in line:
                continue
            old, new = line.split('\t')[:2]
            result[old.strip().lower()] = new.strip()
    return result


def plan():
    platform = declared([SOURCE])
    ours = {}
    for old in DB_UNITS:
        for m in DECL.finditer(read(SC_DB / f'{old}.pas')):
            ours.setdefault(m.group(1).lower(), m.group(1))
    maps = rename_maps()
    ours_cased = set(ours.values())
    platform_cased = {k for k in platform}
    used = set()
    for old in DB_UNITS:
        used |= set(SC_NAME.findall(read(SC_DB / f'{old}.pas')))
    names, clashes, unknown = {}, [], []
    for name in sorted(used):
        if name == 'ESCAPE':
            continue
        if name in BY_HAND:
            names[name] = BY_HAND[name]
            continue
        if name.lower() not in ours and (name[0] + name[3:]).lower() not in platform_cased and name.lower() not in maps:
            # in a comment only (TSCNav*, TSCDB ...): left as it is
            continue
        dropped = name[0] + name[3:]
        if name.lower() in maps:
            names[name] = maps[name.lower()]
        elif name.lower() in ours:
            names[name] = dropped
            if dropped.lower() in platform and not platform[dropped.lower()].startswith(str(OUT / 'Data.Sql.')):
                clashes.append((name, dropped, platform[dropped.lower()]))
        elif dropped.lower() in platform:
            names[name] = dropped
        else:
            unknown.append(name)
    return names, clashes, unknown


# what the platform's compiler takes otherwise (unleashed mode): applied after the renames, file by file
FIXUPS = [
    # match is a keyword (pattern matching): the method's name escaped
    (r'(?<![&A-Za-z0-9_])Match(?![A-Za-z0-9_])', '&Match'),
    # Delphi's TParallel.For: the keyword escaped as System.Threading declares it
    (r'TParallel\.For', 'TParallel.&For'),
]


def fixup(text):
    for pattern, replacement in FIXUPS:
        text = re.sub(pattern, replacement, text)
    return text


def port(names):
    unit_names = dict(DB_UNITS)
    unit_names.update(CORE_UNITS)
    unit_re = re.compile(r'\b(' + '|'.join(re.escape(u) for u in sorted(unit_names, key=len, reverse=True)) +
                         r')\b(?!\.\w)')
    gone = [n for n, v in names.items() if v is None]
    name_re = re.compile(r'(?<![A-Za-z0-9_])(' + '|'.join(re.escape(n) for n in sorted(names, key=len, reverse=True)) +
                         r')(?![A-Za-z0-9_])')
    for old, new in DB_UNITS.items():
        text = read(SC_DB / f'{old}.pas')
        text = unit_re.sub(lambda m: unit_names[m.group(1)], text)
        for name in gone:
            # its declaration line goes; the uses become the platform's name
            text = re.sub(r'^\s*' + name + r'\s*=\s*class\([^)]*\)\s*;?[^\n]*\n', '', text, flags=re.M)
        text = name_re.sub(lambda m: names[m.group(1)] or {'TSCDataSource': 'TDataSource'}[m.group(1)], text)
        text = fixup(text)
        text = text.replace('\r\n', '\n').replace('\n', '\r\n')
        (OUT / f'{new}.pas').write_bytes(b'\xef\xbb\xbf' + text.encode('utf-8'))


def main():
    names, clashes, unknown = plan()
    if '--plan' in sys.argv:
        for old, new in sorted(DB_UNITS.items()):
            print(f'unit  {old:30} {new}')
        for old, new in sorted(names.items()):
            print(f'name  {old:40} {new}')
    for name, dropped, where in clashes:
        print(f'CLASH {name} -> {dropped}: {os.path.relpath(where, ROOT)}')
    for name in unknown:
        print(f'UNKNOWN {name}')
    if '--plan' not in sys.argv:
        if clashes:
            sys.exit('clashes: settle them in BY_HAND first')
        port(names)
        print(f'{len(DB_UNITS)} units -> {os.path.relpath(OUT, ROOT)}')


if __name__ == '__main__':
    main()
