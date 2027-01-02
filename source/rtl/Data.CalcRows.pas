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

  { The fields of a data set that have a CalcExpression, ready to be worked out }
  TCalcExpressions = class abstract
  public
    { puts the values of the record being calculated into its fields: AStored: the fkInternalCalc ones, else the
      fkCalculated ones }
    procedure Calculate(AStored: Boolean); virtual; abstract;
  end;

  TCalcRowsDataSet = class(TDataSet)
  private
    FExpressions: TCalcExpressions;
    FFilterBuffer: TRecordBuffer;
    FFilterBufferRow: Int64;
    { LookAt: the record shown (0: none), and what the active buffer had and the state was }
    FLookedRecNo: Integer;
    FLookedRow: Int64;
    FBeforeLook: TBytes;
    FStateBeforeLook: TDataSetState;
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
    { the row that is record ARecNo (from 1) of what is shown; -1: there is no such record }
    function  RowOfRecNo(ARecNo: Integer): Int64; virtual; abstract;
    { this row is to be calculated; AOnlyBlank: only when it has nothing in these fields yet }
    function  WantsInternalCalc(ARow: Int64; AOnlyBlank: Boolean): Boolean; virtual; abstract;

    { ---- TField.CalcExpression ---- }
    { reads the expressions of the fields; nil: there are none. Raises for one that is wrong }
    function  MakeCalcExpressions: TCalcExpressions; virtual; abstract;
    { for InternalOpen, once the fields are there and before they are bound; and for InternalClose }
    procedure ReadyCalcExpressions;
    procedure DropCalcExpressions;
    { the value of this calculated field is made here, by its expression or by OnCalcFields. Without either a
      fkInternalCalc field is a field like others }
    function  IsWorkedOut(AField: TField): Boolean;
    procedure DoOnCalcFields; override;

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
    { there are such fields, and a handler or an expression for one. Without it they are fields like others }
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
    { The fields, RecNo, the bookmark and UpdateStatus are those of record ARecNo (from 1) until LookBack, and State is
      dsBrowse. The data set stays on its record, an edit goes on, and nobody is told: a grid reads the row it paints
      so. False: there is no such record. Only for reading; not across anything that moves or closes the data set }
    function  LookAt(ARecNo: Integer): Boolean;
    procedure LookBack;
    { the record LookAt shows; 0: none }
    property LookedRecNo: Integer read FLookedRecNo;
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
  DropCalcExpressions;
end;

function TCalcRowsDataSet.SameInternalCalc(AIndex: Integer; const ALeft, ARight: Variant): Boolean;
begin
  var NoLeft := VarIsNull(ALeft) or VarIsEmpty(ALeft);
  var NoRight := VarIsNull(ARight) or VarIsEmpty(ARight);
  Result := if NoLeft or NoRight then NoLeft = NoRight else VarCompareValue(ALeft, ARight) = vrEqual;
end;

function TCalcRowsDataSet.LookAt(ARecNo: Integer): Boolean;
begin
  LookBack;
  if not (State in [dsBrowse, dsEdit, dsInsert]) or (Pointer(ActiveBuffer) = nil) then
    Exit(False);

  var Row := RowOfRecNo(ARecNo);
  if Row < 0 then
    Exit(False);

  var Buffer := ActiveBuffer;
  SetLength(FBeforeLook, SizeOf(TRowBuffer) + CalcFieldsSize);
  Move(Pointer(Buffer)^, FBeforeLook[0], Length(FBeforeLook));
  FStateBeforeLook := SetTempState(dsBrowse);
  FLookedRecNo := ARecNo;
  FLookedRow := Row;
  try
    ClearCalcFields(TRecBuf(Buffer));
    PRowBuffer(Buffer).Row := Row;
    PRowBuffer(Buffer).BookmarkFlag := bfCurrent;
    PRowBuffer(Buffer).Bookmark := Row;
    GetCalcFields(TRecBuf(Buffer));
  except
    LookBack;
    raise;
  end;
  Result := True;
end;

procedure TCalcRowsDataSet.LookBack;
begin
  if FLookedRecNo = 0 then
    Exit;

  FLookedRecNo := 0;
  { closed, or gone elsewhere, meanwhile: the buffer is another record's by now }
  if State <> dsBrowse then
    Exit;
  RestoreState(FStateBeforeLook);
  var Buffer := ActiveBuffer;
  if (Pointer(Buffer) <> nil) and (PRowBuffer(Buffer).Row = FLookedRow) and
     (Length(FBeforeLook) = SizeOf(TRowBuffer) + CalcFieldsSize) then
    Move(FBeforeLook[0], Pointer(Buffer)^, Length(FBeforeLook));
end;

{$REGION 'TField.CalcExpression'}
procedure TCalcRowsDataSet.ReadyCalcExpressions;
begin
  DropCalcExpressions;
  FExpressions := MakeCalcExpressions;
end;

procedure TCalcRowsDataSet.DropCalcExpressions;
begin
  FreeAndNil(FExpressions);
end;

function TCalcRowsDataSet.IsWorkedOut(AField: TField): Boolean;
begin
  Result := (AField <> nil) and (AField.FieldKind in [fkCalculated, fkInternalCalc]) and
    (Assigned(OnCalcFields) or (AField.CalcExpression.Trim <> ''));
end;

procedure TCalcRowsDataSet.DoOnCalcFields;
begin
  if FExpressions <> nil then
    FExpressions.Calculate(State = dsInternalCalc);
  inherited DoOnCalcFields;
end;
{$ENDREGION}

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
  Result := EditsRow and (FLookedRecNo = 0) and (State in [dsCalcFields, dsInternalCalc]) and (Pointer(CalcBuffer) = Pointer(ActiveBuffer));
end;

function TCalcRowsDataSet.CalculatesInternal: Boolean;
begin
  if (InternalCalcCount = 0) or not InternalCalcFields then
    Exit(False);

  Result := Assigned(OnCalcFields);
  if not Result and (FExpressions <> nil) then
    for var I := 0 to InternalCalcCount - 1 do
      if IsWorkedOut(InternalCalcField(I)) then
        Exit(True);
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
