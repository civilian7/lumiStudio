{ What a data set that keeps its rows itself needs for fields that are calculated, whatever it keeps the rows in: the
  record buffer with a place for the calculated and lookup fields, and the turns OnCalcFields is called in for the ones
  that are stored (fkInternalCalc). TMemoryDataSet and TJsonDataSet are descendants. }
unit Data.CalcRows;

interface

uses
  System.Classes,
  System.SysUtils,
  System.Variants,
  Data.DB;

type
  { A record buffer names a row; the values are read from where the rows are. The calculated and lookup fields follow it,
    each a byte (0: NULL) and its value }
  PRowBuffer = ^TRowBuffer;
  TRowBuffer = packed record
    Row: Int64;
    BookmarkFlag: TBookmarkFlag;
    Bookmark: Int64;
  end;

  TCalcRowsDataSet = class(TDataSet)
  private
    FFilterBuffer: TRecordBuffer;
    FFilterBufferRow: Int64;
  protected
    { ---- what the descendant tells ---- }
    { the row OnFilterRecord is being asked about; -1: none }
    function  FilteredRow: Int64; virtual; abstract;
    { no row passes the filter, or there is none: the buffer may still name one shown before }
    function  ShowsNoRow: Boolean; virtual; abstract;
    { a row is being edited or inserted, its values are not where the rows are yet }
    function  EditsRow: Boolean; virtual; abstract;
    { the fkInternalCalc fields: how many, each, and what they have in the row being edited }
    function  InternalCalcCount: Integer; virtual; abstract;
    function  InternalCalcField(AIndex: Integer): TField; virtual; abstract;
    function  EditedInternalCalc: TArray<Variant>; virtual; abstract;
    function  SameInternalCalc(AIndex: Integer; const ALeft, ARight: Variant): Boolean; virtual;
    { this row is to be calculated; AOnlyBlank: only when it has nothing in these fields yet }
    function  WantsInternalCalc(ARow: Int64; AOnlyBlank: Boolean): Boolean; virtual; abstract;

    { ---- fkCalculated, fkLookup ---- }
    function  AllocRecordBuffer: TRecordBuffer; override;
    procedure FreeRecordBuffer(var Buffer: TRecordBuffer); override;
    procedure InternalInitRecord(Buffer: TRecBuf); override;
    procedure ClearCalcFields(Buffer: TRecBuf); override;
    { the buffer whose calculated fields are read or written now: of the row being calculated, being filtered, or the
      current one }
    function  CalcFieldBuffer: TRecBuf;
    { the filter is done with its rows }
    procedure ForgetFilterBuffer;
    function  ReadCalcField(AField: TField; var ABuffer: TValueBuffer): Boolean;
    procedure WriteCalcField(AField: TField; ABuffer: TValueBuffer);

    { ---- fkInternalCalc ---- }
    { the row being calculated is the one being edited }
    function  CalculatesEdit: Boolean;
    { there are such fields and a handler for them. Without one they are fields like others }
    function  CalculatesInternal: Boolean;
    { these rows, with State = dsInternalCalc }
    procedure CalcInternalRows(AFirst, ALast: Integer; AOnlyBlank: Boolean);
    { the row being edited; tells no one }
    procedure CalcInternalOfEdit;
    { the same, and tells which fields have changed }
    procedure RefreshInternalCalcFields(Buffer: TRecordBuffer); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

implementation

constructor TCalcRowsDataSet.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FFilterBufferRow := -1;
end;

destructor TCalcRowsDataSet.Destroy;
begin
  inherited Destroy;
  ForgetFilterBuffer;
end;

function TCalcRowsDataSet.SameInternalCalc(AIndex: Integer; const ALeft, ARight: Variant): Boolean;
begin
  var NoLeft := VarIsNull(ALeft) or VarIsEmpty(ALeft);
  var NoRight := VarIsNull(ARight) or VarIsEmpty(ARight);
  Result := if NoLeft or NoRight then NoLeft = NoRight else VarCompareValue(ALeft, ARight) = vrEqual;
end;

{$REGION 'fkCalculated, fkLookup'}
function TCalcRowsDataSet.AllocRecordBuffer: TRecordBuffer;
begin
  Result := AllocMem(SizeOf(TRowBuffer) + CalcFieldsSize);
end;

procedure TCalcRowsDataSet.FreeRecordBuffer(var Buffer: TRecordBuffer);
begin
  if Buffer <> nil then
    FreeMem(Buffer);
  Buffer := nil;
end;

procedure TCalcRowsDataSet.InternalInitRecord(Buffer: TRecBuf);
begin
  FillChar(Pointer(Buffer)^, SizeOf(TRowBuffer) + CalcFieldsSize, 0);
end;

procedure TCalcRowsDataSet.ClearCalcFields(Buffer: TRecBuf);
begin
  if CalcFieldsSize > 0 then
    FillChar(PByte(Buffer)[SizeOf(TRowBuffer)], CalcFieldsSize, 0);
end;

function TCalcRowsDataSet.CalcFieldBuffer: TRecBuf;
begin
  if State in [dsCalcFields, dsInternalCalc] then
    Exit(TRecBuf(CalcBuffer));

  var Row := FilteredRow;
  if Row < 0 then
    Exit(TRecBuf(ActiveBuffer));

  { made when a filter reads such a field first; one that does not pays nothing }
  if FFilterBuffer = nil then
    FFilterBuffer := AllocRecordBuffer;
  if FFilterBufferRow <> Row then
  begin
    PRowBuffer(FFilterBuffer).Row := Row;
    FFilterBufferRow := Row;
    GetCalcFields(FFilterBuffer);
  end;
  Result := TRecBuf(FFilterBuffer);
end;

procedure TCalcRowsDataSet.ForgetFilterBuffer;
begin
  FreeRecordBuffer(FFilterBuffer);
  FFilterBufferRow := -1;
end;

function TCalcRowsDataSet.ReadCalcField(AField: TField; var ABuffer: TValueBuffer): Boolean;
begin
  if (State = dsBrowse) and ShowsNoRow then
    Exit(False);

  var Place := PByte(CalcFieldBuffer) + SizeOf(TRowBuffer) + AField.Offset;
  Result := Place^ <> 0;
  if Result and (ABuffer <> nil) then
    Move(Place[1], ABuffer[0], AField.DataSize);
end;

procedure TCalcRowsDataSet.WriteCalcField(AField: TField; ABuffer: TValueBuffer);
begin
  var Offset := SizeOf(TRowBuffer) + AField.Offset;
  var Place := PByte(CalcFieldBuffer) + Offset;
  var Before: TBytes := nil;
  if Assigned(AField.OnValidate) then
  begin
    SetLength(Before, AField.DataSize + 1);
    Move(Place^, Before[0], Length(Before));
  end;

  if ABuffer = nil then
    Place^ := 0
  else
  begin
    Place^ := 1;
    Move(ABuffer[0], Place[1], AField.DataSize);
  end;

  try
    ValidateNewValue(AField);
  except
    if State in [dsEdit, dsInsert] then
      Move(Before[0], PByte(CalcFieldBuffer)[Offset], Length(Before));
    raise;
  end;

  if State in [dsEdit, dsInsert, dsCalcFields] then
    DataEvent(deFieldChange, NativeInt(AField));
end;
{$ENDREGION}

{$REGION 'fkInternalCalc'}
function TCalcRowsDataSet.CalculatesEdit: Boolean;
begin
  Result := EditsRow and (State in [dsCalcFields, dsInternalCalc]) and (Pointer(CalcBuffer) = Pointer(ActiveBuffer));
end;

function TCalcRowsDataSet.CalculatesInternal: Boolean;
begin
  Result := (InternalCalcCount > 0) and InternalCalcFields and Assigned(OnCalcFields);
end;

procedure TCalcRowsDataSet.CalcInternalRows(AFirst, ALast: Integer; AOnlyBlank: Boolean);
begin
  if not CalculatesInternal or not IsCursorOpen or (State = dsInternalCalc) then
    Exit;

  var Buffer: TRecordBuffer := nil;
  try
    for var I := AFirst to ALast do
    begin
      if not WantsInternalCalc(I, AOnlyBlank) then
        Continue;
      if Buffer = nil then
        Buffer := AllocRecordBuffer;
      ClearCalcFields(TRecBuf(Buffer));
      PRowBuffer(Buffer).Row := I;
      inherited RefreshInternalCalcFields(Buffer);
    end;
  finally
    FreeRecordBuffer(Buffer);
  end;
end;

procedure TCalcRowsDataSet.CalcInternalOfEdit;
begin
  if CalculatesInternal and EditsRow then
    inherited RefreshInternalCalcFields(ActiveBuffer);
end;

procedure TCalcRowsDataSet.RefreshInternalCalcFields(Buffer: TRecordBuffer);
begin
  if State = dsInternalCalc then
    Exit;

  var Before := EditedInternalCalc;
  CalcInternalOfEdit;
  for var I := 0 to High(Before) do
  begin
    { a handler that was told may have ended the edit }
    if not EditsRow or not (State in [dsEdit, dsInsert]) then
      Exit;
    var Now := EditedInternalCalc;
    if (I > High(Now)) or SameInternalCalc(I, Before[I], Now[I]) then
      Continue;
    var Field := InternalCalcField(I);
    if Field <> nil then
      DataEvent(deFieldChange, NativeInt(Field));
  end;
end;
{$ENDREGION}

end.
