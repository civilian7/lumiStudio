"""The file types the installers register (LumiStudioInstaller.pas; lumi.iss) are the ones Tools > Options does:
extension, ProgID, icon and the name in both languages. Only the sources are read.

python -I tests\\installer\\filetypes.py"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
sys.stdout.reconfigure(encoding='utf-8', errors='replace')


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


def ide_types():
    """FileAssociations (IdeSettings.pas): extension -> (ProgID, icon, Korean name, English name)"""
    constants = dict(re.findall(r"^\s*(\w+FileExtension) = '([^']+)';", read('tools/common/LumiProjectFile.pas'), re.M))
    korean = dict(re.findall(r"^\s*(SFileType\w+) = '([^']+)';", read('source/ide/IdeStrings.pas'), re.M))
    english = dict(re.findall(r'^IdeStrings\.(SFileType\w+)=(.+?)\s*$', read('source/ide/data/lang/en/ide.lang'), re.M))
    source = read('source/ide/IdeSettings.pas')
    body = source[source.rindex('function FileAssociations'):]
    body = body[:body.index('end;')]
    found = re.findall(r"TFileAssocSpec\.Make\(([^,]+), '([^']+)', SRes\(@(\w+)\), (-?\d+)\)", body)
    if len(found) != body.count('TFileAssocSpec.Make('):
        sys.exit('FileAssociations: a line filetypes.py cannot read')
    return {(name.strip("'") if name.startswith("'") else constants[name]): (prog_id, icon, korean[text], english[text])
            for name, prog_id, text, icon in found}


def setup_types():
    """LumiStudioInstaller.pas: extension -> (ProgID, icon, Korean name, English name), and each type's task"""
    source = read('tools/installer/setup/LumiStudioInstaller.pas')
    rows = re.findall(r"\(Extension: '(\w+)'; ProgId: '([^']+)'; Icon: (-?\d+); Korean: '([^']+)'; English: '([^']+)'; "
                      r"Task: (\w+)\)", source)
    if len(rows) != source.count('(Extension: '):
        sys.exit('LumiStudioInstaller.pas: a line filetypes.py cannot read')
    tasks = dict(re.findall(r"^  (\w+Task) = '(\w+)';", source, re.M))
    texts = {tasks[name]: re.findall(r"'([^']*)'", body)
             for name, body in re.findall(r"^  AddTask\((\w+), InLanguage\((.*?)\),\s", source, re.M | re.S)}
    return ({'.' + ext: ('LumiStudio.' + prog_id, icon, korean, english) for ext, prog_id, icon, korean, english, task in rows},
            {'.' + ext: tasks[task] for ext, prog_id, icon, korean, english, task in rows}, texts)


def installer_types():
    """lumi.iss: the same, and each type's task"""
    script = read('tools/installer/lumi.iss')

    def column(name):
        return re.findall(r'"([^"]*)"', re.search(r'^#dim ' + name + r'\[\d+\] \{(.*)\}', script, re.M).group(1))

    messages = dict(re.findall(r'^(\w+\.\w+)=(.+?)\s*$', script, re.M))
    rows = list(zip(column('TypeExt'), column('TypeId'), column('TypeIcon'), column('TypeName'), column('TypeTask'),
                    strict=True))
    if len(rows) != int(re.search(r'^#define TypeCount (\d+)', script, re.M).group(1)):
        sys.exit('lumi.iss: TypeCount is not the number of types')
    types = {ext: (prog_id, icon, messages['korean.' + name], messages['english.' + name])
             for ext, prog_id, icon, name, task in rows}
    return types, {ext: task for ext, prog_id, icon, name, task in rows}, messages


ide = ide_types()
installer, tasks, messages = installer_types()
wrong = []
for extension in sorted(set(ide) | set(installer)):
    if ide.get(extension) != installer.get(extension):
        wrong.append(f'{extension}: IdeSettings {ide.get(extension)}, lumi.iss {installer.get(extension)}')
# .pas alone has a task of its own; a task's text names its types
for extension, task in tasks.items():
    if task != ('pasfiles' if extension == '.pas' else 'lumifiles'):
        wrong.append(f'{extension}: task {task}')
    text = 'OpenPasFiles' if task == 'pasfiles' else 'OpenLumiFiles'
    for language in ('korean', 'english'):
        if not re.search(re.escape(extension) + r'\b', messages[f'{language}.{text}']):
            wrong.append(f'{extension}: not in {language}.{text}')
setup, setup_tasks, texts = setup_types()
for extension in sorted(set(ide) | set(setup)):
    if ide.get(extension) != setup.get(extension):
        wrong.append(f'{extension}: IdeSettings {ide.get(extension)}, LumiStudioInstaller {setup.get(extension)}')
for extension, task in setup_tasks.items():
    if task != tasks.get(extension):
        wrong.append(f'{extension}: task {task} in LumiStudioInstaller')
    for text in texts[task][:2]:
        if not re.search(re.escape(extension) + r'\b', text):
            wrong.append(f'{extension}: not in "{text}"')
print('\n'.join(wrong) if wrong else f'FILE TYPES OK ({len(ide)})')
sys.exit(1 if wrong else 0)
