{ A command that takes no focus does not run while its field holds what is refused. The person gets out: the first Esc
  puts the field back, on every form, and then a cancel button made of a TSpeedButton can be pressed. The form closes. }
unit WayBackTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.DateUtils,
  System.TypInfo,
  System.Variants,
  Winapi.Windows,
  Winapi.Messages,
  Data.DB,
  Data.MemoryDataSet,
  testregistry,
  TestChk,
  KeyTestCase,
  Vcl.Base.Forms,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Edit,
  Vcl.NumberEdit,
  Vcl.Samples.Spin,
  Vcl.Calculator,
  Vcl.DateTimePicker,
  Vcl.Mask,
  Vcl.Memo,
  Vcl.ComboBox,
  Vcl.Grid,
  Vcl.VerticalGrid,
  Vcl.DBGrids,
  Vcl.DataControls,
  Vcl.DbNumberEdit,
  Vcl.DbValueCtrls,
  Vcl.DbExtraCtrls,
  Vcl.DbMoreCtrls,
  Vcl.DbMarkdownEditor,
  Vcl.TextEditor.DB,
  Vcl.Buttons,
  Vcl.Ribbon,
  Vcl.Forms;
{$ENDREGION}

type
  { how the form is closed }
  TClosing = (clCross, clAltF4, clCode);

  TShownEdit = class(TCustomEdit);

  TWayBackTests = class(TKeyTestCase)
  private
    FData: TMemoryDataSet;
    FSource: TDataSource;
    FUndo: TSpeedButton;
    FRefuses: Boolean;
    FTold: Integer;
    FMessage: string;
    FHint: string;
    FFound: string;
    FOpened: Integer;
    procedure ItemOpened(ASender: TObject; AItem: TRibbonItem);
    procedure Click(AControl: TWinControl);
    procedure UseData(AType: TFieldType; const AValue: Variant);
    function  Add(AClass: TControlClass): TWinControl;
    procedure Open(AField: TWinControl; AKeyEntry: Boolean);
    procedure StartAgain;
    procedure RefuseIt(Sender: TField);
    procedure Failed(Sender: TObject; E: Exception);
    procedure RaiseAnother(Sender: TObject);
    { refused, Esc, and the button runs }
    procedure Back(AField: TWinControl; const AKept, AWhy: string);
    procedure Refused(const AClass: TControlClass; AType: TFieldType; const AValue: Variant; const ATyped: string;
      AKeyEntry, AByField: Boolean);
    procedure Closes(AClass: TControlClass; AType: TFieldType; const AValue: Variant; const ATyped: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Data_RefusedByTheField;
    procedure Data_NoValue;
    procedure Cells;
    procedure Unbound;
    procedure NoCancelButton;
    procedure SecondEscCancels;
    procedure Told_AtTheField;
    procedure Told_ByAnException;
    procedure Form_Closes;
    procedure Form_ClosesFromTheRibbon;
  end;

implementation

function TextOf(AField: TWinControl): string;
begin
  Result := if AField is TCustomMemo then TCustomMemo(AField).Text else
    if AField is TCustomComboBox then TCustomComboBox(AField).Text else
    if AField is TCustomEdit then TCustomEdit(AField).Text else
    if AField is TDateTimePicker then DateTimeToStr(TDateTimePicker(AField).DateTime) else
    if IsPublishedProp(AField, 'Text') then GetStrProp(AField, 'Text') else '';
end;

procedure TWayBackTests.SetUp;
begin
  inherited;
  FRefuses := False;
  FTold := 0;
  FMessage := '';
  FHint := '';
  FFound := '';
end;

procedure TWayBackTests.TearDown;
begin
  Application.OnException := nil;
  FRefuses := False;
  inherited;
  FreeAndNil(FSource);
  FreeAndNil(FData);
end;

procedure TWayBackTests.StartAgain;
begin
  FRefuses := False;
  if Assigned(FData) then
    FData.Cancel;
  Form.Free;
  FreeAndNil(FSource);
  FreeAndNil(FData);
  var Found := FFound;
  SetUp;
  FFound := Found;
end;

procedure TWayBackTests.RefuseIt(Sender: TField);
begin
  if FRefuses then
    DatabaseError('not that one');
end;

procedure TWayBackTests.Failed(Sender: TObject; E: Exception);
begin
  Inc(FTold);
  FMessage := E.Message;
  FHint := RefusalHint(E);
end;

procedure TWayBackTests.RaiseAnother(Sender: TObject);
begin
  raise Exception.Create('another');
end;

procedure TWayBackTests.Click(AControl: TWinControl);
begin
  var Where := AControl.ClientToScreen(Point(AControl.Width div 2, AControl.Height div 2));
  Where := Form.ScreenToClient(Where);
  var Place := MakeLParam(Where.X, Where.Y);
  PostMessage(Form.Handle, WM_LBUTTONDOWN, MK_LBUTTON, Place);
  PostMessage(Form.Handle, WM_LBUTTONUP, 0, Place);
  Pump;
end;

procedure TWayBackTests.UseData(AType: TFieldType; const AValue: Variant);
begin
  FData := TMemoryDataSet.Create(nil);
  FData.AddField('Item', AType, if AType = ftString then 40 else 0);
  FData.Open;
  FSource := TDataSource.Create(nil);
  FSource.DataSet := FData;
  FData.AppendRecord([AValue]);
  FData.FieldByName('Item').OnValidate := RefuseIt;
end;

function TWayBackTests.Add(AClass: TControlClass): TWinControl;
begin
  Result := TWinControl(AClass.Create(Form));
  Result.Parent := Form;
  Result.SetBounds(10, 10, 300, if (Result is TCustomGrid) or (Result is TCustomVerticalGrid) then 120 else 28);
  if Result is TDBComboBox then
    TDBComboBox(Result).Style := cbsDropDown;
  if Assigned(FSource) and IsPublishedProp(Result, 'DataSource') then
  begin
    SetObjectProp(Result, 'DataSource', FSource);
    if IsPublishedProp(Result, 'DataField') then
      SetStrProp(Result, 'DataField', 'Item');
  end;
end;

procedure TWayBackTests.Open(AField: TWinControl; AKeyEntry: Boolean);
begin
  Application.OnException := Failed;
  Form.KeyEntry := if AKeyEntry then keOn else keOff;
  { a cancel button of the program's own: it was not told to leave the field alone }
  FUndo := TSpeedButton.Create(Form);
  FUndo.OnClick := CountOk;
  Place(FUndo, 6);
  Form.Show;
  Pump;
  SetActiveWindow(Form.Handle);
  AField.SetFocus;
  if AField is TCustomGrid then
    TCustomGrid(AField).EditorMode := True;
  if AField is TCustomVerticalGrid then
    TCustomVerticalGrid(AField).BeginEdit(0, 0);
  Pump;
end;

procedure TWayBackTests.Back(AField: TWinControl; const AKept, AWhy: string);
begin
  Oks := 0;
  Cancels := 0;
  Click(FUndo);
  if Oks <> 0 then
  begin
    FFound := FFound + AWhy + ': not refused; ';
    Exit;
  end;
  Press(VK_ESCAPE);
  if Cancels <> 0 then
    FFound := FFound + AWhy + ': Esc cancelled the form; ';
  if TextOf(AField) <> AKept then
    FFound := FFound + Format('%s: "%s" for "%s"; ', [AWhy, TextOf(AField), AKept]);
  Click(FUndo);
  if Oks <> 1 then
    FFound := FFound + AWhy + ': the button is still held (' + FMessage + '); ';
  if (Cancels <> 0) or not Form.Visible then
    FFound := FFound + AWhy + ': cancelled; ';
end;

procedure TWayBackTests.Refused(const AClass: TControlClass; AType: TFieldType; const AValue: Variant;
  const ATyped: string; AKeyEntry, AByField: Boolean);
begin
  UseData(AType, AValue);
  var Field := Add(AClass);
  Open(Field, AKeyEntry);
  var Kept := TextOf(Field);
  if Field is TCustomEdit then
    TCustomEdit(Field).SelectAll;
  if Field is TDBComboBox then
    TDBComboBox(Field).SelectAll;
  if Field is TDBCheckBox then
    Press(VK_SPACE)
  else
    Say(ATyped);
  FRefuses := AByField;
  var Why := AClass.ClassName + (if AKeyEntry then ', KeyEntry' else '');
  Back(Field, Kept, Why);
  if (FData.FieldByName('Item').AsVariant <> AValue) then
    FFound := FFound + Why + ': written; ';
  StartAgain;
end;

procedure TWayBackTests.Data_RefusedByTheField;
begin
  for var KeyEntry in [False, True] do
  begin
    for var FieldClass in TArray<TControlClass>([TDBEdit, TDBMemo, TDBButtonEdit, TDBMaskEdit, TDBComboEdit,
      TDBComboBox, TDBPasswordEdit, TDBFileEdit, TDBSearchBox]) do
      Refused(FieldClass, ftString, 'five', '12', KeyEntry, True);
    for var FieldClass in TArray<TControlClass>([TDBSpinEdit, TDBCalcEdit, TDBNumberEdit]) do
      Refused(FieldClass, ftInteger, 5, '12', KeyEntry, True);
    Refused(TDBDateTimePicker, ftDate, EncodeDate(2026, 3, 10), '2027', KeyEntry, True);
    Refused(TDBCheckBox, ftBoolean, False, ' ', KeyEntry, True);
  end;
  Chk.AreEqual('', FFound);
end;

{ what was typed is no value for the field }
procedure TWayBackTests.Data_NoValue;
begin
  for var KeyEntry in [False, True] do
  begin
    Refused(TDBEdit, ftDate, EncodeDate(2026, 3, 10), '99/99', KeyEntry, False);
    Refused(TDBEdit, ftInteger, 5, '1-2', KeyEntry, False);
    Refused(TDBComboBox, ftDate, EncodeDate(2026, 3, 10), '99/99', KeyEntry, False);
    Refused(TDBSpinEdit, ftInteger, 5, '1.5', KeyEntry, False);
    Refused(TDBNumberEdit, ftInteger, 5, '1.5', KeyEntry, False);
  end;
  Chk.AreEqual('', FFound);
end;

procedure TWayBackTests.Cells;
begin
  for var KeyEntry in [False, True] do
    for var GridClass in TArray<TControlClass>([TDBGrid, TDBVerticalGrid]) do
      for var Kind in [ftInteger, ftString, ftDate] do
      begin
        var Kept: Variant := if Kind = ftInteger then Variant(5) else if Kind = ftString then Variant('five') else
          Variant(EncodeDate(2026, 3, 10));
        UseData(Kind, Kept);
        var Grid := Add(GridClass);
        Open(Grid, KeyEntry);
        Say(if Kind = ftDate then '2027' else '12');
        FRefuses := True;
        var Why := GridClass.ClassName + ' ' + FieldTypeNames[Kind] + (if KeyEntry then ', KeyEntry' else '');
        Back(Grid, '', Why);
        if FData.FieldByName('Item').AsVariant <> Kept then
          FFound := FFound + Why + ': written; ';
        StartAgain;
      end;
  Chk.AreEqual('', FFound);
end;

procedure TWayBackTests.Unbound;
begin
  for var KeyEntry in [False, True] do
  begin
    var Suffix := if KeyEntry then ', KeyEntry' else '';

    var Number := Add(TNumberEdit) as TNumberEdit;
    Number.Value := 5;
    Open(Number, KeyEntry);
    Number.SelectAll;
    Say('1.5');
    Back(Number, '5', 'a number with decimals' + Suffix);
    StartAgain;

    var Spin := Add(TSpinEdit) as TSpinEdit;
    Spin.Value := 5;
    Open(Spin, KeyEntry);
    Spin.SelectAll;
    Say('1.5');
    Back(Spin, '5', 'TSpinEdit' + Suffix);
    StartAgain;

    var Day := Add(TDateTimePicker) as TDateTimePicker;
    Day.DateTime := EncodeDate(2026, 3, 10);
    Open(Day, KeyEntry);
    var Kept := TextOf(Day);
    { no year and no day; the picker shows the one before again by itself }
    Say('99');
    Oks := 0;
    Cancels := 0;
    Click(FUndo);
    Click(FUndo);
    if (Oks = 0) or (Cancels <> 0) or (TextOf(Day) <> Kept) then
      FFound := FFound + 'TDateTimePicker' + Suffix + ' ' + TextOf(Day) + '; ';
    StartAgain;
  end;
  Chk.AreEqual('', FFound);
end;

procedure TWayBackTests.NoCancelButton;
begin
  UseData(ftInteger, 5);
  var Field := Add(TDBNumberEdit);
  FreeAndNil(Cancel);
  Open(Field, False);
  TCustomEdit(Field).SelectAll;
  Say('12');
  FRefuses := True;
  Back(Field, '5', 'no cancel button');
  Chk.AreEqual('', FFound);
end;

{ the field is put back once; Esc is the form's again. Where nothing was refused it always is }
procedure TWayBackTests.SecondEscCancels;
begin
  UseData(ftInteger, 5);
  var Field := Add(TDBNumberEdit);
  Open(Field, False);
  TCustomEdit(Field).SelectAll;
  Say('12');
  FRefuses := True;
  Click(FUndo);
  Press(VK_ESCAPE);
  Chk.AreEqual(0, Cancels);
  Press(VK_ESCAPE);
  Chk.AreEqual(1, Cancels);

  FRefuses := False;
  TCustomEdit(Field).SelectAll;
  Say('7');
  Press(VK_ESCAPE);
  Chk.AreEqual(2, Cancels, 'as before');
  Chk.AreEqual('7', TextOf(Field));
  Click(FUndo);
  Press(VK_ESCAPE);
  Chk.AreEqual(3, Cancels, 'the command ran');
end;

procedure TWayBackTests.Told_AtTheField;
begin
  var Number := Add(TNumberEdit) as TNumberEdit;
  Open(Number, False);
  Say('1.5');
  Click(FUndo);
  Chk.AreEqual(0, Oks);
  var Shown := TShownEdit(Number).Balloon.Text;
  Chk.IsTrue(Shown.StartsWith(Number.ErrorText) and Shown.Contains('Esc'), Shown);
  Chk.IsTrue(Number.ErrorText <> '');
  Chk.IsFalse(Number.ErrorText.Contains('Esc'), 'the reason itself is as it was');
end;

procedure TWayBackTests.Told_ByAnException;
begin
  UseData(ftInteger, 5);
  var Field := Add(TDBNumberEdit);
  Open(Field, False);
  TCustomEdit(Field).SelectAll;
  Say('12');
  FRefuses := True;
  Click(FUndo);
  Chk.AreEqual(1, FTold);
  Chk.AreEqual('not that one', FMessage, 'what the program gets');
  Chk.IsTrue(FHint.Contains('Esc'), FHint);
  { any other error has no such way back }
  FData.FieldByName('Item').OnValidate := nil;
  FUndo.OnClick := RaiseAnother;
  Click(FUndo);
  Chk.AreEqual('another', FMessage);
  Chk.AreEqual('', FHint);
end;

procedure TWayBackTests.Closes(AClass: TControlClass; AType: TFieldType; const AValue: Variant; const ATyped: string);
begin
  for var Pressed in [False, True] do
    for var Closing := Low(TClosing) to High(TClosing) do
    begin
      UseData(AType, AValue);
      var Field := Add(AClass);
      Open(Field, False);
      if Field is TCustomEdit then
        TCustomEdit(Field).SelectAll;
      Say(ATyped);
      FRefuses := True;
      { refused once already, or still being typed }
      if Pressed then
        Click(FUndo);
      var Before := FTold;
      case Closing of
        clCross:
          PostMessage(Form.Handle, WM_SYSCOMMAND, SC_CLOSE, 0);
        clAltF4:
          begin
            HoldKey(VK_MENU, True);
            PostMessage(Form.Handle, WM_SYSKEYDOWN, VK_F4, 1 or (1 shl 29));
          end;
        clCode:
          Form.Close;
      end;
      Pump;
      HoldKey(VK_MENU, False);
      var Why := Format('%s %s%s: ', [AClass.ClassName, GetEnumName(TypeInfo(TClosing), Ord(Closing)),
        if Pressed then ', refused' else '']);
      if Form.Visible then
        FFound := FFound + Why + 'open; ';
      if FTold <> Before then
        FFound := FFound + Why + 'told ' + FMessage + '; ';
      if FData.FieldByName('Item').AsVariant <> AValue then
        FFound := FFound + Why + 'written; ';
      StartAgain;
    end;
end;

procedure TWayBackTests.Form_Closes;
begin
  Closes(TDBEdit, ftDate, EncodeDate(2026, 3, 10), '99/99');
  Closes(TDBEdit, ftString, 'five', '12');
  Closes(TDBMemo, ftString, 'five', '12');
  Closes(TDBMaskEdit, ftString, 'five', '12');
  Closes(TDBComboBox, ftString, 'five', '12');
  Closes(TDBNumberEdit, ftInteger, 5, '1.5');
  Closes(TDBDateTimePicker, ftDate, EncodeDate(2026, 3, 10), '2027');
  Closes(TDBGrid, ftInteger, 5, '12');
  Closes(TDBVerticalGrid, ftInteger, 5, '12');
  Chk.AreEqual('', FFound);
end;

procedure TWayBackTests.ItemOpened(ASender: TObject; AItem: TRibbonItem);
begin
  Inc(FOpened);
end;

{ F4 opens the item the keys are on; Alt+F4 is the window's }
procedure TWayBackTests.Form_ClosesFromTheRibbon;
begin
  for var Kind in [rikDropdown, rikSplit] do
  begin
    var Ribbon := TRibbon.Create(Form);
    Ribbon.Parent := Form;
    Ribbon.OnItemDropdown := ItemOpened;
    Ribbon.Tabs.Add('Home').Groups.Add('File').Items.AddButton('More', 'save', risLarge).Kind := Kind;
    Form.Show;
    Pump;
    SetActiveWindow(Form.Handle);
    Ribbon.SetFocus;
    Pump;
    Press(VK_DOWN);
    FOpened := 0;
    Press(VK_F4);
    Chk.AreEqual(1, FOpened, 'F4');

    HoldKey(VK_MENU, True);
    PostMessage(Form.Handle, WM_SYSKEYDOWN, VK_DOWN, 1 or (1 shl 29));
    Pump;
    Chk.AreEqual(2, FOpened, 'Alt+Down');
    PostMessage(Form.Handle, WM_SYSKEYDOWN, VK_F4, 1 or (1 shl 29));
    Pump;
    HoldKey(VK_MENU, False);
    Chk.AreEqual(2, FOpened, 'Alt+F4 opens nothing');
    Chk.IsFalse(Form.Visible, 'Alt+F4 closes the form');
    Ribbon.Free;
  end;
end;

initialization
  RegisterTest(TWayBackTests);
end.
