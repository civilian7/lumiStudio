{ The date picker: digits that wait for another are kept when the field is left, and a date that is not there is not
  turned into another one. }
unit DatePickerKeyTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Data.DB,
  Data.MemoryDataSet,
  fpcunit,
  testregistry,
  TestChk,
  KeyTestCase,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Edit,
  Vcl.Forms,
  Vcl.DataControls,
  Vcl.DateTimePicker;
{$ENDREGION}

type
  TDatePickerKeyTests = class(TKeyTestCase)
  private
    FPicker: TDateTimePicker;
    FNext: TEdit;
    procedure Use(APicker: TDateTimePicker; AYear, AMonth, ADay: Word);
    function  Shown: string;
  protected
    procedure SetUp; override;
  published
    procedure Tab_KeepsTheMonth;
    procedure Arrow_KeepsTheMonth;
    procedure LeavingByFocus_KeepsTheDay;
    procedure Enter_KeepsTheDayBeforeOk;
    procedure Enter_WithoutDefaultButton;
    procedure Up_StepsFromWhatWasTyped;
    procedure ShortYear_StaysAndTells;
    procedure ShortYear_LeavingKeepsTheOldYear;
    procedure Zero_IsNoMonth;
    procedure NoSuchMonth_IsNotDecember;
    procedure NoSuchDay_IsNotTheLast;
    procedure FebruaryDay_IsNotTheLast;
    procedure MonthWithFewerDays_GoesOn;
    procedure Whole_DateTyped;
    procedure SameValue_TellsOnce;
    procedure Range_IsKept;
    procedure Range_EnterDoesNotGoOn;
    procedure Empty_BecomesADate;
    procedure Time_Hour;
    procedure ReadOnly_TakesNothing;
    procedure Field_GetsItOnLeaving;
    procedure Field_GetsItBeforeOk;
    procedure CodeSetsTheDate_TypedIsGone;
  end;

implementation

procedure TDatePickerKeyTests.SetUp;
begin
  inherited;
  FNext := TEdit.Create(Form);
  Use(TDateTimePicker.Create(Form), 2026, 5, 15);
  Place(FNext, 1);
end;

procedure TDatePickerKeyTests.Use(APicker: TDateTimePicker; AYear, AMonth, ADay: Word);
begin
  FreeAndNil(FPicker);
  FPicker := APicker;
  FPicker.Format := 'yyyy-MM-dd';
  FPicker.DateTime := EncodeDate(AYear, AMonth, ADay);
  FPicker.OnChange := CountChange;
  Place(FPicker, 0);
  FPicker.TabOrder := 0;
  Form.Show;
  FPicker.SetFocus;
  Pump;
  Changes := 0;
end;

function TDatePickerKeyTests.Shown: string;
begin
  Result := if FPicker.IsEmpty then 'none' else FormatDateTime('yyyy-mm-dd', FPicker.DateTime);
end;

procedure TDatePickerKeyTests.Tab_KeepsTheMonth;
begin
  Press(VK_TAB);
  Say('1');
  Press(VK_TAB);
  Chk.AreEqual('2026-01-15', Shown);
  Chk.AreEqual(1, Changes, 'told once');
  Say('3');
  Press(VK_TAB);
  Chk.AreEqual('2026-01-03', Shown);
  Chk.AreEqual(2, Changes, 'told once more');
  Chk.IsTrue(FNext.Focused, 'on to the next field');
end;

procedure TDatePickerKeyTests.Arrow_KeepsTheMonth;
begin
  Press(VK_RIGHT);
  Say('1');
  Press(VK_LEFT);
  Chk.AreEqual('2026-01-15', Shown);
  Press(VK_RIGHT);
  Press(VK_RIGHT);
  Say('2');
  Press(VK_HOME);
  Chk.AreEqual('2026-01-02', Shown, 'Home');
end;

procedure TDatePickerKeyTests.LeavingByFocus_KeepsTheDay;
begin
  Press(VK_RIGHT);
  Press(VK_RIGHT);
  Say('2');
  FNext.SetFocus;
  Chk.AreEqual('2026-05-02', Shown);
  Chk.AreEqual(1, Changes);
end;

procedure TDatePickerKeyTests.Enter_KeepsTheDayBeforeOk;
begin
  var Seen := '';
  WhenOk := procedure begin Seen := Shown; end;
  Press(VK_RIGHT);
  Press(VK_RIGHT);
  Say('2');
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks);
  Chk.AreEqual('2026-05-02', Seen, 'what OK saw');
  Chk.AreEqual(1, Changes);
  FNext.SetFocus;
  Chk.AreEqual(1, Changes, 'not told again on leaving');
end;

procedure TDatePickerKeyTests.Enter_WithoutDefaultButton;
begin
  Ok.Default := False;
  Press(VK_RIGHT);
  Say('1');
  Press(VK_RETURN);
  Chk.AreEqual('2026-01-15', Shown);
  Chk.AreEqual(0, Oks);
end;

procedure TDatePickerKeyTests.Up_StepsFromWhatWasTyped;
begin
  Press(VK_RIGHT);
  Say('1');
  Press(VK_UP);
  Chk.AreEqual('2026-02-15', Shown);
end;

procedure TDatePickerKeyTests.ShortYear_StaysAndTells;
begin
  Say('20');
  Press(VK_TAB);
  Chk.AreEqual('2026-05-15', Shown);
  Chk.AreEqual(0, Changes);
  Say('2027');
  Chk.AreEqual('2027-05-15', Shown, 'still in the year');
  FPicker.SetFocus;
  Press(VK_HOME);
  Say('202');
  Press(VK_RETURN);
  Chk.AreEqual(0, Oks, 'a year half typed is not saved');
  Chk.AreEqual('2027-05-15', Shown);
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks, 'the old year seen, Enter again goes on');
end;

procedure TDatePickerKeyTests.ShortYear_LeavingKeepsTheOldYear;
begin
  Say('20');
  FNext.SetFocus;
  Chk.IsTrue(FNext.Focused, 'nobody is held');
  Chk.AreEqual('2026-05-15', Shown);
  Chk.AreEqual(0, Changes);
end;

procedure TDatePickerKeyTests.Zero_IsNoMonth;
begin
  Press(VK_RIGHT);
  Say('0');
  Press(VK_TAB);
  Chk.AreEqual('2026-05-15', Shown);
  Say('00');
  Chk.AreEqual('2026-05-15', Shown, 'not January');
  Say('08');
  Chk.AreEqual('2026-08-15', Shown);
end;

procedure TDatePickerKeyTests.NoSuchMonth_IsNotDecember;
begin
  Press(VK_RIGHT);
  Say('13');
  Chk.AreEqual('2026-05-15', Shown);
  Chk.AreEqual(0, Changes);
  Say('12');
  Chk.AreEqual('2026-12-15', Shown, 'typed again in the same place');
end;

procedure TDatePickerKeyTests.NoSuchDay_IsNotTheLast;
begin
  Press(VK_RIGHT);
  Press(VK_RIGHT);
  Say('35');
  Chk.AreEqual('2026-05-15', Shown);
  Say('31');
  Chk.AreEqual('2026-05-31', Shown);
end;

procedure TDatePickerKeyTests.FebruaryDay_IsNotTheLast;
begin
  Say('20270230');
  Chk.AreEqual('2027-02-15', Shown, 'the day typed is not there');
  Say('28');
  Chk.AreEqual('2027-02-28', Shown);
end;

procedure TDatePickerKeyTests.MonthWithFewerDays_GoesOn;
begin
  FPicker.DateTime := EncodeDate(2026, 1, 31);
  Say('20260204');
  Chk.AreEqual('2026-02-04', Shown);
end;

procedure TDatePickerKeyTests.Whole_DateTyped;
begin
  Say('20271105');
  Chk.AreEqual('2027-11-05', Shown);
  Chk.AreEqual(3, Changes);
end;

procedure TDatePickerKeyTests.SameValue_TellsOnce;
begin
  FPicker.DateTime := EncodeDate(2026, 1, 15);
  Press(VK_RIGHT);
  Say('1');
  Press(VK_TAB);
  Chk.AreEqual('2026-01-15', Shown);
  Chk.IsTrue(Changes <= 1, 'at most once');
end;

procedure TDatePickerKeyTests.Range_IsKept;
begin
  FPicker.MinDate := EncodeDate(2026, 3, 10);
  FPicker.MaxDate := EncodeDate(2026, 12, 31);
  Press(VK_RIGHT);
  Say('1');
  FNext.SetFocus;
  Chk.AreEqual('2026-03-10', Shown, 'the earliest, as with 01');
end;

procedure TDatePickerKeyTests.Range_EnterDoesNotGoOn;
begin
  FPicker.MinDate := EncodeDate(2026, 3, 10);
  Press(VK_RIGHT);
  Say('1');
  Press(VK_RETURN);
  Chk.AreEqual(0, Oks, 'another date than the one typed is seen before it is saved');
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks);
end;

procedure TDatePickerKeyTests.Empty_BecomesADate;
begin
  FPicker.AllowEmpty := True;
  FPicker.DateTime := EncodeDate(2026, 5, 15);
  FPicker.Clear;
  Press(VK_RIGHT);
  Press(VK_TAB);
  Chk.AreEqual('none', Shown, 'nothing typed, still empty');
  Press(VK_LEFT);
  Say('1');
  Press(VK_TAB);
  Chk.AreEqual('2026-01-15', Shown);
end;

procedure TDatePickerKeyTests.Time_Hour;
begin
  FPicker.Kind := dtkTime;
  FPicker.Format := 'HH:mm';
  FPicker.DateTime := EncodeDate(2026, 5, 15) + EncodeTime(9, 30, 0, 0);
  Press(VK_HOME);
  Say('1');
  Press(VK_TAB);
  Say('0');
  Press(VK_TAB);
  Chk.AreEqual('2026-05-15 01:00', FormatDateTime('yyyy-mm-dd hh:nn', FPicker.DateTime), 'zero is a minute');
end;

procedure TDatePickerKeyTests.ReadOnly_TakesNothing;
begin
  FPicker.ReadOnly := True;
  Press(VK_RIGHT);
  Say('1');
  Press(VK_TAB);
  Chk.AreEqual('2026-05-15', Shown);
end;

procedure TDatePickerKeyTests.Field_GetsItOnLeaving;
begin
  var Data := TMemoryDataSet.Create(Form);
  Data.AddField('Day', ftDate);
  Data.Open;
  Data.AppendRecord([EncodeDate(2026, 5, 15)]);
  var Source := TDataSource.Create(Form);
  Source.DataSet := Data;
  var Picker := TDBDateTimePicker.Create(Form);
  Use(Picker, 2026, 5, 15);
  Picker.DataSource := Source;
  Picker.DataField := 'Day';
  Press(VK_RIGHT);
  Say('1');
  FNext.SetFocus;
  Chk.IsTrue(Data.State = dsEdit, 'the record is being edited');
  Chk.AreEqual('2026-01-15', FormatDateTime('yyyy-mm-dd', Data.FieldByName('Day').AsDateTime), 'in the field, not posted');
end;

procedure TDatePickerKeyTests.Field_GetsItBeforeOk;
begin
  var Data := TMemoryDataSet.Create(Form);
  Data.AddField('Day', ftDate);
  Data.Open;
  Data.AppendRecord([EncodeDate(2026, 5, 15)]);
  var Source := TDataSource.Create(Form);
  Source.DataSet := Data;
  var Picker := TDBDateTimePicker.Create(Form);
  Use(Picker, 2026, 5, 15);
  Picker.DataSource := Source;
  Picker.DataField := 'Day';
  var Seen := '';
  WhenOk := procedure begin Seen := FormatDateTime('yyyy-mm-dd', Data.FieldByName('Day').AsDateTime); end;
  Press(VK_RIGHT);
  Say('1');
  Press(VK_RETURN);
  Chk.AreEqual('2026-01-15', Seen);
end;

procedure TDatePickerKeyTests.CodeSetsTheDate_TypedIsGone;
begin
  Press(VK_RIGHT);
  Say('1');
  FPicker.DateTime := EncodeDate(2030, 7, 7);
  Press(VK_TAB);
  Chk.AreEqual('2030-07-07', Shown, 'digits typed into the date before');
end;

initialization
  RegisterTest(TDatePickerKeyTests);

end.
