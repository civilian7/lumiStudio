// Made by tools\uia\audit_uia.py --gen: one of each registered visual control on a form.
program UiaAudit;

{$APPTYPE GUI}

uses
  SysUtils, Classes, System.TypInfo, Vcl.Base.Controls, Vcl.Base.Forms,
  Vcl.AiChat,
  Vcl.Bar,
  Vcl.BarContainer,
  Vcl.Barcode,
  Vcl.Base.StdCtrls,
  Vcl.Bevel,
  Vcl.Buttons,
  Vcl.Chart,
  Vcl.CheckControls,
  Vcl.CheckGroup,
  Vcl.ComboBox,
  Vcl.DBGrids,
  Vcl.DataControls,
  Vcl.DateTimePicker,
  Vcl.DbBarcode,
  Vcl.DbBoardCtrls,
  Vcl.DbLookupCombo,
  Vcl.DbNavigator,
  Vcl.Dock.Host,
  Vcl.Dock.Panel,
  Vcl.Edge,
  Vcl.Edit,
  Vcl.FlowPanel,
  Vcl.Gantt,
  Vcl.GraphView,
  Vcl.Grid,
  Vcl.GridPanel,
  Vcl.Inspector,
  Vcl.Kanban,
  Vcl.Labels,
  Vcl.ListBox,
  Vcl.ListView,
  Vcl.Lottie,
  Vcl.MapView,
  Vcl.Mask,
  Vcl.Memo,
  Vcl.MonthCalendar,
  Vcl.NavView,
  Vcl.OleControl,
  Vcl.OrgChart,
  Vcl.OtpInput,
  Vcl.PageControl,
  Vcl.PaintBox,
  Vcl.Panel,
  Vcl.PivotFieldList,
  Vcl.PivotGrid,
  Vcl.RadioGroup,
  Vcl.RangeControls,
  Vcl.Samples.Spin,
  Vcl.Scheduler,
  Vcl.ScrollBox,
  Vcl.Shape,
  Vcl.Shell.ShellCtrls,
  Vcl.Splitter,
  Vcl.StatusBar,
  Vcl.TabControl,
  Vcl.TableSizePicker,
  Vcl.Tabs,
  Vcl.Terminal,
  Vcl.TextEditor.DiffViewer,
  Vcl.TextEditor.StatusBar,
  Vcl.ToolButton,
  Vcl.TreeView,
  Vcl.UpDown,
  Vcl.ValEdit,
  Vcl.WinXCtrls,
  Vcl.Wizard,
  Vcl.Workbench;

type
  TControlClass = class of TControl;

var
  Form: TForm;
  Log: TStringList;
  Index: Integer;

procedure Add(AClass: TControlClass);
begin
  try
    var Control := AClass.Create(Form);
    Control.Name := Copy(AClass.ClassName, 2, 100);
    Control.Parent := Form;
    Control.SetBounds(8 + (Index mod 4) * 220, 8 + (Index div 4) * 70, 200, 60);
    Inc(Index);
  except
    on E: Exception do Log.Add(AClass.ClassName + ': ' + E.Message);
  end;
end;

type
  THandlers = class
    procedure Click(Sender: TObject);
  end;

procedure THandlers.Click(Sender: TObject);
begin
  SetStrProp(Sender, GetPropInfo(Sender, 'Caption'), 'Clicked');
end;

var
  Handlers: THandlers;

procedure SetData;
var
  Node: TTreeNode;
begin
  TButton(Form.FindComponent('Button')).OnClick := Handlers.Click;
  for var Text in ['one', 'two', 'three'] do TListItem(TListBox(Form.FindComponent('ListBox')).Items.Add).Caption := Text;
  Node := TTreeNode(TTreeView(Form.FindComponent('TreeView')).RootNodes.Add);
  Node.Text := 'parent';
  Node.AddChild('child');
  TSlider(Form.FindComponent('Slider')).Max := 100;
  for var K := 4 to 40 do TListItem(TListBox(Form.FindComponent('ListBox')).Items.Add).Caption := 'row ' + IntToStr(K);
  for var Text in ['red', 'green', 'blue'] do TComboBox(Form.FindComponent('ComboBox')).Items.Add(Text);
  TGrid(Form.FindComponent('Grid')).Columns.AddColumn('first');
  TGrid(Form.FindComponent('Grid')).Columns.AddColumn('second');
  TGrid(Form.FindComponent('Grid')).RowCount := 3;
  TGrid(Form.FindComponent('Grid')).Cells[0, 1] := 'cell';
  { two pages, a button on each: the tree has the tabs and what the open page holds }
  for var PageName in ['Open', 'Closed'] do
  begin
    var Page := TPageControl(Form.FindComponent('PageControl')).AddTab(PageName);
    var Inside := TButton.Create(Form);
    Inside.Name := 'On' + PageName;
    Inside.Parent := Page;
  end;
  TPageControl(Form.FindComponent('PageControl')).TabIndex := 0;
end;

procedure SetSample;
var
  Done: TStringList;
  I: Integer;
  Info: PPropInfo;
begin
  Done := TStringList.Create;
  for I := 0 to Form.ComponentCount - 1 do
  begin
    for var Prop in ['Caption', 'Text'] do
    begin
      Info := GetPropInfo(Form.Components[I], Prop);
      if (Info <> nil) and (Info^.PropType^.Kind in [tkString, tkLString, tkUString, tkWString]) then
      begin
        SetStrProp(Form.Components[I], Info, 'Sample');
        { a control may refuse it: the PIN boxes take digits }
        if GetStrProp(Form.Components[I], Info) = 'Sample' then
          Done.Add(Form.Components[I].ClassName + '=' + Prop);
        Break;
      end;
    end;
  end;
  Done.SaveToFile(ChangeFileExt(ParamStr(0), '.set'));
end;

begin
  Log := TStringList.Create;
  Application.Initialize;
  { beside the screen and deaf to the keyboard: what the user types meanwhile stays out of the boxes }
  Application.Unattended := True;
  Application.CreateForm(TForm, Form);
  Form.Caption := 'UiaAudit';
  Form.SetBounds(0, 0, 940, 1400);
  Add(TAiChat);
  Add(TBarContainer);
  Add(TBarcode);
  Add(TBevel);
  Add(TButton);
  Add(TChart);
  Add(TCheckBox);
  Add(TCheckGroup);
  Add(TComboBox);
  Add(TDateTimePicker);
  Add(TDbBarcode);
  Add(TDbButtonEdit);
  Add(TDbCheckBox);
  Add(TDbColorButton);
  Add(TDbComboBox);
  Add(TDbComboEdit);
  Add(TDbDateTimePicker);
  Add(TDbEdit);
  Add(TDbGantt);
  Add(TDbGrid);
  Add(TDbImage);
  Add(TDbKanban);
  Add(TDbListBox);
  Add(TDbLookupCombo);
  Add(TDbMaskEdit);
  Add(TDbMemo);
  Add(TDbMonthCalendar);
  Add(TDbNavigator);
  Add(TDbOrgChart);
  Add(TDbRadioGroup);
  Add(TDbRating);
  Add(TDbScheduler);
  Add(TDbSlider);
  Add(TDbSpinEdit);
  Add(TDbSwitch);
  Add(TDbText);
  Add(TDbTreeView);
  Add(TDiffViewer);
  Add(TDockHost);
  Add(TDockPanel);
  Add(TEdit);
  Add(TEditorStatusBar);
  Add(TFlowPanel);
  Add(TGantt);
  Add(TGraphView);
  Add(TGrid);
  Add(TGridPanel);
  Add(TGroupBox);
  Add(TImage);
  Add(TKanban);
  Add(TLabel);
  Add(TLinkLabel);
  Add(TListBox);
  Add(TListView);
  Add(TLottieButton);
  Add(TLottieViewer);
  Add(TMapView);
  Add(TMaskEdit);
  Add(TMemo);
  Add(TMenuBar);
  Add(TMonthCalendar);
  Add(TNavView);
  Add(TObjectInspector);
  Add(TOleControl);
  Add(TOrgChart);
  Add(TOtpInput);
  Add(TPageControl);
  Add(TPaintBox);
  Add(TPanel);
  Add(TPivotFieldList);
  Add(TPivotGrid);
  Add(TProgressBar);
  Add(TRadioButton);
  Add(TRadioGroup);
  Add(TScheduler);
  Add(TScrollBar);
  Add(TScrollBox);
  Add(TSearchBox);
  Add(TShape);
  Add(TShellListView);
  Add(TShellTreeComboBox);
  Add(TShellTreeView);
  Add(TSlider);
  Add(TSpeedButton);
  Add(TSpinEdit);
  Add(TSplitter);
  Add(TStatusBar);
  Add(TSwitch);
  Add(TTabControl);
  Add(TTabSet);
  Add(TTableSizePicker);
  Add(TTerminal);
  Add(TTitleBar);
  Add(TToolBar);
  Add(TToolButton);
  Add(TTreeView);
  Add(TUpDown);
  Add(TValueListEditor);
  Add(TWebView);
  Add(TWizard);
  Add(TWorkbench);
  SetSample;
  Handlers := THandlers.Create;
  SetData;
  Log.SaveToFile(ChangeFileExt(ParamStr(0), '.log'));
  Application.Run;
end.
