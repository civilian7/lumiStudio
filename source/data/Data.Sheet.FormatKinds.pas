unit Data.Sheet.FormatKinds;

{ Number formats by what they are for, as the format window of Excel has them: a number with its decimals, a currency, a
  date. A format is made of such a choice, and a choice is found again for a format. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sheet.Types;
{$ENDREGION}

type
  TFormatKind = (fkGeneral, fkNumber, fkCurrency, fkAccounting, fkDate, fkTime, fkPercent, fkFraction, fkScientific, fkText,
    fkSpecial, fkCustom);

  { numbers below zero: -1, 1 in red, -1 in red, (1), (1) in red }
  TNegativeKind = (nkMinus, nkRed, nkRedMinus, nkBrackets, nkRedBrackets);

  TFormatChoice = record
    Kind: TFormatKind;
    Decimals: Integer;
    HasCommas: Boolean;
    { of CurrencySymbols; 0 none }
    Symbol: Integer;
    Negative: TNegativeKind;
    { of FormatsOf(Kind), or the format itself of a custom one }
    Text: string;
    class function Make(AKind: TFormatKind): TFormatChoice; static;
    function AsFormat: string;
  end;

const
  CurrencySymbols: array[0..4] of string = ('', '"₩"', '[$$-409]', '[$€-2]', '[$¥-411]');
  CurrencyNames: array[0..4] of string = ('', '₩', '$', '€', '¥');
  MaxDecimals = 30;

{ those of a kind that are chosen from a list }
function FormatsOf(AKind: TFormatKind): TArray<string>;
function ChoiceOf(const AFormat: string): TFormatChoice;
{ it can be used: its quotes and brackets are closed }
function IsUsableFormat(const AFormat: string): Boolean;

implementation

class function TFormatChoice.Make(AKind: TFormatKind): TFormatChoice;
begin
  Result.Kind := AKind;
  Result.Decimals := if AKind = fkScientific then 2 else 0;
  Result.HasCommas := AKind in [fkCurrency, fkAccounting];
  Result.Symbol := if AKind in [fkCurrency, fkAccounting] then 1 else 0;
  Result.Negative := nkMinus;
  var Offered := FormatsOf(AKind);
  Result.Text := if Offered = nil then '' else Offered[0];
end;

function TFormatChoice.AsFormat: string;
begin
  var Digits := (if HasCommas then '#,##0' else '0') + (if Decimals > 0 then '.' + StringOfChar('0', Decimals) else '');
  var Sign := CurrencySymbols[Symbol];
  case Kind of
    fkGeneral: Result := 'General';
    fkNumber, fkCurrency:
      begin
        var Shown := Sign + Digits;
        case Negative of
          nkRed: Result := Shown + ';[Red]' + Shown;
          nkRedMinus: Result := Shown + '_ ;[Red]\-' + Shown + '\ ';
          nkBrackets: Result := Shown + '_);\(' + Shown + '\)';
          nkRedBrackets: Result := Shown + '_);[Red]\(' + Shown + '\)';
        else
          Result := if Sign = '' then Shown + '_ ' else Shown + ';\-' + Shown;
        end;
      end;
    fkAccounting:
      begin
        var Nothing := '"-"' + StringOfChar('?', Decimals);
        Result := '_-' + Sign + '* ' + Digits + '_-;-' + Sign + '* ' + Digits + '_-;_-' + Sign + '* ' + Nothing + '_-;_-@_-';
      end;
    fkPercent: Result := '0' + (if Decimals > 0 then '.' + StringOfChar('0', Decimals) else '') + '%';
    fkScientific: Result := '0' + (if Decimals > 0 then '.' + StringOfChar('0', Decimals) else '') + 'E+00';
    fkText: Result := '@';
  else
    Result := Text;
  end;
end;

function FormatsOf(AKind: TFormatKind): TArray<string>;
begin
  case AKind of
    fkDate:
      Result := ['yyyy-mm-dd', 'yyyy"년" m"월" d"일" dddd', 'yyyy"년" m"월" d"일"', 'yyyy"년" m"월"', 'm"월" d"일"', 'yyyy-mm',
        'mm-dd', 'yy-m-d', 'yyyy/m/d', 'm/d', 'm/d/yy', 'mm/dd/yy', 'd-mmm', 'd-mmm-yy', 'mmm-yy', 'yyyy-mm-dd h:mm',
        'yyyy-mm-dd h:mm AM/PM'];
    fkTime:
      Result := ['h:mm:ss', 'h:mm', 'h:mm AM/PM', 'h:mm:ss AM/PM', 'h"시" mm"분"', 'h"시" mm"분" ss"초"', 'mm:ss', 'mm:ss.0',
        '[h]:mm:ss', '[h]:mm'];
    fkFraction:
      Result := ['# ?/?', '# ??/??', '# ???/???', '# ?/2', '# ?/4', '# ?/8', '# ??/16', '# ?/10', '# ??/100'];
    fkSpecial:
      Result := ['000-000', '00000', '000-0000', '0000-0000', '000000-0000000', '[DBNum1][$-412]General',
        '[DBNum2][$-412]General', '[DBNum4][$-412]General'];
  else
    Result := nil;
  end;
end;

{ without what does not change how it looks }
function Bare(const AFormat: string): string;
begin
  Result := AFormat;
  if Result.EndsWith(';@') and (Pos(';', Result) = Length(Result) - 1) then
    SetLength(Result, Length(Result) - 2);
  if Result.StartsWith('[$-412]') then
    Delete(Result, 1, 7);
end;

function ChoiceOf(const AFormat: string): TFormatChoice;
begin
  Result := TFormatChoice.Make(fkGeneral);
  if (AFormat = '') or SameText(AFormat, 'General') then
    Exit;
  if AFormat = '@' then
    Exit(TFormatChoice.Make(fkText));
  var Format := Bare(AFormat);
  for var Kind in [fkDate, fkTime, fkFraction, fkSpecial] do
    for var Offered in FormatsOf(Kind) do
      if SameText(Bare(Offered), Format) then
      begin
        Result := TFormatChoice.Make(Kind);
        Result.Text := Offered;
        Exit;
      end;

  { the decimals it would have }
  var Decimals := 0;
  var Point := Pos('.', AFormat);
  if Point > 0 then
    while (Point + Decimals < Length(AFormat)) and (AFormat[Point + Decimals + 1] = '0') do
      Inc(Decimals);
  if Decimals <= MaxDecimals then
    for var Kind in [fkPercent, fkScientific, fkNumber, fkCurrency, fkAccounting] do
    begin
      Result := TFormatChoice.Make(Kind);
      Result.Decimals := Decimals;
      if Kind in [fkPercent, fkScientific] then
      begin
        if Result.AsFormat = AFormat then
          Exit;
        Continue;
      end;
      for var HasCommas in [True, False] do
        for var Symbol := 0 to High(CurrencySymbols) do
          for var Negative := Low(TNegativeKind) to High(TNegativeKind) do
          begin
            if ((Kind = fkNumber) <> (Symbol = 0)) and (Kind <> fkAccounting) then
              Continue;
            Result.HasCommas := HasCommas;
            Result.Symbol := Symbol;
            Result.Negative := Negative;
            var Made := Result.AsFormat;
            { '#,##0' is a number as well as '#,##0_ ' }
            if (Made = AFormat) or ((Kind <> fkAccounting) and (Negative = nkMinus) and
              (AFormat = CurrencySymbols[Symbol] + (if HasCommas then '#,##0' else '0') +
              (if Decimals > 0 then '.' + StringOfChar('0', Decimals) else ''))) or
              (StringReplace(Made, '\', '', [rfReplaceAll]) = StringReplace(AFormat, '\', '', [rfReplaceAll])) then
              Exit;
          end;
    end;
  Result := TFormatChoice.Make(fkCustom);
  Result.Text := AFormat;
end;

function IsUsableFormat(const AFormat: string): Boolean;
begin
  var Sections := 1;
  var I := 1;
  while I <= Length(AFormat) do
  begin
    case AFormat[I] of
      '"', '[':
        begin
          var Last := if AFormat[I] = '"' then '"' else ']';
          I := AFormat.IndexOf(Last, I) + 1;
          if I = 0 then
            Exit(False);
        end;
      '\', '_', '*':
        begin
          Inc(I);
          if I > Length(AFormat) then
            Exit(False);
        end;
      ';': Inc(Sections);
    end;
    Inc(I);
  end;
  Result := (AFormat <> '') and (Sections <= 4);
end;

end.
