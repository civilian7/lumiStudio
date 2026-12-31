unit Data.Sheet.Tables;

{ A table of a sheet: a part with a name whose columns have names, so that a formula can say '표1[금액]'. Its cells are cells
  like others; here is only what it is. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sheet.Types,
  Data.Sheet.TableStyles,
  Data.Sheet.Filters,
  Data.Sheet.Formulas;
{$ENDREGION}

type
  TSheetTableColumn = record
    { what stands in its header cell }
    Name: string;
    { of all its cells, as the first of them has it; '' none }
    Formula: string;
    IsArray: Boolean;
    { what stood below it as the totals were hidden, as it is typed }
    Total: string;
    { what a file says of its looks, as it stands there }
    Attributes: string;
  end;

  TSheetTable = record
    Name: string;
    { the other name a file has for it; '' the same }
    FileName: string;
    { with headers and totals }
    Area: TSheetArea;
    HasHeader: Boolean;
    HasTotals: Boolean;
    { the totals were there and are hidden; the columns know them }
    KnowsTotals: Boolean;
    Columns: TArray<TSheetTableColumn>;
    { it has the buttons of a filter }
    HasFilter: Boolean;
    { of a file, as they stand there: what is filtered, how it was sorted, the style, the rest }
    FilterXml: string;
    SortXml: string;
    StyleXml: string;
    Attributes: string;
    { what it is about, for those who cannot see it }
    ExtensionXml: string;
    function Copied: TSheetTable;
    function DataArea: TSheetArea;
    { -1 none }
    function ColumnAt(const AName: string): Integer;
    { the cells a reference means in a formula of the row ARow; '' or the error }
    function Find(const AReference: TTableReference; ARow: Integer; out AArea: TSheetArea): string;
    { rows or columns came or went. False when nothing is left of it; ALost are the columns that are gone. AHasLostFilter: a
      condition went with them }
    function Shift(AIsRows: Boolean; AAt, ACount: Integer; out ALost: TArray<string>; out AHasLostFilter: Boolean): Boolean;
    { the same place and names }
    function IsLike(const AOther: TSheetTable): Boolean;
    { of what a file says about its looks }
    function StyleName: string;
    function StyleOptions: TTableOptions;
    procedure SetLooks(const AName: string; AOptions: TTableOptions);
  end;

const
  UsualTableStyle = '<tableStyleInfo name="TableStyleMedium2" showFirstColumn="0" showLastColumn="0" showRowStripes="1" ' +
    'showColumnStripes="0"/>';

{ AArea is the one before }
function ShiftFilter(const AXml: string; const AArea: TSheetArea; AAt, ACount: Integer; out AHasLost: Boolean): string;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.StrUtils;
{$ENDREGION}

{ a filter counts the columns }
function ShiftFilter(const AXml: string; const AArea: TSheetArea; AAt, ACount: Integer; out AHasLost: Boolean): string;
begin
  AHasLost := False;
  Result := AXml;
  var First := Max(AAt, AArea.Left);
  var Count := if ACount > 0 then ACount else Min(0, First - Min(AArea.Right + 1, AAt - ACount));
  if (AXml <> '') and (Count <> 0) and ((ACount < 0) or ((AAt > AArea.Left) and (AAt <= AArea.Right))) then
    Result := ShiftFilterColumns(AXml, First - AArea.Left, Count, AHasLost);
end;

function TSheetTable.Copied: TSheetTable;
begin
  Result := Self;
  Result.Columns := Copy(Columns);
end;

function TSheetTable.DataArea: TSheetArea;
begin
  Result := Area;
  if HasHeader then
    Inc(Result.Top);
  if HasTotals then
    Dec(Result.Bottom);
end;

function TSheetTable.ColumnAt(const AName: string): Integer;
begin
  { formulas write the names as they are }
  for var I := 0 to High(Columns) do
    if Columns[I].Name = AName then
      Exit(I);
  for var I := 0 to High(Columns) do
    if AnsiSameText(Columns[I].Name, AName) then
      Exit(I);
  Result := -1;
end;

function TSheetTable.Find(const AReference: TTableReference; ARow: Integer; out AArea: TSheetArea): string;
begin
  Result := '';
  AArea := Area;
  var Data := DataArea;
  var Parts := AReference.Parts;
  if AReference.IsLost then
    Exit(ErrorRef);
  if AReference.First <> '' then
  begin
    var First := ColumnAt(AReference.First);
    var Last := if AReference.Last = '' then First else ColumnAt(AReference.Last);
    if (First < 0) or (Last < 0) then
      Exit(ErrorRef);
    AArea.Left := Area.Left + (if First < Last then First else Last);
    AArea.Right := Area.Left + (if First < Last then Last else First);
  end;
  if tpThisRow in Parts then
  begin
    if (ARow < Data.Top) or (ARow > Data.Bottom) then
      Exit(ErrorValue);
    AArea.Top := ARow;
    AArea.Bottom := ARow;
    Exit;
  end;
  if tpAll in Parts then
    Exit;
  if (Parts = [tpHeaders]) and not HasHeader or ((Parts = [tpTotals]) and not HasTotals) then
    Exit(ErrorRef);
  if Parts = [] then
    Parts := [tpData];
  AArea.Top := if (tpHeaders in Parts) and HasHeader then Area.Top else (if (Parts * [tpHeaders, tpData]) <> [] then Data.Top else Area.Bottom);
  AArea.Bottom := if (tpTotals in Parts) and HasTotals then Area.Bottom else (if (Parts * [tpTotals, tpData]) <> [] then Data.Bottom
    else Area.Top);
end;

function TSheetTable.Shift(AIsRows: Boolean; AAt, ACount: Integer; out ALost: TArray<string>; out AHasLostFilter: Boolean): Boolean;
begin
  AHasLostFilter := False;
  ALost := nil;
  var Before := Area;
  if AIsRows then
  begin
    if ACount < 0 then
    begin
      var Past := AAt - ACount;
      HasHeader := HasHeader and not ((AAt <= Area.Top) and (Past > Area.Top));
      HasTotals := HasTotals and not ((AAt <= Area.Bottom) and (Past > Area.Bottom));
    end;
    Result := AdjustSpan(Area.Top, Area.Bottom, AAt, ACount, SheetRowLimit);
  end
  else
  begin
    Result := AdjustSpan(Area.Left, Area.Right, AAt, ACount, SheetColLimit);
    var Kept: TArray<TSheetTableColumn> := nil;
    for var I := 0 to High(Columns) do
    begin
      if (ACount > 0) and (Before.Left < AAt) and (Before.Left + I = AAt) then
        SetLength(Kept, Length(Kept) + ACount);
      if (ACount < 0) and (Before.Left + I >= AAt) and (Before.Left + I < AAt - ACount) then
        ALost := ALost + [Columns[I].Name]
      else
        Kept := Kept + [Columns[I]];
    end;
    FilterXml := ShiftFilter(FilterXml, Before, AAt, ACount, AHasLostFilter);
    Columns := Kept;
  end;
  if (Area.Top <> Before.Top) or (Area.Left <> Before.Left) or (Area.Bottom <> Before.Bottom) or (Area.Right <> Before.Right) then
    SortXml := '';
end;

{ the value of an attribute of StyleXml, as it stands there }
function LookAttribute(const AXml, AName: string): string;
begin
  Result := '';
  var At := Pos(' ' + AName + '="', AXml);
  if At = 0 then
    Exit;
  Inc(At, Length(AName) + 3);
  Result := Copy(AXml, At, Pos('"', AXml, At) - At);
end;

function TSheetTable.StyleName: string;
begin
  Result := LookAttribute(StyleXml, 'name').Replace('&lt;', '<').Replace('&gt;', '>').Replace('&quot;', '"').Replace('&amp;', '&');
end;

function TSheetTable.StyleOptions: TTableOptions;
const
  Names: array[toFirstColumn..toColumnStripes] of string = ('showFirstColumn', 'showLastColumn', 'showRowStripes',
    'showColumnStripes');
begin
  Result := [];
  if HasHeader then
    Include(Result, toHeader);
  if HasTotals then
    Include(Result, toTotals);
  for var Option := toFirstColumn to toColumnStripes do
    if MatchStr(LookAttribute(StyleXml, Names[Option]), ['1', 'true']) then
      Include(Result, Option);
end;

procedure TSheetTable.SetLooks(const AName: string; AOptions: TTableOptions);
begin
  StyleXml := '<tableStyleInfo' + (if AName = '' then '' else ' name="' + AName.Replace('&', '&amp;').Replace('<', '&lt;').Replace('"',
    '&quot;') + '"') + ' showFirstColumn="' + IntToStr(Ord(toFirstColumn in AOptions)) + '" showLastColumn="' +
    IntToStr(Ord(toLastColumn in AOptions)) + '" showRowStripes="' + IntToStr(Ord(toRowStripes in AOptions)) +
    '" showColumnStripes="' + IntToStr(Ord(toColumnStripes in AOptions)) + '"/>';
end;

function TSheetTable.IsLike(const AOther: TSheetTable): Boolean;
begin
  Result := (Name = AOther.Name) and (Area.Address = AOther.Area.Address) and (HasHeader = AOther.HasHeader) and
    (HasTotals = AOther.HasTotals) and (Length(Columns) = Length(AOther.Columns));
  if Result then
    for var I := 0 to High(Columns) do
      Result := Result and (Columns[I].Name = AOther.Columns[I].Name);
end;

end.
