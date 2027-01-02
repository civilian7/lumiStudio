r"""Design-time packages, one per run-time package (Delphi's vcl -> dclstd, dbrtl -> dcldb ...): from the table
below this writes
  source\vcl\dcl<package>.fpk           DESIGNONLY, requires the run-time package
  source\vcl\<registration unit>.pas    Register: the components on their palette pages, with their icons
                                        (source\vcl\icons, SVG)
  source\ide\IdePaletteOrder.inc        the palette's order within a page (Delphi's), whatever order the
                                        packages load in
lumi lib builds every source\vcl\dcl*.fpk; the IDE and lumidesign load every dcl*.fpl beside the run-time ones.
A run-time package with no component (rtl, rtlwin, testing) has none. Each dcl*.fpk names its version
resource, dcl<package>.rc (tools\pkginfo\gen_pkginfo.py).

  python tools\dcl\gen_dcl.py
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
VCL = ROOT / 'source' / 'vcl'

# (run-time package, its dpk, registration unit, [(page, [(unit, class, icon or None)])])
# the order within a page is Delphi's palette order (the IDE sorts by it)
PACKAGES = [
    ('vcl', 'source/vcl/vcl.fpk', 'Vcl.Reg', [
        ('Standard', [('Vcl.Labels', 'TLabel', 'Label'), ('Vcl.Panel', 'TPanel', 'Panel'),
                      ('Vcl.ActionList', 'TActionList', 'ActionList')]),
        ('Additional', [('Vcl.Base.StdCtrls', 'TImage', 'Image'), ('Vcl.Labels', 'TLinkLabel', 'LinkLabel'),
                       ('Vcl.Base.Forms', 'TApplicationEvents', 'Events'), ('Vcl.Labels', 'THelpLabel', 'Help')]),
        ('Win32', [('Vcl.Base.Forms', 'TTitleBar', 'TitleBar')]),
        ('System', [('Vcl.Timers', 'TTimer', 'Timer')]),
    ]),
    # the monitors of the system
    ('rtlwinx', 'source/rtl/rtlwinx.fpk', 'System.MonitorsReg', [
        ('System', [('System.FolderMonitor', 'TFolderMonitor', 'FolderMonitor'),
                    ('System.Services', 'TServiceMonitor', 'ServiceMonitor'),
                    ('System.Speech', 'TSpeech', 'Speech'),
                    ('System.NetworkMonitor', 'TNetworkMonitor', 'NetworkMonitor'),
                    ('System.DeviceMonitor', 'TDeviceMonitor', 'DeviceMonitor'),
                    ('System.ProcessMonitor', 'TProcessMonitor', 'ProcessMonitor'),
                    ('System.PerfCounters', 'TPerfCounters', 'PerfCounters'),
                   ('System.EventLog', 'TEventLogMonitor', 'Events')]),
    ]),
    ('dbrtl', 'source/rtl/dbrtl.fpk', 'Data.DBReg', [
        ('Data Access', [('Data.DB', 'TDataSource', 'DataSource')]),
    ]),
    # Delphi's BDE page order (Table, Query, Database), on Data Access with TDataSource
    ('dbsql', 'source/data/dbsql.fpk', 'Data.SqlReg', [
        ('Data Access', [('Data.Sql.Components', 'TTable', 'Table'), ('Data.Sql.Components', 'TQuery', 'Query'),
                         ('Data.Sql.Components', 'TDatabase', 'Database')]),
    ]),
    # a backend over HTTP: the connection and the data set (next to the database ones on Data Access)
    ('dbrest', 'source/data/dbrest.fpk', 'Data.RestReg', [
        ('Data Access', [('Data.Rest.DataSet', 'TRestDataSet', 'RestDataSet'),
                         ('Data.Rest.Connection', 'TRestConnection', 'RestConnection')]),
    ]),
    ('vclctrls', 'source/vcl/vclctrls.fpk', 'Vcl.ControlsReg', [
        ('Standard', [('Vcl.Bar', 'TMenuBar', 'MenuBar'), ('Vcl.Bar', 'TPopupMenu', 'PopupMenu'),
                      ('Vcl.Edit', 'TEdit', 'Edit'), ('Vcl.Memo', 'TMemo', 'Memo'), ('Vcl.Buttons', 'TButton', 'Button'),
                      ('Vcl.CheckControls', 'TCheckBox', 'CheckBox'), ('Vcl.CheckControls', 'TRadioButton', 'RadioButton'),
                      ('Vcl.ListBox', 'TListBox', 'ListBox'), ('Vcl.ComboBox', 'TComboBox', 'ComboBox'),
                      ('Vcl.RangeControls', 'TScrollBar', 'ScrollBar'), ('Vcl.CheckControls', 'TGroupBox', 'GroupBox'),
                      ('Vcl.RadioGroup', 'TRadioGroup', 'RadioGroup'), ('Vcl.CheckGroup', 'TCheckGroup', 'CheckGroup')]),
        ('Additional', [('Vcl.Buttons', 'TSpeedButton', 'SpeedButton'), ('Vcl.Mask', 'TMaskEdit', 'MaskEdit'),
                        ('Vcl.IPEdit', 'TIPEdit', 'IPEdit'),
                        ('Vcl.Shape', 'TShape', 'Shape'), ('Vcl.Bevel', 'TBevel', 'Bevel'),
                        ('Vcl.ScrollBox', 'TScrollBox', 'ScrollBox'), ('Vcl.Splitter', 'TSplitter', 'Splitter'),
                        ('Vcl.FlowPanel', 'TFlowPanel', 'FlowPanel'), ('Vcl.GridPanel', 'TGridPanel', 'GridPanel'),
                        ('Vcl.FieldPanel', 'TFieldPanel', 'FieldPanel'), ('Vcl.FieldPanel', 'TFieldBox', 'FieldBox'),
                        ('Vcl.FieldPanel', 'TFieldHeading', 'FieldHeading'),
                        ('Vcl.ContentPanel', 'TContentPanel', 'ContentPanel'),
                        ('Vcl.ValEdit', 'TValueListEditor', 'ValueListEditor'), ('Vcl.Samples.Spin', 'TSpinEdit', 'SpinEdit'),
                        ('Vcl.NumberEdit', 'TNumberEdit', 'NumberEdit'),
                        ('Vcl.PaintBox', 'TPaintBox', 'PaintBox'), ('Vcl.OtpInput', 'TOtpInput', 'OtpInput')]),
        ('Win32', [('Vcl.TabControl', 'TTabControl', 'TabControl'), ('Vcl.PageControl', 'TPageControl', 'PageControl'),
                   ('Vcl.RangeControls', 'TSlider', 'Slider'), ('Vcl.RangeControls', 'TProgressBar', 'ProgressBar'),
                   ('Vcl.UpDown', 'TUpDown', 'UpDown'), ('Vcl.DateTimePicker', 'TDateTimePicker', 'DateTimePicker'),
                   ('Vcl.MonthCalendar', 'TMonthCalendar', 'MonthCalendar'), ('Vcl.TreeView', 'TTreeView', 'TreeView'),
                   ('Vcl.ListView', 'TListView', 'ListView'), ('Vcl.StatusBar', 'TStatusBar', 'StatusBar'),
                   ('Vcl.Bar', 'TToolBar', 'ToolBar'), ('Vcl.ControlToolBar', 'TControlToolBar', 'ToolBar'), ('Vcl.ToolButton', 'TToolButton', 'ToolButton'),
                   ('Vcl.ImgList', 'TImageList', 'Image')]),
        ('System', [('Vcl.GlobalHotKeys', 'TGlobalHotKeys', 'GlobalHotKeys'),
                   ('Vcl.TrayIcon', 'TTrayIcon', 'TrayIcon')]),
        ('Windows 10', [('Vcl.WinXCtrls', 'TSwitch', 'Switch'), ('Vcl.WinXCtrls', 'TSearchBox', 'SearchBox')]),
        ('Dialogs', [('Vcl.PrintDialog', 'TPrintDialog', 'PrintDialog'), ('Vcl.TaskDialog', 'TTaskDialog', 'TaskDialog'),
                    ('Vcl.Dialogs', 'TOpenDialog', 'OpenDialog'), ('Vcl.Dialogs', 'TSaveDialog', 'SaveDialog'),
                    ('Vcl.Dialogs', 'TFileOpenDialog', 'OpenDialog'),
                    ('Vcl.Dialogs', 'TFileSaveDialog', 'SaveDialog')]),
        ('Samples', [('Vcl.Shell.ShellCtrls', 'TShellTreeView', 'TreeView'), ('Vcl.Shell.ShellCtrls', 'TShellListView', 'ListView'),
                     ('Vcl.Shell.ShellCtrls', 'TShellTreeComboBox', 'ComboBox')]),
        ('Buttons', [('Vcl.Buttons', 'TImageButton', 'SpeedButton'), ('Vcl.TaskDialog', 'TCommandLink', 'Button'),
                    ('Vcl.Buttons', 'TIconButton', 'SpeedButton'), ('Vcl.Buttons', 'TMenuButton', 'DropDown'),
                    ('Vcl.Buttons', 'TSplitButton', 'DropDown'), ('Vcl.Buttons', 'TToggleButton', 'Switch'),
                    ('Vcl.Buttons', 'TSegmentedButton', 'ButtonGroup'),
                    ('Vcl.ButtonGroup', 'TButtonGroup', 'ButtonGroup'),
                    ('Vcl.FontStyleGroup', 'TFontStyleGroup', 'ButtonGroup'),
                    ('Vcl.CheckControls', 'TRadioButtonGroup', 'RadioGroup'),
                    ('Vcl.DropDownButton', 'TDropDownButton', 'DropDown'),
                    ('Vcl.DropDownButton', 'TListButton', 'DropDown'),
                    ('Vcl.DropDownButton', 'TDropDownTreeViewButton', 'DropDown'),
                    ('Vcl.DropDownButton', 'TDropDownCheckBoxButton', 'DropDown'),
                    ('Vcl.ColorButton', 'TColorButton', 'Palette'),
                    ('Vcl.CaptionButton', 'TCaptionBarButton', 'TitleBar')]),
        ('Inputs', [('Vcl.ButtonEdit', 'TButtonEdit', 'ButtonEdit'),
                   ('Vcl.ButtonEdit', 'TDropdownEdit', 'DropDown'), ('Vcl.ButtonEdit', 'TFileEdit', 'FileEdit'),
                   ('Vcl.ButtonEdit', 'TDirectoryEdit', 'FolderEdit'),
                   ('Vcl.ButtonEdit', 'TPasswordEdit', 'PasswordEdit'),
                   ('Vcl.Calculator', 'TCalcEdit', 'Calculator'),
                   ('Vcl.Calculator', 'TCalculator', 'Calculator'),
                   ('Vcl.DateRangePicker', 'TDateRangePicker', 'DateTimePicker'),
                   ('Vcl.KeyCaptureEdit', 'TKeyCaptureEdit', 'Keyboard'), ('Vcl.TagEdit', 'TTagEdit', 'Tag'),
                   ('Vcl.Stepper', 'TStepper', 'UpDown'), ('Vcl.RangeSlider', 'TRangeSlider', 'RangeSlider'),
                   ('Vcl.Rating', 'TRating', 'Rating'), ('Vcl.Knob', 'TKnob', 'Knob'),
                   ('Vcl.VolumeControl', 'TVolumeControl', 'Volume'),
                   ('Vcl.SignaturePad', 'TSignaturePad', 'Signature'),
                   ('Vcl.DualListBox', 'TDualListBox', 'DualListBox'),
                   ('Vcl.FontComboBox', 'TFontComboBox', 'ComboBox'),
                   ('Vcl.FontComboBox', 'TFontSizeComboBox', 'ComboBox'),
                   ('Vcl.LineCombos', 'TLineStyleComboBox', 'ComboBox'),
                   ('Vcl.LineCombos', 'TLineWidthComboBox', 'ComboBox'),
                   ('Vcl.BrushComboBox', 'TBrushComboBox', 'ComboBox'),
                   ('Vcl.ColorButton', 'TColorPalette', 'Palette')]),
        ('Display', [('Vcl.Buttons', 'TBadge', 'Badge'), ('Vcl.Gauge', 'TGauge', 'Gauge'),
                    ('Vcl.MiniChart', 'TMiniChart', 'Chart'), ('Vcl.FlapDisplay', 'TFlapDisplay', 'OtpInput'),
                    ('Vcl.ScrollText', 'TScrollText', 'Label'),
                    ('Vcl.WaveProgressBar', 'TWaveProgressBar', 'ProgressBar'),
                    ('Vcl.WinXCtrls', 'TSpinner', 'Spinner')]),
        ('Layout', [('Vcl.DialogFooter', 'TDialogFooter', 'Panel')]),
        ('Viewers', [('Vcl.CardView', 'TCardView', 'CardView'), ('Vcl.ThumbView', 'TThumbView', 'CardView'),
                    ('Vcl.TimeLine', 'TTimeLine', 'TimeLine'), ('Vcl.ImageBox', 'TImageBox', 'Image'),
                    ('Vcl.WicImageView', 'TWicImageView', 'Image'), ('Vcl.TextViewer', 'TTextViewer', 'Memo'),
                    ('Vcl.HtmlViewer', 'THtmlViewer', 'HtmlViewer'),
                    ('Vcl.HexViewer', 'THexViewer', 'HexViewer')]),
    ]),
    ('vclgrid', 'source/vcl/vclgrid.fpk', 'Vcl.GridReg', [
        # Delphi's StringGrid place
        ('Additional', [('Vcl.Grid', 'TGrid', 'Grid'),
                       ('Vcl.BandGrid', 'TBandGrid', 'Grid'), ('Vcl.TreeList', 'TTreeList', 'TreeView'),
                       ('Vcl.VerticalGrid', 'TVerticalGrid', 'Grid'),
                       ('Vcl.FilterEditor', 'TFilterEditor', 'Filter'),
                       ('Vcl.GridToolBar', 'TGridToolBar', 'ToolBar')]),
        ('Layout', [('Vcl.GridBox', 'TGridBox', 'ContentPanel')]),
    ]),
    ('vclsheet', 'source/vcl/vclsheet.fpk', 'Vcl.SheetReg', [
        ('Additional', [('Vcl.Sheet', 'TSpreadsheet', 'Grid')]),
    ]),
    ('vcldb', 'source/vcl/vcldb.fpk', 'Vcl.DBReg', [
        # a dataset (Data.DB): with the data controls, not in vclctrls
        ('Data Access', [('Data.MemoryDataSet', 'TMemoryTable', 'MemDataSet')]),
        # Delphi's order (DBGrid, DBNavigator, DBText, DBEdit, DBMemo, DBImage, DBListBox, DBComboBox, DBCheckBox,
        # DBRadioGroup, DBLookupComboBox), then the platform's own
        ('Data Controls', [('Vcl.DBGrids', 'TDBGrid', 'Grid'), ('Vcl.DbNavigator', 'TDBNavigator', 'DbNavigator'),
                           ('Vcl.DataControls', 'TDBText', 'Label'), ('Vcl.DataControls', 'TDBEdit', 'Edit'),
                           ('Vcl.DataControls', 'TDBMemo', 'Memo'), ('Vcl.DataControls', 'TDBImage', 'Image'),
                           ('Vcl.DataControls', 'TDBListBox', 'ListBox'), ('Vcl.DataControls', 'TDBComboBox', 'ComboBox'),
                           ('Vcl.DataControls', 'TDBCheckBox', 'CheckBox'), ('Vcl.DataControls', 'TDBRadioGroup', 'RadioGroup'),
                           ('Vcl.DbLookupCombo', 'TDBLookupCombo', 'ComboBox'), ('Vcl.DataControls', 'TDBMaskEdit', 'MaskEdit'),
                           ('Vcl.DataControls', 'TDBButtonEdit', 'Edit'), ('Vcl.DataControls', 'TDBComboEdit', 'ComboBox'),
                           ('Vcl.DataControls', 'TDBSpinEdit', 'SpinEdit'),
                           ('Vcl.DbNumberEdit', 'TDBNumberEdit', 'NumberEdit'),
                           ('Vcl.DataControls', 'TDBDateTimePicker', 'DateTimePicker'),
                           ('Vcl.DataControls', 'TDBMonthCalendar', 'MonthCalendar'), ('Vcl.DataControls', 'TDBSwitch', 'Switch'),
                           ('Vcl.DataControls', 'TDBSlider', 'Slider'), ('Vcl.DataControls', 'TDBRating', 'Rating'),
                           ('Vcl.DataControls', 'TDBColorButton', 'Button'),
                           ('Vcl.DBGrids', 'TDBVerticalGrid', 'Grid'),
                          ('Vcl.DBGrids', 'TDBBandGrid', 'Grid'), ('Vcl.DBGrids', 'TDBTreeList', 'TreeView'),
                          ('Vcl.DbExtraCtrls', 'TDBPasswordEdit', 'PasswordEdit'),
                          ('Vcl.DbExtraCtrls', 'TDBFileEdit', 'FileEdit'),
                          ('Vcl.DbExtraCtrls', 'TDBDirectoryEdit', 'FolderEdit'),
                          ('Vcl.DbExtraCtrls', 'TDBCalcEdit', 'Calculator'),
                          ('Vcl.DbExtraCtrls', 'TDBDateRangePicker', 'DateTimePicker'),
                          ('Vcl.DbExtraCtrls', 'TDBSignaturePad', 'Signature'),
                          ('Vcl.DbExtraCtrls', 'TDBBadge', 'Badge'),
                          ('Vcl.DbExtraCtrls', 'TDBLinkLabel', 'LinkLabel'),
                          ('Vcl.DbExtraCtrls', 'TDBFlapDisplay', 'OtpInput'),
                          ('Vcl.DbExtraCtrls', 'TDBTextViewer', 'Memo'),
                          ('Vcl.DbExtraCtrls', 'TDBHtmlViewer', 'HtmlViewer'),
                          ('Vcl.DbExtraCtrls', 'TDBHexViewer', 'HexViewer'),
                          ('Vcl.DbListCtrls', 'TDBListView', 'ListView'),
                          ('Vcl.DbListCtrls', 'TDBCardView', 'CardView'),
                          ('Vcl.DbListCtrls', 'TDBThumbView', 'CardView'),
                          ('Vcl.DbListCtrls', 'TDBTimeLine', 'TimeLine'),
                          ('Vcl.DbListCtrls', 'TDBMiniChart', 'Chart'),
                          ('Vcl.DbMoreCtrls', 'TDBUpDown', 'UpDown'),
                          ('Vcl.DbMoreCtrls', 'TDBScrollBar', 'ScrollBar'),
                          ('Vcl.DbMoreCtrls', 'TDBFontComboBox', 'ComboBox'),
                          ('Vcl.DbMoreCtrls', 'TDBFontSizeComboBox', 'ComboBox'),
                          ('Vcl.DbMoreCtrls', 'TDBLineStyleComboBox', 'ComboBox'),
                          ('Vcl.DbMoreCtrls', 'TDBLineWidthComboBox', 'ComboBox'),
                          ('Vcl.DbMoreCtrls', 'TDBBrushComboBox', 'ComboBox'),
                          ('Vcl.DbMoreCtrls', 'TDBColorPalette', 'Palette'),
                          ('Vcl.DbMoreCtrls', 'TDBFontStyleGroup', 'ButtonGroup'),
                          ('Vcl.DbMoreCtrls', 'TDBRadioButton', 'RadioButton'),
                          ('Vcl.DbMoreCtrls', 'TDBCheckGroup', 'CheckGroup'),
                          ('Vcl.DbMoreCtrls', 'TDBDropDownCheckBoxButton', 'DropDown'),
                          ('Vcl.DbMoreCtrls', 'TDBDualListBox', 'DualListBox'),
                          ('Vcl.DbMoreCtrls', 'TDBSearchBox', 'SearchBox'),
                          ('Vcl.DbMoreCtrls', 'TDBShellTreeComboBox', 'ComboBox'),
                          ('Vcl.DbMoreCtrls', 'TDBListButton', 'DropDown'),
                          ('Vcl.DbMoreCtrls', 'TDBDropDownTreeViewButton', 'DropDown'),
                          ('Vcl.DbMoreCtrls', 'TDBValueListEditor', 'ValueListEditor'),
                          ('Vcl.DbMoreCtrls', 'TDBGauge', 'Gauge'),
                          ('Vcl.DbMoreCtrls', 'TDBScrollText', 'Label'),
                          ('Vcl.DbValueCtrls', 'TDBToggleButton', 'Switch'),
                          ('Vcl.DbValueCtrls', 'TDBSegmentedButton', 'ButtonGroup'),
                          ('Vcl.DbValueCtrls', 'TDBKnob', 'Knob'), ('Vcl.DbValueCtrls', 'TDBStepper', 'UpDown'),
                          ('Vcl.DbValueCtrls', 'TDBVolumeControl', 'Volume'),
                          ('Vcl.DbValueCtrls', 'TDBOtpInput', 'OtpInput'),
                          ('Vcl.DbValueCtrls', 'TDBKeyCaptureEdit', 'Keyboard'),
                          ('Vcl.DbValueCtrls', 'TDBProgressBar', 'ProgressBar'),
                          ('Vcl.DbValueCtrls', 'TDBWaveProgressBar', 'ProgressBar'),
                          ('Vcl.DbValueCtrls', 'TDBTagEdit', 'Tag'),
                          ('Vcl.DbValueCtrls', 'TDBRangeSlider', 'RangeSlider')]),
    ]),
    # the pivot grid and its field list; the link that feeds it a dataset with the data controls
    ('vclpivot', 'source/vcl/vclpivot.fpk', 'Vcl.PivotReg', [
        ('Pivot', [('Vcl.PivotGrid', 'TPivotGrid', 'Grid'), ('Vcl.PivotFieldList', 'TPivotFieldList', 'ListBox')]),
        ('Data Controls', [('Vcl.DbPivotLink', 'TDBPivotLink', 'DataSource')]),
    ]),
    ('vclbarcode', 'source/vcl/vclbarcode.fpk', 'Vcl.BarcodeReg', [
        ('Additional', [('Vcl.Barcode', 'TBarcode', 'Image'),
                        ('System.Barcode.Reader', 'TBarcodeReader', 'BarcodeReader'),
                        ('Vcl.BarcodeScanner', 'TBarcodeScanner', 'BarcodeScanner')]),
        ('Data Controls', [('Vcl.DbBarcode', 'TDBBarcode', 'Image')]),
    ]),
    ('vclboards', 'source/vcl/vclboards.fpk', 'Vcl.BoardsReg', [
        ('Boards', [('Vcl.Gantt', 'TGantt', 'Grid'), ('Vcl.Kanban', 'TKanban', 'ListView'),
                    ('Vcl.Scheduler', 'TScheduler', 'MonthCalendar'), ('Vcl.OrgChart', 'TOrgChart', 'TreeView'),
                    ('Vcl.GraphView', 'TGraphView', 'PaintBox')]),
        ('Data Controls', [('Vcl.DbBoardCtrls', 'TDBGantt', 'Grid'), ('Vcl.DbBoardCtrls', 'TDBKanban', 'ListView'),
                           ('Vcl.DbBoardCtrls', 'TDBScheduler', 'MonthCalendar'),
                           ('Vcl.DbBoardCtrls', 'TDBOrgChart', 'TreeView'), ('Vcl.DbBoardCtrls', 'TDBTreeView', 'TreeView')]),
    ]),
    ('vcldock', 'source/vcl/vcldock.fpk', 'Vcl.DockReg', [
        ('Docking', [('Vcl.Dock.Host', 'TDockHost', 'Panel'), ('Vcl.Dock.Panel', 'TDockPanel', 'Panel'),
                     ('Vcl.BarContainer', 'TBarContainer', 'ToolBar')]),
    ]),
    ('vcleditor', 'source/vcl/vcleditor.fpk', 'Vcl.TextEditorReg', [
        ('Text Editor', [('Vcl.TextEditor', 'TTextEditor', 'Memo'),
                         ('Vcl.TextEditor.MacroRecorder', 'TTextEditorMacroRecorder', None)]),
    ]),
    ('vcleditorcode', 'source/vcl/vcleditorcode.fpk', 'Vcl.CodeEditorReg', [
        ('Text Editor', [('Vcl.TextEditor.CodeEditor', 'TCodeEditor', 'Memo'),
                         ('Vcl.TextEditor.StatusBar', 'TEditorStatusBar', 'StatusBar'),
                         ('Vcl.TextEditor.HighlighterLibrary', 'THighlighterLibrary', None)]),
    ]),
    ('vcleditordiff', 'source/vcl/vcleditordiff.fpk', 'Vcl.DiffViewerReg', [
        ('Text Editor', [('Vcl.TextEditor.DiffViewer', 'TDiffViewer', None)]),
    ]),
    # vcleditormd (TMarkdownSourceEditor) is not a palette control: the package stays for programs that use it
    ('vcleditordb', 'source/vcl/vcleditordb.fpk', 'Vcl.DBTextEditorReg', [
        ('Data Controls', [('Vcl.TextEditor.DB', 'TDBTextEditor', 'Memo')]),
    ]),
    ('vcleditorsql', 'source/vcl/vcleditorsql.fpk', 'Vcl.SqlEditorReg', [
        ('Text Editor', [('Vcl.TextEditor.SQL.Editor', 'TSQLEditor', 'Memo')]),
    ]),
    # vclx's and vcldb's controls that need WebView2
    ('vclxweb', 'source/vcl/vclxweb.fpk', 'Vcl.ExtraWebReg', [
        ('Data Controls', [('Vcl.DbMarkdownEditor', 'TDBMarkdownEditor', 'Memo')]),
    ]),
    ('vcllottie', 'source/vcl/vcllottie.fpk', 'Vcl.LottieReg', [
        ('Lottie', [('Vcl.Lottie', 'TLottieViewer', None), ('Vcl.Lottie', 'TLottieButton', 'Button')]),
    ]),
    ('vclwebview', 'source/vcl/vclwebview.fpk', 'Vcl.WebViewReg', [
        ('Internet', [('Vcl.Edge', 'TWebView', None)]),
        ('Viewers', [('Vcl.MarkdownViewer', 'TMarkdownViewer', 'HtmlViewer'),
                    ('Vcl.MarkdownEditor', 'TMarkdownEditor', 'Memo')]),
    ]),
    ('vclai', 'source/vcl/vclai.fpk', 'Vcl.AiReg', [
        ('AI', [('Vcl.AiChat', 'TAiChat', 'AiChat')]),
    ]),
    # a phone in the same network: the link (phonelink's, without the screen) and what shows its QR code
    ('vclphonelink', 'source/vcl/vclphonelink.fpk', 'Vcl.PhoneLinkReg', [
        ('Internet', [('Net.PhoneLink', 'TPhoneLink', None), ('Vcl.PhoneLinkView', 'TPhoneLinkView', 'Image'),
                      ('Vcl.PhoneScanner', 'TPhoneScanner', 'PhoneScanner')]),
    ]),
    ('vclterminal', 'source/vcl/vclterminal.fpk', 'Vcl.TerminalReg', [
        ('System', [('Vcl.Terminal', 'TTerminal', None)]),
    ]),
    ('vclscript', 'source/vcl/vclscript.fpk', 'Vcl.ScriptReg', [
        ('System', [('Vcl.Script', 'TFormScript', 'Script')]),
    ]),
    # vclmermaid (TMermaid) has no component: the package is for programs that draw diagrams
    ('vclchart', 'source/vcl/vclchart.fpk', 'Vcl.ChartReg', [
        ('Chart', [('Vcl.Chart', 'TChart', 'Chart')]),
    ]),
    ('vclx', 'source/vcl/vclx.fpk', 'Vcl.ExtraReg', [
        ('Additional', [('Vcl.Tabs', 'TTabSet', 'TabControl'), ('Vcl.TableSizePicker', 'TTableSizePicker', 'Grid'),
                        ('Vcl.Wizard', 'TWizard', 'Wizard'), ('Vcl.SlideShow', 'TSlideShow', 'SlideShow'),
                        ('Vcl.Touch.Keyboard', 'TVirtualKeyboard', 'Keyboard')]),
        ('ActiveX', [('Vcl.OleControl', 'TOleControl', 'Panel')]),
        ('Inputs', [('Vcl.ColorPicker', 'THueSatField', 'Palette'),
                   ('Vcl.ColorPicker', 'TLuminanceBar', 'Palette'),
                   ('Vcl.ColorPicker', 'TSwatchGrid', 'Palette')]),
        ('Display', [('Vcl.Chip', 'TChip', 'Tag'), ('Vcl.InfoBar', 'TInfoBar', 'InfoBar'),
                    ('Vcl.Divider', 'TDivider', 'Divider'), ('Vcl.Line', 'TLine', 'Divider'),
                    ('Vcl.Ruler', 'TRuler', 'Ruler'), ('Vcl.Ruler', 'TRulerCorner', 'Ruler'),
                    ('Vcl.DocumentRuler', 'TDocumentRuler', 'Ruler')]),
        ('Layout', [('Vcl.Accordion', 'TAccordion', 'Accordion'), ('Vcl.SplitPanel', 'TSplitPanel', 'SplitPanel'),
                   ('Vcl.LayoutPanel', 'TLayoutPanel', 'GridPanel'), ('Vcl.TreePanel', 'TTreePanel', 'TreeView'),
                   ('Vcl.InlineDialog', 'TInlineDialog', 'TaskDialog'),
                   ('Vcl.Breadcrumb', 'TBreadcrumb', 'Breadcrumb')]),
        ('Viewers', [('Vcl.FileTreeView', 'TFileTreeView', 'TreeView')]),
        ('System', [('Vcl.SpellCheck', 'TSpellChecker', 'SpellCheck')]),
    ]),
    ('vclinspector', 'source/vcl/vclinspector.fpk', 'Vcl.InspectorReg', [
        ('Additional', [('Vcl.Inspector', 'TObjectInspector', 'ValueListEditor')]),
    ]),
    ('vclreport', 'source/vcl/vclreport.fpk', 'Vcl.ReportReg', [
        ('Report', [('Vcl.Report', 'TReport', 'Report'), ('Vcl.ReportBundle', 'TReportBundle', 'ReportBundle'), ('Vcl.ReportViewer', 'TReportViewer', 'ReportViewer')]),
    ]),
    ('vclapp', 'source/vcl/vclapp.fpk', 'Vcl.AppReg', [
        ('Windows 10', [('Vcl.NavView', 'TNavView', 'TreeView')]),
        ('Docking', [('Vcl.Workbench', 'TWorkbench', 'Panel')]),
        ('Standard', [('Vcl.CommandList', 'TCommandList', 'ActionList')]),
        # Delphi's page name for its ribbon
        ('Ribbon Controls', [('Vcl.Ribbon', 'TRibbon', 'Ribbon'), ('Vcl.Backstage', 'TBackstage', 'Backstage')]),
        ('Viewers', [('Vcl.LogViewer', 'TLogViewer', 'LogViewer'),
                    ('Vcl.LogHighlighter', 'TLogHighlighter', 'LogViewer'),
                    ('Vcl.ThemeViewer', 'TThemeViewer', 'Palette')]),
        ('System', [('Vcl.IdleLock', 'TIdleLock', 'Lock')]),
    ]),
    ('vclshell', 'source/vcl/vclshell.fpk', 'AppShell.Reg', [
        ('App Shell', [('AppShell.Workspace', 'TShellWorkspace', 'PageControl'),
                       ('AppShell.Host.Rail', 'TShellRail', 'ToolBar')]),
    ]),
]

# Delphi's palette order within the pages (what Vcl.Icons registered, in that order); the classes not here follow
# in the table's order
DELPHI_ORDER = '''TMenuBar TPopupMenu TLabel TEdit TMemo TButton TCheckBox TRadioButton TListBox TComboBox TScrollBar TGroupBox
TRadioGroup TCheckGroup TPanel TActionList
TSpeedButton TMaskEdit TIPEdit TImage TShape TBevel TScrollBox TSplitter TFlowPanel TGridPanel TFieldPanel TFieldBox TFieldHeading
TContentPanel TValueListEditor TLinkLabel
TSpinEdit TPaintBox TGrid
TTabControl TPageControl TSlider TProgressBar TUpDown TDateTimePicker TMonthCalendar TTreeView TListView TStatusBar
TToolBar TControlToolBar TToolButton TImageList TTitleBar
TTimer
TSwitch TSearchBox
TPrintDialog TTaskDialog
TDataSource TMemoryTable'''.split()

# what each component is for, one sentence (Delphi's registration has none): Korean (compiled in, ko.lang) and
# English (en.lang). The palette's tooltip, lumidesign palette, the IDE's API.
DESCRIPTIONS = {
    # rtlwinx
    'TFolderMonitor': ('폴더 아래에서 파일이 생기고, 바뀌고, 지워지고, 이름이 바뀐 것을 알립니다.',
                       'Reports the files created, changed, deleted and renamed under a folder.'),
    'TServiceMonitor': ('Windows 서비스의 상태가 바뀌면 알립니다.',
                        'Reports when the state of a Windows service changes.'),
    'TSpeech': ('Windows 에 들어 있는 음성으로 글을 읽습니다.', 'Reads text aloud with the voices built into Windows.'),
    'TNetworkMonitor': ('네트워크가 끊기거나 이어지고, 이 PC 의 주소가 바뀐 것을 알립니다.',
                        'Reports when the network is lost or back and when the addresses of this PC change.'),
    'TDeviceMonitor': ('USB 장치, 직렬 포트, 드라이브를 꽂고 뽑은 것을 알립니다.',
                       'Reports USB devices, serial ports and drives plugged in and out.'),
    'TProcessMonitor': ('프로세스의 CPU, 메모리, 입출력을 재고 시작과 끝을 알립니다.',
                        'Measures the CPU, memory and I/O of processes and reports their start and end.'),
    'TPerfCounters': ('Windows 의 성능 카운터를 영어 이름으로 되풀이해 잽니다.',
                      'Measures the performance counters of Windows by their English names at an interval.'),
    # vcl
    'TLabel': ('글자를 보여 줍니다. 입력은 받지 않습니다.', 'Shows text; takes no input.'),
    'TPanel': ('다른 컨트롤을 담는 패널입니다.', 'A container for other controls.'),
    'TActionList': ('메뉴와 버튼이 함께 쓰는 액션을 모아 둡니다.', 'Holds the actions menus and buttons share.'),
    'TImage': ('그림을 보여 줍니다.', 'Shows a picture.'),
    'TLinkLabel': ('누를 수 있는 링크가 든 글자입니다.', 'Text with links to click.'),
    'TTitleBar': ('폼이 직접 그리는 제목 표시줄입니다. 그 안에 컨트롤을 놓을 수 있습니다.',
                  "The form's own title bar, drawn by the form; controls can sit in it."),
    'TTimer': ('정해진 간격마다 OnTimer 를 실행합니다.', 'Runs OnTimer at an interval.'),
    # dbrtl
    'TDataSource': ('데이터셋과 데이터 컨트롤을 잇습니다.', 'Connects a dataset to data-aware controls.'),
    # dbsql
    'TDatabase': ('데이터베이스 하나에 연결합니다. Driver 로 SQLite, PostgreSQL, MySQL, Oracle, SQL Server, ODBC 를 고릅니다.',
                  'Connects to a database; Driver picks SQLite, PostgreSQL, MySQL, Oracle, SQL Server or ODBC.'),
    'TQuery': ('SQL 로 조회하거나 실행합니다.', 'Runs SQL: a query to open or a statement to execute.'),
    'TTable': ('테이블 하나를 통째로 엽니다. 편집하면 그 테이블에 반영됩니다.',
               'Opens a whole table; edits are written back to it.'),
    # dbrest
    'TRestConnection': ('REST 백엔드 하나에 연결합니다. 주소, 로그인 방식(Bearer·API 키·Basic), 공통 헤더를 정합니다.',
                        'Connects to a REST backend: its address, how to sign in (Bearer, API key, Basic) and the headers every call carries.'),
    'TRestDataSet': ('REST 백엔드의 경로 하나를 데이터셋으로 엽니다. 추가·수정·삭제는 각 경로로 한 행씩 보냅니다.',
                     'Opens a path of a REST backend as a dataset; inserts, updates and deletes go to their paths a row at a time.'),
    # vclctrls
    'TMenuBar': ('폼의 주 메뉴 막대입니다.', "The form's main menu bar."),
    'TImageList': ('메뉴와 버튼 같은 컨트롤이 번호로 고르는 SVG 아이콘 모음입니다.',
                   'SVG icons that menus, buttons and other controls pick by index.'),
    'TGlobalHotKeys': ('앱이 뒤에 있어도 받는 전역 핫키를 등록하고, 누르면 할 일을 실행합니다.',
                       'Registers global hotkeys, received even when the application is in the background, and runs what each is for.'),
    'TPopupMenu': ('오른쪽 버튼으로 여는 문맥 메뉴입니다.', 'A context menu, opened with the right mouse button.'),
    'TEdit': ('한 줄 글자 입력 칸입니다.', 'A single-line text box.'),
    'TMemo': ('여러 줄 글자 입력 칸입니다.', 'A multi-line text box.'),
    'TButton': ('누르면 OnClick 을 실행하는 버튼입니다.', 'A push button; a click runs OnClick.'),
    'TCheckBox': ('켬과 끔을 고르는 확인란입니다.', 'A check box: on or off.'),
    'TRadioButton': ('같은 묶음에서 하나만 고르는 버튼입니다.', 'An option button: one of its group is chosen.'),
    'TListBox': ('목록에서 항목을 고릅니다.', 'A list of items to choose from.'),
    'TComboBox': ('입력 칸과 드롭다운 목록을 합친 상자입니다.', 'A text box with a drop-down list.'),
    'TScrollBar': ('값이나 보이는 범위를 옮기는 막대입니다.', 'A bar that moves a value or the visible range.'),
    'TGroupBox': ('제목 붙은 테두리로 컨트롤을 묶습니다.', 'A captioned frame around a group of controls.'),
    'TRadioGroup': ('라디오 버튼 묶음입니다. 고른 것은 ItemIndex 입니다.', 'A group of option buttons; ItemIndex is the chosen one.'),
    'TCheckGroup': ('확인란 묶음입니다. 여러 개를 켤 수 있고, 켜진 것은 Checked[Index] 로 압니다.', 'A group of check boxes; any number can be on, Checked[Index] tells which.'),
    'TSpeedButton': ('툴바에 쓰는 납작한 버튼입니다. 포커스를 받지 않습니다.', 'A flat tool button; takes no focus.'),
    'TMaskEdit': ('정해진 입력 형식(마스크)을 따르는 입력 칸입니다.', 'A text box that keeps to an input mask.'),
    'TShape': ('사각형, 원 같은 도형을 그립니다.', 'Draws a shape: a rectangle, an ellipse ...'),
    'TBevel': ('구분선이나 들어가고 나온 테두리를 그립니다.', 'Draws a line or a sunken or raised frame.'),
    'TScrollBox': ('내용이 넘치면 스크롤되는 상자입니다.', 'A container that scrolls what does not fit.'),
    'TSplitter': ('끌어서 옆 컨트롤의 크기를 바꾸는 막대입니다.', 'A bar dragged to resize the controls beside it.'),
    'TFlowPanel': ('자식 컨트롤을 차례로 배치하는 패널입니다.', 'A panel that lays its controls out one after another.'),
    'TGridPanel': ('자식 컨트롤을 행과 열의 칸에 배치하는 패널입니다.', 'A panel that lays its controls out in rows and columns.'),
    'TFieldPanel': ('입력 폼의 칸을 줄과 단에 맞춰 놓는 패널입니다. 칸의 자리와 폭은 적지 않습니다.',
                    'Lays out the fields of an input form in lines and columns; no places or widths to give.'),
    'TFieldBox': ('입력 폼의 칸입니다. 라벨과 입력 컨트롤이 한 줄에 놓입니다.', 'A field of an input form: a label and its input controls on one line.'),
    'TFieldHeading': ('입력 폼의 칸들을 구역으로 나누는 제목입니다.', 'The heading of a group of fields on an input form.'),
    'TContentPanel': ('제목과 설명이 있고 접을 수 있는 패널입니다.', 'A panel with a title and a description that can be collapsed.'),
    'TValueListEditor': ('이름=값 쌍을 표로 편집합니다.', 'Edits name=value pairs in a grid.'),
    'TOtpInput': ('인증 코드나 PIN 을 한 칸에 한 자리씩 받는 입력 칸입니다. 다 채우면 OnComplete 를 실행합니다.',
                  'A box for each digit of a code or a PIN; OnComplete runs when all are filled.'),
    'TVirtualKeyboard': ('화면에 그려 누르는 키보드입니다. 한글은 두벌식으로 직접 조합하며, Execute 로 창을 띄워 글을 받을 수도 있습니다.',
                         'An on-screen keyboard. It composes Hangul itself; Execute shows it in a window and returns the text.'),
    'TWizard': ('정해진 순서대로 단계를 넘기며 입력을 받습니다. 단계마다 페이지가 하나입니다.',
                'Takes input step by step in a set order, a page for each step.'),
    'TSpinEdit': ('위아래 버튼으로 숫자를 바꾸는 입력 칸입니다.', 'A number box with up and down buttons.'),
    'TIPEdit': ('IPv4 주소를 네 칸으로 나누어 받는 입력 칸입니다. 한 칸에 0부터 255까지 들어갑니다.',
                'A box for an IPv4 address in four parts, each from 0 to 255.'),
    'TNumberEdit': ('정수, 실수, 통화를 받는 숫자 입력 칸입니다. 천 단위 구분 기호, 계산기, 범위 검사를 갖추고 있습니다.', 'A number box for whole numbers, reals and currency, with thousands separators, a calculator and range checks.'),
    'TPaintBox': ('OnPaint 에서 직접 그리는 영역입니다.', 'An area its OnPaint draws.'),
    'TTabControl': ('탭 줄과 내용 영역 하나입니다.', 'A row of tabs over one content area.'),
    'TPageControl': ('탭마다 따로 페이지를 가집니다.', 'Tabs, each with a page of its own.'),
    'TSlider': ('끌어서 값을 고르는 슬라이더입니다.', 'A slider: drag to choose a value.'),
    'TProgressBar': ('진행 정도를 막대로 보여 줍니다.', 'Shows progress as a bar.'),
    'TUpDown': ('짝 컨트롤의 값을 올리고 내리는 버튼입니다.', "Up and down buttons for a companion control's value."),
    'TDateTimePicker': ('날짜나 시간을 고릅니다.', 'Picks a date or a time.'),
    'TMonthCalendar': ('한 달 달력에서 날짜를 고릅니다.', 'Picks a date from a month calendar.'),
    'TTreeView': ('항목을 계층(트리)으로 보여 줍니다.', 'Shows items as a tree.'),
    'TListView': ('항목을 아이콘, 목록, 자세히 보기로 보여 줍니다.', 'Shows items as icons, a list or report columns.'),
    'TStatusBar': ('창 아래쪽 상태 표시줄입니다.', 'A status bar at the bottom of a window.'),
    'TControlToolBar': ('Control 에 지정한 그리드·목록·로그 뷰의 명령을 버튼으로 채우는 툴바입니다.', 'A tool bar that fills itself with the commands of its Control: a grid, a list, a log view.'),
    'TToolBar': ('버튼을 늘어놓는 툴바입니다.', 'A tool bar of buttons.'),
    'TToolButton': ('툴바에 올리는 버튼입니다. 버튼, 체크, 드롭다운, 구분선을 고릅니다.', 'A button for a tool bar: a button, a check, a drop-down, a separator.'),
    'TSwitch': ('켬과 끔을 바꾸는 스위치입니다.', 'A toggle switch: on or off.'),
    'TSearchBox': ('검색어 입력 칸입니다.', 'A search box.'),
    'TPrintDialog': ('인쇄 대화상자입니다.', 'The print dialog.'),
    'TTaskDialog': ('제목, 설명, 버튼, 확인란을 갖춘 작업 대화상자입니다.', 'A task dialog: heading, text, buttons, a check box.'),
    'TMemoryTable': ('메모리 안의 표입니다. 필드 정의와 행을 폼 파일에 글자로 담습니다.',
                  'An in-memory table; its field definitions and rows are kept in the form file as text.'),
    # vclgrid
    'TGrid': ('행과 열의 표입니다. 편집, 정렬, 필터를 지원합니다.', 'A grid of rows and columns: editing, sorting, filtering.'),
    # vclsheet
    'TSpreadsheet': ('엑셀처럼 쓰는 표 계산 화면입니다. 수식과 서식이 있고 .xlsx 파일을 읽고 씁니다.',
                     'A spreadsheet that works as Excel does: formulas, formats, .xlsx files read and written.'),
    # vcldb
    'TDBGrid': ('데이터셋의 행을 표로 보여 주고 편집합니다.', "Shows and edits a dataset's rows in a grid."),
    'TDBVerticalGrid': ('현재 레코드를 필드마다 한 행으로 보여 주고 편집합니다.',
                        'Shows and edits the current record, one row for each field.'),
    'TDBNavigator': ('데이터셋을 옮겨 다니고 편집하는 버튼 줄입니다.', 'Buttons to move through and edit a dataset.'),
    'TDBText': ('필드 값을 글자로 보여 줍니다.', "Shows a field's value as text."),
    'TDBEdit': ('필드에 연결한 한 줄 입력 칸입니다.', 'A single-line text box bound to a field.'),
    'TDBMemo': ('필드에 연결한 여러 줄 입력 칸입니다.', 'A multi-line text box bound to a field.'),
    'TDBImage': ('필드의 그림을 보여 줍니다.', "Shows a field's picture."),
    'TDBListBox': ('목록에서 필드 값을 고릅니다.', "Chooses a field's value from a list."),
    'TDBComboBox': ('드롭다운 목록에서 필드 값을 고릅니다.', "Chooses a field's value from a drop-down list."),
    'TDBCheckBox': ('필드 값을 켬과 끔으로 보여 주고 바꿉니다.', "Shows and sets a field's value as on or off."),
    'TDBRadioGroup': ('라디오 버튼으로 필드 값을 고릅니다.', "Chooses a field's value with option buttons."),
    'TDBLookupCombo': ('다른 데이터셋에서 찾아 필드 값을 고르는 드롭다운 상자입니다.',
                       "A drop-down that chooses a field's value from another dataset (a lookup)."),
    'TDBMaskEdit': ('필드에 연결한, 입력 형식(마스크)을 따르는 입력 칸입니다.', 'A masked text box bound to a field.'),
    'TDBButtonEdit': ('필드에 연결한, 버튼 달린 입력 칸입니다.', 'A text box with a button, bound to a field.'),
    'TDBComboEdit': ('필드에 연결한, 드롭다운 목록이 달린 입력 칸입니다.', 'A text box with a drop-down list, bound to a field.'),
    'TDBSpinEdit': ('필드에 연결한 숫자 입력 칸입니다.', 'A number box bound to a field.'),
    'TDBNumberEdit': ('필드에 연결한 숫자 입력 칸입니다.', 'A number box bound to a field.'),
    'TDBDateTimePicker': ('필드의 날짜나 시간을 고릅니다.', "Picks a field's date or time."),
    'TDBMonthCalendar': ('달력에서 필드의 날짜를 고릅니다.', "Picks a field's date from a month calendar."),
    'TDBSwitch': ('필드 값을 스위치로 켜고 끕니다.', "Switches a field's value on or off."),
    'TDBSlider': ('필드 값을 슬라이더로 고릅니다.', "Chooses a field's value with a slider."),
    'TDBRating': ('필드 값을 별점으로 보여 주고 고릅니다.', "Shows and chooses a field's value as a star rating."),
    'TDBColorButton': ('필드에 연결한 색 고르기 버튼입니다.', 'A color picker button bound to a field.'),
    # vcleditor*
    'TTextEditor': ('구문 강조, 접기, 미니맵을 갖춘 텍스트 편집기입니다.', 'A text editor: syntax highlighting, folding, a minimap.'),
    'TTextEditorMacroRecorder': ('텍스트 편집기의 키 입력을 기록하고 재생합니다.', "Records and plays back a text editor's keystrokes."),
    'TCodeEditor': ('코드 편집기입니다. TTextEditor 에 편집기 API 를 더했습니다.', 'A code editor: TTextEditor with an editor API.'),
    'TEditorStatusBar': ('코드 편집기에 붙이는 상태 표시줄입니다. 줄, 칸 같은 값을 스스로 읽습니다.',
                         "A status bar for a code editor; it reads the line, the column and the like itself."),
    'THighlighterLibrary': ('구문 강조 정의를 모아 둡니다.', 'Holds syntax highlighting definitions.'),
    'TDiffViewer': ('두 텍스트의 차이를 나란히 보여 줍니다.', "Shows two texts' differences side by side."),
    'TDBTextEditor': ('필드에 연결한 텍스트 편집기입니다.', 'A text editor bound to a field.'),
    # vcllottie
    'TLottieViewer': ('로티 애니메이션을 재생합니다.', 'Plays a Lottie animation.'),
    'TLottieButton': ('로티 애니메이션이 든 버튼입니다.', 'A button with a Lottie animation.'),
    # vclwebview
    'TWebView': ('웹 페이지를 보여 줍니다(Edge WebView2).', 'Shows web pages (Edge WebView2).'),
    # vclai
    'TAiChat': ('AI와 주고받는 대화 창입니다. Provider 에 서비스를 넣으면 됩니다.', 'A chat with an AI service: the one given to Provider.'),
    # vclphonelink
    'TPhoneScanner': ('휴대폰으로 찍은 바코드를 바코드 스캐너로 찍은 것처럼 받습니다.',
                      'Takes barcodes photographed with a phone as if a barcode scanner had read them.'),
    'TPhoneLink': ('같은 네트워크의 휴대폰 브라우저에서 사진과 글을 받고, 파일과 글을 내줍니다.',
                   "Receives photos and text from the browser of a phone in the same network, and hands files and text out to it."),
    'TPhoneLinkView': ('TPhoneLink 의 주소를 QR 코드로 보여 주고, 연결과 받은 것을 알립니다.',
                       "Shows a TPhoneLink's address as a QR code, and what has come."),
    # vclscript
    'TFormScript': ('폼과 폼의 컨트롤을 자바스크립트로 다룹니다.', 'Runs JavaScript over its form and the form\'s controls.'),
    # vclchart
    'TChart': ('차트입니다. 선, 막대, 영역, 범위, 캔들, 원을 Plotly JSON 이나 코드로 그립니다.',
               'A chart: lines, bars, areas, ranges, candlesticks and pies, from Plotly JSON or code.'),
    # vclterminal
    'TTerminal': ('명령줄 터미널입니다.', 'A command-line terminal.'),
    # vclx
    'TTabSet': ('탭 줄입니다. 툴바나 상태 표시줄에도 넣을 수 있습니다.', 'A row of tabs; fits in a tool bar or a status bar too.'),
    'TTableSizePicker': ('격자 위를 지나가며 표의 행과 열 수를 고릅니다.', 'Picks a table size by moving over a grid.'),
    'TObjectInspector': ('객체의 속성을 보여 주고 고칩니다.', "Shows and edits an object's properties."),
    'TSlideShow': ('그림을 차례로 보여 줍니다. 그림이 바뀔 때 전환 효과를 씁니다.', 'Shows pictures one after another, with a transition effect from each to the next.'),
    'TOleControl': ('ActiveX 컨트롤(.ocx)을 폼에 올립니다. ClassId 에 클래스 ID 나 ProgID 를 적습니다.', 'Hosts an ActiveX control (.ocx) on the form. ClassId is the class id or the ProgID.'),
    'TNavView': ('섹션 접기, 배지, 검색을 갖춘 옆 탐색 메뉴입니다.', 'A side navigation menu: folding sections, badges, search.'),
    'TDockHost': ('도킹 패널이 붙는 자리입니다.', 'Where docking panels dock.'),
    'TDockPanel': ('붙였다 뗐다 할 수 있는 도킹 패널입니다.', 'A panel that docks and floats.'),
    'TBarContainer': ('여러 툴바를 행으로 배치하고 넘치면 다음 행으로 넘깁니다.',
                      'Lays tool bars out in rows, wrapping to the next row when one is full.'),
    'TWorkbench': ('왼쪽, 오른쪽, 아래 도킹 자리와 가운데 문서 영역을 갖춘 앱 셸입니다.',
                   'An application shell: left, right and bottom docking sites around a document area.'),
    'TCommandList': ('메뉴, 툴바, 단축키가 함께 쓰는 명령 목록입니다. 누르면 할 일을 명령마다 한 번만 정합니다.',
                     'The commands menus, tool bars and shortcuts share: what each does is set once.'),
    'TRibbon': ('오피스식 리본입니다. 탭, 그룹, 아이템으로 명령을 늘어놓고, 폭이 줄면 그룹이 차례로 줄어듭니다.',
                'An Office-style ribbon: commands in tabs, groups and items; the groups shrink in turn as it narrows.'),
    'TBackstage': ('리본의 파일 버튼이 여는, 창 전체를 덮는 화면입니다.',
                   "The view that covers the whole window, opened by the ribbon's File button."),
    'TShellWorkspace': ('화면을 탭으로 열고, 나누고, 떼어 별도 창으로 띄우는 작업 영역입니다.',
                        'Opens screens in tabs that split and tear off into windows of their own.'),
    'TShellRail': ('작업대의 옆 패널을 여닫는 아이콘 줄입니다.', "The icon bar that opens and closes a workbench's side panels."),
    'TShellTreeView': ('파일 시스템의 폴더를 트리로 보여 줍니다.', "Shows the file system's folders as a tree."),
    'TShellListView': ('폴더 안의 파일을 목록으로 보여 줍니다.', "Shows a folder's files as a list."),
    'TShellTreeComboBox': ('폴더를 고르는 드롭다운 상자입니다.', 'A drop-down for choosing a folder.'),
    # vclpivot
    'TPivotGrid': ('피벗 표입니다. 행, 열, 값 영역에 필드를 놓아 집계합니다.',
                   'A pivot table: fields placed on the row, column and value areas are aggregated.'),
    'TPivotFieldList': ('피벗 표의 필드 목록입니다. 필드를 끌어 행, 열, 값 영역에 놓습니다.',
                        "A pivot table's field list: drag fields onto the row, column and value areas."),
    'TDBPivotLink': ('데이터셋을 피벗 표에 잇습니다. 데이터셋이 바뀌면 피벗을 다시 계산합니다.',
                     'Connects a dataset to a pivot table; when the dataset changes the pivot is computed again.'),
    # vclbarcode
    'TBarcode': ('1차원, 2차원 바코드(QR 코드 포함)를 그립니다.', 'Draws a linear or 2D barcode (QR codes too).'),
    'TDBBarcode': ('필드 값을 바코드로 보여 줍니다.', "Shows a field's value as a barcode."),
    'TBarcodeReader': ('그림 파일, 비트맵, 클립보드에서 바코드와 QR 코드를 읽습니다.',
                       'Reads barcodes and QR codes from picture files, bitmaps and the clipboard.'),
    'TBarcodeScanner': ('바코드 스캐너(키보드, 직렬 포트, 네트워크, POS)로 찍은 값을 포커스와 관계없이 받습니다.',
                        'Receives what a barcode scanner (keyboard, serial port, network, POS) reads, wherever the focus is.'),
    # vclboards
    'TGantt': ('작업과 기간을 막대로 보여 주는 간트 차트입니다.', 'A Gantt chart: tasks and their periods as bars.'),
    'TKanban': ('열마다 카드를 늘어놓는 칸반 보드입니다. 카드를 끌어 옮깁니다.',
                'A Kanban board: cards in columns, dragged from one to another.'),
    'TScheduler': ('일, 주, 월 단위로 일정을 보여 주고 고칩니다.', 'Shows and edits appointments by day, week or month.'),
    'TReportViewer': ('폼에 놓는 리포트 뷰어입니다. Report 의 쪽을 보고, 찾고, 인쇄하고, 파일로 내보냅니다.',
                      'A report viewer on a form: reads, searches, prints and exports the pages of Report.'),
    'TReportBundle': ('여러 리포트를 표지와 함께 문서 하나로 미리 보고, 인쇄하고, 저장합니다.',
                      'Joins several reports, with a cover, into one document to preview, print and save.'),
    'TReport': ('리포트입니다. 템플릿과 데이터셋으로 쪽을 만들어 미리보기, 인쇄, PDF 로 냅니다.',
                'A report: pages from a template and datasets, to preview, print or write as PDF.'),
    'TOrgChart': ('조직도처럼 계층을 상자와 선으로 그립니다.', 'Draws a hierarchy as boxes and lines, as an org chart.'),
    'TGraphView': ('노드와 연결선으로 된 그래프를 배치해 그립니다.', 'Lays out and draws a graph of nodes and edges.'),
    'TDBGantt': ('데이터셋의 레코드를 간트 차트의 작업으로 보여 줍니다.', "Shows a dataset's records as a Gantt chart's tasks."),
    'TDBKanban': ('데이터셋의 레코드를 칸반 카드로 보여 줍니다. 카드를 옮기면 상태 필드에 씁니다.',
                  "Shows a dataset's records as Kanban cards; moving a card writes its status field."),
    'TDBScheduler': ('데이터셋의 레코드를 일정으로 보여 줍니다.', "Shows a dataset's records as appointments."),
    'TDBOrgChart': ('데이터셋의 레코드를 부모 키로 이어 조직도로 그립니다.',
                    "Draws a dataset's records as an org chart, linked by their parent key."),
    'TDBTreeView': ('데이터셋의 레코드를 부모 키로 이어 트리로 보여 줍니다.',
                    "Shows a dataset's records as a tree, linked by their parent key."),
    # the controls that were made in code only until 0.7.0
    'TApplicationEvents': ('앱 전체의 이벤트(OnIdle, OnException, OnMessage 등)를 폼에서 받습니다.',
                          "Receives the application's events (OnIdle, OnException, OnMessage) on a form."),
    'THelpLabel': ('누르면 도움말 문서나 주제를 여는 라벨입니다.',
                  'A label that opens a help document or topic.'),
    'TEventLogMonitor': ('Windows 이벤트 로그에 조건에 맞는 기록이 생기면 알립니다.',
                        'Reports new records of the Windows event log that match a condition.'),
    'TOpenDialog': ('파일 열기 대화상자입니다.',
                   'The dialog that opens a file.'),
    'TSaveDialog': ('파일 저장 대화상자입니다.',
                   'The dialog that saves a file.'),
    'TFileOpenDialog': ('파일 종류와 옵션을 자세히 정하는 열기 대화상자입니다. 폴더도 고릅니다.',
                       'An open dialog with file types and options in detail; chooses folders too.'),
    'TFileSaveDialog': ('파일 종류와 옵션을 자세히 정하는 저장 대화상자입니다.',
                       'A save dialog with file types and options in detail.'),
    'TCommandLink': ('제목과 설명을 함께 보여 주는 큰 버튼입니다.', 'A large button with a title and a note.'),
    'TSQLEditor': ('SQL을 색칠하고 자동 완성하는 편집기입니다.', 'An editor for SQL with colors and completion.'),
    'TImageButton': ('그림을 보여 주는 버튼입니다.',
                    'A button that shows a picture.'),
    'TIconButton': ('아이콘만 있는 버튼입니다.',
                   'A button with only an icon.'),
    'TMenuButton': ('누르면 메뉴를 펼치는 버튼입니다.',
                   'A button that opens a menu.'),
    'TSplitButton': ('버튼과 메뉴를 펼치는 화살표가 나뉜 버튼입니다.',
                    'A button with a separate arrow that opens a menu.'),
    'TToggleButton': ('누를 때마다 켜지고 꺼지는 버튼입니다.',
                     'A button that switches on and off.'),
    'TSegmentedButton': ('여러 칸 가운데 하나를 고르는 버튼입니다.',
                        'A button of segments, one of them chosen.'),
    'TButtonGroup': ('버튼을 한 줄로 묶습니다. 하나만 또는 여럿을 켤 수 있습니다.',
                    'A row of buttons: actions, one choice, or several.'),
    'TFontStyleGroup': ('굵게, 기울임, 밑줄 같은 글꼴 스타일을 켜고 끄는 버튼 묶음입니다.',
                       'Buttons for the font styles: bold, italic, underline and more.'),
    'TRadioButtonGroup': ('항목 가운데 하나를 고르는 라디오 버튼 묶음입니다.',
                         'A group of radio buttons, one of them chosen.'),
    'TDropDownButton': ('목록을 펼쳐 하나를 고르는 버튼입니다.',
                       'A button that drops down a list to choose from.'),
    'TListButton': ('여러 열로 된 목록을 펼쳐 한 행을 고르는 버튼입니다.',
                   'A button that drops down a list with several columns.'),
    'TDropDownTreeViewButton': ('트리를 펼쳐 노드 하나를 고르는 버튼입니다.',
                               'A button that drops down a tree to choose a node from.'),
    'TDropDownCheckBoxButton': ('체크 목록을 펼쳐 여러 항목을 고르는 버튼입니다.',
                               'A button that drops down a check list for several choices.'),
    'TColorButton': ('지금 색을 보여 주고, 누르면 팔레트를 펼쳐 색을 고릅니다.',
                    'Shows a color and drops down a palette to choose another.'),
    'TCaptionBarButton': ('캡션바에 놓는 버튼입니다.',
                         'A button for the caption bar.'),
    'TButtonEdit': ('안에 아이콘 버튼이 있는 입력 칸입니다.',
                   'An edit box with icon buttons in it.'),
    'TDropdownEdit': ('버튼을 누르면 지정한 컨트롤을 펼치는 입력 칸입니다.',
                     'An edit box that drops down the control you give it.'),
    'TFileEdit': ('파일을 고르는 버튼이 있는 입력 칸입니다.',
                 'An edit box with a button that chooses a file.'),
    'TDirectoryEdit': ('폴더를 고르는 버튼이 있는 입력 칸입니다.',
                      'An edit box with a button that chooses a folder.'),
    'TPasswordEdit': ('글자를 가리고, 버튼으로 잠깐 보여 주는 비밀번호 입력 칸입니다.',
                     'A password box with a button that shows the text.'),
    'TCalcEdit': ('계산기를 펼치는 숫자 입력 칸입니다. 새 화면에는 TNumberEdit를 쓰세요.',
                 'A number box that drops down a calculator; use TNumberEdit on new forms.'),
    'TCalculator': ('폼에 놓는 계산기입니다.',
                   'A calculator on a form.'),
    'TDateRangePicker': ('시작일과 끝일을 함께 고릅니다.',
                        'Chooses a first and a last date.'),
    'TKeyCaptureEdit': ('누른 키 조합을 단축키로 받는 입력 칸입니다.',
                       'A box that takes the pressed keys as a shortcut.'),
    'TTagEdit': ('글자를 태그로 쌓는 입력 칸입니다.',
                'An edit box that collects tags.'),
    'TStepper': ('버튼, 키보드, 휠로 숫자를 올리고 내립니다.',
                'Steps a number up and down with buttons, keys and the wheel.'),
    'TRangeSlider': ('핸들 두 개로 값의 범위를 고르는 슬라이더입니다.',
                    'A slider with two thumbs for a range of values.'),
    'TRating': ('별점을 보여 주고 고릅니다.',
               'Shows and chooses a star rating.'),
    'TKnob': ('다이얼을 돌려 값을 고릅니다.',
             'Chooses a value by turning a dial.'),
    'TVolumeControl': ('소리 크기를 조절하고 음소거합니다.',
                      'Sets the volume and mutes it.'),
    'TSignaturePad': ('마우스나 펜으로 서명을 받습니다.',
                     'Takes a signature drawn with the mouse or a pen.'),
    'TDualListBox': ('두 목록 사이에서 항목을 옮겨 고릅니다.',
                    'Chooses items by moving them between two lists.'),
    'TFontComboBox': ('설치된 글꼴을 제 모양으로 보여 주고 고릅니다.',
                     'Chooses an installed font, each shown in its own face.'),
    'TFontSizeComboBox': ('글꼴 크기를 고르거나 입력합니다.',
                         'Chooses or takes a font size.'),
    'TLineStyleComboBox': ('실선, 파선, 점선 같은 선 모양을 고릅니다.',
                          'Chooses a line style: solid, dashed, dotted and more.'),
    'TLineWidthComboBox': ('선 굵기를 고릅니다.',
                          'Chooses a line width.'),
    'TBrushComboBox': ('채우기 무늬를 고릅니다.',
                      'Chooses a fill pattern.'),
    'TColorPalette': ('색 견본을 늘어놓은 팔레트입니다.',
                     'A palette of color swatches.'),
    'THueSatField': ('색상과 채도를 평면에서 고릅니다.',
                    'Chooses hue and saturation on a field.'),
    'TLuminanceBar': ('명도를 막대에서 고릅니다.',
                     'Chooses luminance on a bar.'),
    'TSwatchGrid': ('기본 색이나 사용자 지정 색을 격자에서 고릅니다.',
                   'Chooses a basic or custom color from a grid.'),
    'TBadge': ('개수나 상태를 작게 보여 주는 배지입니다. 다른 컨트롤에 붙일 수 있습니다.',
              'A small badge with a count or a state; it can be attached to a control.'),
    'TGauge': ('바늘로 값을 가리키는 게이지입니다.',
              'A gauge whose needle points at a value.'),
    'TMiniChart': ('카드에 얹는 작은 차트입니다.',
                  'A small chart for a card.'),
    'TFlapDisplay': ('글자판이 넘어가며 바뀌는 표시판입니다.',
                    'A split-flap display.'),
    'TScrollText': ('글자가 한 방향으로 흐르는 전광판입니다.',
                   'Text that runs in one direction.'),
    'TWaveProgressBar': ('물결로 채워지는 진행 표시입니다.',
                        'A progress display filled with waves.'),
    'TSpinner': ('기다리는 동안 도는 표시입니다.',
                'A turning mark while something is awaited.'),
    'TChip': ('닫기 버튼을 둘 수 있는 칩입니다.',
             'A chip, with a close button if wanted.'),
    'TInfoBar': ('폼 안에 안내나 경고를 보여 주는 띠입니다.',
                'A bar in the form with a notice or a warning.'),
    'TDivider': ('캡션을 넣을 수 있는 구분선입니다.',
                'A dividing line, with a caption if wanted.'),
    'TLine': ('선 하나를 긋습니다.',
             'Draws one line.'),
    'TRuler': ('눈금과 현재 위치를 보여 주는 눈금자입니다.',
              'A ruler with its ticks and the current position.'),
    'TRulerCorner': ('가로와 세로 눈금자가 만나는 모서리입니다.',
                    'The corner where two rulers meet.'),
    'TDocumentRuler': ('용지 여백, 들여쓰기, 탭을 끌어서 정하는 눈금자입니다.',
                      'A ruler whose margins, indents and tabs are dragged.'),
    'TAccordion': ('패널을 세로로 쌓아 접고 펼칩니다.',
                  'Panels stacked and folded.'),
    'TSplitPanel': ('끌어서 나눌 수 있는 두 칸짜리 패널입니다.',
                   'A panel in two parts with a splitter between them.'),
    'TLayoutPanel': ('실행 중에 배치를 바꿀 수 있는 격자 패널입니다.',
                    'A grid panel whose layout can be changed while the program runs.'),
    'TTreePanel': ('툴바와 트리를 한데 묶은 패널입니다.',
                  'A panel with a tool bar and a tree.'),
    'TInlineDialog': ('폼 안에 띄우는 대화상자입니다. ShowModal이나 Open으로 엽니다.',
                     'A dialog inside the form, opened with ShowModal or Open.'),
    'TBreadcrumb': ('지금 위치의 경로를 보여 주고, 눌러서 옮겨 갑니다.',
                   'Shows the path to the current place; its parts are clicked to go there.'),
    'TDialogFooter': ('대화상자 아래의 확인, 취소 버튼 줄입니다.',
                     'The row of buttons at the bottom of a dialog.'),
    'TGridBox': ('제목 줄과 푸터가 있는 그리드 상자입니다.',
                'A grid in a box with a heading and a footer.'),
    'TCardView': ('항목을 카드로 늘어놓습니다.',
                 'Shows items as cards.'),
    'TThumbView': ('그림을 썸네일로 늘어놓습니다.',
                  'Shows pictures as thumbnails.'),
    'TTimeLine': ('일어난 일을 시간 순서로 보여 줍니다.',
                 'Shows events in the order of time.'),
    'TImageBox': ('그림을 파일, 데이터, URL에서 읽어 보여 주고 확대합니다.',
                 'Shows a picture from a file, data or a URL, with zoom.'),
    'TWicImageView': ('그림 하나를 비율에 맞춰 가운데에 보여 줍니다.',
                     'Shows one picture, fitted and centered.'),
    'TTextViewer': ('글을 읽기 전용으로 보여 줍니다.',
                   'Shows text, read only.'),
    'THtmlViewer': ('HTML과 마크다운 문서를 보여 줍니다.',
                   'Shows HTML and Markdown documents.'),
    'THexViewer': ('바이트를 16진수로 보여 줍니다.',
                  'Shows bytes in hexadecimal.'),
    'TLogViewer': ('로그를 빠르게 보여 주고 찾고 거릅니다.',
                  'Shows a log fast, with find and filters.'),
    'TLogHighlighter': ('로그 뷰어의 글자를 규칙에 따라 색칠합니다.',
                       "Colors a log viewer's text by rules."),
    'TThemeViewer': ('테마의 색을 보여 주고 고칩니다.',
                    "Shows and edits the theme's colors."),
    'TMarkdownViewer': ('마크다운 문서를 WebView2로 보여 줍니다.',
                       'Shows Markdown documents with WebView2.'),
    'TMarkdownEditor': ('마크다운을 완성된 모양 그대로 고치는 편집기입니다. WebView2를 씁니다.',
                       'Edits Markdown as it will look, with WebView2.'),
    'TFileTreeView': ('폴더와 파일을 트리로 보여 줍니다.',
                     'Shows folders and files as a tree.'),
    'TTrayIcon': ('알림 영역에 아이콘을 두고, 창을 그리로 감춥니다.',
                 'Puts an icon in the notification area and hides the window there.'),
    'TIdleLock': ('자리를 비우면 앱을 잠급니다. 비밀번호나 Windows Hello로 풉니다.',
                 'Locks the program when it is left idle; a password or Windows Hello opens it.'),
    'TSpellChecker': ('맞춤법을 검사합니다.',
                     'Checks spelling.'),
    'TBandGrid': ('열을 밴드로 묶는 그리드입니다.',
                 'A grid whose columns are grouped in bands.'),
    'TTreeList': ('첫 열이 트리인 그리드입니다.',
                 'A grid whose first column is a tree.'),
    'TVerticalGrid': ('필드를 행으로, 레코드를 열로 보여 주는 그리드입니다.',
                     'A grid with fields as rows and records as columns.'),
    'TFilterEditor': ('그리드의 필터 조건을 폼에서 만듭니다.',
                     "Builds a grid's filter conditions on a form."),
    'TGridToolBar': ('그리드를 다루는 버튼이 있는 툴바입니다.',
                    'A tool bar with the buttons a grid needs.'),
    'TDBBandGrid': ('데이터셋을 밴드로 묶은 그리드로 보여 줍니다.',
                   'Shows a dataset in a grid with bands.'),
    'TDBTreeList': ('데이터셋을 여러 열이 있는 트리로 보여 줍니다.',
                   'Shows a dataset as a tree with columns.'),
    'TDBPasswordEdit': ('필드에 연결한 비밀번호 입력 칸입니다.',
                       'A password box bound to a field.'),
    'TDBFileEdit': ('필드에 연결한 파일 경로 입력 칸입니다.',
                   'A file path box bound to a field.'),
    'TDBDirectoryEdit': ('필드에 연결한 폴더 경로 입력 칸입니다.',
                        'A folder path box bound to a field.'),
    'TDBCalcEdit': ('필드에 연결한 계산기 입력 칸입니다. 새 화면에는 TDBNumberEdit를 쓰세요.',
                   'A calculator box bound to a field; use TDBNumberEdit on new forms.'),
    'TDBDateRangePicker': ('시작일과 끝일을 필드 둘에 연결합니다.',
                          'A first and a last date bound to two fields.'),
    'TDBSignaturePad': ('서명을 BLOB 필드에 저장합니다.',
                       'Keeps a signature in a BLOB field.'),
    'TDBBadge': ('필드 값을 배지로 보여 줍니다.',
                "Shows a field's value as a badge."),
    'TDBLinkLabel': ('필드 값을 링크 라벨로 보여 줍니다.',
                    "Shows a field's value as a link."),
    'TDBFlapDisplay': ('필드 값을 넘어가는 글자판으로 보여 줍니다.',
                      "Shows a field's value on a split-flap display."),
    'TDBTextViewer': ('필드의 글을 읽기 전용으로 보여 줍니다.',
                     "Shows a field's text, read only."),
    'TDBHtmlViewer': ('필드의 HTML을 보여 줍니다.',
                     "Shows a field's HTML."),
    'TDBHexViewer': ('BLOB 필드를 16진수로 보여 줍니다.',
                    'Shows a BLOB field in hexadecimal.'),
    'TDBListView': ('레코드를 리스트 뷰의 항목으로 보여 줍니다.',
                   'Shows records as the items of a list view.'),
    'TDBCardView': ('레코드를 카드로 보여 줍니다.',
                   'Shows records as cards.'),
    'TDBThumbView': ('레코드의 그림을 썸네일로 보여 줍니다.',
                    "Shows the records' pictures as thumbnails."),
    'TDBTimeLine': ('레코드를 타임라인으로 보여 줍니다.',
                   'Shows records on a time line.'),
    'TDBMiniChart': ('숫자 필드를 레코드 순서대로 작은 차트로 그립니다.',
                    'Draws a number field, record by record, as a small chart.'),
    'TDBUpDown': ('필드의 정수를 올리고 내립니다.',
                 "Steps a field's integer up and down."),
    'TDBScrollBar': ('필드에 연결한 스크롤바입니다.',
                    'A scroll bar bound to a field.'),
    'TDBFontComboBox': ('필드에 연결한 글꼴 콤보입니다.',
                       'A font combo box bound to a field.'),
    'TDBFontSizeComboBox': ('필드에 연결한 글꼴 크기 콤보입니다.',
                           'A font size combo box bound to a field.'),
    'TDBLineStyleComboBox': ('필드에 연결한 선 모양 콤보입니다.',
                            'A line style combo box bound to a field.'),
    'TDBLineWidthComboBox': ('필드에 연결한 선 굵기 콤보입니다.',
                            'A line width combo box bound to a field.'),
    'TDBBrushComboBox': ('필드에 연결한 채우기 무늬 콤보입니다.',
                        'A fill pattern combo box bound to a field.'),
    'TDBColorPalette': ('필드에 연결한 색 팔레트입니다.',
                       'A color palette bound to a field.'),
    'TDBFontStyleGroup': ('필드에 연결한 글꼴 스타일 버튼 묶음입니다.',
                         'The font style buttons bound to a field.'),
    'TDBRadioButton': ('필드 값이 정한 값과 같으면 켜지는 라디오 버튼입니다.',
                      'A radio button that is on when the field has its value.'),
    'TDBCheckGroup': ('필드에 연결한 체크 박스 묶음입니다.',
                     'A group of check boxes bound to a field.'),
    'TDBDropDownCheckBoxButton': ('체크 목록에서 고른 것을 필드에 저장하는 버튼입니다.',
                                 'A drop-down check list bound to a field.'),
    'TDBDualListBox': ('두 목록에서 고른 항목을 필드에 저장합니다.',
                      'Two lists whose chosen items are kept in a field.'),
    'TDBSearchBox': ('필드에 연결한 검색 상자입니다.',
                    'A search box bound to a field.'),
    'TDBShellTreeComboBox': ('고른 폴더의 경로를 필드에 저장합니다.',
                            'Keeps the path of the chosen folder in a field.'),
    'TDBListButton': ('여러 열 목록에서 고른 행의 키를 필드에 저장합니다.',
                     "A drop-down list with columns that keeps the chosen row's key in a field."),
    'TDBDropDownTreeViewButton': ('트리에서 고른 노드의 경로를 필드에 저장합니다.',
                                 "A drop-down tree that keeps the chosen node's path in a field."),
    'TDBValueListEditor': ('이름과 값의 목록을 필드 하나에 저장합니다.',
                          'Keeps a list of names and values in one field.'),
    'TDBGauge': ('필드 값을 게이지로 보여 줍니다.',
                "Shows a field's value on a gauge."),
    'TDBScrollText': ('필드의 글을 흐르는 글자로 보여 줍니다.',
                     "Shows a field's text running."),
    'TDBToggleButton': ('필드에 연결한 토글 버튼입니다.',
                       'A toggle button bound to a field.'),
    'TDBSegmentedButton': ('고른 칸의 번호를 필드에 저장하는 버튼입니다.',
                          'A segmented button that keeps the chosen index in a field.'),
    'TDBKnob': ('필드에 연결한 다이얼입니다.',
               'A dial bound to a field.'),
    'TDBStepper': ('필드에 연결한 증감 컨트롤입니다.',
                  'A stepper bound to a field.'),
    'TDBVolumeControl': ('필드에 연결한 소리 크기 조절입니다.',
                        'A volume control bound to a field.'),
    'TDBOtpInput': ('필드에 연결한 인증 코드 입력 칸입니다.',
                   'A verification code box bound to a field.'),
    'TDBKeyCaptureEdit': ('필드에 연결한 단축키 입력 칸입니다.',
                         'A shortcut box bound to a field.'),
    'TDBProgressBar': ('필드 값을 진행 막대로 보여 줍니다.',
                      "Shows a field's value as a progress bar."),
    'TDBWaveProgressBar': ('필드 값을 물결 진행 표시로 보여 줍니다.',
                          "Shows a field's value as a wave progress."),
    'TDBTagEdit': ('태그 목록을 필드 하나에 저장합니다.',
                  'Keeps a list of tags in one field.'),
    'TDBRangeSlider': ('범위의 두 끝을 필드 둘에 연결한 슬라이더입니다.',
                      'A range slider bound to two fields.'),
    'TDBMarkdownEditor': ('필드에 연결한 마크다운 편집기입니다. WebView2를 씁니다.',
                         'A Markdown editor bound to a field, with WebView2.'),
}

GENERATED = 'Generated by tools\\dcl\\gen_dcl.py from its table: change the table, not this file.'
LANG_BEGIN = '# ---- the design packages\' component descriptions (tools\\dcl\\gen_dcl.py writes this block) ----'
LANG_END = '# ---- end of the design packages\' component descriptions ----'


def pascal_string(text):
    return "'" + text.replace("'", "''") + "'"


def description_name(cls):
    return 'S' + cls[1:] + 'Description'


def requires_of(dpk):
    text = re.sub(r'\{[^}]*\}|//[^\n]*', '', (ROOT / dpk).read_text(encoding='utf-8-sig'))
    m = re.search(r'^\s*requires\b(.*?);', text, re.S | re.M)
    return re.findall(r'([\w.]+)', m.group(1)) if m else []


def write(path, text):
    old = path.read_bytes() if path.exists() else None
    data = text.replace('\n', '\r\n').encode('utf-8')
    if old != data:
        path.write_bytes(data)
        print('wrote', path.relative_to(ROOT))


# a package's component editors (Delphi's RegisterComponentEditor): {package: [(design unit, editor class, unit, class)]}.
# The design unit is the design package's, beside the registration unit - never in the run-time package.
EDITORS = {
    'vclctrls': [('Vcl.Std.Design', 'TPageControlEditor', 'Vcl.PageControl', 'TPageControl'),
                 ('Vcl.Std.Design', 'TPageControlEditor', 'Vcl.PageControl', 'TPageTabSheet'),
                 ('Vcl.Std.Design', 'TToolBarEditor', 'Vcl.Bar', 'TToolBar'),
                 ('Vcl.Std.Design', 'TCalendarEditor', 'Vcl.MonthCalendar', 'TMonthCalendar'),
                 ('Vcl.Std.Design', 'TCalendarEditor', 'Vcl.DateTimePicker', 'TDateTimePicker'),
                 ('Vcl.Std.Design', 'TCalendarEditor', 'Vcl.DateRangePicker', 'TDateRangePicker'),
                 ('Vcl.Designer.Editors', 'TPanelsEditor', 'Vcl.StatusBar', 'TStatusBar'),
                 ('Vcl.Designer.Editors', 'TTreeItemsEditor', 'Vcl.TreeView', 'TTreeView'),
                 ('Vcl.Designer.Editors', 'TListViewEditor', 'Vcl.ListView', 'TListView'),
                 ('Vcl.Designer.Editors', 'TLinesEditor', 'Vcl.Memo', 'TCustomMemo'),
                 ('Vcl.Designer.Editors', 'TListItemsEditor', 'Vcl.ListBox', 'TCustomListBox'),
                 ('Vcl.Designer.Editors', 'TListItemsEditor', 'Vcl.ComboBox', 'TCustomComboBox'),
                 ('Vcl.Designer.Editors', 'TListItemsEditor', 'Vcl.ItemGroup', 'TCustomItemGroup'),
                 ('Vcl.Designer.Editors', 'TListItemsEditor', 'Vcl.CheckControls', 'TRadioButtonGroup'),
                 ('Vcl.Designer.Editors', 'TListItemsEditor', 'Vcl.ValEdit', 'TValueListEditor'),
                 ('Vcl.Designer.Editors', 'TListItemsEditor', 'Vcl.GlobalHotKeys', 'TGlobalHotKeys'),
                 ('Vcl.Designer.Editors', 'TTabsEditor', 'Vcl.TabControl', 'TTabControl'),
                 ('Vcl.Designer.Editors', 'TMenuItemsEditor', 'Vcl.Bar', 'TMenuBar'),
                 ('Vcl.Designer.Editors', 'TMenuItemsEditor', 'Vcl.Bar', 'TPopupMenu'),
                 ('Vcl.GridPanel.Design', 'TGridPanelEditor', 'Vcl.GridPanel', 'TCustomGridPanel'),
                 ('Vcl.Designer.Editors', 'TDialogButtonsEditor', 'Vcl.TaskDialog', 'TCustomTaskDialog')],
    # TDBGrid is a TGrid: it takes the grid's
    'vclgrid': [('Vcl.Grid.Design', 'TGridEditor', 'Vcl.Grid', 'TGrid')],
    'vcldb': [('Vcl.Db.Design', 'TDataSourceEditor', 'Data.DB', 'TDataSource'),
             ('Vcl.MemTable.Design', 'TMemTableEditor', 'Data.MemoryDataSet', 'TMemoryTable'),
             ('Vcl.DbGrid.Design', 'TDBGridEditor', 'Vcl.DBGrids', 'TCustomDBGrid')],
    'dbsql': [('Vcl.Sql.Design', 'TQueryPreviewEditor', 'Data.Sql.Components', 'TQuery'),
              ('Vcl.Sql.Design', 'TDatabaseSetupEditor', 'Data.Sql.Components', 'TDatabase')],
    'dbrest': [('Vcl.Rest.Design', 'TRestDataSetEditor', 'Data.Rest.DataSet', 'TRestDataSet')],
    'vclchart': [('Vcl.Chart.Design', 'TChartComponentEditor', 'Vcl.Chart', 'TChart')],
    'vclreport': [('Vcl.Report.Design', 'TReportComponentEditor', 'Vcl.Report', 'TReport')],
    'vclx': [('Vcl.Wizard.Design', 'TWizardEditor', 'Vcl.Wizard', 'TWizard'),
             ('Vcl.Wizard.Design', 'TWizardEditor', 'Vcl.Wizard', 'TWizardPage'),
             ('Vcl.Designer.Editors', 'TListItemsEditor', 'Vcl.Tabs', 'TTabSet'),
             ('Vcl.OleControl.Design', 'TOleControlEditor', 'Vcl.OleControl', 'TOleControl')],
    'vclboards': [('Vcl.Std.Design', 'TCalendarEditor', 'Vcl.Scheduler', 'TScheduler')],
    'vclapp': [('Vcl.Designer.Editors', 'TNavItemsEditor', 'Vcl.NavView', 'TNavView'),
               ('Vcl.Ribbon.Design', 'TRibbonEditor', 'Vcl.Ribbon', 'TRibbon'),
               ('Vcl.Ribbon.Design', 'TBackstageEditor', 'Vcl.Backstage', 'TBackstage')],
}

# properties and events a class does not need in the Object Inspector (RegisterPropertyHidden): the ancestors publish
# them, the form file still reads and writes them. {package: [(unit, class, [names])]}
HIDDEN = {
    'vclctrls': [('Vcl.ToolButton', 'TToolButton',
                  ['OnDblClick', 'OnMouseDown', 'OnMouseUp', 'OnMouseMove', 'OnMouseEnter', 'OnMouseLeave',
                   'OnMouseWheel', 'OnKeyDown', 'OnKeyUp', 'OnKeyPress', 'OnEnter', 'OnExit', 'OnResize',
                   'OnContextPopup', 'OnDragDrop', 'OnDragOver', 'OnEndDrag', 'OnStartDrag']),
                 # an address has a form of its own: these have nothing to do in it
                 ('Vcl.IPEdit', 'TIPEdit',
                  ['CharCase', 'MaxLength', 'MinLength', 'NumbersOnly', 'PasswordChar', 'TrimMode'])],
}

# a package's property editors (Delphi's RegisterPropertyEditor), for string properties by class and name:
# {package: [(design unit, editor class, unit, class, property[, its type: string when left out])]}
PROPERTY_EDITORS = {
    'dbsql': [('Vcl.Sql.Design', 'TStatementIdEditor', 'Data.Sql.Components', 'TMapper', 'StatementId'),
              ('Vcl.Sql.Design', 'TDatabaseDriverEditor', 'Data.Sql.Components', 'TDatabase', 'Driver', 'Data.Sql.Components.TDatabaseDriver')],
    'vclgrid': [('Vcl.Grid.Design', 'TEditorNameEditor', 'Vcl.Grid', 'TGridColumn', 'EditorName')],
}

# what a design package's own editors need beside their component's runtime package
# Vcl.Db.Design (the screen wizard and field list verbs of every data set) is dclvcldb's
EDITOR_REQUIRES = {'vcldb': ['dclvclgrid'],
                   'vclgrid': ['vclx', 'vclinspector'],
                   'vclboards': ['vclctrls', 'dclvclctrls'],
                   # the designer's preview runs a template's script and its queries
                   'vclreport': ['script', 'reportscript', 'reportdata'],
                   'dbrest': ['vclx', 'vcldb', 'dclvcldb'],
                   'dbsql': ['vclctrls', 'vclgrid', 'vcleditorsql', 'vclx', 'vclinspector', 'vcldb', 'dclvcldb']}

# design units of an editor that another design package contains (Vcl.Designer.Editors is designide's)
EDITOR_ELSEWHERE = {'vclboards': ['Vcl.Std.Design']}

# design units a package's editors use that are no editor themselves (Vcl.MemTable.Design's field definitions editor)
DESIGN_UNITS = {'vcldb': ['Vcl.FieldDefs.Design']}

# classes a form file names that are not on the palette (Delphi's RegisterClasses): made by another component's editor
CLASSES = {'vclctrls': [('Vcl.PageControl', 'TPageTabSheet'),
                        ('Vcl.StdActns', 'TScrollHomeAction'), ('Vcl.StdActns', 'TScrollEndAction'),
                        ('Vcl.StdActns', 'TScrollPageUpAction'), ('Vcl.StdActns', 'TScrollPageDownAction'),
                        ('Vcl.StdActns', 'TEditAction'), ('Vcl.StdActns', 'TViewAction'),
                        ('Vcl.StdActns', 'TNavigateAction'), ('Vcl.StdActns', 'TFindAction'),
                        ('Vcl.StdActns', 'TMediaAction'), ('Vcl.StdActns', 'TExportAction'),
                        ('Vcl.StdActns', 'TContentAction'), ('Vcl.StdActns', 'TPrintAction'),
                        ('Vcl.ExtActns', 'TWindowAction'), ('Vcl.ExtActns', 'TTabAction'),
                        ('Vcl.ExtActns', 'TFormatAction'), ('Vcl.ExtActns', 'TFileAction'),
                        ('Vcl.ExtActns', 'TInternetAction'), ('Vcl.ListActns', 'TListAction'),
                        ('Vcl.ListActns', 'TStaticListAction'), ('Vcl.ListActns', 'TVirtualListAction')],
           'vclgrid': [('Vcl.GridActions', 'TGridSelectAllAction'), ('Vcl.GridActions', 'TGridClearFiltersAction'),
                       ('Vcl.GridActions', 'TGridPrintAction'), ('Vcl.GridActions', 'TGridAction'),
                       ('Vcl.TreeListActions', 'TTreeListAction'), ('Vcl.BandGridActions', 'TBandGridAction'),
                       ('Vcl.VerticalGridActions', 'TVerticalGridAction')],
           'vclpivot': [('Vcl.PivotActions', 'TPivotAction')],
           'vclsheet': [('Vcl.SheetActions', 'TSheetAction')],
           'vcldock': [('Vcl.BarActns', 'TBarCustomizeAction')],
           'vcldb': [('Vcl.DBActns', 'TDataSetAction')],
           'vcleditorcode': [('Vcl.TextEditor.Actions', 'TCodeEditorCutAction'),
                             ('Vcl.TextEditor.Actions', 'TCodeEditorCopyAction'),
                             ('Vcl.TextEditor.Actions', 'TCodeEditorPasteAction'),
                             ('Vcl.TextEditor.Actions', 'TCodeEditorUndoAction'),
                             ('Vcl.TextEditor.Actions', 'TCodeEditorRedoAction'),
                             ('Vcl.TextEditor.Actions', 'TCodeEditorSelectAllAction')],
           'vclx': [('Vcl.Wizard', 'TWizardPage'),
                    ('Vcl.DialogActns', 'TDialogAction')],
           'vclapp': [('Vcl.Workbench', 'TWorkbenchPanel'), ('Vcl.AppActns', 'THelpAction'),
                      ('Vcl.AppActns', 'TDownloadAction')]}

order = []
lang = {'ko': [], 'en': []}
for package, dpk, unit, pages in PACKAGES:
    classes = [(u, cls) for page, items in pages for u, cls, icon in items]
    for u, cls in classes:
        assert cls in DESCRIPTIONS, 'no description: ' + cls
        ko, en = DESCRIPTIONS[cls]
        lang['ko'].append(f'{unit}.{description_name(cls)}={ko}')
        lang['en'].append(f'{unit}.{description_name(cls)}={en}')
    units = []
    for page, items in pages:
        for u, cls, icon in items:
            if u not in units:
                units.append(u)
            order.append(cls)
    icons = []
    for page, items in pages:
        for u, cls, icon in items:
            if icon and icon not in icons:
                icons.append(icon)
    for icon in icons:
        assert (VCL / 'icons' / (icon + '.svg')).exists(), icon

    lines = [f'unit {unit};', '',
             f'{{ {GENERATED}', f'  The design-time registration of {package}\'s components: their palette pages and icons. In the',
             f'  design package dcl{package}, never in an application: a design host (the IDE, lumidesign) loads the',
             '  package and calls Register through its REGPROCS table. }', '',
             'interface', '', 'procedure Register;', '', 'implementation', '',
             "{$REGION 'uses'}", 'uses', '  System.Classes,', '  System.Lang,', '  Vcl.FormFile,', '  Vcl.FormFile.Design,']
    units = list(dict.fromkeys(units + [u for u, cls in CLASSES.get(package, [])]))
    editors = EDITORS.get(package, [])
    hidden = HIDDEN.get(package, [])
    property_editors = PROPERTY_EDITORS.get(package, [])
    if property_editors:
        units = list(dict.fromkeys(['System.TypInfo', 'Vcl.Inspector.Editors'] + units + [e[0] for e in property_editors] + [e[2] for e in property_editors]))
    if editors:
        units = list(dict.fromkeys(['Vcl.Designer'] + units + [e[0] for e in editors] + [e[2] for e in editors]))
    if hidden:
        units = list(dict.fromkeys(['System.Inspector.Attributes'] + units + [h[0] for h in hidden]))
    lines += [f'  {u}' + (';' if i == len(units) - 1 else ',') for i, u in enumerate(units)]
    lines += ['{$ENDREGION}', '']
    # the descriptions: Korean compiled in, the language files (data\lang) by key Unit.Name
    lines.append('resourcestring')
    lines += [f'  {description_name(cls)} = {pascal_string(DESCRIPTIONS[cls][0])};' for u, cls in classes]
    lines += ['', 'var', f'  Descriptions: array[0..{len(classes) - 1}] of TResStringItem;', '']
    lines += [f"{{$embedstr {icon}Icon 'icons\\{icon}.svg'}}" for icon in icons]
    if icons:
        lines.append('')
    lines += ['procedure Register;', 'begin']
    for page, items in pages:
        names = ', '.join(f'{u}.{cls}' for u, cls, icon in items)
        lines.append(f"  RegisterComponents('{page}', [{names}]);")
    if icons:
        lines.append('')
        for page, items in pages:
            for u, cls, icon in items:
                if icon:
                    lines.append(f'  RegisterFormClassIcon({u}.{cls}, DecodeEmbedded({icon}Icon));')
    if CLASSES.get(package):
        names = ',\n    '.join(f'{u}.{cls}' for u, cls in CLASSES[package])
        lines += ['', f'  RegisterClasses([{names}]);']
    if editors:
        lines.append('')
        lines += [f'  RegisterComponentEditor({u}.{cls}, {du}.{ed});' for du, ed, u, cls in editors]
    if property_editors:
        lines.append('')
        lines += [f"  RegisterPropertyEditor(TypeInfo({kind[0] if kind else 'string'}), {u}.{cls}, '{prop}', {du}.{ed});" for du, ed, u, cls, prop, *kind in property_editors]
    if hidden:
        lines.append('')
        for u, cls, names in hidden:
            lines += [f"  RegisterPropertyHidden({u}.{cls}, '{n}');" for n in names]
    lines.append('')
    lines += [f'  RegisterComponentDescription({u}.{cls}, @{description_name(cls)});' for u, cls in classes]
    lines += ['end;', '', 'initialization']
    for i, (u, cls) in enumerate(classes):
        name = description_name(cls)
        lines.append(f"  Descriptions[{i}].Res := @{name}; Descriptions[{i}].Name := '{name}';")
    lines += [f"  RegisterLangStrings('{unit}', Descriptions);", '', 'finalization',
              '  { the strings live in this package: off the registries before it is unloaded }']
    lines += [f'  UnregisterComponentDescription({u}.{cls});' for u, cls in classes]
    lines += ['  UnregisterLangStrings(Descriptions);', '', 'end.', '']
    write(VCL / (unit + '.pas'), '\n'.join(lines))

    requires = [r for r in ['rtlwin', 'rtl'] + requires_of(dpk) + [package] if r]
    if 'vcl' not in requires:
        requires.append('vcl')   # Vcl.FormFile
    requires.append('designide')   # Vcl.FormFile.Design: the palette's icons and descriptions
    requires += EDITOR_REQUIRES.get(package, [])
    requires = list(dict.fromkeys(requires))
    dpk_lines = [f'package dcl{package};', '',
                 f'{{ {GENERATED}', f'  Design-time package of {package}: registers its components with a design host (the IDE\'s',
                 '  palette). Never linked into an application. }', '{$DESIGNONLY}', '{$I package.inc}',
                 f'{{$R dcl{package}.rc}}', '', 'requires']
    dpk_lines += [f'  {r}' + (';' if i == len(requires) - 1 else ',') for i, r in enumerate(requires)]
    # Vcl.Designer.Editors is designide's: not this package's
    contained = list(dict.fromkeys(DESIGN_UNITS.get(package, []) + [e[0] for e in editors + property_editors if e[0] not in ['Vcl.Designer.Editors'] + EDITOR_ELSEWHERE.get(package, [])])) + [unit]
    dpk_lines += ['', 'contains'] + [f'  {u}' + (';' if i == len(contained) - 1 else ',') for i, u in enumerate(contained)]
    dpk_lines += ['', 'end.', '']
    write(VCL / f'dcl{package}.fpk', '\n'.join(dpk_lines))

assert len(order) == len(set(order)), 'a class twice'
assert set(DELPHI_ORDER) <= set(order), set(DELPHI_ORDER) - set(order)
order = DELPHI_ORDER + [c for c in order if c not in DELPHI_ORDER]
inc = [f'{{ {GENERATED}', '  The palette\'s order within a page (Delphi\'s): the classes the design packages register, in that order. }',
       'const', '  PaletteOrder: array[0..%d] of string = (' % (len(order) - 1)]
row = '    '
for i, cls in enumerate(order):
    item = f"'{cls}'" + (', ' if i < len(order) - 1 else ');')
    if len(row) + len(item) > 118:
        inc.append(row.rstrip())
        row = '    '
    row += item
inc.append(row)
inc.append('')
write(ROOT / 'source' / 'ide' / 'IdePaletteOrder.inc', '\n'.join(inc))

assert set(DESCRIPTIONS) == set(order), set(DESCRIPTIONS) ^ set(order)

# the descriptions' keys in the library's language files (build-studio copies them to data\lang): one block,
# written again whole. A string of another unit that was put inside it is moved in front, not lost.
REG_UNITS = {unit for package, dpk, unit, pages in PACKAGES}
for code, entries in lang.items():
    path = VCL / 'lang' / f'{code}.lang'
    raw = path.read_bytes()
    bom = raw.startswith(b'\xef\xbb\xbf')
    text = raw[3 if bom else 0:].decode('utf-8')
    nl = '\r\n' if '\r\n' in text else '\n'
    text = text.replace('\r\n', '\n')
    if LANG_BEGIN in text:
        head, rest = text.split(LANG_BEGIN, 1)
        written, tail = rest.split(LANG_END, 1)
        strays = [line for line in written.split('\n') if line.strip() and line.split('=')[0].rpartition('.')[0] not in REG_UNITS]
        text = '\n'.join([head.rstrip('\n')] + strays) + '\n' + tail.lstrip('\n')
    block = '\n'.join([LANG_BEGIN] + entries + [LANG_END]) + '\n'
    text = text.rstrip('\n') + '\n\n' + block
    data = (b'\xef\xbb\xbf' if bom else b'') + text.replace('\n', nl).encode('utf-8')
    if data != raw:
        path.write_bytes(data)
        print('wrote', path.relative_to(ROOT))
