unit Data.Sheet.Filters;

{ What a filter lets through, as Excel does it: the conditions of its columns, read from what a file says of them and
  written so, and whether a cell fits one. The conditions this does not know (colors, icons) are kept as they stand. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sheet.Types;
{$ENDREGION}

type
  TFilterKind = (fkNone, fkValues, fkRules, fkTop, fkDynamic, fkOther);

  { all moments with these parts; -1 those behind it do not matter }
  TFilterDate = record
    Year: Integer;
    { month, day, hour, minute, second }
    Parts: array[0..4] of Integer;
  end;

  TFilterRule = record
    { '=', '<>', '>', '>=', '<', '<=' }
    Sign: string;
    Text: string;
  end;

  { the condition of a column }
  TFilterColumn = record
    { from the first one of the filter }
    Col: Integer;
    HidesButton: Boolean;
    Kind: TFilterKind;
    { as the cells show them }
    Values: TArray<string>;
    HasBlanks: Boolean;
    Dates: TArray<TFilterDate>;
    Rules: TArray<TFilterRule>;
    NeedsAll: Boolean;
    { of the largest or the smallest }
    Count: Double;
    IsPercent: Boolean;
    IsBottom: Boolean;
    { 'aboveAverage', 'thisWeek', 'Q1' }
    Dynamic: string;
    { what stands in it in a file }
    Xml: string;
    class function OfValues(ACol: Integer; const AValues: TArray<string>; AHasBlanks: Boolean): TFilterColumn; static;
    class function OfRule(ACol: Integer; const ASign, AText: string): TFilterColumn; static;
    class function OfRules(ACol: Integer; const ARules: TArray<TFilterRule>; ANeedsAll: Boolean): TFilterColumn; static;
    class function OfTop(ACol: Integer; ACount: Double; AIsPercent: Boolean = False; AIsBottom: Boolean = False): TFilterColumn; static;
    class function OfDynamic(ACol: Integer; const AName: string): TFilterColumn; static;
  end;

  { a condition made ready for the cells of its column }
  TFilterJudge = class
  strict private
    FColumn: TFilterColumn;
    { of the values, in capitals; sorted }
    FValues: TArray<string>;
    { what the texts of the rules mean, as if typed }
    FWanted: TArray<TSheetValue>;
    { of the numbers: those let through; the borders do not belong to them when IsOpen }
    FFrom: Double;
    FUpTo: Double;
    FIsOpen: Boolean;
    FMonths: set of 1..12;
    FIsNever: Boolean;
    FIsAlways: Boolean;
    function FitsRule(AAt: Integer; const AValue: TSheetValue; const AShown: string): Boolean;
    procedure ReadDynamic(const AAll: TArray<Double>; ANow: TDateTime);
  public
    { AAll are the numbers of the column, NaN for an error }
    constructor Create(const AColumn: TFilterColumn; const AAll: TArray<Double>; ANow: TDateTime);
    { AShown is what the cell shows; AIsDate: as a date }
    function Fits(const AValue: TSheetValue; const AShown: string; AIsDate: Boolean): Boolean;
    { fkOther: this cannot tell }
    function IsKnown: Boolean;
  end;

{ of the parts of an autoFilter as they stand there; ARest is what is none of a column }
function ReadFilterColumns(const AXml: string; out ARest: string): TArray<TFilterColumn>;
{ of the column ACol, whose values are AAll, without AExcluded; none when nothing is left out. '' are the empty cells }
function FilterWithout(ACol: Integer; const AAll, AExcluded: TArray<string>): TFilterColumn;
function FilterColumnsXml(const AColumns: TArray<TFilterColumn>; const ARest: string = ''): string;
{ columns came or went at AAt, counted from the first one of the filter. HasLost: conditions went with them }
function ShiftFilterColumns(const AXml: string; AAt, ACount: Integer; out AHasLost: Boolean): string;
{ the sorting of a file: the column of the sheet that is sorted by, -1 none }
function SortColumnOf(const AXml: string; out AIsFalling: Boolean): Integer;
function SortXmlOf(const AData: TSheetArea; ACol: Integer; AIsFalling: Boolean): string;
{ * any letters, ? any one, ~ takes the next as it is; both in capitals }
function FitsPattern(const AText, APattern: string): Boolean;
function HasPatternSigns(const AText: string): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.StrUtils,
  System.DateUtils,
  System.Generics.Collections,
  Data.Excel.Xlsx.Xml,
  Data.Sheet.Formats,
  Data.Sheet.Calc;
{$ENDREGION}

const
  DateParts: array[0..4] of string = ('month', 'day', 'hour', 'minute', 'second');
  { of customFilter }
  Operators: array[0..5] of string = ('equal', 'notEqual', 'greaterThan', 'greaterThanOrEqual', 'lessThan', 'lessThanOrEqual');
  Signs: array[0..5] of string = ('=', '<>', '>', '>=', '<', '<=');

{ ---- patterns ---- }

function FitsPattern(const AText, APattern: string): Boolean;
begin
  var T := 1;
  var P := 1;
  var StarAt := 0;
  var Resume := 0;
  while T <= Length(AText) do
  begin
    var Wanted := if P <= Length(APattern) then APattern[P] else #0;
    if (Wanted = '*') and (P <= Length(APattern)) then
    begin
      StarAt := P;
      Resume := T;
      Inc(P);
      Continue;
    end;
    var Step := 1;
    var IsAny := Wanted = '?';
    if (Wanted = '~') and (P < Length(APattern)) then
    begin
      Wanted := APattern[P + 1];
      Step := 2;
    end;
    if (P <= Length(APattern)) and (IsAny or (Wanted = AText[T])) then
    begin
      Inc(P, Step);
      Inc(T);
    end
    else if StarAt > 0 then
    begin
      Inc(Resume);
      T := Resume;
      P := StarAt + 1;
    end
    else
      Exit(False);
  end;
  while (P <= Length(APattern)) and (APattern[P] = '*') do
    Inc(P);
  Result := P > Length(APattern);
end;

function HasPatternSigns(const AText: string): Boolean;
begin
  Result := (Pos('*', AText) > 0) or (Pos('?', AText) > 0) or (Pos('~', AText) > 0);
end;

{ ---- conditions ---- }

class function TFilterColumn.OfValues(ACol: Integer; const AValues: TArray<string>; AHasBlanks: Boolean): TFilterColumn;
begin
  Result := Default(TFilterColumn);
  Result.Col := ACol;
  Result.Kind := fkValues;
  Result.Values := AValues;
  Result.HasBlanks := AHasBlanks;
  Result.Xml := '<filters' + (if AHasBlanks then ' blank="1"' else '') + '>';
  for var Value in AValues do
    Result.Xml := Result.Xml + '<filter val="' + XmlEscape(Value, True) + '"/>';
  Result.Xml := Result.Xml + '</filters>';
end;

class function TFilterColumn.OfRule(ACol: Integer; const ASign, AText: string): TFilterColumn;
begin
  var Rule: TFilterRule;
  Rule.Sign := ASign;
  Rule.Text := AText;
  Result := OfRules(ACol, [Rule], False);
end;

class function TFilterColumn.OfRules(ACol: Integer; const ARules: TArray<TFilterRule>; ANeedsAll: Boolean): TFilterColumn;
begin
  Result := Default(TFilterColumn);
  Result.Col := ACol;
  Result.Kind := fkRules;
  Result.Rules := ARules;
  Result.NeedsAll := ANeedsAll;
  Result.Xml := '<customFilters' + (if ANeedsAll then ' and="1"' else '') + '>';
  for var Rule in ARules do
  begin
    var At := IndexStr(Rule.Sign, Signs);
    Result.Xml := Result.Xml + '<customFilter' + (if At > 0 then ' operator="' + Operators[At] + '"' else '') + ' val="' +
      XmlEscape(if Rule.Text = '' then ' ' else Rule.Text, True) + '"/>';
  end;
  Result.Xml := Result.Xml + '</customFilters>';
end;

class function TFilterColumn.OfTop(ACol: Integer; ACount: Double; AIsPercent, AIsBottom: Boolean): TFilterColumn;
begin
  Result := Default(TFilterColumn);
  Result.Col := ACol;
  Result.Kind := fkTop;
  Result.Count := ACount;
  Result.IsPercent := AIsPercent;
  Result.IsBottom := AIsBottom;
  Result.Xml := '<top10' + (if AIsBottom then ' top="0"' else '') + (if AIsPercent then ' percent="1"' else '') + ' val="' +
    PlainNumber(ACount) + '"/>';
end;

class function TFilterColumn.OfDynamic(ACol: Integer; const AName: string): TFilterColumn;
begin
  Result := Default(TFilterColumn);
  Result.Col := ACol;
  Result.Kind := fkDynamic;
  Result.Dynamic := AName;
  Result.Xml := '<dynamicFilter type="' + AName + '"/>';
end;

function FilterWithout(ACol: Integer; const AAll, AExcluded: TArray<string>): TFilterColumn;
begin
  Result := Default(TFilterColumn);
  Result.Col := ACol;
  if AExcluded = nil then
    Exit;
  if (Length(AExcluded) = 1) and (AExcluded[0] = '') then
    Exit(TFilterColumn.OfRule(ACol, '<>', ''));
  var Without := autofree TDictionary<string, Boolean>.Create;
  for var Text in AExcluded do
    Without.AddOrSetValue(Text, True);
  var Values := autofree TList<string>.Create;
  var HasBlanks := False;
  for var Text in AAll do
    if Without.ContainsKey(Text) then
      Continue
    else if Text = '' then
      HasBlanks := True
    else
      Values.Add(Text);
  Result := TFilterColumn.OfValues(ACol, Values.ToArray, HasBlanks);
end;

{ ---- as a file has them ---- }

function ReadFilterColumns(const AXml: string; out ARest: string): TArray<TFilterColumn>;

  function IsOn(AReader: TXmlReader; const AName: string; AUsual: Boolean): Boolean;
  begin
    var Value: string;
    Result := AUsual;
    if AReader.TryAttr(AName, Value) then
      Result := (Value = '1') or SameText(Value, 'true');
  end;

begin
  Result := nil;
  ARest := '';
  if AXml = '' then
    Exit;
  var Bytes := TEncoding.UTF8.GetBytes('<x>' + AXml + '</x>');
  var Xml := autofree TXmlReader.Create(Bytes);
  var Start := 0;
  var RestStart := 0;
  while Xml.Next <> xtEof do
  begin
    var At := High(Result);
    if Xml.Depth = 2 then
    begin
      if Xml.Token = xtStart then
      begin
        RestStart := Xml.TokenStart;
        Start := Xml.TokenEnd;
      end;
      if (Xml.Token = xtEnd) and Xml.NameIs('filterColumn') then
        Result[At].Xml := TEncoding.UTF8.GetString(Bytes, Start, Max(0, Xml.TokenStart - Start))
      else if Xml.Token = xtEnd then
        ARest := ARest + TEncoding.UTF8.GetString(Bytes, RestStart, Xml.TokenEnd - RestStart);
    end;
    if Xml.Token <> xtStart then
      Continue;
    if (Xml.Depth = 2) and Xml.NameIs('filterColumn') then
    begin
      var Column := Default(TFilterColumn);
      Column.Col := StrToIntDef(Xml.Attr('colId'), 0);
      Column.HidesButton := IsOn(Xml, 'hiddenButton', False) or not IsOn(Xml, 'showButton', True);
      Result := Result + [Column];
      Continue;
    end;
    if (At < 0) or (Xml.Depth < 3) then
      Continue;
    if Xml.NameIs('filters') then
    begin
      Result[At].Kind := fkValues;
      Result[At].HasBlanks := IsOn(Xml, 'blank', False);
    end
    else if Xml.NameIs('filter') and (Result[At].Kind = fkValues) then
      Result[At].Values := Result[At].Values + [Xml.Attr('val')]
    else if Xml.NameIs('dateGroupItem') then
    begin
      var Item: TFilterDate;
      Item.Year := StrToIntDef(Xml.Attr('year'), 0);
      for var I := 0 to High(Item.Parts) do
        Item.Parts[I] := -1;
      for var I := 0 to IndexStr(Xml.Attr('dateTimeGrouping'), DateParts) do
        Item.Parts[I] := StrToIntDef(Xml.Attr(DateParts[I]), -1);
      Result[At].Dates := Result[At].Dates + [Item];
    end
    else if Xml.NameIs('customFilters') then
    begin
      Result[At].Kind := fkRules;
      Result[At].NeedsAll := IsOn(Xml, 'and', False);
    end
    else if Xml.NameIs('customFilter') and (Result[At].Kind = fkRules) then
    begin
      var Rule: TFilterRule;
      Rule.Sign := Signs[Max(0, IndexStr(Xml.Attr('operator'), Operators))];
      Rule.Text := Xml.Attr('val');
      Result[At].Rules := Result[At].Rules + [Rule];
    end
    else if Xml.NameIs('top10') then
    begin
      Result[At].Kind := fkTop;
      Result[At].IsBottom := not IsOn(Xml, 'top', True);
      Result[At].IsPercent := IsOn(Xml, 'percent', False);
      if not TryPlainNumber(Xml.Attr('val'), Result[At].Count) then
        Result[At].Count := 10;
    end
    else if Xml.NameIs('dynamicFilter') then
    begin
      Result[At].Kind := fkDynamic;
      Result[At].Dynamic := Xml.Attr('type');
    end
    else if Result[At].Kind = fkNone then
      Result[At].Kind := fkOther;
  end;
end;

function FilterColumnsXml(const AColumns: TArray<TFilterColumn>; const ARest: string): string;
begin
  { a file has them in their order }
  var Sorted := Copy(AColumns);
  for var I := 1 to High(Sorted) do
    for var J := I downto 1 do
      if Sorted[J].Col < Sorted[J - 1].Col then
      begin
        var Column := Sorted[J];
        Sorted[J] := Sorted[J - 1];
        Sorted[J - 1] := Column;
      end;
  Result := '';
  for var Column in Sorted do
    if (Column.Xml <> '') or Column.HidesButton then
      Result := Result + '<filterColumn colId="' + IntToStr(Column.Col) + '"' + (if Column.HidesButton then ' hiddenButton="1"' else '') +
        (if Column.Xml = '' then '/>' else '>' + Column.Xml + '</filterColumn>');
  Result := Result + ARest;
end;

function ShiftFilterColumns(const AXml: string; AAt, ACount: Integer; out AHasLost: Boolean): string;
begin
  AHasLost := False;
  var Rest: string;
  var Kept: TArray<TFilterColumn> := nil;
  for var Column in ReadFilterColumns(AXml, Rest) do
  begin
    var Moved := Column;
    if (ACount < 0) and (Column.Col >= AAt) and (Column.Col < AAt - ACount) then
    begin
      AHasLost := AHasLost or (Column.Kind <> fkNone);
      Continue;
    end;
    if Column.Col >= AAt then
      Inc(Moved.Col, ACount);
    Kept := Kept + [Moved];
  end;
  Result := FilterColumnsXml(Kept, Rest);
end;

function SortColumnOf(const AXml: string; out AIsFalling: Boolean): Integer;
begin
  Result := -1;
  AIsFalling := False;
  if AXml = '' then
    Exit;
  var Xml := autofree TXmlReader.Create(TEncoding.UTF8.GetBytes(AXml));
  while Xml.Next <> xtEof do
    if (Xml.Token = xtStart) and Xml.NameIs('sortCondition') then
    begin
      var Area: TSheetArea;
      if TryArea(Xml.Attr('ref'), Area) then
        Result := Area.Left;
      AIsFalling := MatchStr(Xml.Attr('descending'), ['1', 'true']);
      Exit;
    end;
end;

function SortXmlOf(const AData: TSheetArea; ACol: Integer; AIsFalling: Boolean): string;
begin
  Result := '<sortState ref="' + AData.Address + '"><sortCondition' + (if AIsFalling then ' descending="1"' else '') + ' ref="' +
    TSheetArea.Make(AData.Top, ACol, AData.Bottom, ACol).Address + '"/></sortState>';
end;

{ ---- judging ---- }

constructor TFilterJudge.Create(const AColumn: TFilterColumn; const AAll: TArray<Double>; ANow: TDateTime);
begin
  inherited Create;
  FColumn := AColumn;
  FFrom := NegInfinity;
  FUpTo := Infinity;
  for var Value in AColumn.Values do
    FValues := FValues + [AnsiUpperCase(Trim(Value))];
  TArray.Sort<string>(FValues);
  for var Rule in AColumn.Rules do
  begin
    var Format: string;
    var Wanted := ReadTyped(Trim(Rule.Text), Format);
    if not (Wanted.Kind in [svNumber, svBoolean]) then
      Wanted := TSheetValue.OfText(Trim(Rule.Text));
    FWanted := FWanted + [Wanted];
  end;
  { with an error among them there is no top, and Excel hides nothing then }
  for var Number in AAll do
    FIsAlways := FIsAlways or (AColumn.Kind = fkTop) and IsNan(Number);
  if (AColumn.Kind = fkTop) and (AAll <> nil) and not FIsAlways then
  begin
    { as many as there are, and those that are the same as the last one }
    var Sorted := Copy(AAll);
    TArray.Sort<Double>(Sorted);
    var Count := if AColumn.IsPercent then Floor(Length(Sorted) * AColumn.Count / 100) else Floor(AColumn.Count);
    Count := EnsureRange(Count, 1, Length(Sorted));
    if AColumn.IsBottom then
      FUpTo := Sorted[Count - 1]
    else
      FFrom := Sorted[Length(Sorted) - Count];
  end;
  if AColumn.Kind = fkDynamic then
    ReadDynamic(AAll, ANow);
end;

procedure TFilterJudge.ReadDynamic(const AAll: TArray<Double>; ANow: TDateTime);

  procedure Span(AFrom, AUpTo: TDateTime);
  begin
    FFrom := SerialOf(AFrom);
    FUpTo := SerialOf(AUpTo);
  end;

begin
  var Name := FColumn.Dynamic;
  if EndsText('Average', Name) then
  begin
    { nothing is above an average that is an error }
    FIsNever := AAll = nil;
    for var Number in AAll do
      FIsNever := FIsNever or IsNan(Number);
    if FIsNever then
      Exit;
    var Sum: Double := 0;
    for var Number in AAll do
      Sum := Sum + Number;
    if SameText(Name, 'aboveAverage') then
      FFrom := Sum / Length(AAll)
    else
      FUpTo := Sum / Length(AAll);
    FIsOpen := True;
    Exit;
  end;
  var Today := DateOf(ANow);
  { a week begins on Sunday }
  var Week := Today - (DayOfWeek(Today) - 1);
  var Month := StartOfTheMonth(Today);
  var Quarter := IncMonth(StartOfTheYear(Today), (MonthOf(Today) - 1) div 3 * 3);
  var Year := YearOf(Today);
  case LowerCase(Name) of
    'today': Span(Today, Today + 1);
    'yesterday': Span(Today - 1, Today);
    'tomorrow': Span(Today + 1, Today + 2);
    'thisweek': Span(Week, Week + 7);
    'lastweek': Span(Week - 7, Week);
    'nextweek': Span(Week + 7, Week + 14);
    'thismonth': Span(Month, IncMonth(Month, 1));
    'lastmonth': Span(IncMonth(Month, -1), Month);
    'nextmonth': Span(IncMonth(Month, 1), IncMonth(Month, 2));
    'thisquarter': Span(Quarter, IncMonth(Quarter, 3));
    'lastquarter': Span(IncMonth(Quarter, -3), Quarter);
    'nextquarter': Span(IncMonth(Quarter, 3), IncMonth(Quarter, 6));
    'thisyear': Span(EncodeDate(Year, 1, 1), EncodeDate(Year + 1, 1, 1));
    'lastyear': Span(EncodeDate(Year - 1, 1, 1), EncodeDate(Year, 1, 1));
    'nextyear': Span(EncodeDate(Year + 1, 1, 1), EncodeDate(Year + 2, 1, 1));
    'yeartodate': Span(EncodeDate(Year, 1, 1), Today + 1);
  else
    var Number := StrToIntDef(Copy(Name, 2, 2), 0);
    if SameText(Copy(Name, 1, 1), 'Q') and InRange(Number, 1, 4) then
      FMonths := [Number * 3 - 2, Number * 3 - 1, Number * 3]
    else if SameText(Copy(Name, 1, 1), 'M') and InRange(Number, 1, 12) then
      FMonths := [Number]
    else
      FColumn.Kind := fkOther;
  end;
end;

function TFilterJudge.IsKnown: Boolean;
begin
  Result := FColumn.Kind <> fkOther;
end;

function TFilterJudge.FitsRule(AAt: Integer; const AValue: TSheetValue; const AShown: string): Boolean;
begin
  var Sign := FColumn.Rules[AAt].Sign;
  var Wanted := FWanted[AAt];
  if (Wanted.Kind = svText) and HasPatternSigns(Wanted.Text) and (Wanted.Text <> '~') then
  begin
    { only texts are like a pattern; what is less or more than one is odd, but so it is in Excel }
    var IsLike := (AValue.Kind = svText) and FitsPattern(AnsiUpperCase(Trim(AShown)), AnsiUpperCase(Wanted.Text));
    case Sign of
      '=', '<=': Result := IsLike;
      '<>': Result := not IsLike;
      '>': Result := (AValue.Kind = svText) and not IsLike;
      '>=': Result := AValue.Kind = svText;
    else
      Result := False;
    end;
    Exit;
  end;
  { the same is what looks the same }
  var IsShown := AnsiSameText(Trim(AShown), Trim(FColumn.Rules[AAt].Text));
  if Sign = '=' then
    Exit(IsShown);
  if Sign = '<>' then
  begin
    if Wanted.Kind = svText then
      Exit(not IsShown);
    Exit((AValue.Kind <> Wanted.Kind) or (CompareNumbers(AValue.Number, Wanted.Number) <> 0));
  end;
  { numbers with numbers and texts with texts }
  if AValue.Kind <> Wanted.Kind then
    Exit(False);
  var Order := if Wanted.Kind = svText then AnsiCompareText(AValue.Text, Wanted.Text) else CompareNumbers(AValue.Number, Wanted.Number);
  case Sign of
    '>': Result := Order > 0;
    '>=': Result := Order >= 0;
    '<': Result := Order < 0;
  else
    Result := Order <= 0;
  end;
end;

function TFilterJudge.Fits(const AValue: TSheetValue; const AShown: string; AIsDate: Boolean): Boolean;
begin
  Result := True;
  case FColumn.Kind of
    fkValues:
      begin
        var Shown := AnsiUpperCase(Trim(AShown));
        if Shown = '' then
          Exit(FColumn.HasBlanks);
        var At: Integer;
        Result := TArray.BinarySearch<string>(FValues, Shown, At);
        if Result or (FColumn.Dates = nil) or not AValue.IsNumber or not AIsDate or (AValue.Number < 0) or (AValue.Number >= 2958466) then
          Exit;
        var Seconds := Round(Frac(AValue.Number) * 86400);
        var Year, Month, Day: Word;
        DatePartsOf(Trunc(AValue.Number) + Seconds div 86400, Year, Month, Day);
        Seconds := Seconds mod 86400;
        var Parts: array[0..4] of Integer;
        Parts[0] := Month;
        Parts[1] := Day;
        Parts[2] := Seconds div 3600;
        Parts[3] := Seconds div 60 mod 60;
        Parts[4] := Seconds mod 60;
        for var Item in FColumn.Dates do
        begin
          Result := Item.Year = Year;
          for var I := 0 to 4 do
            Result := Result and ((Item.Parts[I] < 0) or (Item.Parts[I] = Parts[I]));
          if Result then
            Exit;
        end;
      end;
    fkRules:
      begin
        Result := FColumn.NeedsAll or (FColumn.Rules = nil);
        for var I := 0 to High(FColumn.Rules) do
          if FitsRule(I, AValue, AShown) <> FColumn.NeedsAll then
            Exit(not FColumn.NeedsAll);
      end;
    fkTop, fkDynamic:
      begin
        if FIsAlways then
          Exit;
        if not AValue.IsNumber or FIsNever then
          Exit(False);
        { a number that is not shown as a date is none }
        if (FColumn.Kind = fkDynamic) and not FIsOpen and not AIsDate then
          Exit(False);
        if FMonths <> [] then
        begin
          var Year, Month, Day: Word;
          if (AValue.Number < 0) or (AValue.Number >= 2958466) then
            Exit(False);
          DatePartsOf(Trunc(AValue.Number), Year, Month, Day);
          Exit(Month in FMonths);
        end;
        if FIsOpen then
          Result := (AValue.Number > FFrom) and (AValue.Number < FUpTo)
        else if FColumn.Kind = fkTop then
          Result := (AValue.Number >= FFrom) and (AValue.Number <= FUpTo)
        else
          Result := (AValue.Number >= FFrom) and (AValue.Number < FUpTo);
      end;
  end;
end;

end.
