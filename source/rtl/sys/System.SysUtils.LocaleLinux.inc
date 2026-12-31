{ Linux: the format settings of the C library's locale (LC_ALL, LC_TIME.., LANG), which cwstring has set. Adapted
  from the Free Pascal run time library's clocale unit (rtl-extra/src/unix/clocale.pp, COPYING.FPC). Windows' locale
  identifiers (LCID) mean nothing here. }

function UnixLangInfo(Item: cint): PAnsiChar; cdecl; external 'c' name 'nl_langinfo';

const
  { glibc's items: category shl 16 plus the index }
  LangTime = 2 shl 16;
  LangAbDay1 = LangTime;
  LangDay1 = LangTime + 7;
  LangAbMonth1 = LangTime + 14;
  LangMonth1 = LangTime + 26;
  LangAm = LangTime + 38;
  LangPm = LangTime + 39;
  LangDateFormat = LangTime + 41;
  LangTimeFormat = LangTime + 42;
  LangDecimalPoint = 1 shl 16;
  LangThousandsSep = (1 shl 16) + 1;
  LangMoney = 4 shl 16;
  LangFracDigits = LangMoney + 8;
  LangPosPrecedes = LangMoney + 9;
  LangPosSpace = LangMoney + 10;
  LangNegPrecedes = LangMoney + 11;
  LangNegSpace = LangMoney + 12;
  LangNegSignPosition = LangMoney + 14;
  LangCurrency = LangMoney + 15;

function LangText(Item: cint): string;
var
  Text: RawByteString;
begin
  Text := UnixLangInfo(Item);
  SetCodePage(Text, CP_UTF8, False);
  Result := string(Text);
end;

function LangByte(Item: cint): Byte;
begin
  Result := Byte(UnixLangInfo(Item)^);
end;

{ the C library's strftime format as Delphi's; Separator: the first literal between two fields that is an ASCII
  punctuation mark, which becomes AsSeparator ('/' or ':') }
function LangFormat(const Source: string; AsSeparator: Char; var Separator: Char): string;
var
  I: Integer;
  Short, Clock12, Marker: Boolean;
  Field: string;
  Found: Boolean;
begin
  Result := '';
  Clock12 := False;
  Marker := False;
  Found := False;
  I := 1;
  while I <= Length(Source) do
  begin
    if Source[I] <> '%' then
    begin
      if CharInSet(Source[I], ['-', '/', '.', ':']) and (Result <> '') then
      begin
        if not Found then
        begin
          Separator := Source[I];
          Found := True;
        end;
        if Source[I] = Separator then
          Result := Result + AsSeparator
        else
          Result := Result + '"' + Source[I] + '"';
      end
      else if CharInSet(Source[I], [' ', ',']) then
        Result := Result + Source[I]
      else
        Result := Result + '"' + Source[I] + '"';
      Inc(I);
      Continue;
    end;
    Inc(I);
    Short := False;
    while (I <= Length(Source)) and CharInSet(Source[I], ['0'..'9', '_', '-', '^', '#', 'E', 'O']) do
    begin
      Short := Short or (Source[I] = '-');
      Inc(I);
    end;
    if I > Length(Source) then
      Break;
    Field := '';
    case Source[I] of
      'a': Field := 'ddd';
      'A': Field := 'dddd';
      'b', 'h': Field := 'mmm';
      'B': Field := 'mmmm';
      'd': if Short then Field := 'd' else Field := 'dd';
      'e': Field := 'd';
      'm': if Short then Field := 'm' else Field := 'mm';
      'y', 'g': Field := 'yy';
      'Y', 'G': Field := 'yyyy';
      'D': Field := 'mm' + AsSeparator + 'dd' + AsSeparator + 'yy';
      'F': Field := 'yyyy' + AsSeparator + 'mm' + AsSeparator + 'dd';
      'H': Field := 'hh';
      'k': Field := 'h';
      'I': begin Field := 'hh'; Clock12 := True; end;
      'l': begin Field := 'h'; Clock12 := True; end;
      'M': Field := 'nn';
      'S': Field := 'ss';
      'T': Field := 'hh' + AsSeparator + 'nn' + AsSeparator + 'ss';
      'R': Field := 'hh' + AsSeparator + 'nn';
      'r': begin Field := 'hh' + AsSeparator + 'nn' + AsSeparator + 'ss'; Clock12 := True; end;
      'p', 'P': begin Field := 'AMPM'; Marker := True; end;
      '%': Field := '"%"';
    end;
    Result := Result + Field;
    Inc(I);
  end;
  if Clock12 and not Marker then
    Result := Result + ' AMPM';
end;

{ Windows' order of the negative currency formats, from the locale's sign position, symbol position and space }
function NegativeCurrencyFormat(Default: Byte): Byte;
const
  Formats: array[0..4, 0..1, 0..1] of Byte = (
    ((4, 15), (0, 14)), ((5, 8), (1, 9)), ((7, 10), (3, 11)), ((6, 13), (1, 9)), ((7, 10), (2, 12)));
var
  Precedes, Space, Sign: Byte;
begin
  Precedes := LangByte(LangNegPrecedes);
  Space := LangByte(LangNegSpace);
  Sign := LangByte(LangNegSignPosition);
  if (Sign <= 4) and (Precedes <= 1) and (Space <= 1) then
    Result := Formats[Sign, Precedes, Space]
  else
    Result := Default;
end;

procedure GetFormatSettings;
var
  I: Integer;
  Text: string;
  Precedes, Space, Digits: Byte;
begin
  with DefaultFormatSettings do
  begin
    for I := 1 to 12 do
    begin
      ShortMonthNames[I] := LangText(LangAbMonth1 + I - 1);
      LongMonthNames[I] := LangText(LangMonth1 + I - 1);
    end;
    for I := 1 to 7 do
    begin
      ShortDayNames[I] := LangText(LangAbDay1 + I - 1);
      LongDayNames[I] := LangText(LangDay1 + I - 1);
    end;
    DateSeparator := '/';
    ShortDateFormat := LangFormat(LangText(LangDateFormat), '/', DateSeparator);
    LongDateFormat := ShortDateFormat;
    TimeSeparator := ':';
    LongTimeFormat := LangFormat(LangText(LangTimeFormat), ':', TimeSeparator);
    ShortTimeFormat := StringReplace(LongTimeFormat, ':ss', '', []);
    TimeAMString := LangText(LangAm);
    TimePMString := LangText(LangPm);

    Text := LangText(LangDecimalPoint);
    if Text <> '' then
      DecimalSeparator := Text[1];
    { the C locale has no thousands separator: the default ',' stays }
    Text := LangText(LangThousandsSep);
    if (Text <> '') and (Text[1] <> DecimalSeparator) then
      ThousandSeparator := Text[1];
    if DecimalSeparator = ',' then
      ListSeparator := ';'
    else
      ListSeparator := ',';

    { its first character says where the symbol goes }
    CurrencyString := Copy(LangText(LangCurrency), 2, MaxInt);
    Digits := LangByte(LangFracDigits);
    if Digits <= 10 then
      CurrencyDecimals := Digits;
    Precedes := LangByte(LangPosPrecedes);
    Space := LangByte(LangPosSpace);
    if (Precedes <= 1) and (Space <= 1) then
      CurrencyFormat := Byte(Precedes = 0) + Space * 2;
    NegCurrFormat := NegativeCurrencyFormat(NegCurrFormat);
  end;
end;

procedure GetLocaleFormatSettings(LCID: Integer; var FormatSettings: TFormatSettings);
begin
  raise ENotImplemented.CreateResFmt(@SNotOnThisSystem, ['GetLocaleFormatSettings']);
end;

function GetLocaleStr(LID, LT: Longint; const Def: string): string;
begin
  raise ENotImplemented.CreateResFmt(@SNotOnThisSystem, ['GetLocaleStr']);
end;

function GetLocaleChar(LID, LT: Longint; Def: Char): Char;
begin
  raise ENotImplemented.CreateResFmt(@SNotOnThisSystem, ['GetLocaleChar']);
end;

{ the era formats: only the Gregorian calendar, so the year, and no era's name }
function ConvertEraString(Count ,Year,Month,Day : integer) : string;
begin
  Result := '';
end;

function ConvertEraYearString(Count ,Year,Month,Day : integer) : string;
begin
  if Count <= 2 then
    Result := Format('%.2d', [Year mod 100])
  else
    Result := Format('%.4d', [Year]);
  if (Count = 1) and (Result[1] = '0') then
    Delete(Result, 1, 1);
end;

{ Windows' language identifiers for the languages whose formats differ (FormatDateTime's 'e') }
procedure InitInternational;
var
  Language: string;
begin
  InitInternationalGeneric;
  Language := GetEnvironmentVariable('LC_ALL');
  if Language = '' then
    Language := GetEnvironmentVariable('LC_TIME');
  if Language = '' then
    Language := GetEnvironmentVariable('LANG');
  SysLocale.DefaultLCID := $0409;
  SysLocale.PriLangID := 9;
  SysLocale.SubLangID := 1;
  if Copy(Language, 1, 2) = 'ko' then
  begin
    SysLocale.DefaultLCID := $0412;
    SysLocale.PriLangID := $12;
  end
  else if Copy(Language, 1, 2) = 'ja' then
  begin
    SysLocale.DefaultLCID := $0411;
    SysLocale.PriLangID := $11;
  end
  else if Copy(Language, 1, 5) = 'zh_TW' then
  begin
    SysLocale.DefaultLCID := $0404;
    SysLocale.PriLangID := 4;
  end;
  SysLocale.FarEast := SysLocale.PriLangID <> 9;
  GetFormatSettings;
end;
