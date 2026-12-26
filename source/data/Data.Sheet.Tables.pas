unit Data.Sheet.Tables;

{ A table of a sheet: a part with a name whose columns have names, so that a formula can say 표1[금액]. Its cells are cells
  like others; here is only what it is. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sheet.Types,
  Data.Sheet.Formulas;
{$ENDREGION}

type
  TSheetTableColumn = record
    { what stands in its header cell }
    Name: string;
    { of all its cells, as the first of them has it; '' none }
    Formula: string;
    IsArray: Boolean;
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
    Columns: TArray<TSheetTableColumn>;
    { it has the buttons of a filter }
    HasFilter: Boolean;
    { of a file, as they stand there: what is filtered, how it was sorted, the style, the rest }
    FilterXml: string;
    SortXml: string;
    StyleXml: string;
    Attributes: string;
    function Copied: TSheetTable;
    function DataArea: TSheetArea;
    { -1 none }
    function ColumnAt(const AName: string): Integer;
    { the cells a reference means in a formula of the row ARow; '' or the error }
    function Find(const AReference: TTableReference; ARow: Integer; out AArea: TSheetArea): string;
    { rows or columns came or went. False when nothing is left of it; ALost are the columns that are gone }
    function Shift(AIsRows: Boolean; AAt, ACount: Integer; out ALost: TArray<string>): Boolean;
    { the same place and names }
    function IsLike(const AOther: TSheetTable): Boolean;
  end;

const
  UsualTableStyle = '<tableStyleInfo name="TableStyleMedium2" showFirstColumn="0" showLastColumn="0" showRowStripes="1" ' +
    'showColumnStripes="0"/>';

implementation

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

function TSheetTable.Shift(AIsRows: Boolean; AAt, ACount: Integer; out ALost: TArray<string>): Boolean;
begin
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
    { a filter counts the columns }
    if Length(Kept) <> Length(Columns) then
      FilterXml := '';
    Columns := Kept;
  end;
  if (Area.Top <> Before.Top) or (Area.Left <> Before.Left) or (Area.Bottom <> Before.Bottom) or (Area.Right <> Before.Right) then
    SortXml := '';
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
