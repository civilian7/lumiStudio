unit Reporting.Data;

{ The rows a report prints: tables read whole into memory, from a dataset or from JSON. Read whole, because a header may
  print the total of rows that come after it, and because a report walks its rows more than once (the total of pages).
  An array inside a JSON row is a table of its own, "orders.items", whose rows know their row above. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Json,
  Data.DB;
{$ENDREGION}

type
  EReportData = class(Exception);

  TReportTable = class
  public const
    SeveralParents = -2;
  private
    FCaption: string;
    FColumns: TStringList;
    FRows: TList<TArray<Variant>>;
    FParent: TReportTable;
    FParentRows: TList<Integer>;
    FChildRows: TObjectDictionary<Integer, TList<Integer>>;
    FIsRelated: Boolean;
    function GetRowCount: Integer;
    function GetValue(ARow, AColumn: Integer): Variant;
  public
    constructor Create(const ACaption: string; AParent: TReportTable = nil);
    destructor Destroy; override;
    function AddColumn(const AColumn: string): Integer;
    { -1: no such column }
    function ColumnOf(const AColumn: string): Integer;
    function AddRow(AParentRow: Integer = -1): Integer;
    procedure SetValue(ARow, AColumn: Integer; const AValue: Variant);
    { every row of the dataset, from the first; its place is kept }
    { AMaxRows 0: all }
    procedure ReadDataSet(ADataSet: TDataSet; AMaxRows: Integer = 0);
    { the rows under a row of Parent }
    function RowsUnder(AParentRow: Integer): TArray<Integer>;
    { the row of Parent this one is under; -1: none, SeveralParents: more than one says the same }
    function ParentRowOf(ARow: Integer): Integer;
    { Each row goes under the row of AMaster that its columns point to: ALink "OrderNo=No", this table's column = the
      master's, more with commas. A row without a value there is under none. False: AProblem has the column that is
      not there. Afterwards the table is as one that came inside its master's rows (JSON) }
    function Relate(AMaster: TReportTable; const ALink: string; out AProblem: string): Boolean;
    { on its own again }
    procedure Unrelate;
    { its Parent was given by Relate }
    property IsRelated: Boolean read FIsRelated;
    { "orders", "orders.items" }
    property Caption: string read FCaption;
    property Columns: TStringList read FColumns;
    property RowCount: Integer read GetRowCount;
    property Values[ARow, AColumn: Integer]: Variant read GetValue; default;
    property Parent: TReportTable read FParent;
  end;

  TReportData = class
  private
    FTables: TObjectList<TReportTable>;
    FValues: TDictionary<string, Variant>;
    FNotes: TStringList;
    procedure ReadRow(ATable: TReportTable; ARow: Integer; const APrefix: string; AObject: TJsonObject);
    procedure ReadArray(const ACaption: string; AArray: TJsonArray; AParent: TReportTable; AParentRow: Integer);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    { an existing table of the name is replaced }
    function AddTable(const ACaption: string): TReportTable;
    procedure AddDataSet(const ACaption: string; ADataSet: TDataSet; AMaxRows: Integer = 0);
    { an array of objects as a table; the arrays inside its rows are the tables under it }
    procedure AddJsonArray(const ACaption: string; AArray: TJsonArray);
    { an object: its arrays are tables, its other values are names; an array: the table "data" }
    procedure AddJson(const AText: string); overload;
    procedure AddJson(AObject: TJsonObject); overload;
    { every table with its columns, its rows and what they are under, each value as it is: a text that looks like a
      date stays a text }
    // AWithDecimals: a decimal as its digits, {"Decimal": "0.10"}; without, for a reader from before them, as the
    // number a Double makes of it
    function TablesToJson(AWithDecimals: Boolean = True): TJsonArray;
    { what TablesToJson gave; a table of the same name is replaced }
    procedure AddTablesFromJson(ATables: TJsonArray);
    { with the tables inside it; those related to it stand on their own from then on }
    procedure RemoveTable(const ACaption: string);
    { by the whole name or by its last part ("items" for "orders.items"); nil }
    function FindTable(const ACaption: string): TReportTable;
    property Tables: TObjectList<TReportTable> read FTables;
    { the single values: company.name }
    property Values: TDictionary<string, Variant> read FValues;
    { what the script's log() wrote while the rows were read; the engine takes the lines to its own log }
    property Notes: TStringList read FNotes;
  end;

{ the bytes of a picture's value: a blob, or JSON's base64 (with a data: prefix or without) }
function ReportValueToBytes(const AValue: Variant): TBytes;
{ and the other way: base64 on one line }
function ReportBytesToText(const ABytes: TBytes): string;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Variants,
  System.NetEncoding,
  Data.FmtBcd,
  Reporting.Numbers,
  Reporting.Expressions;
{$ENDREGION}

resourcestring
  SReportJsonRoot = '리포트 데이터는 JSON 객체나 배열이어야 합니다';

{$REGION 'values'}
function ReportBytesToText(const ABytes: TBytes): string;
begin
  Result := TNetEncoding.Base64.EncodeBytesToString(ABytes).Replace(#13, '').Replace(#10, '');
end;

function BytesToValue(const ABytes: TBytes): Variant;
begin
  if Length(ABytes) = 0 then
    Exit(Null);

  Result := VarArrayCreate([0, High(ABytes)], varByte);
  var Data: PByte := VarArrayLock(Result);
  try
    Move(ABytes[0], Data^, Length(ABytes));
  finally
    VarArrayUnlock(Result);
  end;
end;

function ReportValueToBytes(const AValue: Variant): TBytes;
begin
  Result := nil;
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
    Exit;

  if VarIsArray(AValue) then
  begin
    SetLength(Result, VarArrayHighBound(AValue, 1) - VarArrayLowBound(AValue, 1) + 1);
    if Length(Result) = 0 then
      Exit;
    var Data: PByte := VarArrayLock(AValue);
    try
      Move(Data^, Result[0], Length(Result));
    finally
      VarArrayUnlock(AValue);
    end;
    Exit;
  end;

  var Text := VarToStr(AValue);
  if Text.StartsWith('data:') then
    Text := Copy(Text, Pos(',', Text) + 1);
  if Text <> '' then
    Result := TNetEncoding.Base64.DecodeStringToBytes(Text);
end;

{ JSON has no dates: a text that is one (2026-12-24, 2026-12-24T09:30:00Z) becomes one }
function JsonTextValue(const AText: string): Variant;
begin
  if (Length(AText) >= 10) and (Length(AText) <= 32) and (AText[5] = '-') and (AText[8] = '-') and
    CharInSet(AText[1], ['0'..'9']) and ((Length(AText) = 10) or CharInSet(AText[11], ['T', ' '])) then
  begin
    var YearPart, MonthPart, DayPart: Integer;
    var Day: TDateTime;
    if TryStrToInt(Copy(AText, 1, 4), YearPart) and TryStrToInt(Copy(AText, 6, 2), MonthPart) and
      TryStrToInt(Copy(AText, 9, 2), DayPart) and TryEncodeDate(YearPart, MonthPart, DayPart, Day) then
    begin
      { the time as written: a report prints the text's own clock, whatever its zone }
      var Time: TDateTime := 0;
      if (Length(AText) >= 16) and not TryStrToTime(Copy(AText, 12, if Length(AText) >= 19 then 8 else 5), Time,
        TFormatSettings.Invariant) then
        Exit(AText);
      Exit(VarFromDateTime(Day + Time));
    end;
  end;
  Result := AText;
end;

function JsonValue(AItem: PJsonDataValue): Variant;
begin
  case AItem.Typ of
    jdtString: Result := JsonTextValue(AItem.Value);
    jdtInt: Result := Int64(AItem.IntValue);
    jdtLong: Result := AItem.LongValue;
    jdtULong: Result := AItem.ULongValue;
    jdtFloat: Result := AItem.VariantValue;   { an amount a Double does not hold comes as a Currency }
    jdtDateTime, jdtUtcDateTime: Result := VarFromDateTime(AItem.DateTimeValue);
    jdtBool: Result := AItem.BoolValue;
  else
    Result := Null;
  end;
end;
{$ENDREGION}

{$REGION 'TReportTable'}
constructor TReportTable.Create(const ACaption: string; AParent: TReportTable);
begin
  inherited Create;
  FCaption := ACaption;
  FParent := AParent;
  FColumns := TStringList.Create;
  FColumns.CaseSensitive := False;
  FRows := TList<TArray<Variant>>.Create;
  FParentRows := TList<Integer>.Create;
  FChildRows := TObjectDictionary<Integer, TList<Integer>>.Create([doOwnsValues]);
end;

destructor TReportTable.Destroy;
begin
  FChildRows.Free;
  FParentRows.Free;
  FRows.Free;
  FColumns.Free;
  inherited;
end;

function TReportTable.GetRowCount: Integer;
begin
  Result := FRows.Count;
end;

function TReportTable.GetValue(ARow, AColumn: Integer): Variant;
begin
  { a column that came with a later row (JSON) is null in those before }
  var Row := FRows[ARow];
  Result := if AColumn < Length(Row) then Row[AColumn] else Null;
end;

procedure TReportTable.SetValue(ARow, AColumn: Integer; const AValue: Variant);
begin
  var Row := FRows[ARow];
  if AColumn >= Length(Row) then
  begin
    var Before := Length(Row);
    SetLength(Row, AColumn + 1);
    for var I := Before to AColumn do
      Row[I] := Null;
  end;
  Row[AColumn] := AValue;
  FRows[ARow] := Row;
end;

function TReportTable.AddColumn(const AColumn: string): Integer;
begin
  Result := FColumns.IndexOf(AColumn);
  if Result < 0 then
    Result := FColumns.Add(AColumn);
end;

function TReportTable.ColumnOf(const AColumn: string): Integer;
begin
  Result := FColumns.IndexOf(AColumn);
end;

function TReportTable.AddRow(AParentRow: Integer): Integer;
begin
  var Row: TArray<Variant>;
  SetLength(Row, FColumns.Count);
  for var I := 0 to High(Row) do
    Row[I] := Null;
  Result := FRows.Add(Row);
  FParentRows.Add(AParentRow);

  if AParentRow >= 0 then
  begin
    var Siblings: TList<Integer>;
    if not FChildRows.TryGetValue(AParentRow, Siblings) then
    begin
      Siblings := TList<Integer>.Create;
      FChildRows.Add(AParentRow, Siblings);
    end;
    Siblings.Add(Result);
  end;
end;

function TReportTable.RowsUnder(AParentRow: Integer): TArray<Integer>;
begin
  var Siblings: TList<Integer>;
  Result := if FChildRows.TryGetValue(AParentRow, Siblings) then Siblings.ToArray else nil;
end;

function TReportTable.ParentRowOf(ARow: Integer): Integer;
begin
  Result := if (ARow >= 0) and (ARow < FParentRows.Count) then FParentRows[ARow] else -1;
end;

procedure TReportTable.Unrelate;
begin
  if not FIsRelated then
    Exit;
  FIsRelated := False;
  FParent := nil;
  FChildRows.Clear;
  for var I := 0 to FParentRows.Count - 1 do
    FParentRows[I] := -1;
end;

function TReportTable.Relate(AMaster: TReportTable; const ALink: string; out AProblem: string): Boolean;

  { a row's values in the columns as one text; '': one of them is null }
  function KeyOf(ATable: TReportTable; ARow: Integer; const AColumns: TArray<Integer>): string;
  begin
    Result := '';
    for var Column in AColumns do
    begin
      var Value := ATable[ARow, Column];
      if ReportValueIsNull(Value) then
        Exit('');
      Result := Result + FormatReportValue(Value, '') + #1;
    end;
  end;

begin
  Unrelate;
  AProblem := '';
  var OwnColumns, MasterColumns: TArray<Integer>;
  for var Pair in ALink.Split([',']) do
  begin
    var Sides := Pair.Split(['=']);
    if Length(Sides) <> 2 then
    begin
      AProblem := Trim(Pair);
      Exit(False);
    end;
    OwnColumns := OwnColumns + [ColumnOf(Trim(Sides[0]))];
    MasterColumns := MasterColumns + [AMaster.ColumnOf(Trim(Sides[1]))];
    { a table without rows may have come without its columns }
    if (OwnColumns[High(OwnColumns)] < 0) and (RowCount > 0) then
      AProblem := FCaption + '.' + Trim(Sides[0])
    else if (MasterColumns[High(MasterColumns)] < 0) and (AMaster.RowCount > 0) then
      AProblem := AMaster.Caption + '.' + Trim(Sides[1]);
    if AProblem <> '' then
      Exit(False);
  end;

  Result := True;
  FIsRelated := True;
  FParent := AMaster;
  if (RowCount = 0) or (AMaster.RowCount = 0) then
    Exit;

  { a detail row can be under several master rows that say the same }
  var Own := TObjectDictionary<string, TList<Integer>>.Create([doOwnsValues]);
  try
    for var I := 0 to RowCount - 1 do
    begin
      var Key := KeyOf(Self, I, OwnColumns);
      if Key = '' then
        Continue;
      var Rows: TList<Integer>;
      if not Own.TryGetValue(Key, Rows) then
      begin
        Rows := TList<Integer>.Create;
        Own.Add(Key, Rows);
      end;
      Rows.Add(I);
    end;

    for var I := 0 to AMaster.RowCount - 1 do
    begin
      var Rows: TList<Integer>;
      var Key := KeyOf(AMaster, I, MasterColumns);
      if (Key = '') or not Own.TryGetValue(Key, Rows) then
        Continue;
      FChildRows.Add(I, TList<Integer>.Create(Rows));
      for var Row in Rows do
        FParentRows[Row] := if FParentRows[Row] = -1 then I else SeveralParents;
    end;
  finally
    Own.Free;
  end;
end;

procedure TReportTable.ReadDataSet(ADataSet: TDataSet; AMaxRows: Integer);
begin
  for var I := 0 to ADataSet.FieldCount - 1 do
    AddColumn(ADataSet.Fields[I].FieldName);

  ADataSet.DisableControls;
  try
    var Place := ADataSet.GetBookmark;
    try
      ADataSet.First;
      while not ADataSet.Eof and ((AMaxRows <= 0) or (RowCount < AMaxRows)) do
      begin
        var RowNumber := AddRow;
        for var I := 0 to ADataSet.FieldCount - 1 do
        begin
          var Field := ADataSet.Fields[I];
          if Field.IsNull then
            Continue;
          if Field.IsBlob and not (Field.DataType in [ftMemo, ftWideMemo, ftFmtMemo]) then
            SetValue(RowNumber, I, BytesToValue(Field.AsBytes))
          else if Field.DataType in [ftMemo, ftWideMemo, ftFmtMemo] then
            SetValue(RowNumber, I, Field.AsString)
          else if Field.DataType in [ftDate, ftDateTime, ftTimeStamp] then
            SetValue(RowNumber, I, VarFromDateTime(Field.AsDateTime))
          else
            SetValue(RowNumber, I, Field.Value);
        end;
        ADataSet.Next;
      end;

      if ADataSet.BookmarkValid(Place) then
        ADataSet.GotoBookmark(Place);
    finally
      ADataSet.FreeBookmark(Place);
    end;
  finally
    ADataSet.EnableControls;
  end;
end;
{$ENDREGION}

{$REGION 'TReportData'}
constructor TReportData.Create;
begin
  inherited Create;
  FTables := TObjectList<TReportTable>.Create;
  FValues := TDictionary<string, Variant>.Create;
  FNotes := TStringList.Create;
end;

destructor TReportData.Destroy;
begin
  FNotes.Free;
  FValues.Free;
  FTables.Free;
  inherited;
end;

procedure TReportData.Clear;
begin
  FTables.Clear;
  FValues.Clear;
  FNotes.Clear;
end;

function TReportData.FindTable(const ACaption: string): TReportTable;
begin
  for var Table in FTables do
    if SameText(Table.Caption, ACaption) then
      Exit(Table);
  for var Table in FTables do
    if Table.Caption.EndsWith('.' + ACaption, True) then
      Exit(Table);
  Result := nil;
end;

procedure TReportData.RemoveTable(const ACaption: string);
begin
  for var I := FTables.Count - 1 downto 0 do
  begin
    var Gone := FTables[I];
    if not SameText(Gone.Caption, ACaption) and not Gone.Caption.StartsWith(ACaption + '.', True) then
      Continue;
    for var Table in FTables do
      if Table.IsRelated and (Table.Parent = Gone) then
        Table.Unrelate;
    FTables.Delete(I);
  end;
end;

function TReportData.AddTable(const ACaption: string): TReportTable;
begin
  RemoveTable(ACaption);
  Result := TReportTable.Create(ACaption);
  FTables.Add(Result);
end;

procedure TReportData.AddDataSet(const ACaption: string; ADataSet: TDataSet; AMaxRows: Integer);
begin
  AddTable(ACaption).ReadDataSet(ADataSet, AMaxRows);
end;

procedure TReportData.AddJsonArray(const ACaption: string; AArray: TJsonArray);
begin
  { what stands under the name goes }
  AddTable(ACaption);
  FTables.Delete(FTables.Count - 1);
  ReadArray(ACaption, AArray, nil, -1);
end;

procedure TReportData.ReadRow(ATable: TReportTable; ARow: Integer; const APrefix: string; AObject: TJsonObject);
begin
  for var I := 0 to AObject.Count - 1 do
  begin
    var Key := APrefix + AObject.Names[I];
    var Item := AObject.Items[I];
    case Item.Typ of
      { an object in the row (customer, with a name) is the column customer.name }
      jdtObject:
        if Item.ObjectValue <> nil then
          ReadRow(ATable, ARow, Key + '.', Item.ObjectValue);
      jdtArray:
        ReadArray(ATable.Caption + '.' + Key, Item.ArrayValue, ATable, ARow);
    else
      ATable.SetValue(ARow, ATable.AddColumn(Key), JsonValue(Item));
    end;
  end;
end;

procedure TReportData.ReadArray(const ACaption: string; AArray: TJsonArray; AParent: TReportTable;
  AParentRow: Integer);
begin
  var Table: TReportTable := nil;
  for var Existing in FTables do
    if SameText(Existing.Caption, ACaption) and (Existing.Parent = AParent) then
      Table := Existing;
  if Table = nil then
  begin
    Table := TReportTable.Create(ACaption, AParent);
    FTables.Add(Table);
  end;

  for var I := 0 to AArray.Count - 1 do
  begin
    var RowNumber := Table.AddRow(AParentRow);
    if (AArray.Types[I] = jdtObject) and (AArray.O[I] <> nil) then
      ReadRow(Table, RowNumber, '', AArray.O[I])
    else
      { ["a", "b"]: one column }
      Table.SetValue(RowNumber, Table.AddColumn('value'), JsonValue(AArray.Items[I]));
  end;
end;

{ a date and bytes are objects, as JSON has neither }
function TReportData.TablesToJson(AWithDecimals: Boolean): TJsonArray;
begin
  Result := TJsonArray.Create;
  try
    for var Table in FTables do
    begin
      var Entry := Result.AddObject;
      Entry.S['Caption'] := Table.Caption;
      Entry.I['Parent'] := FTables.IndexOf(Table.Parent);
      var Columns := Entry.A['Columns'];
      for var Column in Table.Columns do
        Columns.Add(Column);

      var Rows := Entry.A['Rows'];
      var Under := Entry.A['Under'];
      for var I := 0 to Table.RowCount - 1 do
      begin
        if Table.Parent <> nil then
          Under.Add(Table.ParentRowOf(I));
        var Cells := Rows.AddArray;
        for var J := 0 to Table.Columns.Count - 1 do
        begin
          var Value := Table[I, J];
          if VarIsArray(Value) then
            Cells.AddObject.S['Bytes'] := ReportBytesToText(ReportValueToBytes(Value))
          else if VarType(Value) = varDate then
            { days, as TDateTime counts them: nothing is lost }
            Cells.AddObject.F['Date'] := Double(VarToDateTime(Value))
          else if VarIsNull(Value) or VarIsEmpty(Value) then
            Cells.Add(TJsonObject(nil))
          else if VarType(Value) = varBoolean then
            Cells.Add(Boolean(Value))
          else if VarType(Value) = varCurrency then
            Cells.AddObject.S['Amount'] := CurrToStr(Currency(Value), TFormatSettings.Invariant)
          else if VarIsFMTBcd(Value) and not AWithDecimals then
            Cells.Add(Double(Value))
          else if VarIsFMTBcd(Value) then
            Cells.AddObject.S['Decimal'] := ReportNumberText(Value)
          else if VarIsOrdinal(Value) then
            Cells.Add(Int64(Value))
          else if VarIsFloat(Value) then
            Cells.Add(Double(Value))
          else
            Cells.Add(VarToStr(Value));
        end;
      end;
    end;
  except
    Result.Free;
    raise;
  end;
end;

procedure TReportData.AddTablesFromJson(ATables: TJsonArray);

  function ValueOf(ACell: PJsonDataValue): Variant;
  begin
    case ACell.Typ of
      jdtString: Result := ACell.Value;
      jdtObject:
        begin
          var Marked := ACell.ObjectValue;
          if Marked = nil then
            Result := Null
          else if Marked.Contains('Date') then
            Result := VarFromDateTime(TDateTime(Marked.F['Date']))
          else if Marked.Contains('Decimal') then
            Result := VarFMTBcdCreate(StrToBcd(Marked.S['Decimal'], TFormatSettings.Invariant))
          else if Marked.Contains('Amount') then
            Result := StrToCurr(Marked.S['Amount'], TFormatSettings.Invariant)
          else
            Result := BytesToValue(TNetEncoding.Base64.DecodeStringToBytes(Marked.S['Bytes']));
        end;
    else
      Result := JsonValue(ACell);
    end;
  end;

begin
  var Added: TArray<TReportTable> := nil;
  for var I := 0 to ATables.Count - 1 do
  begin
    var Entry := ATables.O[I];
    var Place: Integer := Entry.I['Parent'];
    var Table: TReportTable;
    { one inside another stands after it }
    if (Place >= 0) and (Place < Length(Added)) then
    begin
      Table := TReportTable.Create(Entry.S['Caption'], Added[Place]);
      FTables.Add(Table);
    end
    else
      Table := AddTable(Entry.S['Caption']);
    Added := Added + [Table];

    var Columns := Entry.A['Columns'];
    for var J := 0 to Columns.Count - 1 do
      Table.AddColumn(Columns.S[J]);
    var Rows := Entry.A['Rows'];
    var Under := Entry.A['Under'];
    for var J := 0 to Rows.Count - 1 do
    begin
      var RowNumber := Table.AddRow(if J < Under.Count then Under.I[J] else -1);
      var Cells := Rows.A[J];
      for var K := 0 to Cells.Count - 1 do
        Table.SetValue(RowNumber, K, ValueOf(Cells.Items[K]));
    end;
  end;
end;

procedure TReportData.AddJson(AObject: TJsonObject);

  procedure ReadValues(const APrefix: string; ASource: TJsonObject);
  begin
    for var I := 0 to ASource.Count - 1 do
    begin
      var Key := APrefix + ASource.Names[I];
      var Item := ASource.Items[I];
      case Item.Typ of
        jdtObject:
          if Item.ObjectValue <> nil then
            ReadValues(Key + '.', Item.ObjectValue);
        jdtArray:
          begin
            AddTable(Key);
            FTables.Delete(FTables.Count - 1);
            ReadArray(Key, Item.ArrayValue, nil, -1);
          end;
      else
        FValues.AddOrSetValue(LowerCase(Key), JsonValue(Item));
      end;
    end;
  end;

begin
  ReadValues('', AObject);
end;

procedure TReportData.AddJson(const AText: string);
begin
  var Root := TJsonBaseObject.Parse(AText);
  try
    if Root is TJsonObject then
      AddJson(TJsonObject(Root))
    else if Root is TJsonArray then
    begin
      AddTable('data');
      FTables.Delete(FTables.Count - 1);
      ReadArray('data', TJsonArray(Root), nil, -1);
    end
    else
      raise EReportData.Create(SRes(@SReportJsonRoot));
  finally
    Root.Free;
  end;
end;
{$ENDREGION}

var
  ReportingDataResStrings: array[0..0] of TResStringItem;

initialization
  ReportingDataResStrings[0].Res := @SReportJsonRoot; ReportingDataResStrings[0].Name := 'SReportJsonRoot';
  RegisterLangStrings('Reporting.Data', ReportingDataResStrings);

finalization
  UnregisterLangStrings(ReportingDataResStrings);

end.
