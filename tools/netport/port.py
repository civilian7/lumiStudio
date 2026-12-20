r"""SC's socket core (SC_SOURCE\Component\Socket\src: its FBSocket, FBSocket.Http and FBSocket.WebSocket
packages) into the platform as source\net\Net.* (2026-12-11: "socket 가져와서 포팅해", the core only). It takes
the place of the HTTP client and server over lumihttp.dll and lumihttpserver.dll.

  python -I tools\netport\port.py            copy the units, their SC core units renamed, into source\net
  python -I tools\netport\port.py --plan     the units and the SC names they use, nothing written

One-shot: it was run once. source\net has been edited by hand since (Net.Server's accessors, Net.HttpClient's
proxy, tools\netport\escape_keywords.py) - running it again overwrites those edits.

SC's sources are only read. The units keep their names (Net.*); the SC core units they use become the platform's
(System.*, as tools\vclport\names2.py and tools\dbport\port.py did).
"""
import io
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'source'
SOCKET = Path(os.environ.get('SC_SOURCE', 'SC')) / 'Component' / 'Socket'   # SC_SOURCE: SC's checkout
OUT = SOURCE / 'net'
PACKAGES = ['FBSocket', 'FBSocket.Http', 'FBSocket.WebSocket']

# SC's core units: the platform's (source\system)
CORE_UNITS = {
    'SCArray': 'System.ArrayUtils', 'SCCompress': 'System.Compress', 'SCCrypt': 'System.Crypt',
    'SCDateUtils': 'System.DateUtilsExt', 'SCDictionary': 'System.DictionaryExt',
    'SCHash.Base': 'System.Hash.Base', 'SCHash.Crypto': 'System.Hash.Crypto', 'SCHash.IO': 'System.Hash.IO',
    'SCHash.NonCrypto.CRC': 'System.Hash.NonCrypto.CRC',
    'SCIOUtils': 'System.IOUtilsExt', 'SCJson': 'System.Json', 'SCJsonHelpers': 'System.JsonHelpers',
    'SCJsonMapper': 'System.JsonMapper', 'SCLog': 'System.Log', 'SCRegEx': 'System.RegExExt',
    'SCSyncObjs': 'System.SyncObjsExt', 'SCTimerQueue': 'System.TimerQueue', 'SCUtils': 'System.Utils',
    'SCProcess': 'System.Process', 'SCXml.Dom': 'System.Xml.Dom', 'SCXml.Api': 'System.Xml.Api',
    'SCDllLoader': 'System.DllLoader', 'SCBase64': 'System.Base64', 'SCEncoding': 'System.EncodingDetect',
    'SCValue': 'System.Value', 'SCGlobal': 'System.Global', 'SCLang': 'System.Lang', 'SCEventBus': 'System.EventBus',
    'SCSettings': 'System.Settings', 'SCYaml': 'System.Yaml', 'SCCrashHooks': 'System.CrashHooks',
}

DECL = re.compile(r'^\s*([TIEP]\w+)\s*=\s*(?:packed\s+)?(class|interface|record|\(|set|type|array|procedure|'
                  r'function|reference|\^|[\w.<>, ]+\s*;)', re.I | re.M)
SC_NAME = re.compile(r'(?<![A-Za-z0-9_])([TIEP]SC[A-Z][A-Za-z0-9_]*)(?![A-Za-z0-9_])')
UNIT_IN = re.compile(r"([\w.]+) in '\.\.[\\/]src[\\/]")


def read(path):
    return io.open(path, encoding='utf-8-sig', errors='replace').read()


def units():
    result = []
    for package in PACKAGES:
        result += UNIT_IN.findall(read(SOCKET / 'packages' / f'{package}.dpk'))
    return result


def includes(names):
    """the include files the units take, and those these take"""
    found = set()
    todo = [f'{name}.pas' for name in names]
    while todo:
        for name in re.findall(r"\{\$I(?:NCLUDE)?\s+([^}\s]+)\s*\}", read(SOCKET / 'src' / todo.pop())):
            if name not in found:
                found.add(name)
                todo.append(name)
    return sorted(found)


# what the platform's compiler takes otherwise (unleashed mode): applied after the renames, file by file
FIXUPS = [
    # match, lock, defer are keywords: the identifiers escaped
    (r'(?<![&A-Za-z0-9_.])(Match|Lock|Defer|TryLock)(?=\s*[:(;,)\]=.<\[]|\s+(?:of|in|do|then)\b)', r'&\1'),
    (r'TParallel\.For', 'TParallel.&For'),
]


def fixup(text):
    return text


# the old HTTP units over lumihttp.dll and lumihttpserver.dll: gone with this port (their names free)
OLD_UNITS = ['Net.Http.Api', 'Net.Http.Fluent', 'Net.HttpServer.Api', 'Net.HttpServer', 'Net.Http.Client',
             'Net.Http.Server', 'Net.HttpServer.Auth']

# the units of source\net no package builds (SC's MCP, update, REST ... over the old HTTP): not looked at for clashes
UNBUILT_UNITS = ['Net.Http.Rest', 'Net.Http.Mcp']

# names by hand: where dropping SC clashes or says too little
BY_HAND = {
    # System.NetEncoding has Delphi's EHTTPException
    'ESCHttpException': 'EHttpStatusException',
    # Win32's TAcl (a security descriptor's)
    'TSCAcl': 'TIpAcl',
    # System.Win.ComObj's, Data.DB's
    'TSCConnectEvent': 'TSocketConnectEvent',
    'TSCDataEvent': 'TSocketDataEvent',
    # Vcl.CommandServer's
    'TSCLineConnection': 'TLineClientConnection',
    # Winsock's TSocket (a handle)
    'TSCSocket': 'TNetSocket',
    # System.Template's
    'TSCTemplate': 'THtmlTemplate',
    'TSCTemplateNode': 'THtmlTemplateNode',
    'TSCTemplateNodeKind': 'THtmlTemplateNodeKind',
    'TSCTemplateProgram': 'THtmlTemplateProgram',
    'TSCTemplateProgramRef': 'THtmlTemplateProgramRef',
    'ISCTemplateProgramRef': 'IHtmlTemplateProgramRef',
    # SCDictionary's (System.DictionaryExt)
    'ISCMap': 'IMap',
    'TSCSafeMap': 'TSafeMap',
    # only in a comment of Net.Validator: the name Net.JsonBind declares
    'TSCJsonBind': 'TJsonBind',
}


def declared(skip):
    names = {}
    for base, dirs, files in os.walk(SOURCE):
        dirs[:] = [d for d in dirs if d.lower() not in ('lang', 'highlighters', 'res', '__history')]
        for f in files:
            if f.lower().endswith(('.pas', '.inc')) and f[:-4] not in OLD_UNITS + UNBUILT_UNITS + skip:
                for m in DECL.finditer(read(os.path.join(base, f))):
                    names.setdefault(m.group(1).lower(), os.path.join(base, f))
    return names


def rename_maps():
    result = {}
    for name in ('rename-map.txt', 'rename-step3.txt'):
        for line in read(ROOT / 'tools' / 'screname' / name).splitlines():
            if line.startswith('#') or '	' not in line:
                continue
            old, new = line.split('	')[:2]
            result[old.strip().lower()] = new.strip()
    return result


def plan(unit_list):
    platform = declared(unit_list)
    ours = {}
    text = {}
    for name in unit_list:
        text[name] = read(SOCKET / 'src' / f'{name}.pas')
        for m in DECL.finditer(text[name]):
            ours.setdefault(m.group(1).lower(), m.group(1))
    # every identifier the sources use: a dropped name must not be one of them
    words = set()
    for body in text.values():
        words |= {w.lower() for w in re.findall(r'[A-Za-z_]\w*', body)}
    maps = rename_maps()
    names, clashes, unknown = {}, [], []
    used = set()
    for body in text.values():
        used |= set(SC_NAME.findall(body))
    for name in sorted(used):
        if name in BY_HAND:
            names[name] = BY_HAND[name]
            continue
        dropped = name[0] + name[3:]
        if name.lower() in ours:
            names[name] = dropped
            if dropped.lower() in platform:
                clashes.append((name, dropped, platform[dropped.lower()]))
            elif dropped.lower() in words:
                clashes.append((name, dropped, 'a name the sources use'))
        elif name.lower() in maps:
            names[name] = maps[name.lower()]
        elif dropped.lower() in platform:
            names[name] = dropped
        else:
            unknown.append(name)
    return names, clashes, unknown


# the platform's own in place of SC's (see its head)
KEEP = {'Net.Winsock.inc', 'zLib.inc'}


def port(unit_list, names):
    unit_re = re.compile(r'\b(' + '|'.join(re.escape(u) for u in sorted(CORE_UNITS, key=len, reverse=True)) +
                         r')\b(?!\.\w)')
    name_re = re.compile(r'(?<![A-Za-z0-9_])(' + '|'.join(re.escape(n) for n in sorted(names, key=len, reverse=True)) +
                         r')(?![A-Za-z0-9_])')
    for name in unit_list:
        text = read(SOCKET / 'src' / f'{name}.pas')
        text = unit_re.sub(lambda m: CORE_UNITS[m.group(1)], text)
        text = name_re.sub(lambda m: names[m.group(1)], text)
        text = fixup(text)
        text = text.replace('\r\n', '\n').replace('\n', '\r\n')
        (OUT / f'{name}.pas').write_bytes(b'\xef\xbb\xbf' + text.encode('utf-8'))
    for name in includes(unit_list):
        if name in KEEP:
            continue
        text = read(SOCKET / 'src' / name).replace('\r\n', '\n').replace('\n', '\r\n')
        (OUT / name).write_bytes(b'\xef\xbb\xbf' + text.encode('utf-8'))


def main():
    unit_list = units()
    names, clashes, unknown = plan(unit_list)
    if '--plan' in sys.argv:
        for name in unit_list:
            print('unit ', name)
        for old, new in sorted(names.items()):
            print(f'name  {old:40} {new}')
    for name, dropped, where in clashes:
        print(f'CLASH {name} -> {dropped}: {where}')
    for name in unknown:
        print(f'UNKNOWN {name}')
    if '--plan' in sys.argv:
        return
    if clashes or unknown:
        sys.exit('settle them in BY_HAND first')
    port(unit_list, names)
    print(f'{len(unit_list)} units -> {os.path.relpath(OUT, ROOT)}')


if __name__ == '__main__':
    main()
