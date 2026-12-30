{ KeyEntry where the fields are not plain ones: data controls, the cells of a grid, an MDI child, and commands from a
  ribbon and a menu on the screen while something is being typed. }
unit KeyEntryPlaceTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.TypInfo,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  KeyTestCase,
  Data.DB,
  Data.MemoryDataSet,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.PopupControl,
  Vcl.ShortCuts,
  Vcl.ActionList,
  Vcl.Edit,
  Vcl.NumberEdit,
  Vcl.DataControls,
  Vcl.DbNumberEdit,
  Vcl.DbExtraCtrls,
  Vcl.DbMoreCtrls,
  Vcl.DbValueCtrls,
  Vcl.DBGrids,
  Vcl.Grid,
  Vcl.GridEditorAdapters,
  Vcl.NavView,
  Vcl.Accordion,
  Vcl.FieldPanel,
  Vcl.Buttons,
  KeyBaseForm,
  KeyOnForm,
  KeyOffForm,
  KeyAppForm,
  Vcl.Ribbon,
  Vcl.BarBase,
  Vcl.Bar,
  Vcl.Timers,
  Vcl.Forms;
{$ENDREGION}

type
  TOpenText = class(TCustomEdit)
  public
    property Text;
  end;

  TKeyEntryPlaceTests = class(TKeyTestCase)
  private
    FData: TMemoryDataSet;
    FSource: TDataSource;
    FBefore, FAfter: TEdit;
    FGrid: TGrid;
    FMenu: TPopupMenu;
    FMenuTimer: TTimer;
    FMenuStep: Integer;
    FRuns: Integer;
    FSeen: string;
    FCancelMoves: Boolean;
    { what a command reads when it runs }
    FRead: TFunc<string>;
    { what LookAtKey does with Enter and Esc }
    FTakesKey: Boolean;
    FMovesTo: TEdit;
    function  Special(ARow: Integer; AKeys: TEditSpecialKeys = [eskReturn]): TEdit;
    procedure Start(AControl: TCustomControl);
    procedure Another(ARow: Integer);
    procedure UseData;
    function  Bound(AClass: TComponentClass; ARow: Integer; const AField: string): TCustomControl;
    function  Value(const AField: string): string;
    procedure CheckField(AClass: TComponentClass; const AField, ATyped, AWas, AIs: string);
    procedure OpenGrid(AKind: TEditorKind);
    procedure Ran(Sender: TObject);
    procedure LookAtKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Failed(Sender: TObject; E: Exception);
    procedure Refuse(Sender: TField);
    procedure MenuStep(Sender: TObject);
    procedure PopupAndPick;
    procedure PressSave;
    procedure PostIt(Sender: TObject);
    procedure CancelIt(Sender: TObject);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { data controls }
    procedure Data_Edit;
    procedure Data_Number;
    procedure Data_Spin;
    procedure Data_Date;
    procedure Data_Combo;
    procedure Data_ComboEdit;
    procedure Data_Mask;
    procedure Data_CheckBox;
    procedure Data_LeavingWrites;
    procedure Data_Memo;
    procedure Data_EscIsOnlyThisField;
    procedure Data_RefusedStays;
    procedure Data_ValidateRefuses;
    procedure Grid_ValidateRefuses;
    procedure Data_PostWhereItWasTyped;
    procedure Data_CancelledWhereItWasTyped;
    procedure Data_TagRefusedStops;
    procedure Data_RangeTypedStops;
    procedure Data_SpinBlank;
    procedure Data_SpinRange;
    procedure Data_SavePosts;
    procedure Data_NextRecordHasItsOwn;
    procedure Data_NewRecordHasItsOwn;
    { the cells of a grid }
    procedure Grid_EnterTakesTheCell;
    procedure Grid_EscDropsTheCell;
    procedure Grid_ArrowsStayInside;
    procedure Grid_SaveFindsTheCell;
    procedure Grid_NumberCell;
    procedure Grid_EnterComesIn;
    { an MDI child }
    procedure Mdi_ChildFollowsTheMainForm;
    procedure Arrows_WhileTheMouseIsPressed;
    procedure Mdi_CommandOfTheMainFormFinishesTheChild;
    { commands on the screen }
    procedure Ribbon_FindsTheValue;
    procedure Ribbon_KeyTipFindsTheValue;
    procedure Popup_FindsTheValue;
    procedure Popup_NoValueDoesNotRun;
    { what is not filled in }
    procedure Enter_PassesNavigation;
    { a field whose OnKeyDown looks at Enter first }
    procedure Special_HandledStays;
    procedure Special_HandledAndMoved;
    procedure Special_LeftAloneGoesOn;
    procedure Special_LastFieldGoesToOk;
    procedure Special_ButtonFromThisField;
    procedure Special_OffAsBefore;
    procedure Special_EscLeftAlone;
    procedure Special_InAGridIsTheGrids;
    { from the form file }
    procedure FormFile_BaseSaysOn;
    procedure FormFile_InheritedSaysOff;
    procedure FormFile_InheritedFollowsTheApp;
    { a panel of fields }
    procedure Panel_HiddenAndDisabledArePassed;
  end;

implementation

procedure TKeyEntryPlaceTests.SetUp;
begin
  inherited;
  FRuns := 0;
  FSeen := '';
  FRead := nil;
  Form.KeyEntry := keOn;
  { an unattended form is never the active one, which commands go by; the desktop is the test's own }
  Application.Unattended := False;
end;

procedure TKeyEntryPlaceTests.TearDown;
begin
  HoldKey(VK_CONTROL, False);
  Application.OnException := nil;
  Application.SetMainForm(nil);
  inherited;
end;

procedure TKeyEntryPlaceTests.Start(AControl: TCustomControl);
begin
  Ok.TabOrder := 100;
  Cancel.TabOrder := 101;
  Form.Show;
  AControl.SetFocus;
  Pump;
end;

procedure TKeyEntryPlaceTests.Another(ARow: Integer);
begin
  Place(TEdit.Create(Form), ARow);
end;

procedure TKeyEntryPlaceTests.UseData;
begin
  FData := TMemoryDataSet.Create(Form);
  FData.AddField('Name', ftString, 20);
  FData.AddField('Amount', ftInteger);
  FData.AddField('Day', ftDate);
  FData.AddField('Other', ftString, 20);
  FData.Open;
  FData.AppendRecord(['a', 1, EncodeDate(2026, 3, 10)]);
  FData.AppendRecord(['b', 2, EncodeDate(2026, 4, 11)]);
  FData.First;
  FSource := TDataSource.Create(Form);
  FSource.DataSet := FData;
end;

function TKeyEntryPlaceTests.Bound(AClass: TComponentClass; ARow: Integer; const AField: string): TCustomControl;
begin
  Result := AClass.Create(Form) as TCustomControl;
  Place(Result, ARow);
  SetObjectProp(Result, 'DataSource', FSource);
  SetStrProp(Result, 'DataField', AField);
end;

function TKeyEntryPlaceTests.Value(const AField: string): string;
begin
  var Field := FData.FieldByName(AField);
  Result := if Field.DataType = ftDate then FormatDateTime('yyyy-mm-dd', Field.AsDateTime) else Field.AsString;
end;

{ Esc puts back what the field had, Enter puts what was typed in it and goes on; the record is not posted by either }
procedure TKeyEntryPlaceTests.CheckField(AClass: TComponentClass; const AField, ATyped, AWas, AIs: string);
begin
  UseData;
  var Tested := Bound(AClass, 0, AField);
  FAfter := TEdit.Create(Form);
  Place(FAfter, 3);
  if Tested is TDBComboBox then
    TDBComboBox(Tested).Items.CommaText := 'a,b';
  Start(Tested);
  if Tested is TDBMemo then
    TDBMemo(Tested).SelectAll;
  Say(ATyped);
  Press(VK_ESCAPE);
  Chk.AreEqual(0, Cancels, 'Esc is the field''s first');
  Chk.IsTrue(Tested.Focused);
  Chk.AreEqual(AWas, Value(AField), 'nothing in the field');
  if Tested is TDBMemo then
    TDBMemo(Tested).SelectAll;
  Say(ATyped);
  Press(VK_RETURN);
  Chk.IsTrue(FAfter.Focused, 'on to the next');
  Chk.AreEqual(AIs, Value(AField));
  Chk.IsTrue(FData.State = dsEdit, 'not posted');
  Chk.AreEqual(0, Oks);
end;

procedure TKeyEntryPlaceTests.Data_Edit;
begin
  CheckField(TDBEdit, 'Name', 'xy', 'a', 'xy');
end;

procedure TKeyEntryPlaceTests.Data_Number;
begin
  CheckField(TDBNumberEdit, 'Amount', '25', '1', '25');
end;

procedure TKeyEntryPlaceTests.Data_Spin;
begin
  CheckField(TDBSpinEdit, 'Amount', '25', '1', '25');
end;

procedure TKeyEntryPlaceTests.Data_Date;
begin
  CheckField(TDBDateTimePicker, 'Day', '20270811', '2026-03-10', '2027-08-11');
end;

procedure TKeyEntryPlaceTests.Data_Combo;
begin
  { a list to choose from: the letter finds the line }
  CheckField(TDBComboBox, 'Name', 'b', 'a', 'b');
end;

procedure TKeyEntryPlaceTests.Data_ComboEdit;
begin
  CheckField(TDBComboEdit, 'Name', 'xy', 'a', 'xy');
end;

procedure TKeyEntryPlaceTests.Data_Mask;
begin
  CheckField(TDBMaskEdit, 'Name', 'xy', 'a', 'xy');
end;

procedure TKeyEntryPlaceTests.Data_CheckBox;
begin
  UseData;
  var Check := Bound(TDBCheckBox, 0, 'Name') as TDBCheckBox;
  Check.ValueChecked := 'y';
  Check.ValueUnchecked := 'a';
  FAfter := TEdit.Create(Form);
  Place(FAfter, 3);
  Start(Check);
  Press(VK_SPACE);
  Chk.IsTrue(Check.Checked);
  Press(VK_RETURN);
  Chk.IsTrue(FAfter.Focused);
  Chk.AreEqual('y', Value('Name'));
end;

{ no KeyEntry in it: what is chosen in a list, too, is in the field for whoever looks after it is left }
procedure TKeyEntryPlaceTests.Data_LeavingWrites;
begin
  Form.KeyEntry := keOff;
  UseData;
  var Combo := Bound(TDBComboBox, 0, 'Name') as TDBComboBox;
  Combo.Items.CommaText := 'a,b';
  FAfter := TEdit.Create(Form);
  Place(FAfter, 3);
  Start(Combo);
  Combo.OnExit := Ran;
  FRead := function: string
    begin
      Result := Value('Name');
    end;
  Say('b');
  Press(VK_TAB);
  Chk.IsTrue(FAfter.Focused);
  Chk.AreEqual('b', FSeen, 'OnExit finds it');
  Chk.IsTrue(FData.State = dsEdit, 'not posted');
end;

procedure TKeyEntryPlaceTests.Data_Memo;
begin
  { Enter is a line there }
  UseData;
  var Memo := Bound(TDBMemo, 0, 'Name') as TDBMemo;
  Start(Memo);
  Memo.SelectAll;
  Say('xy');
  Press(VK_ESCAPE);
  Chk.AreEqual(0, Cancels);
  Chk.AreEqual('a', Memo.Text);
  Memo.SelectAll;
  Say('xy');
  FBefore := TEdit.Create(Form);
  Place(FBefore, 5);
  FBefore.SetFocus;
  Pump;
  Chk.AreEqual('xy', Value('Name'));
end;

procedure TKeyEntryPlaceTests.Data_EscIsOnlyThisField;
begin
  UseData;
  var Name := Bound(TDBEdit, 0, 'Name');
  var Amount := Bound(TDBNumberEdit, 1, 'Amount') as TDBNumberEdit;
  Start(Name);
  Say('xy');
  Press(VK_RETURN);
  Chk.IsTrue(Amount.Focused);
  Say('77');
  Press(VK_ESCAPE);
  Chk.AreEqual('1', Amount.ValueText);
  Chk.AreEqual('xy', Value('Name'), 'the field before keeps its value');
  Chk.IsTrue(FData.State = dsEdit, 'the record is still being edited');
  Chk.AreEqual(0, Cancels);
  Press(VK_ESCAPE);
  Chk.AreEqual(1, Cancels, 'nothing to put back: the form''s');
end;

procedure TKeyEntryPlaceTests.Failed(Sender: TObject; E: Exception);
begin
  FSeen := FSeen + E.ClassName + ';';
end;

procedure TKeyEntryPlaceTests.Refuse(Sender: TField);
begin
  raise EDatabaseError.Create('refused');
end;

{ OnValidate of the field refuses: whichever way the control is left, the focus is back in it with what was typed, the field
  has what it had, and Esc shows that again, so that one gets out }
procedure TKeyEntryPlaceTests.Data_ValidateRefuses;
const
  Classes: array[0..8] of TComponentClass = (TDBEdit, TDBNumberEdit, TDBSpinEdit, TDBDateTimePicker, TDBMemo, TDBMaskEdit, TDBComboEdit, TDBComboBox, TDBCheckBox);

  function Shown(AControl: TCustomControl): string;
  begin
    if AControl is TDBDateTimePicker then
      Result := FormatDateTime('yyyy-mm-dd', TDBDateTimePicker(AControl).DateTime)
    else
    if AControl is TDBCheckBox then
      Result := if TDBCheckBox(AControl).Checked then 'y' else 'a'
    else
    if AControl is TDBMemo then
      Result := TDBMemo(AControl).Text
    else
      Result := GetStrProp(AControl, 'Text');
  end;

begin
  UseData;
  Application.OnException := Failed;
  FAfter := TEdit.Create(Form);
  Place(FAfter, 3);
  Start(FAfter);
  for var I := 0 to High(Classes) do
    { 0: another control is clicked; 1: the record is posted }
    for var Key in [VK_TAB, VK_RETURN, 0, 1] do
    begin
      { a memo takes Enter }
      if (Classes[I] = TDBMemo) and (Key = VK_RETURN) then
        Continue;
      var What := Format('%s, %d: ', [Classes[I].ClassName, Key]);
      FData.First;
      var Name := if I in [1, 2] then 'Amount' else if I = 3 then 'Day' else 'Name';
      var Tested := Bound(Classes[I], 0, Name);
      if Tested is TDBComboBox then
        TDBComboBox(Tested).Items.CommaText := 'a,b';
      if Tested is TDBCheckBox then
      begin
        TDBCheckBox(Tested).ValueChecked := 'y';
        TDBCheckBox(Tested).ValueUnchecked := 'a';
      end;
      Tested.SetFocus;
      if Tested is TDBMemo then
        TDBMemo(Tested).SelectAll;
      Pump;
      FSeen := '';
      var Was := Value(Name);
      FData.FieldByName(Name).OnValidate := Refuse;
      if Tested is TDBCheckBox then
        Press(VK_SPACE)
      else
        Say(if I in [1, 2] then '25' else if I = 3 then '20270811' else 'b');
      var Typed := Shown(Tested);
      Chk.IsTrue(Typed <> Was, What + Typed);
      if Key > 1 then
        Press(Key)
      else
        try
          if Key = 1 then
            FData.Post
          else
            FAfter.SetFocus;
        except
          on E: EDatabaseError do
            FSeen := FSeen + E.ClassName + ';';
        end;
      Pump;
      Chk.AreEqual('EDatabaseError;', FSeen, What + 'told once');
      Chk.IsTrue(Tested.Focused, What + 'the focus');
      Chk.AreEqual(Typed, Shown(Tested), What + 'what was typed');
      Chk.AreEqual(Was, Value(Name), What + 'the field');
      Chk.IsTrue(FData.State = dsEdit, What + 'not posted');

      FSeen := '';
      Press(VK_ESCAPE);
      Chk.AreEqual(Was, Shown(Tested), What + 'Esc');
      Chk.AreEqual(0, Cancels, What + 'Esc is the field''s');
      FAfter.SetFocus;
      Pump;
      Chk.IsTrue(FAfter.Focused, What + 'and out');
      Chk.AreEqual('', FSeen, What + 'nothing is refused any more');
      FData.FieldByName(Name).OnValidate := nil;
      FData.Cancel;
      Tested.Free;
    end;
end;

{ Saved without leaving the field, as by a shortcut: what was typed is in the record, also when the record was being
  edited already. Told together, so that one run names every control }
procedure TKeyEntryPlaceTests.Data_PostWhereItWasTyped;
const
  Classes: array[0..19] of TComponentClass = (TDBEdit, TDBNumberEdit, TDBSpinEdit, TDBDateTimePicker, TDBMemo, TDBMaskEdit,
    TDBComboEdit, TDBComboBox, TDBCheckBox, TDBButtonEdit, TDBPasswordEdit, TDBFileEdit, TDBDirectoryEdit, TDBCalcEdit,
    TDBSearchBox, TDBTagEdit, TDBFontComboBox, TDBFontSizeComboBox, TDBOtpInput, TDBSlider);
begin
  UseData;
  Application.OnException := Failed;
  var Other := Bound(TDBEdit, 6, 'Other');
  var Lost := '';
  Start(Other);
  for var I := 0 to High(Classes) do
    for var Way in ['Post', 'Post in edit', 'Ctrl+S', 'Alt+S'] do
    begin
      FData.First;
      FData.Edit;
      FData.FieldByName('Name').AsString := 'a';
      FData.FieldByName('Amount').AsInteger := 1;
      FData.FieldByName('Day').AsDateTime := EncodeDate(2026, 3, 10);
      FData.Post;
      var Name := if Classes[I] = TDBDateTimePicker then 'Day'
        else if (Classes[I] = TDBNumberEdit) or (Classes[I] = TDBSpinEdit) or (Classes[I] = TDBCalcEdit) or
          (Classes[I] = TDBFontSizeComboBox) or (Classes[I] = TDBSlider) then 'Amount'
        else 'Name';
      var Tested := Bound(Classes[I], 0, Name);
      if Tested is TDBComboBox then
        TDBComboBox(Tested).Items.CommaText := 'a,b';
      if Tested is TDBCheckBox then
      begin
        TDBCheckBox(Tested).ValueChecked := 'y';
        TDBCheckBox(Tested).ValueUnchecked := 'a';
      end;
      var Save := TButton.Create(Form);
      Place(Save, 7);
      Save.Caption := '&Save';
      Save.OnClick := PostIt;
      var Actions := TActionList.Create(Form);
      var Action := TAction.Create(Form);
      Action.ActionList := Actions;
      Action.ShortCut := ShortCut(Ord('S'), [ssCtrl]);
      Action.OnExecute := PostIt;
      if Tested is TDBSearchBox then
        TDBSearchBox(Tested).Activate
      else
      if Tested is TDBTagEdit then
        (Tested.Controls[0] as TEdit).SetFocus
      else
        Tested.SetFocus;
      Pump;
      FSeen := '';
      if Way = 'Post in edit' then
      begin
        FData.Edit;
        FData.FieldByName('Other').AsString := 'o';
      end;
      if Tested is TDBCheckBox then
        Press(VK_SPACE)
      else
      if Tested is TDBSlider then
        Press(VK_RIGHT)
      else
        Say(if Tested is TDBOtpInput then '2' else if Name = 'Amount' then '25' else if Name = 'Day' then '20270811' else 'b');
      try
        if Way = 'Ctrl+S' then
        begin
          HoldKey(VK_CONTROL, True);
          Press(Ord('S'));
          HoldKey(VK_CONTROL, False);
        end
        else
        if Way = 'Alt+S' then
          Drive('{ALT+S}')
        else
          FData.Post;
      except
        on E: Exception do
          FSeen := E.Message;
      end;
      Pump;
      var Kept := Value(Name);
      var Good := if Name = 'Day' then Kept = '2027-08-11'
        else if Tested is TDBCheckBox then Kept = 'y'
        else if Tested is TDBSlider then (Kept <> '1') and (Kept <> '')
        else if Name = 'Amount' then Pos('25', Kept) > 0
        else if Tested is TDBOtpInput then Kept = '2'
        else if Tested is TDBFontComboBox then Kept <> 'a'
        else Pos('b', Kept) > 0;
      { what is told later (OnTextChanged of a search box) does not begin another edit }
      if Tested is TDBSearchBox then
      begin
        Sleep(260);
        Pump;
      end;
      if not Good or (FData.State <> dsBrowse) or (FSeen <> '') then
        Lost := Lost + Format('%s by %s: "%s" %s; ', [Classes[I].ClassName, Way, Kept, FSeen]);
      if FData.State <> dsBrowse then
        FData.Cancel;
      Other.SetFocus;
      Pump;
      if FData.State <> dsBrowse then
        FData.Cancel;
      Tested.Free;
      Save.Free;
      Action.Free;
      Actions.Free;
    end;
  if Lost <> '' then
    Fail(Lost);
end;

procedure TKeyEntryPlaceTests.CancelIt(Sender: TObject);
begin
  FSeen := FSeen + 'pressed';
  if FCancelMoves then
    Ok.SetFocus;
  FData.Cancel;
end;

{ a cancel button pressed with the mouse: nothing of what was typed goes to the field, then or when the field is left }
procedure TKeyEntryPlaceTests.Data_CancelledWhereItWasTyped;
const
  Classes: array[0..19] of TComponentClass = (TDBEdit, TDBNumberEdit, TDBSpinEdit, TDBDateTimePicker, TDBMemo, TDBMaskEdit,
    TDBComboEdit, TDBComboBox, TDBCheckBox, TDBButtonEdit, TDBPasswordEdit, TDBFileEdit, TDBDirectoryEdit, TDBCalcEdit,
    TDBSearchBox, TDBTagEdit, TDBFontComboBox, TDBFontSizeComboBox, TDBOtpInput, TDBSlider);
begin
  UseData;
  Application.OnException := Failed;
  var Other := Bound(TDBEdit, 6, 'Other');
  var Kept := '';
  Start(Other);
  Cancel.OnClick := CancelIt;
  for var I := 0 to High(Classes) do
    for var Way in ['stays', 'moves'] do
    begin
      FCancelMoves := Way = 'moves';
      FData.First;
      FData.Edit;
      FData.FieldByName('Name').AsString := 'a';
      FData.FieldByName('Amount').AsInteger := 1;
      FData.FieldByName('Day').AsDateTime := EncodeDate(2026, 3, 10);
      FData.Post;
      var Name := if Classes[I] = TDBDateTimePicker then 'Day'
        else if (Classes[I] = TDBNumberEdit) or (Classes[I] = TDBSpinEdit) or (Classes[I] = TDBCalcEdit) or
          (Classes[I] = TDBFontSizeComboBox) or (Classes[I] = TDBSlider) then 'Amount'
        else 'Name';
      var Before := Value(Name);
      var Tested := Bound(Classes[I], 0, Name);
      if Tested is TDBComboBox then
        TDBComboBox(Tested).Items.CommaText := 'a,b';
      if Tested is TDBCheckBox then
      begin
        TDBCheckBox(Tested).ValueChecked := 'y';
        TDBCheckBox(Tested).ValueUnchecked := 'a';
      end;
      if Tested is TDBSearchBox then
        TDBSearchBox(Tested).Activate
      else
      if Tested is TDBTagEdit then
        (Tested.Controls[0] as TEdit).SetFocus
      else
        Tested.SetFocus;
      Pump;
      FSeen := '';
      if Tested is TDBCheckBox then
        Press(VK_SPACE)
      else
      if Tested is TDBSlider then
        Press(VK_RIGHT)
      else
        Say(if Tested is TDBOtpInput then '2' else if Name = 'Amount' then '25' else if Name = 'Day' then '20270811' else 'b');
      var At := Cancel.ClientToScreen(Point(Cancel.Width div 2, Cancel.Height div 2));
      Winapi.Windows.ScreenToClient(Form.Handle, At);
      PostMessage(Form.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(At.X, At.Y));
      PostMessage(Form.Handle, WM_LBUTTONUP, 0, MakeLParam(At.X, At.Y));
      Pump;
      { what is told later (OnTextChanged of a search box) }
      if Tested is TDBSearchBox then
      begin
        Sleep(260);
        Pump;
      end;
      var First := Value(Name) + BoolToStr(FData.State = dsBrowse, True);
      Other.SetFocus;
      Pump;
      if (First <> Before + 'True') or (Value(Name) <> Before) or (FData.State <> dsBrowse) or (FSeen <> 'pressed') then
        Kept := Kept + Format('%s, the focus %s: "%s" %s %s; ', [Classes[I].ClassName, Way, Value(Name), First, FSeen]);
      if FData.State <> dsBrowse then
        FData.Cancel;
      Tested.Free;
    end;
  if Kept <> '' then
    Fail(Kept);
end;

procedure TKeyEntryPlaceTests.PostIt(Sender: TObject);
begin
  FData.Post;
end;

{ the second "b" is no tag: it is not left out of what is saved without a word }
procedure TKeyEntryPlaceTests.Data_TagRefusedStops;
begin
  UseData;
  FData.Edit;
  FData.FieldByName('Name').AsString := 'a,b';
  FData.Post;
  var Tags := Bound(TDBTagEdit, 0, 'Name') as TDBTagEdit;
  Start(Tags);
  (Tags.Controls[0] as TEdit).SetFocus;
  Say('b');
  try
    FData.Post;
    Fail('posted');
  except
    on EDatabaseError do;
  end;
  Chk.IsTrue(FData.State = dsEdit);
  Say('c');
  FData.Post;
  Chk.AreEqual('a,b,bc', Value('Name'));
  Say('d');
  FData.Cancel;
  Chk.AreEqual('', TEdit(Tags.Controls[0]).Text, 'cancelled');
  Chk.AreEqual(3, Tags.TagCount);
end;

{ what is typed there becomes no period }
procedure TKeyEntryPlaceTests.Data_RangeTypedStops;
begin
  UseData;
  var Range := TDBDateRangePicker.Create(Form);
  Place(Range, 0);
  Range.DataSource := FSource;
  Range.StartDataField := 'Day';
  Range.ReadOnly := False;
  Start(Range);
  Say('5');
  Chk.IsTrue(FData.State = dsEdit);
  try
    FData.Post;
    Fail('posted');
  except
    on EDatabaseError do;
  end;
  FData.Cancel;
  Chk.AreEqual('2026-03-10', Value('Day'));
  Chk.IsTrue(Pos('5', Range.Text) <> Length(Range.Text), 'the record''s again');
end;

{ digits that were erased again are no value, nor is the one of the record before }
procedure TKeyEntryPlaceTests.Data_SpinBlank;
begin
  UseData;
  var Spin := Bound(TDBSpinEdit, 0, 'Amount') as TDBSpinEdit;
  FAfter := TEdit.Create(Form);
  Place(FAfter, 3);
  Start(Spin);
  Say('25');
  Spin.SelectAll;
  Press(VK_DELETE);
  Press(VK_TAB);
  Chk.AreEqual('1', Spin.Text, 'left');
  FData.Cancel;

  FData.Edit;
  FData.FieldByName('Amount').Clear;
  FData.Post;
  Spin.SetFocus;
  Say('25');
  Spin.SelectAll;
  Press(VK_DELETE);
  FData.Post;
  Chk.IsTrue(FData.FieldByName('Amount').IsNull, 'posted');
  Chk.AreEqual('', Spin.Text);
  Press(VK_TAB);
  Chk.IsTrue(FAfter.Focused);
  Chk.AreEqual('', Spin.Text, 'and left');
  Chk.IsTrue(FData.State = dsBrowse, 'a field only passed is not edited');
end;

procedure TKeyEntryPlaceTests.Data_SpinRange;
begin
  UseData;
  var Spin := Bound(TDBSpinEdit, 0, 'Amount') as TDBSpinEdit;
  Spin.Max := 100;
  Spin.OnChange := Ran;
  Start(Spin);
  Say('250');
  Chk.AreEqual(0, FRuns, 'while it is typed');
  var Said := '';
  try
    FData.Post;
  except
    on E: EDatabaseError do
      Said := E.Message;
  end;
  Chk.IsTrue(Said.Contains('100'), 'outside the range: ' + Said);
  Chk.AreEqual('250', Spin.Text);
  Spin.SelectAll;
  Say('90');
  FData.Post;
  Chk.AreEqual('90', Value('Amount'), 'as when it is left');
  Chk.AreEqual(1, FRuns);

  FSource.AutoEdit := False;
  Say('7');
  Chk.AreEqual('90', Spin.Text, 'the record is not being edited');
  FSource.AutoEdit := True;
  Spin.ReadOnly := True;
  Say('7');
  Chk.AreEqual('90', Spin.Text);
  Chk.IsTrue(FData.State = dsBrowse);
end;

{ the cell stays open with what was typed, in its row }
procedure TKeyEntryPlaceTests.Grid_ValidateRefuses;
begin
  UseData;
  Application.OnException := Failed;
  var Grid := TDBGrid.Create(Form);
  Grid.Parent := Form;
  Grid.SetBounds(10, 50, 400, 150);
  Grid.DataSource := FSource;
  FAfter := TEdit.Create(Form);
  Place(FAfter, 7);
  Start(Grid);
  for var Key in [VK_RETURN, VK_TAB, VK_DOWN, 0] do
  begin
    var What := Format('key %d: ', [Key]);
    FData.First;
    Grid.SetFocus;
    Grid.Col := 0;
    Grid.Row := 0;
    Grid.EditorMode := True;
    Pump;
    FSeen := '';
    FData.FieldByName('Name').OnValidate := Refuse;
    Say('xy');
    if Key <> 0 then
      Press(Key)
    else
      try
        FAfter.SetFocus;
      except
        on E: EDatabaseError do
          FSeen := FSeen + E.ClassName + ';';
      end;
    Pump;
    Chk.AreEqual('EDatabaseError;', FSeen, What + 'told once');
    Chk.IsTrue(Grid.EditorMode, What + 'the cell is still open');
    Chk.IsTrue(Form.ActiveControl is TCustomEdit, What + 'the focus');
    Chk.IsTrue(Form.ActiveControl <> FAfter, What + 'the focus is in the cell');
    Chk.AreEqual('xy', TOpenText(Form.ActiveControl).Text, What + 'what was typed');
    Chk.AreEqual(0, Grid.Row, What + 'the row');
    Chk.AreEqual('a', Value('Name'), What + 'the field');

    if Key = 0 then
    begin
      { accepted now }
      FData.FieldByName('Name').OnValidate := nil;
      Press(VK_RETURN);
      Chk.IsFalse(Grid.EditorMode);
      Chk.AreEqual('xy', Grid.Cells[0, 0]);
    end
    else
    begin
      Press(VK_ESCAPE);
      Chk.IsFalse(Grid.EditorMode, What + 'Esc');
      Chk.AreEqual('a', Grid.Cells[0, 0], What + 'Esc');
      FData.FieldByName('Name').OnValidate := nil;
      FData.Cancel;
    end;
  end;
end;

procedure TKeyEntryPlaceTests.Data_RefusedStays;
begin
  UseData;
  Application.OnException := Failed;
  var Amount := Bound(TDBEdit, 0, 'Amount') as TDBEdit;
  Bound(TDBEdit, 1, 'Name');
  Start(Amount);
  Say('no');
  Press(VK_RETURN);
  Chk.IsTrue(Amount.Focused, 'with what is wrong');
  Chk.AreEqual('1', Value('Amount'));
  Chk.IsTrue(FSeen <> '', 'and it is told');
  FSeen := '';
  Press(VK_ESCAPE);
  Chk.AreEqual('1', Amount.Text);
  Press(VK_RETURN);
  Chk.AreEqual('', FSeen);
  Chk.IsFalse(Amount.Focused);
end;

procedure TKeyEntryPlaceTests.Ran(Sender: TObject);
begin
  Inc(FRuns);
  if Assigned(FRead) then
    FSeen := FRead();
end;

procedure TKeyEntryPlaceTests.PressSave;
begin
  var List := TActionList.Create(Form);
  var Save := TAction.Create(Form);
  Save.ActionList := List;
  Save.ShortCut := ShortCut(Ord('S'), [ssCtrl]);
  Save.OnExecute := Ran;
  HoldKey(VK_CONTROL, True);
  Press(Ord('S'));
  HoldKey(VK_CONTROL, False);
end;

procedure TKeyEntryPlaceTests.Data_SavePosts;
begin
  UseData;
  var Name := Bound(TDBEdit, 0, 'Name') as TDBEdit;
  FRead := function: string
    begin
      FData.Post;
      Result := Value('Name');
    end;
  Start(Name);
  Say('xy');
  PressSave;
  Chk.AreEqual(1, FRuns);
  Chk.AreEqual('xy', FSeen);
  Say('z');
  Press(VK_ESCAPE);
  Chk.AreEqual('xy', Name.Text, 'back to what was saved');
end;

procedure TKeyEntryPlaceTests.Data_NextRecordHasItsOwn;
begin
  UseData;
  var Name := Bound(TDBEdit, 0, 'Name') as TDBEdit;
  Start(Name);
  { the same text as the next record's: nothing changes on the screen when it comes }
  Say('b');
  FData.Post;
  FData.Next;
  Pump;
  Chk.AreEqual('b', Name.Text);
  Press(VK_ESCAPE);
  Chk.AreEqual('b', Name.Text, 'not the record before''s');
  Chk.IsTrue(FData.State = dsBrowse, 'and nothing is edited');
  Chk.AreEqual(1, Cancels);
end;

procedure TKeyEntryPlaceTests.Data_NewRecordHasItsOwn;
begin
  UseData;
  var Name := Bound(TDBEdit, 0, 'Name') as TDBEdit;
  Start(Name);
  Name.SelectAll;
  Press(VK_DELETE);
  Chk.AreEqual('', Name.Text);
  FData.Append;
  Pump;
  Press(VK_ESCAPE);
  Chk.AreEqual('', Name.Text, 'not the record before''s');
end;

procedure TKeyEntryPlaceTests.OpenGrid(AKind: TEditorKind);
begin
  FBefore := TEdit.Create(Form);
  Place(FBefore, 0);
  FGrid := TGrid.Create(Form);
  FGrid.Parent := Form;
  FGrid.SetBounds(10, 50, 400, 150);
  for var I := 0 to 1 do
  begin
    FGrid.Columns.Add.Width := 150;
    FGrid.Columns[I].EditorKind := AKind;
  end;
  FGrid.Options := FGrid.Options - [goReadOnly];
  FGrid.RowCount := 3;
  FGrid.Cells[0, 0] := '1';
  FAfter := TEdit.Create(Form);
  Place(FAfter, 7);
  Start(FBefore);
  FGrid.Col := 0;
  FGrid.Row := 0;
end;

procedure TKeyEntryPlaceTests.Grid_EnterTakesTheCell;
begin
  OpenGrid(ekText);
  FGrid.SetFocus;
  FGrid.EditorMode := True;
  Pump;
  Say('22');
  Press(VK_RETURN);
  Chk.AreEqual('22', FGrid.Cells[0, 0]);
  Chk.AreEqual(1, FGrid.Row, 'the next row, not the next field');
  Chk.IsFalse(FAfter.Focused);
  Chk.AreEqual(0, Oks);
end;

procedure TKeyEntryPlaceTests.Grid_EscDropsTheCell;
begin
  OpenGrid(ekText);
  FGrid.SetFocus;
  FGrid.EditorMode := True;
  Pump;
  Say('22');
  { one key, one step: the cell is as it was and still in the grid }
  Press(VK_ESCAPE);
  Chk.AreEqual('1', FGrid.Cells[0, 0]);
  Chk.AreEqual(0, Cancels);
  if FGrid.EditorMode then
    Press(VK_ESCAPE);
  Chk.IsFalse(FGrid.EditorMode);
  Chk.AreEqual('1', FGrid.Cells[0, 0]);
  Press(VK_ESCAPE);
  Chk.AreEqual(1, Cancels, 'then the form''s');
end;

procedure TKeyEntryPlaceTests.Grid_ArrowsStayInside;
begin
  OpenGrid(ekText);
  FGrid.SetFocus;
  Press(VK_DOWN);
  Chk.AreEqual(1, FGrid.Row);
  Press(VK_DOWN);
  Press(VK_DOWN);
  Chk.IsFalse(FAfter.Focused, 'the last row holds it');
  FGrid.EditorMode := True;
  Pump;
  Say('5');
  Press(VK_DOWN);
  Chk.IsFalse(FAfter.Focused, 'nor from its editor');
  Chk.IsFalse(FBefore.Focused);
end;

procedure TKeyEntryPlaceTests.Grid_SaveFindsTheCell;
begin
  OpenGrid(ekText);
  FRead := function: string
    begin
      Result := FGrid.Cells[0, 0];
    end;
  FGrid.SetFocus;
  FGrid.EditorMode := True;
  Pump;
  Say('22');
  PressSave;
  Chk.AreEqual(1, FRuns);
  Chk.AreEqual('22', FSeen);
end;

procedure TKeyEntryPlaceTests.Grid_NumberCell;
begin
  OpenGrid(ekSpin);
  FGrid.SetFocus;
  FGrid.EditorMode := True;
  Pump;
  Say('45');
  Press(VK_RETURN);
  Chk.AreEqual('45', FGrid.Cells[0, 0]);
  Chk.AreEqual(1, FGrid.Row);
  Chk.AreEqual(0, Oks);
end;

procedure TKeyEntryPlaceTests.Grid_EnterComesIn;
begin
  OpenGrid(ekText);
  Press(VK_RETURN);
  Chk.IsTrue(FGrid.Focused, 'a grid is filled in');
end;

{ the key goes to the fields whatever the mouse does meanwhile: Shift says Shift, Ctrl and Alt }
procedure TKeyEntryPlaceTests.Arrows_WhileTheMouseIsPressed;
begin
  FBefore := TEdit.Create(Form);
  Place(FBefore, 0);
  FAfter := TEdit.Create(Form);
  Place(FAfter, 1);
  Start(FBefore);
  for var Button in [VK_LBUTTON, VK_RBUTTON, VK_MBUTTON] do
  begin
    HoldKey(Button, True);
    try
      Press(VK_DOWN);
      Chk.IsTrue(FAfter.Focused, 'down ' + IntToStr(Button));
      Press(VK_UP);
      Chk.IsTrue(FBefore.Focused, 'up ' + IntToStr(Button));
    finally
      HoldKey(Button, False);
    end;
  end;
  HoldKey(VK_SHIFT, True);
  Press(VK_DOWN);
  HoldKey(VK_SHIFT, False);
  Chk.IsTrue(FBefore.Focused, 'Shift+Down selects');
end;

procedure TKeyEntryPlaceTests.Mdi_ChildFollowsTheMainForm;
begin
  Form.FormStyle := fsMDIForm;
  Application.SetMainForm(Form);
  Form.Show;
  Pump;
  var Child := TForm.CreateNew(Form);
  Child.SetBounds(0, 0, 300, 200);
  var First := TEdit.Create(Child);
  Place(First, 0, Child);
  var Second := TEdit.Create(Child);
  Place(Second, 1, Child);
  Child.FormStyle := fsMDIChild;
  Pump;
  Chk.IsTrue(Child.UsesKeyEntry);
  First.SetFocus;
  Pump;
  Say('x');
  Press(VK_ESCAPE);
  Chk.AreEqual('', First.Text);
  Press(VK_RETURN);
  Chk.IsTrue(Second.Focused);
  Press(VK_RETURN);
  Chk.IsTrue(Second.Focused, 'not out of the child, nor to the main form''s button');
  Chk.AreEqual(0, Oks);
  Press(VK_UP);
  Chk.IsTrue(First.Focused);
  Press(VK_UP);
  Chk.IsTrue(First.Focused, 'the arrow stays in the child too');
  Child.KeyEntry := keOff;
  Press(VK_RETURN);
  Chk.IsTrue(First.Focused, 'a child has its own say');
end;

procedure TKeyEntryPlaceTests.Mdi_CommandOfTheMainFormFinishesTheChild;
begin
  Form.FormStyle := fsMDIForm;
  Application.SetMainForm(Form);
  Form.Show;
  Pump;
  var Child := TForm.CreateNew(Form);
  Child.SetBounds(0, 0, 300, 200);
  var Number := TNumberEdit.Create(Child);
  Number.MaxValue := '50';
  Number.RangeAction := raClamp;
  Place(Number, 0, Child);
  Child.FormStyle := fsMDIChild;
  Pump;
  Number.SetFocus;
  Pump;
  Say('99');
  FRead := function: string
    begin
      Result := Number.ValueText;
    end;
  PressSave;
  Chk.AreEqual(1, FRuns);
  Chk.AreEqual('50', FSeen);
end;

procedure TKeyEntryPlaceTests.Ribbon_FindsTheValue;
begin
  UseData;
  var Ribbon := TRibbon.Create(Form);
  Ribbon.Parent := Form;
  var Item := Ribbon.Tabs.Add('Home').Groups.Add('File').Items.AddButton('Save it', 'save', risLarge);
  Item.OnClick := Ran;
  var Name := Bound(TDBEdit, 6, 'Name');
  FRead := function: string
    begin
      Result := Value('Name');
    end;
  Start(Name);
  Say('xy');
  Chk.AreEqual('a', Value('Name'), 'not in the field yet');
  for var Element in Ribbon.UIAElements do
    if Element.Name = 'Save it' then
    begin
      Ribbon.UIAElementInvoke(Element.Id);
      Break;
    end;
  Pump;
  Chk.AreEqual(1, FRuns);
  Chk.AreEqual('xy', FSeen);
  Chk.IsTrue(Name.Focused, 'the focus did not move');
end;

procedure TKeyEntryPlaceTests.Ribbon_KeyTipFindsTheValue;
begin
  UseData;
  var Ribbon := TRibbon.Create(Form);
  Ribbon.Parent := Form;
  var Tab := Ribbon.Tabs.Add('Home');
  Tab.KeyTip := 'H';
  var Item := Tab.Groups.Add('File').Items.AddButton('Save it', 'save', risLarge);
  Item.KeyTip := 'S';
  Item.OnClick := Ran;
  var Name := Bound(TDBEdit, 6, 'Name');
  FRead := function: string
    begin
      Result := Value('Name');
    end;
  Start(Name);
  Say('xy');
  Ribbon.BeginKeyTips;
  Ribbon.ProcessKeyTip('H');
  Ribbon.ProcessKeyTip('S');
  Pump;
  Chk.AreEqual(1, FRuns);
  Chk.AreEqual('xy', FSeen);
end;

{ the keys for the menu, from inside its own loop }
procedure TKeyEntryPlaceTests.MenuStep(Sender: TObject);
begin
  Inc(FMenuStep);
  case FMenuStep of
    2: PostMessage(GetFocus, WM_KEYDOWN, VK_DOWN, 1);
    4: PostMessage(GetFocus, WM_KEYDOWN, VK_RETURN, 1);
    { it should have closed }
    40: CloseUnrelatedPopups(nil);
  end;
end;

procedure TKeyEntryPlaceTests.PopupAndPick;
begin
  FMenu := TPopupMenu.Create(Form);
  var Item := FMenu.Items.Add as TMenuItem;
  Item.Caption := 'Save it';
  Item.OnClick := Ran;
  FMenuStep := 0;
  FMenuTimer := TTimer.Create(Form);
  FMenuTimer.Interval := 30;
  FMenuTimer.OnTimer := MenuStep;
  FMenuTimer.Enabled := True;
  FMenu.Popup(60, 60);
  for var I := 1 to 20 do
  begin
    Pump;
    Sleep(10);
  end;
  FMenuTimer.Enabled := False;
  Chk.IsTrue(FMenuStep >= 4, 'the keys were sent');
end;

procedure TKeyEntryPlaceTests.Popup_FindsTheValue;
begin
  UseData;
  var Name := Bound(TDBEdit, 0, 'Name');
  FRead := function: string
    begin
      Result := Value('Name');
    end;
  Start(Name);
  Say('xy');
  PopupAndPick;
  Chk.AreEqual(1, FRuns);
  Chk.AreEqual('xy', FSeen);
end;

procedure TKeyEntryPlaceTests.Popup_NoValueDoesNotRun;
begin
  UseData;
  var Day := Bound(TDBDateTimePicker, 0, 'Day');
  Start(Day);
  Say('202');
  PopupAndPick;
  Chk.AreEqual(0, FRuns, 'the date is to be seen first');
  Chk.IsTrue(Day.Focused);
end;

procedure TKeyEntryPlaceTests.Enter_PassesNavigation;
begin
  FBefore := TEdit.Create(Form);
  Place(FBefore, 0);
  var Navigation := TNavView.Create(Form);
  Place(Navigation, 1);
  var Accordion := TAccordion.Create(Form);
  Place(Accordion, 3);
  Accordion.AddPanel('One');
  FAfter := TEdit.Create(Form);
  Place(FAfter, 6);
  Start(FBefore);
  Press(VK_RETURN);
  Chk.IsTrue(FAfter.Focused);
end;

procedure TKeyEntryPlaceTests.LookAtKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key <> VK_RETURN) and (Key <> VK_ESCAPE) then
    Exit;
  Inc(FRuns);
  if FTakesKey then
    Key := 0;
  if Assigned(FMovesTo) then
    FMovesTo.SetFocus;
end;

function TKeyEntryPlaceTests.Special(ARow: Integer; AKeys: TEditSpecialKeys): TEdit;
begin
  FTakesKey := False;
  FMovesTo := nil;
  Result := TEdit.Create(Form);
  Result.SpecialKeys := AKeys;
  Result.OnKeyDown := LookAtKey;
  Place(Result, ARow);
end;

procedure TKeyEntryPlaceTests.Special_HandledStays;
begin
  var Code := Special(0);
  FAfter := TEdit.Create(Form);
  Place(FAfter, 1);
  Start(Code);
  FTakesKey := True;
  Say('123');
  Press(VK_RETURN);
  Chk.AreEqual(1, FRuns, 'the field''s first');
  Chk.IsTrue(Code.Focused, 'used up');
  Chk.AreEqual(0, Oks);
end;

procedure TKeyEntryPlaceTests.Special_HandledAndMoved;
begin
  var Code := Special(0);
  FAfter := TEdit.Create(Form);
  Place(FAfter, 1);
  FBefore := TEdit.Create(Form);
  Place(FBefore, 2);
  Start(Code);
  { with the key left as it is: the focus went where the program wanted, and no further }
  FMovesTo := FAfter;
  Press(VK_RETURN);
  Chk.AreEqual(1, FRuns);
  Chk.IsTrue(FAfter.Focused);
end;

procedure TKeyEntryPlaceTests.Special_LeftAloneGoesOn;
begin
  var Code := Special(0);
  FAfter := TEdit.Create(Form);
  Place(FAfter, 1);
  Another(2);
  Start(Code);
  Press(VK_RETURN, 3);
  Chk.IsTrue(FRuns > 0);
  Chk.IsTrue(FAfter.Focused, 'one field on');
  HoldKey(VK_SHIFT, True);
  FAfter.OnKeyDown := nil;
  Press(VK_RETURN);
  Chk.IsTrue(Code.Focused);
  HoldKey(VK_SHIFT, False);
end;

procedure TKeyEntryPlaceTests.Special_LastFieldGoesToOk;
begin
  var Code := Special(0);
  Start(Code);
  Press(VK_RETURN);
  Chk.IsTrue(Ok.Focused);
  Chk.AreEqual(0, Oks);
end;

procedure TKeyEntryPlaceTests.Special_ButtonFromThisField;
begin
  var Code := Special(0);
  Code.EnterAction := eaButton;
  Another(1);
  Start(Code);
  Press(VK_RETURN);
  Chk.AreEqual(1, FRuns);
  Chk.AreEqual(1, Oks);
end;

procedure TKeyEntryPlaceTests.Special_OffAsBefore;
begin
  Form.KeyEntry := keOff;
  var Code := Special(0, [eskReturn, eskEscape]);
  Another(1);
  Start(Code);
  Press(VK_RETURN);
  Press(VK_ESCAPE);
  Chk.AreEqual(2, FRuns);
  Chk.IsTrue(Code.Focused);
  Chk.AreEqual(0, Oks);
  Chk.AreEqual(0, Cancels);
end;

procedure TKeyEntryPlaceTests.Special_EscLeftAlone;
begin
  var Code := Special(0, [eskEscape]);
  Start(Code);
  Say('12');
  Press(VK_ESCAPE);
  Chk.AreEqual('', Code.Text);
  Chk.AreEqual(0, Cancels);
  Press(VK_ESCAPE);
  Chk.AreEqual(1, Cancels);
end;

{ the editor of a cell uses SpecialKeys as well }
procedure TKeyEntryPlaceTests.Special_InAGridIsTheGrids;
begin
  OpenGrid(ekText);
  FGrid.SetFocus;
  FGrid.Row := 2;
  FGrid.EditorMode := True;
  Pump;
  Say('9');
  Press(VK_RETURN);
  Chk.AreEqual('9', FGrid.Cells[0, 2]);
  Chk.IsFalse(FAfter.Focused, 'the last row: still the grid''s');
  Chk.IsFalse(Ok.Focused);
end;

procedure TKeyEntryPlaceTests.FormFile_BaseSaysOn;
begin
  var Base := autofree TKeyBaseForm.Create(nil);
  Chk.IsTrue(Base.KeyEntry = keOn);
  var Extended := autofree TKeyOnForm.Create(nil);
  Chk.IsTrue(Extended.KeyEntry = keOn, 'from the form it extends');
  Extended.Show;
  Pump;
  Extended.CodeEdit.SetFocus;
  SendMessage(Extended.Handle, WM_KEYDOWN, VK_RETURN, 1);
  Chk.IsTrue(Extended.NameEdit.Focused);
end;

procedure TKeyEntryPlaceTests.FormFile_InheritedSaysOff;
begin
  Application.KeyEntry := True;
  try
    var Quiet := autofree TKeyOffForm.Create(nil);
    Chk.IsTrue(Quiet.KeyEntry = keOff);
    Chk.IsFalse(Quiet.UsesKeyEntry);
  finally
    Application.KeyEntry := False;
  end;
end;

procedure TKeyEntryPlaceTests.FormFile_InheritedFollowsTheApp;
begin
  var Follower := autofree TKeyAppForm.Create(nil);
  Chk.IsTrue(Follower.KeyEntry = keApplication, 'the default value, written over another');
  Chk.IsFalse(Follower.UsesKeyEntry);
end;

procedure TKeyEntryPlaceTests.Panel_HiddenAndDisabledArePassed;
const
  COUNT = 8;
begin
  var Panel := TFieldPanel.Create(Form);
  Panel.Parent := Form;
  Panel.SetBounds(0, 0, 480, 280);
  var Fields: array[0..COUNT - 1] of TEdit;
  var Boxes: array[0..COUNT - 1] of TFieldBox;
  for var I := 0 to COUNT - 1 do
  begin
    Boxes[I] := TFieldBox.Create(Form);
    Boxes[I].Caption := IntToStr(I);
    Boxes[I].Parent := Panel;
    Fields[I] := TEdit.Create(Form);
    Fields[I].Parent := Boxes[I];
  end;
  { a button beside a field, in the same box }
  var Find := TButton.Create(Form);
  Find.Parent := Boxes[0];
  Fields[1].Visible := False;
  Fields[2].Enabled := False;
  Boxes[3].Visible := False;
  Boxes[4].Enabled := False;
  Fields[6].TabStop := False;
  Start(Fields[0]);
  Press(VK_RETURN);
  Chk.IsTrue(Fields[5].Focused, 'past the button, the hidden, the disabled and what is in such a box');
  Press(VK_RETURN);
  Chk.IsTrue(Fields[7].Focused, 'past what Tab passes');
  HoldKey(VK_SHIFT, True);
  Press(VK_RETURN);
  Press(VK_RETURN);
  HoldKey(VK_SHIFT, False);
  Chk.IsTrue(Fields[0].Focused, 'the same way back');
  { one that comes into sight while the form is filled in }
  Boxes[3].Visible := True;
  Press(VK_RETURN);
  Chk.IsTrue(Fields[3].Focused);
  Fields[7].SetFocus;
  Press(VK_RETURN);
  Chk.IsTrue(Ok.Focused);
  Chk.AreEqual(0, Oks);
end;

initialization
  RegisterTest(TKeyEntryPlaceTests);

end.
