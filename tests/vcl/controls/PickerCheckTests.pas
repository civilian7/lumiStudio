{ The check box of a date picker, and picking with up/down buttons (ShowCheckbox, Checked, DateMode): what the mouse and
  the keys do, what a form file keeps, and what a field that is NULL shows. }
unit PickerCheckTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  Data.DB,
  Data.MemoryDataSet,
  fpcunit,
  testregistry,
  TestChk,
  OwnDesktop,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Clipbrd,
  Vcl.PopupControl,
  Vcl.MonthCalendar,
  Vcl.DateTimePicker,
  Vcl.DataControls,
  Vcl.UIAProvider;
{$ENDREGION}

type
  TPickerCheckTests = class(TTestCase)
  private
    FHost: TForm;
    FPicker: TDateTimePicker;
    FChanges: Integer;
    procedure Changed(ASender: TObject);
    procedure Show(APicker: TDateTimePicker);
    procedure Press(AKey: Word);
    procedure Say(ALetter: Char);
    procedure Click(AX: Integer; AY: Integer = 15);
    { on or off, the date, and how often OnChange came since the last time }
    function  State: string;
    function  UIA: IAccessibleControl;
    function  Reloaded: TDateTimePicker;
  protected
    procedure SetUp; override;
    procedure RunBare; override;
    procedure TearDown; override;
  published
    procedure Checked_IsTheOppositeOfEmpty;
    procedure Box_ClickedAndSpace;
    procedure Off_KeysChangeNothing;
    procedure ReadOnly_BoxStays;
    procedure Calendar_TurnsTheBoxOn;
    procedure UpDown_HasNoCalendar;
    procedure Form_KeepsTheBoxOff;
    procedure Field_NullIsOff;
    procedure Field_OutsideTheRange_IsShownAsItIs;
    procedure Uia_TellsAndToggles;
    procedure Clipboard_TakesAPointer;
  end;

implementation

const
  { on the check box, at 100% }
  BOX_X = 14;

procedure TPickerCheckTests.RunBare;
const
  INPUT_TESTS = 'Box_ClickedAndSpace,Off_KeysChangeNothing,ReadOnly_BoxStays,Calendar_TurnsTheBoxOn,UpDown_HasNoCalendar,Field_NullIsOff,' +
    'Field_OutsideTheRange_IsShownAsItIs';
begin
  if not RanOnOwnDesktop(Self, INPUT_TESTS) then
    inherited RunBare;
end;

procedure TPickerCheckTests.SetUp;
begin
  Application.Unattended := True;
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(0, 0, 400, 200);
  Show(TDateTimePicker.Create(FHost));
end;

procedure TPickerCheckTests.TearDown;
begin
  FreeAndNil(FHost);
end;

procedure TPickerCheckTests.Changed(ASender: TObject);
begin
  Inc(FChanges);
end;

procedure TPickerCheckTests.Show(APicker: TDateTimePicker);
begin
  FPicker := APicker;
  FPicker.Parent := FHost;
  FPicker.SetBounds(0, 0, 220, 30);
  FPicker.Format := 'yyyy-MM-dd';
  FPicker.OnChange := Changed;
  FPicker.DateTime := EncodeDate(2026, 3, 15);
  FHost.Show;
  FPicker.SetFocus;
  Application.ProcessMessages;
  FChanges := 0;
end;

procedure TPickerCheckTests.Press(AKey: Word);
begin
  SendMessage(FPicker.Handle, WM_KEYDOWN, AKey, 1);
end;

procedure TPickerCheckTests.Say(ALetter: Char);
begin
  SendMessage(FPicker.Handle, WM_CHAR, Ord(ALetter), 1);
end;

procedure TPickerCheckTests.Click(AX, AY: Integer);
begin
  SendMessage(FHost.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(AX, AY));
  SendMessage(FHost.Handle, WM_LBUTTONUP, 0, MakeLParam(AX, AY));
end;

function TPickerCheckTests.State: string;
begin
  Result := (if FPicker.Checked then 'on ' else 'off ') + FormatDateTime('yyyy-mm-dd', FPicker.DateTime) + ' ' + FChanges.ToString;
  FChanges := 0;
end;

function TPickerCheckTests.UIA: IAccessibleControl;
begin
  Chk.IsTrue(Supports(FPicker, IAccessibleControl, Result));
end;

function TPickerCheckTests.Reloaded: TDateTimePicker;
begin
  var Stream := autofree TMemoryStream.Create;
  Stream.WriteComponent(FPicker);
  Stream.Position := 0;
  Result := TDateTimePicker.Create(nil);
  Stream.ReadComponent(Result);
end;

procedure TPickerCheckTests.Checked_IsTheOppositeOfEmpty;
begin
  Chk.IsFalse(FPicker.ShowCheckbox);
  Chk.IsTrue(FPicker.Checked);
  Chk.IsTrue(FPicker.DateMode = dmComboBox);

  FPicker.ShowCheckbox := True;
  FPicker.Checked := False;
  Chk.IsTrue(FPicker.IsEmpty);
  Chk.AreEqual('off 2026-03-15 0', State, 'the date stays, and code gives no OnChange');
  FPicker.Checked := True;
  Chk.IsFalse(FPicker.IsEmpty);
  Chk.AreEqual('on 2026-03-15 0', State);
  FPicker.Clear;
  Chk.IsFalse(FPicker.Checked, 'emptied');
  FPicker.DateTime := EncodeDate(2026, 4, 1);
  Chk.AreEqual('on 2026-04-01 0', State, 'a date turns it on, as in Delphi');

  FPicker.Checked := False;
  FPicker.Required := True;
  var Why := '';
  Chk.IsFalse((FPicker as IValidatable).ValidateInput(Why), 'off is no value');
end;

procedure TPickerCheckTests.Box_ClickedAndSpace;
begin
  Press(VK_SPACE);
  Chk.AreEqual('on 2026-03-15 0', State, 'no box');
  FPicker.ShowCheckbox := True;
  Click(BOX_X);
  Chk.AreEqual('off 2026-03-15 1', State);
  Click(BOX_X);
  Chk.AreEqual('on 2026-03-15 1', State);
  Press(VK_SPACE);
  Say(' ');
  Chk.AreEqual('off 2026-03-15 1', State);
  Press(VK_SPACE);
  Chk.AreEqual('on 2026-03-15 1', State);
  Press(VK_RIGHT);
  Press(VK_UP);
  Chk.AreEqual('on 2027-03-15 1', State, 'the first field is right of the box');
  Press(VK_LEFT);
  Press(VK_UP);
  Chk.AreEqual('on 2027-03-15 0', State, 'the box has nothing to step');
end;

procedure TPickerCheckTests.Off_KeysChangeNothing;
begin
  FPicker.ShowCheckbox := True;
  FPicker.AllowEmpty := True;
  FPicker.MinDate := EncodeDate(2020, 1, 1);
  FPicker.MaxDate := EncodeDate(2030, 1, 1);
  FPicker.Checked := False;
  for var Key in TArray<Word>.Create(VK_RIGHT, VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT, VK_HOME, VK_END, VK_DELETE) do
    Press(Key);
  Say('7');
  Click(60);
  Press(VK_UP);
  { the up button: left of the one of the calendar }
  Click(220 - 30, 5);
  FPicker.Perform(WM_MOUSEWHEEL, MakeWParam(0, 120), 0);
  Chk.AreEqual('off 2026-03-15 0', State);

  FPicker.Checked := True;
  Press(VK_DELETE);
  Chk.AreEqual('off 2026-03-15 1', State, 'Delete turns the box off');
end;

procedure TPickerCheckTests.ReadOnly_BoxStays;
begin
  FPicker.ShowCheckbox := True;
  FPicker.ReadOnly := True;
  Click(BOX_X);
  Press(VK_SPACE);
  Chk.AreEqual('on 2026-03-15 0', State);
end;

{ a day picked in the calendar is a value; a picker that is read-only only shows the calendar }
procedure TPickerCheckTests.Calendar_TurnsTheBoxOn;
begin
  PopupDriver :=
    procedure(APopup: TPopupControl)
    begin
      for var I := 0 to APopup.ControlCount - 1 do
        if APopup.Controls[I] is TMonthCalendar then
        begin
          var Calendar := TMonthCalendar(APopup.Controls[I]);
          Calendar.Date := EncodeDate(2026, 3, 20);
          Calendar.OnDateSelect(Calendar);
          Exit;
        end;
    end;
  try
    FPicker.ShowCheckbox := True;
    FPicker.Checked := False;
    FPicker.DroppedDown := True;
    Application.ProcessMessages;
    Chk.IsFalse(FPicker.DroppedDown);
    Chk.AreEqual('on 2026-03-20 1', State);

    FPicker.DateTime := EncodeDate(2026, 3, 15);
    FPicker.ReadOnly := True;
    FPicker.DroppedDown := True;
    Application.ProcessMessages;
    Chk.IsFalse(FPicker.DroppedDown, 'it closes all the same');
    Chk.AreEqual('on 2026-03-15 0', State, 'read-only');
  finally
    PopupDriver := nil;
  end;
end;

procedure TPickerCheckTests.UpDown_HasNoCalendar;
begin
  FPicker.ShowSpinButtons := False;
  FPicker.DateMode := dmUpDown;
  Chk.IsFalse(upExpandCollapse in UIA.UIAPatterns);
  Chk.IsTrue(UIA.UIARole = urEdit);
  Press(VK_F4);
  Chk.IsFalse(FPicker.IsDropdownOpen);
  { the only button is at the right end }
  Click(220 - 8, 5);
  Chk.AreEqual('on 2027-03-15 1', State);
  Click(220 - 8, 25);
  Chk.AreEqual('on 2026-03-15 1', State);
  Press(VK_RIGHT);
  Click(220 - 8, 5);
  Chk.AreEqual('on 2026-04-15 1', State, 'the field that is picked');
  FPicker.DateMode := dmComboBox;
  Chk.IsTrue(upExpandCollapse in UIA.UIAPatterns);
end;

procedure TPickerCheckTests.Form_KeepsTheBoxOff;
begin
  FPicker.ShowCheckbox := True;
  FPicker.DateMode := dmUpDown;
  FPicker.Checked := False;
  FPicker.Name := 'Due';
  var Again := autofree Reloaded;
  Chk.IsTrue(Again.ShowCheckbox);
  Chk.IsTrue(Again.DateMode = dmUpDown);
  Chk.IsFalse(Again.Checked);
  Chk.AreEqual('2026-03-15', FormatDateTime('yyyy-mm-dd', Again.DateTime));
  Again.DateTime := EncodeDate(2026, 4, 1);
  Chk.IsTrue(Again.Checked, 'only while it is read');
end;

procedure TPickerCheckTests.Field_NullIsOff;
begin
  var Table := TMemoryDataSet.Create(FHost);
  Table.AddField('Due', ftDate);
  Table.Open;
  Table.Append;
  Table.FieldByName('Due').AsDateTime := EncodeDate(2026, 5, 5);
  Table.Post;
  Table.Append;
  Table.Post;
  Table.First;
  var Source := TDataSource.Create(FHost);
  Source.DataSet := Table;
  var Bound := TDBDateTimePicker.Create(FHost);
  Bound.ShowCheckbox := True;
  Show(Bound);
  Bound.DataSource := Source;
  Bound.DataField := 'Due';
  Application.ProcessMessages;
  FChanges := 0;
  Chk.AreEqual('on 2026-05-05 0', State);

  Table.Next;
  Chk.IsFalse(Bound.Checked, 'NULL');
  Chk.IsTrue(Table.State = dsBrowse, 'showing it changes nothing');
  Table.First;
  Chk.AreEqual('on 2026-05-05 0', State);

  Click(BOX_X);
  Chk.IsFalse(Bound.Checked);
  Click(BOX_X);
  Chk.AreEqual('on 2026-05-05 2', State, 'on again gives the date back');
  Click(BOX_X);
  Table.Post;
  Chk.IsTrue(Table.FieldByName('Due').IsNull, 'off is NULL');
  Chk.IsFalse(Bound.Checked);
end;

{ the record's date, not the nearest one MinDate allows: that one was taken for the record's }
procedure TPickerCheckTests.Field_OutsideTheRange_IsShownAsItIs;
begin
  var Table := TMemoryDataSet.Create(FHost);
  Table.AddField('Made', ftDateTime);
  Table.AddField('Note', ftString, 20);
  Table.Open;
  var Old := EncodeDate(2020, 1, 2) + EncodeTime(13, 45, 10, 123);
  Table.AppendRecord([Old, 'a']);
  Table.AppendRecord([EncodeDate(2026, 5, 6), 'b']);
  Table.First;
  var Source := TDataSource.Create(FHost);
  Source.DataSet := Table;
  var Bound := TDBDateTimePicker.Create(FHost);
  Show(Bound);
  Bound.MinDate := EncodeDate(2025, 1, 1);
  Bound.DataSource := Source;
  Bound.DataField := 'Made';
  Application.ProcessMessages;
  Chk.AreEqual('on 2020-01-02 0', State, 'loaded');

  Bound.MaxDate := EncodeDate(2030, 1, 1);
  Chk.AreEqual('on 2020-01-02 0', State, 'the range set while it is shown');
  Table.Next;
  Chk.AreEqual('on 2026-05-06 0', State);
  Table.First;
  Chk.AreEqual('on 2020-01-02 0', State, 'back on it');

  { another field changed, the date only walked through }
  Table.Edit;
  Table.FieldByName('Note').AsString := 'c';
  Press(VK_RIGHT);
  Press(VK_RIGHT);
  FHost.ActiveControl := nil;
  if Table.State = dsEdit then
    Table.Post;
  Chk.IsTrue(Table.FieldByName('Made').AsDateTime = Old, 'saved as it was, to the millisecond');
  Chk.AreEqual('c', Table.FieldByName('Note').AsString);

  { what the user enters is held to the range, and giving the edit up shows the record's date again }
  Bound.SetFocus;
  Press(VK_UP);
  Chk.AreEqual('on 2025-01-01 1', State, 'stepped');
  Bound.UndoEdit;
  Chk.AreEqual('on 2020-01-02 1', State, 'undone');
  Table.Cancel;
  Bound.DateTime := EncodeDate(2021, 1, 1);
  Chk.AreEqual('on 2025-01-01 0', State, 'set by the program');
end;

procedure TPickerCheckTests.Uia_TellsAndToggles;
begin
  Chk.IsFalse(upToggle in UIA.UIAPatterns);
  FPicker.ShowCheckbox := True;
  Chk.IsTrue(upToggle in UIA.UIAPatterns);
  Chk.IsTrue(UIA.UIAToggleState = utOn);
  UIA.UIAToggle;
  Chk.IsTrue(UIA.UIAToggleState = utOff);
  Chk.IsTrue(UIA.UIAReadOnly, 'the date cannot be set while it is off');
  Chk.AreEqual('off 2026-03-15 1', State);
  FPicker.Enabled := False;
  UIA.UIAToggle;
  Chk.AreEqual('off 2026-03-15 0', State);
end;

{ the clipboard is the person's: only that a call as in Delphi compiles }
procedure TPickerCheckTests.Clipboard_TakesAPointer;
begin
  var Put: procedure(Buffer: PChar) of object := Clipboard.SetTextBuf;
  Chk.IsTrue(Assigned(Put));
end;

initialization
  RegisterTest(TPickerCheckTests);

end.
