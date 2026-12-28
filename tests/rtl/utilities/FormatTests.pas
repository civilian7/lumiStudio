/// <summary>System.Format: .NET-style format strings (SC's tests) and the readable sizes, durations and times.</summary>
unit FormatTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.DateUtils,
  fpcunit,
  testregistry,
  TestChk,
  System.Format;
{$ENDREGION}

type
  TFormatTests = class(TTestCase)
  published
    procedure Str_IsoDateKeepsLiteralT;
    procedure Str_HexOfNegativeIntegerIs32Bit;
    procedure Str_DecimalOfLowInt64;
    procedure Str_Int64KeepsAllDigits;
    procedure Str_CurrencyBeyondCurrencyRange;
    procedure Str_HalvesOfTheNumberSeen;
    procedure Str_LowerHourIs12Hour;
    procedure Str_FractionDigitCount;
    procedure Bytes_BinaryAndDecimal;
    procedure Duration_Parts;
    procedure ThousandsSep_Signs;
    procedure RelativeTime_Past;
  end;

implementation

procedure TFormatTests.Str_IsoDateKeepsLiteralT;
begin
  Chk.AreEqual('2026-01-02T03:04:05',
    TFormat.Str('{0:yyyy-MM-ddTHH:mm:ss}', [EncodeDateTime(2026, 1, 2, 3, 4, 5, 0)]),
    'the T is a letter in .NET, not FormatDateTime''s short time');
end;

procedure TFormatTests.Str_HexOfNegativeIntegerIs32Bit;
begin
  Chk.AreEqual('FFFFFFFF', TFormat.Str('{0:X}', [-1]), 'a 32-bit negative, not its 64-bit complement');
  Chk.AreEqual('80000000', TFormat.Str('{0:X8}', [Integer($80000000)]));
end;

procedure TFormatTests.Str_DecimalOfLowInt64;
begin
  Chk.AreEqual('-9223372036854775808', TFormat.Str('{0:D}', [Low(Int64)]), 'Abs(Low(Int64)) overflowed');
end;

procedure TFormatTests.Str_Int64KeepsAllDigits;
begin
  var Sep := FormatSettings.ThousandSeparator;
  var Dec := FormatSettings.DecimalSeparator;
  var Big: Int64 := 9007199254740993;
  Chk.AreEqual('9' + Sep + '007' + Sep + '199' + Sep + '254' + Sep + '740' + Sep + '993',
    TFormat.Str('{0:N0}', [Big]), 'through a Double the last digit was lost');
  Chk.AreEqual('9007199254740993' + Dec + '00', TFormat.Str('{0:F2}', [Big]));
  Chk.AreEqual('-1' + Sep + '234' + Dec + '00', TFormat.Str('{0:N}', [Int64(-1234)]));
end;

procedure TFormatTests.Str_CurrencyBeyondCurrencyRange;
begin
  var Value: Double := 1e16;
  var Text := TFormat.Str('{0:C0}', [Value]);
  Chk.IsTrue(Text.Contains('10'), 'past Currency''s range the conversion failed: ' + Text);
end;

procedure TFormatTests.Str_HalvesOfTheNumberSeen;
begin
  Chk.AreEqual('1.01 1.01 1.01 -1.01', TFormat.Str('{0:F2} {0:N2} {0:C2} {1:C2}', [1.005, -1.005]));
  { an amount was rounded to its fourth place first: 1.005 and then 1.01 }
  Chk.AreEqual('1.00 1.00', TFormat.Str('{0:F2} {0:C2}', [1.00495]));
  Chk.AreEqual('3 10.00', TFormat.Str('{0:N0} {1:0.00}', [2.5, 9.995]));
end;

procedure TFormatTests.Str_LowerHourIs12Hour;
begin
  var At := EncodeDateTime(2026, 1, 2, 15, 7, 0, 0);
  Chk.AreEqual('03:07', TFormat.Str('{0:hh:mm}', [At]), '.NET hh is the 12-hour clock');
  Chk.AreEqual('15:07', TFormat.Str('{0:HH:mm}', [At]));
  Chk.AreEqual('12', TFormat.Str('{0:hh}', [EncodeDateTime(2026, 1, 2, 0, 0, 0, 0)]), 'hour 0 reads 12');
end;

procedure TFormatTests.Str_FractionDigitCount;
begin
  var At := EncodeDateTime(2026, 1, 2, 3, 4, 5, 123);
  Chk.AreEqual('05.1', TFormat.Str('{0:ss.f}', [At]));
  Chk.AreEqual('05.12', TFormat.Str('{0:ss.ff}', [At]), 'ff is two digits');
  Chk.AreEqual('05.123', TFormat.Str('{0:ss.fff}', [At]));
end;

procedure TFormatTests.Bytes_BinaryAndDecimal;
begin
  Chk.AreEqual('0 B', TFormat.Bytes(0));
  Chk.AreEqual('1023 B', TFormat.Bytes(1023));
  Chk.AreEqual('1.5 KB', TFormat.Bytes(1536), 'binary; the invariant decimal point');
  Chk.AreEqual('1.5 KB', TFormat.Bytes(1500, False), 'decimal');
  Chk.AreEqual('1 MB', TFormat.Bytes(1024 * 1024), 'no .0');
  Chk.AreEqual('-2 KB', TFormat.Bytes(-2048));
end;

procedure TFormatTests.Duration_Parts;
begin
  var Day := Int64(24 * 3600 * 1000);
  var Text := TFormat.Duration(Day + 3600 * 1000 + 60 * 1000 + 1000);
  Chk.Contains(Text, '1d');
  Chk.Contains(Text, '1h');
  Chk.Contains(Text, '1m');
  Chk.Contains(Text, '1s');
end;

procedure TFormatTests.ThousandsSep_Signs;
begin
  Chk.AreEqual('1,234,567', TFormat.ThousandsSep(1234567), 'always a comma');
  Chk.AreEqual('-1,000', TFormat.ThousandsSep(-1000));
  Chk.AreEqual('-9,223,372,036,854,775,808', TFormat.ThousandsSep(Low(Int64)));
  Chk.AreEqual('999', TFormat.ThousandsSep(999));
end;

procedure TFormatTests.RelativeTime_Past;
begin
  var Now := EncodeDateTime(2026, 12, 21, 12, 0, 0, 0);
  var ThreeMinutes := TFormat.RelativeTime(IncMinute(Now, -3), Now);
  Chk.Contains(ThreeMinutes, '3', 'three minutes ago: ' + ThreeMinutes);
  Chk.AreNotEqual(ThreeMinutes, TFormat.RelativeTime(IncDay(Now, -3), Now), 'days read otherwise than minutes');
end;

initialization
  RegisterTest(TFormatTests);

end.
