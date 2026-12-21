r"""The one table of the UI unification (docs\design\vcl-unification.md): every unit of source\vcl, source\vcl
and source\vcl -> the unit it becomes. Several units into one name = merged into that unit.

Rules (2026-12-05, the user's decisions):
- what shows (controls, forms, graphics) is Vcl.*: a control Delphi has goes into Delphi's unit (Vcl.StdCtrls,
  Vcl.ExtCtrls, Vcl.ComCtrls ...); one Delphi does not have gets a unit of its own, SC dropped (SCKanban ->
  Vcl.Kanban);
- what does not show takes the namespace of its use: System.* (core), Net.* (net), Data.* (export, excel),
  System.Script.* (QuickJS) ...;
- no SC prefix on units or types (TSCForm -> TForm: same names in a hierarchy are merged into one class).

    python -I tools\vclport\plan.py            print the plan: target <- sources, and the checks
"""
import re, sys
from collections import defaultdict
from pathlib import Path

SOURCE = Path(__file__).resolve().parents[2] / 'source'

# Delphi's units (and a few of the platform's own groups): the units merged into each
GROUPS = {
    'Vcl.WinControls': ['Vcl.Base.Controls', 'Vcl.WinControls', 'Vcl.Controls', 'Vcl.UITypes', 'Vcl.ControlEvents', 'Vcl.InputStyle',
                     'Vcl.ClickEffect', 'Vcl.Ime', 'Vcl.HintWindow', 'Vcl.Blink', 'Vcl.PropertyTypes'],
    'Vcl.Forms': ['Vcl.Base.Forms', 'Vcl.Forms', 'Vcl.Form', 'Vcl.Frame', 'Vcl.MainForm', 'Vcl.FormContainer',
                  'Vcl.ScrollBox', 'Vcl.DataModule', 'Vcl.CaptionButton'],
    'Vcl.Graphics': ['Vcl.Graphics', 'Vcl.Base.Graphics', 'Vcl.Canvas', 'Vcl.Color', 'Vcl.Glyphs'],
    'Vcl.Direct2D': ['SCDirect2D', 'SCD2DBitmap', 'SCD2DHwnd', 'SCD2DMissing'],
    'Vcl.StdCtrls': ['Vcl.StdCtrls', 'Vcl.Labels', 'Vcl.Buttons', 'Vcl.ButtonTypes', 'Vcl.ButtonRender', 'Vcl.Edit',
                     'Vcl.EditMenu', 'Vcl.EditTarget', 'Vcl.Memo', 'Vcl.CheckControls', 'Vcl.ComboBox', 'Vcl.ListBox',
                     'Vcl.RangeControls', 'Vcl.ScrollBarRenderer'],
    'Vcl.ExtCtrls': ['Vcl.Base.StdCtrls', 'Vcl.Base.ExtCtrls', 'Vcl.ExtCtrls', 'Vcl.Panel', 'Vcl.Bevel', 'Vcl.Shape',
                     'Vcl.PaintBox', 'Vcl.ImageBox', 'Vcl.Splitter', 'Vcl.RadioGroup', 'Vcl.FlowPanel', 'Vcl.GridPanel',
                     'Vcl.TrayIcon', 'Vcl.ColorButton', 'Vcl.Line'],
    'Vcl.ComCtrls': ['Vcl.PageControl', 'Vcl.TabControl', 'Vcl.TabStyleRenderer', 'Vcl.TabDocument', 'Vcl.TreeView',
                     'Vcl.ListView', 'Vcl.StatusBar', 'Vcl.DateTimePicker', 'Vcl.MonthCalendar', 'Vcl.CalendarOptions',
                     'Vcl.UpDown', 'Vcl.Animate', 'Vcl.RichText'],
    'Vcl.Menus': ['Vcl.Menus', 'Vcl.Bar', 'Vcl.BarBase', 'Vcl.Bar.Popup', 'Vcl.Bar.Floating', 'Vcl.BarContainer',
                  'Vcl.BarCustomize'],
    'Vcl.Dialogs': ['Vcl.Dialogs', 'Vcl.Base.Dialogs', 'Vcl.CommonDialogs', 'Vcl.MessageDialog', 'Vcl.TaskDialog', 'Vcl.InputBox',
                    'Vcl.InputDialog', 'Vcl.ColorDialog', 'Vcl.FontDialog', 'Vcl.PrintDialog', 'Vcl.PrinterSetupDialog',
                    'Vcl.DialogService', 'Vcl.SelectDirectory'],
    'Vcl.Mask': ['SCMaskEdit', 'SCRegexMask'],
    'Vcl.Samples.Spin': ['SCSpinEdit'],
    'Vcl.ButtonGroup': ['SCButtonGroup'],
    'Vcl.Grids': ['Vcl.Grid', 'Vcl.GridSelection', 'Vcl.GridUndo', 'Vcl.GridStyleRules', 'Vcl.GroupTitleRenderer'],
    'Vcl.ValEdit': ['SCValueListEditor'],
    'Vcl.DBCtrls': ['Vcl.DBCtrls', 'Vcl.DataControls', 'Vcl.DbExtraCtrls', 'Vcl.DbMoreCtrls', 'Vcl.DbValueCtrls', 'Vcl.DbListCtrls',
                    'Vcl.DbLookupCombo', 'Vcl.DbNavigator', 'Vcl.DbFieldControls', 'Vcl.DbFieldLink', 'Vcl.DbMapping',
                    'Vcl.DbMarkdownEditor', 'Vcl.DbBoardCtrls'],
    'Vcl.DBGrids': ['SCDbGrid', 'SCDbBandGrid', 'SCDbVerticalGrid', 'SCDbTreeList'],
    'Vcl.ActnList': ['Vcl.ActnList', 'Vcl.ActionList', 'Vcl.ItemAction', 'Vcl.ActionTargets'],
    'Vcl.StdActns': ['SCActions', 'SCStdCommands'],
    'Vcl.ImgList': ['Vcl.ImgList', 'SCImageList'],
    'Vcl.Clipbrd': ['Vcl.Clipbrd', 'Vcl.Clipboard'],
    'Vcl.Printers': ['Vcl.Printers', 'SCPrint', 'SCPrintD2D'],
    'Vcl.Shell.ShellCtrls': ['Vcl.Shell.ShellCtrls', 'SCShellCore', 'SCShellTreeView', 'SCShellListView',
                             'SCShellTreeComboBox'],
    'Vcl.Styles': ['Vcl.Styles', 'Vcl.Style', 'Vcl.StyleDefaults'],
    'Vcl.Themes': ['SCPlatformTheme', 'SCTheme'],
    'Vcl.WinXCtrls': ['SCSwitch', 'SCSearchBox', 'SCSpinner'],
    'Vcl.Tabs': ['SCTabSet'],
    'Vcl.Touch.Keyboard': ['SCVirtualKeyboard'],
    'Vcl.Edge': ['SCWebView'],
    'Vcl.TitleBarCtrls': ['SCCaptionBar'],
    'Vcl.ToolWin': ['Vcl.ToolWin'],
    'Vcl.AppEvnts': ['Vcl.AppEvnts'],
    'Vcl.Svg': ['SCSvg', 'SCSvgBuilder', 'SCSvgCanvas', 'SCSvgGraphic'],
    # the platform's own (UI.* without a Delphi counterpart)
    'Vcl.Automation': ['Vcl.Automation', 'Vcl.UIAProvider', 'Vcl.UIAutomation'],
    'Vcl.Commands': ['Vcl.Commands', 'Vcl.Command', 'Vcl.CommandList'],
    'Vcl.Designer': ['UI.Designer'],
    'Vcl.FormFile': ['UI.FormFile'],
    'Vcl.Settings': ['Vcl.Settings', 'Vcl.SettingsModel'],
    'Vcl.Rtti': ['UI.Rtti'],
    'Vcl.Events': ['UI.Events'],
    'Vcl.Jobs': ['UI.Jobs'],
    'Vcl.Timers': ['UI.Timers'],
    'Vcl.CommandLine': ['UI.CommandLine'],
    'Vcl.CommandServer': ['UI.CommandServer'],
    'Vcl.IdeServices': ['UI.IdeServices'],
    'Vcl.IdeServices.Api': ['UI.IdeServices.Api'],
    'System.Lang': ['SCLang'],
}

# folders whose units do not show: their namespace
# (2026-12-05: the non-visual SC folders are source/system, net and data now)
NON_VISUAL = {'system': 'System', 'net': 'Net', 'data': 'Data'}
# names the rule would give that the RTL already has (or that read better otherwise)
RENAMES = {
    'SCIOUtils': 'System.IOUtilsExt', 'SCHash': 'System.HashExt', 'SCRegEx': 'System.RegExExt',
    'SCSyncObjs': 'System.SyncObjsExt', 'SCThreadPool': 'System.ThreadPoolExt', 'SCDateUtils': 'System.DateUtilsExt',
    'SCRegistry': 'System.Win.RegistryExt', 'SCStrings': 'System.StringsExt', 'SCCommandLine': 'System.CommandLine',
    'SCDictionary': 'System.DictionaryExt', 'SCQuickJS.API': 'System.Script.QuickJS.Api',
    'SCInspector.Attributes': 'System.Inspector.Attributes', 'SCPixelBuffer': 'Vcl.PixelBuffer',
    'SCAnimEngine': 'Vcl.AnimEngine', 'SCAnimTypes': 'Vcl.AnimTypes',
}


def all_units():
    units = {}
    for folder in ['vcl', 'system', 'net', 'data']:
        for p in (SOURCE / folder).rglob('*.pas'):
            units[p.stem] = p
    return units


def target_of(name, path):
    for target, members in GROUPS.items():
        if name in members:
            return target
    if name in RENAMES:
        return RENAMES[name]
    rel = path.relative_to(SOURCE).parts
    # done already (step 1 renamed it), or not ours to rename
    if name == 'Lumi' or re.match(r'^(Vcl|System|Net|Data)\.', name):
        return name
    # SC off every part (TextEditor.SCFind -> Vcl.TextEditor.Find)
    stem = '.'.join(part[2:] if re.match(r'^SC[A-Z]', part) else part for part in name.split('.'))
    if name.startswith('TextEditor'):
        return 'Vcl.' + stem
    stem = re.sub(r'^ResStrings\.', 'Consts.', stem)
    if rel[0] in NON_VISUAL:
        space = NON_VISUAL[rel[0]]
        # no part twice: SCExport.Csv -> Data.Export.Csv, SCExcelMerge -> Data.Excel.Merge, Net.Consts.Client
        last = space.split('.')[-1]
        stem = re.sub(r'(^|\.)' + last + r'\.?(?=[A-Z])', r'\1', stem) if stem != last else stem
        stem = re.sub(r'^Consts\.' + last + '$', 'Consts', stem)
        return space + '.' + stem
    if name.startswith('UI.'):
        return 'Vcl.' + name[3:]
    return 'Vcl.' + stem


def plan():
    units = all_units()
    result = defaultdict(list)
    for name, path in sorted(units.items()):
        result[target_of(name, path)].append(name)
    return units, result


if __name__ == '__main__':
    units, result = plan()
    missing = sorted(m for ms in GROUPS.values() for m in ms if m not in units)
    print('units', len(units), '-> targets', len(result), '; merged groups', sum(1 for v in result.values() if len(v) > 1))
    if missing:
        print('NOT FOUND:', ' '.join(missing))
    # a target that is already a unit elsewhere (RTL, net, design ...)
    others = {p.stem.lower() for top in ['rtl', 'ide', 'testing', 'ToolsAPI']
              for p in (SOURCE / top).rglob('*.pas')}
    clash = sorted(t for t in result if t.lower() in others)
    print('clash with other units:', ' '.join(clash) or '-')
    for t, ms in sorted(result.items()):
        if '-v' in sys.argv or len(ms) > 1:
            print('%-28s <- %s' % (t, ' '.join(ms)))
