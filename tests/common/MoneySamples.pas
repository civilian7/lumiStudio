/// <summary>Amounts at the edges of a Currency, shared by the tests that carry money through a data path. A path that
/// goes through a Double changes some of them.</summary>
unit MoneySamples;

interface

const
  MoneyTexts: array[0..13] of string = (
    '0', '0.0001', '-0.0001', '1500', '1234.5678',
    '14411518807587',            // Currency := Double gives 14411518807587.0016
    '-14411518807587',
    '100000000000001',           // ... and 100000000000000.9984
    '900000000000001',
    '900719925474.0993',         // times 10000 it is the first whole number a Double cannot hold
    '-900719925474.0993',
    '100000000000.1234',
    '922337203685477.5807',      // the largest Currency
    '-922337203685477.5807');

{ the amount written as AText, exactly }
function MoneyOf(const AText: string): Currency;
{ the 64-bit value of an amount: comparing it hides no digit }
function RawOf(const AAmount: Currency): Int64;

implementation

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

function MoneyOf(const AText: string): Currency;
begin
  Result := StrToCurr(AText, TFormatSettings.Invariant);
end;

function RawOf(const AAmount: Currency): Int64;
begin
  Result := PInt64(@AAmount)^;
end;

end.
