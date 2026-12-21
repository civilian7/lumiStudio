unit Data.SqlTimSt;

{ Delphi's Data.SqlTimSt:
  TSQLTimeStamp (Delphi's layout; Fractions are milliseconds) and the two
  conversions SC uses. }

interface

uses
  SysUtils;

type
  TSQLTimeStamp = record
    Year: SmallInt;
    Month: Word;
    Day: Word;
    Hour: Word;
    Minute: Word;
    Second: Word;
    Fractions: Cardinal;
  end;
  PSQLTimeStamp = ^TSQLTimeStamp;

const
  NullSQLTimeStamp: TSQLTimeStamp = (Year: 0; Month: 0; Day: 0; Hour: 0; Minute: 0; Second: 0; Fractions: 0);

function DateTimeToSQLTimeStamp(const DateTime: TDateTime): TSQLTimeStamp;
function SQLTimeStampToDateTime(const DateTime: TSQLTimeStamp): TDateTime;

implementation

function DateTimeToSQLTimeStamp(const DateTime: TDateTime): TSQLTimeStamp;
var
  Year, Month, Day, Hour, Minute, Second, MilliSecond: Word;
begin
  DecodeDate(DateTime, Year, Month, Day);
  DecodeTime(DateTime, Hour, Minute, Second, MilliSecond);
  Result.Year := Year;
  Result.Month := Month;
  Result.Day := Day;
  Result.Hour := Hour;
  Result.Minute := Minute;
  Result.Second := Second;
  Result.Fractions := MilliSecond;
end;

function SQLTimeStampToDateTime(const DateTime: TSQLTimeStamp): TDateTime;
begin
  if (DateTime.Year = 0) and (DateTime.Month = 0) and (DateTime.Day = 0) then
    Result := 0
  else
    Result := EncodeDate(DateTime.Year, DateTime.Month, DateTime.Day);
  if Result >= 0 then
    Result := Result + EncodeTime(DateTime.Hour, DateTime.Minute, DateTime.Second, DateTime.Fractions)
  else
    Result := Result - EncodeTime(DateTime.Hour, DateTime.Minute, DateTime.Second, DateTime.Fractions);
end;

end.
