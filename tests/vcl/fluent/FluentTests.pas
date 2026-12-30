/// <summary>Vcl.Fluent: a screen written in code - chained, by property names, with lambdas on events.</summary>
unit FluentTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Rtti,
  System.UITypes,
  System.TypInfo,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.ControlEvents,
  Vcl.Graphics,
  Vcl.ExtCtrls,
  Vcl.Buttons,
  Vcl.Edit,
  Vcl.Panel,
  Vcl.ListBox,
  Vcl.Grid,
  Vcl.ComboBox,
  Vcl.CheckControls,
  Vcl.Labels,
  Vcl.Memo,
  Vcl.ListView,
  Vcl.TreeView,
  Vcl.PageControl,
  Vcl.Bar,
  Vcl.StatusBar,
  Vcl.NumberEdit,
  Vcl.Timers,
  Vcl.Forms,
  Vcl.FormFile,
  Vcl.Image.Types,
  Charting.Types,
  Vcl.Fluent;
{$ENDREGION}

type
  { a set whose type has another name for a value: ssCommand = ssMeta }
  TShiftHolder = class(TComponent)
  private
    FShift: TShiftState;
    FStyle: TComboStyle;
  published
    property Shift: TShiftState read FShift write FShift;
    property Style: TComboStyle read FStyle write FStyle;
  end;

  TNamesForm = class(TForm)
  published
    Holder: TShiftHolder;
    Other: TShiftHolder;
  end;

  TFluentTests = class(TTestCase)
  private
    FForm: TForm;
    FCount: Integer;
    procedure Refused(const AProc: TProc; const AWhat: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Chain_BuildsAScreen;
    procedure Chain_KeepsVariables;
    procedure Part_IsMadeAndSet;
    procedure Property_IsSetAndRead;
    procedure Property_TakesNames;
    procedure Property_TakesDelphiNames;
    procedure DelphiNames_AreRegistered;
    procedure FormFile_TellsTheRealName;
    procedure Property_Pairs;
    procedure Json_SetsAll;
    procedure Json_FillsLists;
    procedure Json_Wrong_ChangesNothing;
    procedure Json_ReadsNamed;
    procedure Json_GoesThereAndBack;
    procedure Property_Wrong_IsRefused;
    procedure Event_TakesALambdaDirectly;
    procedure Event_KeepsLocals;
    procedure Event_VarParameterGoesBack;
    procedure Event_AnyOne;
    procedure Event_Wrong_IsRefused;
    procedure Event_OwnerFreedInside;
    procedure Event_IsCleared;
  end;

implementation

procedure TFluentTests.SetUp;
begin
  FForm := TUI.Form('test', 400, 300);
  FCount := 0;
end;

procedure TFluentTests.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TFluentTests.Refused(const AProc: TProc; const AWhat: string);
begin
  var Failed := False;
  try
    AProc();
  except
    on E: EPropertyError do
      Failed := E.Message <> '';
  end;
  Chk.IsTrue(Failed, AWhat);
end;

procedure TFluentTests.Chain_BuildsAScreen;
begin
  Chk.AreEqual('test', FForm.Caption);
  Chk.AreEqual(MulDiv(400, FForm.CurrentPPI, 96), FForm.ClientWidth);

  TUI.Wrap<TForm>(FForm)
    .Add<TPanel>('Footer',
      procedure(P: TPanel)
      begin
        TUI.Wrap<TPanel>(P).Align(alBottom).Size(0, 40)
          .Add<TButton>('Ok').Text('OK').Bounds(8, 8, 96, 24).Prop('Tag', 7);
      end)
    .Add<TEdit>('Name',
      procedure(E: TEdit)
      begin
        TUI.Wrap<TEdit>(E).Align(alTop).Prop('Text', 'a').Prop('Font.Size', 12);
      end);

  Chk.AreEqual(2, FForm.ControlCount);
  var Panel := FForm.FindComponent('Footer') as TPanel;
  Chk.IsTrue(Panel.Align = alBottom);
  var Ok := Panel.FindComponent('Ok') as TButton;
  Chk.AreEqual('OK', Ok.Caption);
  Chk.AreEqual(7, Integer(Ok.Tag));
  Chk.AreEqual(12, (FForm.FindComponent('Name') as TEdit).Font.Size);
end;

procedure TFluentTests.Chain_KeepsVariables;
begin
  var First, Second: TButton;
  TUI.Add<TButton>(FForm).Text('one').Keep(First);
  TUI.Add<TButton>(FForm).Keep(Second).Text('two');
  Chk.AreEqual('one', First.Caption);
  Chk.AreEqual('two', Second.Caption);
end;

procedure TFluentTests.Part_IsMadeAndSet;
begin
  var Timer: TTimer := TUI.New<TTimer>(FForm, 'Tick')
    .Props(['Enabled', False, 'Interval', 500])
    .&On('OnTimer', procedure(Sender: TObject) begin Inc(FCount); end);
  Chk.IsFalse(Timer.Enabled);
  Chk.AreEqual(500, Integer(Timer.Interval));
  Chk.IsTrue(FForm.FindComponent('Tick') = Timer);
  Timer.OnTimer(Timer);
  Chk.AreEqual(1, FCount);
end;

procedure TFluentTests.Property_IsSetAndRead;
begin
  var Edit := TEdit.Create(FForm);
  Edit.SetProperty('Text', 'abc').SetProperty('width', 77).SetProperty('Visible', False).SetProperty('Font.Size', 13);
  Chk.AreEqual('abc', Edit.Text);
  Chk.AreEqual(77, Edit.Width);
  Chk.IsFalse(Edit.Visible);
  Chk.AreEqual(13, Edit.Font.Size);
  Chk.AreEqual(77, Edit.GetProperty<Integer>('Width'));
  Chk.AreEqual('abc', Edit.GetProperty<string>('Text'));
  Chk.AreEqual(13, Edit.GetProperty('Font.Size').AsInteger);
  Chk.IsFalse(Edit.GetProperty<Boolean>('Visible'));
  Chk.IsTrue(Edit.HasProperty('Font.Name'));
  Chk.IsFalse(Edit.HasProperty('Font.Nothing'));
  Chk.IsFalse(Edit.HasProperty('Nothing'));
end;

procedure TFluentTests.Property_TakesNames;
begin
  var Edit := TEdit.Create(FForm);
  Edit.SetProperty('Align', 'alTop').SetProperty('Anchors', '[akLeft,akBottom]').SetProperty('Color', 'clRed')
    .SetProperty('Cursor', 'crHandPoint').SetProperty('Font.Style', '[fsBold]');
  Chk.IsTrue(Edit.Align = alTop);
  Chk.IsTrue(Edit.Color = clRed);
  Chk.IsTrue(Edit.Cursor = crHandPoint);
  Chk.IsTrue(Edit.Font.Style = [fsBold]);
  Edit.SetProperty<TAlign>('Align', alLeft);
  Chk.IsTrue(Edit.Align = alLeft);
  Chk.IsTrue(Edit.GetProperty<TAlign>('Align') = alLeft);
  Edit.SetProperty<TFontStyles>('Font.Style', [fsItalic]);
  Chk.IsTrue(Edit.Font.Style = [fsItalic]);

  var List := TListBox.Create(FForm);
  List.Parent := FForm;
  List.SetProperty('Items', 'a' + sLineBreak + 'b');
  Chk.AreEqual(2, List.Items.Count);
end;

procedure TFluentTests.Property_TakesDelphiNames;
begin
  var Combo := TComboBox.Create(FForm);
  Combo.SetProperties('{"Style": "csDropDownList"}');
  Chk.IsTrue(Combo.Style = cbsDropDownList);
  Chk.IsTrue(Combo.GetProperties(['Style']).Contains('cbsDropDownList'), 'the real name is written');
  Combo.SetProperty('Style', 'CSDROPDOWN');
  Chk.IsTrue(Combo.Style = cbsDropDown);
  Refused(procedure begin Combo.SetProperty('Style', 'csSimple'); end, 'there is no such style');

  var Holder := TShiftHolder.Create(FForm);
  Holder.SetProperty('Shift', '[ssCommand,ssCtrl]');
  Chk.IsTrue(Holder.Shift = [ssMeta, ssCtrl]);
  Holder.SetProperties('{"Shift": ["ssShift", "ssCommand"]}');
  Chk.IsTrue(Holder.Shift = [ssShift, ssMeta]);
  Refused(procedure begin Holder.SetProperty('Shift', '[ssCommand,ssNone]'); end, 'no such value in the set');
end;

procedure TFluentTests.DelphiNames_AreRegistered;

  procedure Known(AType: PTypeInfo; const AName: string; AValue: Integer; const AReal: string);
  begin
    Chk.AreEqual(AValue, GetEnumValue(AType, AName), AName);
    Chk.AreEqual(AReal, GetEnumName(AType, AValue), AName);
  end;

begin
  Known(TypeInfo(TComboBoxStyle), 'csDropDown', Ord(csDropDown), 'cbsDropDown');
  Known(TypeInfo(TComboStyle), 'csDropDownList', Ord(csDropDownList), 'cbsDropDownList');
  Known(TypeInfo(TComboStyle), 'csOwnerDrawFixed', Ord(csOwnerDrawFixed), 'cbsOwnerDrawFixed');
  Known(TypeInfo(TComboStyle), 'csOwnerDrawVariable', Ord(csOwnerDrawVariable), 'cbsOwnerDrawVariable');
  Known(TypeInfo(TResampleFilter), 'rfSpline', Ord(rfSpline), 'rfBSpline');
  Known(TypeInfo(TChartTextAlign), 'ctaLeft', Ord(ctaLeft), 'taLeftJustify');
  Known(TypeInfo(TAlignment), 'ctaCenter', Ord(ctaCenter), 'taCenter');
  Known(TypeInfo(TAlignment), 'ctaRight', Ord(ctaRight), 'taRightJustify');
end;

{ a form file is written with the declared names only }
procedure TFluentTests.FormFile_TellsTheRealName;
begin
  RegisterFormClasses([TShiftHolder]);
  var Diags := CheckFormText(TNamesForm, 'format 1' + sLineBreak + 'form NamesForm: TNamesForm {' + sLineBreak +
    '  Holder: TShiftHolder {' + sLineBreak + '    Style = csDropDownList' + sLineBreak + '    Shift = [ssCtrl, ssCommand]' +
    sLineBreak + '  }' + sLineBreak + '  Other: TShiftHolder {' + sLineBreak + '    Style = cbsDropDownList' + sLineBreak +
    '    Shift = [ssNone]' + sLineBreak + '  }' + sLineBreak + '}', 'names.form');
  var Told := '';
  for var Diag in Diags do
    Told := Told + Diag.ToText + sLineBreak;
  Chk.AreEqual(3, Length(Diags), Told);
  Chk.IsTrue((Diags[0].Code = 'LUMI1004') and Diags[0].Message.EndsWith(': write cbsDropDownList'), Diags[0].ToText);
  Chk.IsTrue((Diags[1].Code = 'LUMI1004') and Diags[1].Message.EndsWith(': write ssMeta'), Diags[1].ToText);
  Chk.IsTrue((Diags[2].Code = 'LUMI1004') and not Diags[2].Message.Contains('write'), Diags[2].ToText);
end;

procedure TFluentTests.Property_Pairs;
begin
  var Button := TButton.Create(FForm);
  Button.SetProperties(['Caption', '확인', 'Width', 96, 'Enabled', False, 'Align', 'alRight', 'Hint', 'x']);
  Chk.AreEqual('확인', Button.Caption);
  Chk.AreEqual(96, Button.Width);
  Chk.IsFalse(Button.Enabled);
  Chk.IsTrue(Button.Align = alRight);
  Chk.AreEqual('x', Button.Hint);
  var Failed := False;
  try
    Button.SetProperties(['Caption']);
  except
    on EArgumentException do
      Failed := True;
  end;
  Chk.IsTrue(Failed);
end;

procedure TFluentTests.Json_SetsAll;
begin
  var Edit := TEdit.Create(FForm);
  Edit.SetProperties('{"Text": "서울", "Width": 120, "Enabled": false, "Align": "alTop", "Anchors": ["akLeft", "akBottom"],' +
    ' "Color": "clRed", "Font": {"Size": 12, "Style": ["fsBold"]}, "Font.Name": "Arial"}').SetProperty('Tag', 3);
  Chk.AreEqual('서울', Edit.Text);
  Chk.IsFalse(Edit.Enabled);
  Chk.IsTrue(Edit.Align = alTop);
  Chk.IsTrue(Edit.Color = clRed);
  Chk.AreEqual(12, Edit.Font.Size);
  Chk.IsTrue(Edit.Font.Style = [fsBold]);
  Chk.AreEqual('Arial', Edit.Font.Name);
  Chk.AreEqual(3, Integer(Edit.Tag));
  Edit.SetProperties('{"Font": {"Style": []}}');
  Chk.IsTrue(Edit.Font.Style = []);

  var Button: TButton := TUI.Add<TButton>(FForm).Props('{"Caption": "확인", "Width": 96}');
  Chk.AreEqual('확인', Button.Caption);
  Chk.AreEqual(96, Button.Width);
end;

procedure TFluentTests.Json_FillsLists;
begin
  var List := TListBox.Create(FForm);
  List.Parent := FForm;
  List.SetProperties('{"Items": ["a", "b", "c"]}');
  Chk.AreEqual(3, List.Items.Count);
  Chk.AreEqual('b', List.Items[1].Caption);

  var Grid := TGrid.Create(FForm);
  Grid.Parent := FForm;
  Grid.SetProperties('{"Columns": [{"Title": "이름", "Width": 90}, {"Title": "금액", "Alignment": "taRightJustify"}]}');
  Chk.AreEqual(2, Grid.Columns.Count);
  Chk.AreEqual('이름', Grid.Columns[0].Title);
  Chk.AreEqual(90, Grid.Columns[0].Width);
  Chk.IsTrue(Grid.Columns[1].Alignment = taRightJustify);
  Grid.SetProperties('{"Columns": []}');
  Chk.AreEqual(0, Grid.Columns.Count);
end;

procedure TFluentTests.Json_Wrong_ChangesNothing;
begin
  var Edit := TEdit.Create(FForm);
  Edit.Width := 50;
  for var Wrong in ['{"Width": 90, "Nothing": 1}', '{"Width": 90, "Font": {"Size": "big"}}', '{"Width": 90, "Text": null}',
    '{"Width": 90, "Anchors": ["akNowhere"]}', '{"Width": 90, "Text": ["a"]}', '{"Width": 90, "Text": {"a": 1}}',
    '{"Width": 90, "OnClick": "Click"}', '{"Width": 90.5}'] do
  begin
    var Failed := False;
    try
      Edit.SetProperties(Wrong);
    except
      on EPropertyError do
        Failed := True;
    end;
    Chk.IsTrue(Failed, Wrong);
    Chk.AreEqual(50, Edit.Width, Wrong);
  end;
  for var Broken in ['', '[1]', '{"Width": ', 'x'] do
  begin
    var Failed := False;
    try
      Edit.SetProperties(Broken);
    except
      on EArgumentException do
        Failed := True;
    end;
    Chk.IsTrue(Failed, 'no object: ' + Broken);
  end;
end;

procedure TFluentTests.Json_ReadsNamed;
begin
  var Edit := TEdit.Create(FForm);
  Edit.SetProperties('{"Text": "서울", "Width": 77, "Color": "clRed", "Anchors": ["akLeft", "akTop"], "Font.Style": ["fsBold"]}');
  Chk.AreEqual('{"Text":"서울","Width":77,"Color":"clRed","Anchors":["akTop","akLeft"],"Font.Style":["fsBold"],"Enabled":true}',
    Edit.GetProperties(['Text', 'Width', 'Color', 'Anchors', 'Font.Style', 'Enabled']));
  Refused(procedure begin Edit.GetProperties(['Nothing']); end, 'no such name');
  Refused(procedure begin Edit.GetProperties(['OnClick']); end, 'an event');
end;

procedure TFluentTests.Json_GoesThereAndBack;
begin
  for var Kind in [TComponentClass(TEdit), TButton, TPanel, TMemo, TListBox, TComboBox, TCheckBox, TLabel, TGrid, TListView,
    TTreeView, TPageControl, TToolBar, TStatusBar, TNumberEdit, TTimer] do
  begin
    var First := Kind.Create(FForm);
    var Second := Kind.Create(FForm);
    if First is TControl then
    begin
      TControl(First).Parent := FForm;
      TControl(Second).Parent := FForm;
      TControl(First).SetBounds(5, 6, 107, 48);
      TControl(First).Hint := '힌트';
    end;
    if First.HasProperty('Font') then
      First.SetProperty('Font.Size', 15);
    First.Tag := 9;
    First.Name := 'First';
    var Text := First.GetProperties;
    Chk.IsFalse(Text.Contains('"Name":"First"'), Kind.ClassName);
    { a docked one would take the other's place }
    First.Free;
    Second.SetProperties(Text);
    Chk.AreEqual(Text, Second.GetProperties, Kind.ClassName);
    Chk.AreEqual(9, Integer(Second.Tag), Kind.ClassName);
    Second.Free;
  end;

  var Grid := TGrid.Create(FForm);
  Grid.Parent := FForm;
  Grid.Columns.AddColumn('이름', 90);
  Grid.Columns.AddColumn('금액', 70).Alignment := taRightJustify;
  var Copied := TGrid.Create(FForm);
  Copied.Parent := FForm;
  Copied.SetProperties(Grid.GetProperties);
  Chk.AreEqual(2, Copied.Columns.Count);
  Chk.AreEqual('금액', Copied.Columns[1].Title);
  Chk.IsTrue(Copied.Columns[1].Alignment = taRightJustify);
end;

procedure TFluentTests.Property_Wrong_IsRefused;
begin
  var Edit := TEdit.Create(FForm);
  Edit.Width := 50;
  Refused(procedure begin Edit.SetProperty('Widht', 1); end, 'no such name');
  Refused(procedure begin Edit.SetProperty('Font.Nothing', 1); end, 'no such name inside');
  Refused(procedure begin Edit.SetProperty('Width.X', 1); end, 'nothing inside a number');
  Refused(procedure begin Edit.SetProperty('Width', '10'); end, 'a text is no number');
  Refused(procedure begin Edit.SetProperty('Width', 1.5); end, 'half a pixel');
  Refused(procedure begin Edit.SetProperty('Width', Int64(1) shl 40); end, 'too large');
  Refused(procedure begin Edit.SetProperty('Text', 5); end, 'a number is no text');
  Refused(procedure begin Edit.SetProperty('Align', 'alNowhere'); end, 'no such value');
  Refused(procedure begin Edit.SetProperty('Align', 1); end, 'a number is no name');
  Refused(procedure begin Edit.SetProperty('Font.Style', '[fsNone]'); end, 'no such style');
  Refused(procedure begin Edit.SetProperty('Font', 1); end, 'a number is no font');
  Refused(procedure begin Edit.GetProperty('Nothing'); end, 'nothing to read');
  Refused(procedure begin Edit.GetProperty<Integer>('Text'); end, 'a text read as a number');
  Chk.AreEqual(50, Edit.Width);
end;

{ no adapter: the language takes a lambda that uses nothing but Self }
procedure TFluentTests.Event_TakesALambdaDirectly;
begin
  var Button := TButton.Create(FForm);
  Button.OnClick := procedure(Sender: TObject) begin Inc(FCount); end;
  Button.Click;
  Chk.AreEqual(1, FCount);
end;

procedure TFluentTests.Event_KeepsLocals;

  procedure Fill(AStep: Integer);
  begin
    TUI.Add<TButton>(FForm, 'B' + AStep.ToString).OnClick(procedure(Sender: TObject) begin Inc(FCount, AStep); end);
    TUI.Add<TEdit>(FForm, 'E' + AStep.ToString)
      .OnChange(procedure(Sender: TObject) begin Inc(FCount, AStep * 100); end)
      .OnKeyPress(procedure(Sender: TObject; var Key: Char) begin Key := 'x'; end)
      .OnMouseDown(procedure(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer) begin Inc(FCount, X); end)
      .OnEnter(procedure(Sender: TObject) begin Inc(FCount); end);
  end;

begin
  Fill(1);
  Fill(10);
  (FForm.FindComponent('B1') as TButton).Click;
  (FForm.FindComponent('B10') as TButton).Click;
  Chk.AreEqual(11, FCount);
  (FForm.FindComponent('E10') as TEdit).Text := 'q';
  Chk.AreEqual(1011, FCount);
end;

procedure TFluentTests.Event_VarParameterGoesBack;
begin
  var Edit := TEdit.Create(FForm);
  Edit.SetEvent('OnKeyDown', procedure(Sender: TObject; var Key: Word; Shift: TShiftState) begin Key := Key + 1; end);
  var Key: Word := 5;
  Edit.OnKeyDown(Edit, Key, [ssCtrl]);
  Chk.AreEqual(6, Integer(Key));
end;

procedure TFluentTests.Event_AnyOne;
begin
  FForm.SetEvent('OnCloseQuery',
    procedure(const AArgs: TArray<TValue>)
    begin
      Chk.IsTrue(AArgs[0].AsObject = FForm);
      Inc(FCount, Length(AArgs));
      AArgs[1] := False;
    end);
  var CanClose := True;
  FForm.OnCloseQuery(FForm, CanClose);
  Chk.AreEqual(2, FCount);
  Chk.IsFalse(CanClose);

  var Edit := TEdit.Create(FForm);
  Edit.SetEvent('OnKeyDown',
    procedure(const AArgs: TArray<TValue>)
    begin
      Chk.AreEqual(9, Integer(AArgs[1].AsOrdinal));
      AArgs[1] := TValue.From<Word>(0);
    end);
  var Key: Word := 9;
  Edit.OnKeyDown(Edit, Key, []);
  Chk.AreEqual(0, Integer(Key));
end;

procedure TFluentTests.Event_Wrong_IsRefused;
begin
  var Edit := TEdit.Create(FForm);
  Refused(procedure begin Edit.SetEvent('OnNothing', procedure(Sender: TObject) begin end); end, 'no such event');
  Refused(procedure begin Edit.SetEvent('Text', procedure(Sender: TObject) begin end); end, 'no event');
  Refused(procedure begin Edit.SetEvent('OnKeyDown', procedure(Sender: TObject) begin end); end, 'other parameters');
  Refused(procedure begin Edit.SetEvent('OnClick', procedure(Sender: TObject; var Key: Char) begin end); end, 'more parameters');
  Chk.IsFalse(Assigned(Edit.OnKeyDown));
  { what was refused left nothing behind }
  Chk.AreEqual(0, Edit.ComponentCount);
end;

{ the component goes while its own lambda runs: the code it returns to is still there }
procedure TFluentTests.Event_OwnerFreedInside;
begin
  var Timer := TTimer.Create(nil);
  Timer.Enabled := False;
  Timer.SetEvent('OnTimer',
    procedure(const AArgs: TArray<TValue>)
    begin
      AArgs[0].AsObject.Free;
      Inc(FCount);
    end);
  var Event := Timer.OnTimer;
  Event(Timer);
  Chk.AreEqual(1, FCount);
end;

procedure TFluentTests.Event_IsCleared;
begin
  var Button := TButton.Create(FForm);
  Button.SetEvent('OnClick', procedure(Sender: TObject) begin Inc(FCount); end).ClearEvent('OnClick');
  Chk.IsFalse(Assigned(Button.OnClick));
  Button.Click;
  Chk.AreEqual(0, FCount);
end;

initialization
  RegisterTest(TFluentTests);

end.
