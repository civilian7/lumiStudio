/// <summary>CalColors of TMonthCalendar and TDateTimePicker.</summary>
unit CalendarColorsTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  fpcunit,
  testregistry,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.CalendarOptions,
  Vcl.MonthCalendar,
  Vcl.DateTimePicker,
  Vcl.FormFile,
  Vcl.FormFile.Design;
{$ENDREGION}

type
  TCalendarColorsTests = class(TTestCase)
  published
    procedure Usual_IsNotWritten;
    procedure FormFile_HasThem;
    procedure Backgrounds_ArePainted;
    procedure Texts_ArePainted;
    procedure Assign_CopiesAll;
  end;

implementation

type
  TCalendarForm = class(TForm)
  published
    Calendar: TMonthCalendar;
    Picker: TDateTimePicker;
  end;

{ whether AColor is among the points of a calendar with the given colors, in a part of its height (per cent) }
function Painted(ACalendar: TMonthCalendar; AColor: TColor; AFrom, ATo: Integer): Boolean;
begin
  Result := False;
  var Picture := Vcl.Graphics.TBitmap.Create;
  try
    Picture.PixelFormat := pf32bit;
    Picture.SetSize(ACalendar.Width, ACalendar.Height);
    ACalendar.PaintTo(Picture.Canvas, 0, 0);
    for var I := ACalendar.Height * AFrom div 100 to ACalendar.Height * ATo div 100 - 1 do
      for var J := 0 to ACalendar.Width - 1 do
        if Picture.Canvas.Pixels[J, I] = AColor then
          Exit(True);
  finally
    Picture.Free;
  end;
end;

procedure TCalendarColorsTests.Usual_IsNotWritten;
begin
  var Form := TCalendarForm.CreateNew(nil);
  try
    var Calendar := TMonthCalendar.Create(Form);
    Calendar.Name := 'Calendar';
    Calendar.Parent := Form;
    var Picker := TDateTimePicker.Create(Form);
    Picker.Name := 'Picker';
    Picker.Parent := Form;
    AssertFalse(SaveFormFile(Form).Contains('CalColors'));
    Calendar.CalColors.TitleBackColor := clNavy;
    Picker.CalColors.TextColor := clRed;
    var Saved := SaveFormFile(Form);
    AssertTrue(Saved, Saved.Contains(' TitleBackColor = ') and Saved.Contains(' TextColor = ') and
      not Saved.Contains('MonthBackColor'));
  finally
    Form.Free;
  end;
end;

procedure TCalendarColorsTests.FormFile_HasThem;
begin
  var Form := TCalendarForm.CreateNew(nil);
  try
    LoadFormText(Form, 'format 1' + #10 + 'form Form: TCalendarForm {' + #10 +
      'Calendar: TMonthCalendar {' + #10 + 'CalColors.BackColor = 65535' + #10 + '}' + #10 +
      'Picker: TDateTimePicker {' + #10 + 'CalColors.TrailingTextColor = 255' + #10 + '}' + #10 + '}', 'calendar.form');
    AssertTrue((Form.FindComponent('Calendar') as TMonthCalendar).CalColors.BackColor = clYellow);
    AssertTrue((Form.FindComponent('Picker') as TDateTimePicker).CalColors.TrailingTextColor = clRed);
  finally
    Form.Free;
  end;
end;

procedure TCalendarColorsTests.Backgrounds_ArePainted;
begin
  var Form := TForm.CreateNew(nil);
  try
    var Calendar := TMonthCalendar.Create(Form);
    Calendar.Parent := Form;
    Form.Show;
    AssertFalse('the theme''s', Painted(Calendar, clYellow, 0, 100));
    Calendar.CalColors.BackColor := clYellow;
    Calendar.CalColors.MonthBackColor := clLime;
    Calendar.CalColors.TitleBackColor := clNavy;
    AssertTrue('the title', Painted(Calendar, clNavy, 0, 10));
    AssertTrue('the month', Painted(Calendar, clLime, 30, 70));
    AssertFalse('the title is above it', Painted(Calendar, clNavy, 30, 100));
    AssertTrue('the rest', Painted(Calendar, clYellow, 90, 100));
  finally
    Form.Free;
  end;
end;

procedure TCalendarColorsTests.Texts_ArePainted;
begin
  var Form := TForm.CreateNew(nil);
  try
    var Calendar := TMonthCalendar.Create(Form);
    Calendar.Parent := Form;
    Form.Show;
    { large letters: their middle has the color itself }
    Calendar.Font.Size := 16;
    Calendar.CalColors.TitleTextColor := clRed;
    Calendar.CalColors.TextColor := clBlue;
    AssertTrue('the title', Painted(Calendar, clRed, 0, 15));
    AssertTrue('the days', Painted(Calendar, clBlue, 30, 70));
    AssertFalse('the title only', Painted(Calendar, clRed, 30, 100));
    Calendar.CalColors.TrailingTextColor := clRed;
    AssertTrue('the days of the other months', Painted(Calendar, clRed, 30, 90));
  finally
    Form.Free;
  end;
end;

procedure TCalendarColorsTests.Assign_CopiesAll;
begin
  var First := TMonthCalColors.Create;
  var Second := TMonthCalColors.Create;
  try
    First.BackColor := 1;
    First.TextColor := 2;
    First.TitleBackColor := 3;
    First.TitleTextColor := 4;
    First.MonthBackColor := 5;
    First.TrailingTextColor := 6;
    Second.Assign(First);
    AssertEquals('123456', Format('%d%d%d%d%d%d', [Second.BackColor, Second.TextColor, Second.TitleBackColor, Second.TitleTextColor,
      Second.MonthBackColor, Second.TrailingTextColor]));
  finally
    First.Free;
    Second.Free;
  end;
end;

initialization
  RegisterTest(TCalendarColorsTests);

end.
