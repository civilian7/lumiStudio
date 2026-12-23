/// <summary>System.Holiday: the days of the law, the substitutes, the days an application adds, workdays.</summary>
unit HolidayTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.DateUtils,
  fpcunit,
  testregistry,
  TestChk,
  System.Holiday;
{$ENDREGION}

type
  THolidayTests = class(TTestCase)
  private
    FChanges: Integer;
    procedure Changed(ASender: TObject);
  protected
    procedure TearDown; override;
  published
    procedure LaborAndConstitutionDay_From2026;
    procedure ConstitutionDay_UntilYear2007;
    procedure Substitutes_Of2027;
    procedure Added_InEveryAnswer_ThenRemoved;
    procedure Added_WholeYearList_MovesNoSubstitute;
    procedure AddFromText_LinesAndJson;
    procedure AddFromText_BadLine_AddsNothing;
    procedure WorkdayOnOrAfter_SkipsDaysOff;
    procedure Workday_OutsideTheTable_Fails;
    procedure Listeners_CalledPerChange;
  end;

implementation

function NameOf(AYear, AMonth, ADay: Integer): string;
begin
  TKoreanHolidays.IsHoliday(EncodeDate(AYear, AMonth, ADay), Result);
end;

procedure THolidayTests.TearDown;
begin
  TKoreanHolidays.Unsubscribe(Changed);
  TKoreanHolidays.ClearAdded;
  inherited;
end;

procedure THolidayTests.Changed(ASender: TObject);
begin
  Inc(FChanges);
end;

procedure THolidayTests.LaborAndConstitutionDay_From2026;
begin
  Chk.AreEqual('노동절', NameOf(2026, 5, 1));
  Chk.AreEqual('제헌절', NameOf(2026, 7, 17));
  Chk.AreEqual('', NameOf(2025, 5, 1));
  Chk.AreEqual('', NameOf(2025, 7, 17));
end;

procedure THolidayTests.ConstitutionDay_UntilYear2007;
begin
  Chk.AreEqual('제헌절', NameOf(2007, 7, 17));
  Chk.AreEqual('', NameOf(2008, 7, 17));
end;

{ the astronomy institute's calendar of 2027 }
procedure THolidayTests.Substitutes_Of2027;
begin
  var Found := '';
  for var Day in TKoreanHolidays.ForYear(2027) do
    if Day.Kind = hkSubstitute then
      Found := Found + FormatDateTime('mm-dd', Day.Date) + ' ' + Day.SubstituteFor + ';';
  Chk.AreEqual('02-09 설날;05-03 노동절;07-19 제헌절;08-16 광복절;10-04 개천절;10-11 한글날;12-27 성탄절;', Found);
end;

procedure THolidayTests.Added_InEveryAnswer_ThenRemoved;
begin
  var Day := EncodeDate(2026, 6, 3);
  TKoreanHolidays.Add(Day, '지방선거일');
  Chk.AreEqual('지방선거일', NameOf(2026, 6, 3));
  Chk.IsFalse(TKoreanHolidays.IsWorkday(Day), 'an added day is no workday');
  var Lines := TStringList.Create;
  try
    TKoreanHolidays.FillStrings(Lines, 2026, 2026);
    Chk.IsTrue(Lines.IndexOf('2026-06-03=지방선거일') >= 0, 'in the lines');
  finally
    Lines.Free;
  end;
  Chk.IsTrue(TKoreanHolidays.Remove(Day), 'removed');
  Chk.IsFalse(TKoreanHolidays.Remove(Day), 'only once');
  Chk.IsTrue(TKoreanHolidays.IsWorkday(Day), 'a workday again');
  Chk.IsFalse(TKoreanHolidays.Remove(EncodeDate(2026, 12, 25)), 'a day of the law stays');
end;

procedure THolidayTests.Added_WholeYearList_MovesNoSubstitute;
begin
  var Before := TKoreanHolidays.ToJson(2027, 2027);
  TKoreanHolidays.AddFromText(Before);
  Chk.AreEqual(Before, TKoreanHolidays.ToJson(2027, 2027));
end;

procedure THolidayTests.AddFromText_LinesAndJson;
begin
  TKoreanHolidays.AddFromText('// elections'#13#10#13#10'2026-06-03 = 지방선거일'#13#10'2028-04-12=국회의원선거일');
  Chk.AreEqual('지방선거일', NameOf(2026, 6, 3));
  Chk.AreEqual('국회의원선거일', NameOf(2028, 4, 12));
  var Json := TKoreanHolidays.ToJson(2026, 2026);
  TKoreanHolidays.ClearAdded;
  Chk.AreEqual('', NameOf(2026, 6, 3));
  TKoreanHolidays.AddFromText(Json);
  Chk.AreEqual('지방선거일', NameOf(2026, 6, 3));
end;

procedure THolidayTests.AddFromText_BadLine_AddsNothing;
begin
  for var Bad in ['2026-02-30=없는 날', '2026-06-04', '2026-06-04=', '*-06-04=해마다', '2060-06-04=표 밖', '{"a":1}', '{'] do
  begin
    var Raised := False;
    try
      TKoreanHolidays.AddFromText(if Bad.StartsWith('{') then Bad else '2026-06-03=지방선거일'#10 + Bad);
    except
      on EHolidayError do
        Raised := True;
    end;
    Chk.IsTrue(Raised, Bad);
    Chk.AreEqual('', NameOf(2026, 6, 3));
  end;
end;

procedure THolidayTests.WorkdayOnOrAfter_SkipsDaysOff;
begin
  { the tax office's calendar: the withholding tax of September 2027 is due on 12 October }
  Chk.AreEqual('2027-10-12', FormatDateTime('yyyy-mm-dd', TKoreanHolidays.WorkdayOnOrAfter(EncodeDate(2027, 10, 10))));
  Chk.AreEqual('2026-12-23', FormatDateTime('yyyy-mm-dd', TKoreanHolidays.WorkdayOnOrAfter(EncodeDate(2026, 12, 23))));
  Chk.AreEqual('2027-01-04', FormatDateTime('yyyy-mm-dd', TKoreanHolidays.WorkdayOnOrAfter(EncodeDate(2027, 1, 1))));
end;

procedure THolidayTests.Workday_OutsideTheTable_Fails;
begin
  var Raised := False;
  try
    TKoreanHolidays.IsWorkday(EncodeDate(2051, 1, 2));
  except
    on EHolidayError do
      Raised := True;
  end;
  Chk.IsTrue(Raised, 'no answer from the weekday alone');
end;

procedure THolidayTests.Listeners_CalledPerChange;
begin
  FChanges := 0;
  TKoreanHolidays.Subscribe(Changed);
  TKoreanHolidays.AddFromText('2026-06-03=지방선거일'#10'2028-04-12=국회의원선거일');
  Chk.AreEqual(1, FChanges, 'one call for one text');
  TKoreanHolidays.ClearAdded;
  TKoreanHolidays.ClearAdded;
  Chk.AreEqual(2, FChanges, 'nothing to clear: no call');
  TKoreanHolidays.Unsubscribe(Changed);
  TKoreanHolidays.Add(EncodeDate(2026, 6, 3), '지방선거일');
  Chk.AreEqual(2, FChanges, 'unsubscribed');
end;

initialization
  RegisterTest(THolidayTests);
end.
