unit Data.Sheet.Calc;

{ Working out a formula: the values its tree gives. What a sheet holds is asked of TSheetCells, the rest of the workbook
  of TFormulaHost; the functions are in Data.Sheet.Functions. An error is a value like any other and raises nothing. }

interface

{$REGION 'uses'}
uses
  System.Types,
  System.SysUtils,
  System.Generics.Collections,
  Data.Sheet.Types,
  Data.Sheet.Formulas;
{$ENDREGION}

type
  { a sheet as a formula sees it }
  TSheetCells = class abstract
  public
    { never nil. A cell that is not worked out yet gives an empty one, and the workbook remembers that it was asked for }
    function ValueAt(ARow, ACol: Integer): PSheetValue; virtual; abstract;
    { nothing is beyond them }
    function UsedRows: Integer; virtual; abstract;
    function UsedCols: Integer; virtual; abstract;
    { its formula is a SUBTOTAL, which another one leaves out }
    function IsSubtotal(ARow, ACol: Integer): Boolean; virtual; abstract;
    function IsHiddenRow(ARow: Integer): Boolean; virtual; abstract;
    { a filter of it has a condition }
    function IsFiltered: Boolean; virtual; abstract;
    function HasFormula(ARow, ACol: Integer): Boolean; virtual; abstract;
    { the value there is that of its formula; asking does not count as reading }
    function IsReady(ARow, ACol: Integer): Boolean; virtual; abstract;
  end;

  TOperandKind = (okMissing, okValue, okArea, okArray);

  { what a part of a formula gives: a value, cells, or an array }
  TOperand = record
    Kind: TOperandKind;
    Value: TSheetValue;
    Cells: TSheetCells;
    Area: TSheetArea;
    Items: TArray<TSheetValue>;
    ArrayCols: Integer;
    class function Missing: TOperand; static;
    class function OfValue(const AValue: TSheetValue): TOperand; static;
    class function OfError(const ACode: string): TOperand; static;
    class function OfArea(ACells: TSheetCells; const AArea: TSheetArea): TOperand; static;
    class function OfArray(ARows, ACols: Integer): TOperand; static;
    function RowCount: Integer;
    function ColCount: Integer;
    { as far as there is something }
    function FilledRows: Integer;
    function FilledCols: Integer;
    { from 0; an empty one beyond the end. The pointer is good as long as the operand }
    function At(ARow, ACol: Integer): PSheetValue;
    function IsMany: Boolean;
  end;

  TFormulaHost = class abstract
  public
    function FindSheet(const AName: string): TSheetCells; virtual; abstract;
    function SheetNameOf(ACells: TSheetCells): string; virtual; abstract;
    { nil when there is no such name }
    function FindName(const AName: string; ACells: TSheetCells): TFormulaTree; virtual; abstract;
    { the cells a table reference means in a formula of ACells in the row ARow; '' or the error }
    function FindTable(const AReference: TTableReference; ACells: TSheetCells; ARow: Integer; out AFound: TSheetCells;
      out AArea: TSheetArea): string; virtual; abstract;
    function CurrentTime: TDateTime; virtual;
  end;

  TFormulaCalculator = class;

  { a function at work: its arguments, and what it gives }
  TSheetCall = record
    Args: TArray<TOperand>;
    { set once: the first thing that went wrong is the result }
    Error: string;
    Output: TOperand;
    Calculator: TFormulaCalculator;
    { which of several like functions it is }
    Mode: Integer;
    function Count: Integer;
    { it is there and not left empty }
    function Has(AIndex: Integer): Boolean;
    procedure Fail(const ACode: string);
    function Value(AIndex: Integer): TSheetValue;
    function Num(AIndex: Integer): Double; overload;
    function Num(AIndex: Integer; AUsual: Double): Double; overload;
    { cut to a whole number }
    function Int(AIndex: Integer): Int64; overload;
    function Int(AIndex: Integer; AUsual: Int64): Int64; overload;
    function Str(AIndex: Integer): string;
    function Bool(AIndex: Integer): Boolean; overload;
    function Bool(AIndex: Integer; AUsual: Boolean): Boolean; overload;
    { the numbers of the arguments from AFrom to ATo (-1 the last); texts among cells do not count }
    function Numbers(AFrom: Integer = 0; ATo: Integer = -1): TArray<Double>;
    procedure Give(AValue: Double); overload;
    procedure Give(const AValue: string); overload;
    procedure Give(AValue: Boolean); overload;
    procedure Give(const AValue: TSheetValue); overload;
  end;

  TSheetFunction = procedure(var ACall: TSheetCall);

  TSheetFunctionInfo = record
    Name: string;
    MinCount: Integer;
    MaxCount: Integer;
    { an argument a letter, the last for all that follow: v one value, e one value or an error, r cells or an array as
      they are, a the same worked out item by item, c a range
      and its condition by turns }
    Kinds: string;
    Mode: Integer;
    Action: TSheetFunction;
    { it chooses which of its arguments are worked out: IF }
    IsLazy: Boolean;
    IsVolatile: Boolean;
    { it came after Excel 2007, and a file writes _xlfn. before it }
    IsLater: Boolean;
  end;

  PSheetFunctionInfo = ^TSheetFunctionInfo;

  { The numbers of a column as they lie one after the other, from Top to Bottom - 1; 0 where there is none, which
    changes no sum. Nothing unready and no error is among them }
  TColumnNumbers = class
  public
    Items: TArray<Double>;
    IsCounted: TArray<Byte>;
    Top: Integer;
    Bottom: Integer;
    { False when a cell is in the way }
    function Reach(ACells: TSheetCells; ACol, ATop, ABottom: Integer): Boolean;
  end;

  TSumMark = record
    Sum: Double;
    Count: Int64;
  end;

  { SUM(B$1:B5) goes on from what SUM(B$1:B4) came to: the same additions in the same order }
  TRunningSum = class
  public
    { behind the last row that is in it }
    Bottom: Integer;
    Last: TSumMark;
    { what it came to every so many rows, once a shorter one was asked for after a longer one }
    HasMarks: Boolean;
    Marks: TArray<TSumMark>;
    MarkCount: Integer;
  end;

  { the rows of a column that have the same value, from above to below }
  TRowGroup = record
    First: Integer;
    Last: Integer;
    Count: Integer;
  end;

  { what the rows of a group come to in another column }
  TGroupSum = record
    { behind the last row that is in it }
    Behind: Integer;
    { the row that was taken last }
    Last: Integer;
    { all of them, and those with a number }
    Rows: Integer;
    Numbers: Integer;
    Sum: Double;
  end;

  TGroupSums = class
  public
    Items: TArray<TGroupSum>;
  end;

  { Which rows of a column have a value, so that COUNTIF and its kin need not look at all of them each time. Rows count from
    the first one of the range. It is good as long as cells that are ready keep their values }
  TValueIndex = class
  strict private
    FCells: TSheetCells;
    FTop: Integer;
    FCol: Integer;
    FBottom: Integer;
    FGroups: TArray<TRowGroup>;
    FGroupCount: Integer;
    { a number as text is both }
    FTexts: TDictionary<string, Integer>;
    FNumbers: TDictionary<Int64, Integer>;
    FNextText: TArray<Integer>;
    FNextNumber: TArray<Integer>;
    { those that may equal another one in more than the case of their letters }
    FOdd: TList<string>;
    FSums: TObjectDictionary<TPair<TSheetCells, TPoint>, TGroupSums>;
    procedure Take(ARow: Integer; var AGroup: Integer; var ANext: TArray<Integer>);
  public
    { too much in it, or too odd }
    IsUseless: Boolean;
    constructor Create(ACells: TSheetCells; ATop, ACol: Integer);
    destructor Destroy; override;
    { False when a cell is not worked out yet; ASize grows by what it keeps }
    function Reach(ABottom: Integer; var ASize: Integer): Boolean;
    { the group of the rows that equal AValue, -1 when there is none; False when one by one has to tell }
    function Find(const AValue: TSheetValue; out AGroup: Integer): Boolean;
    function SizeOf(AGroup: Integer): Integer;
    function FirstOf(AGroup: Integer): Integer;
    { the next one of its group, -1 behind the last }
    function NextOf(ARow: Integer; AIsNumber: Boolean): Integer;
    { ASums is missing: only the rows count. False when a cell is not worked out yet, or an error }
    function Total(AGroup, ABottom: Integer; AIsNumber: Boolean; const ASums: TOperand; out ATotal: TGroupSum; var ASize: Integer): Boolean;
  end;

  { MAX(B$1:B5) goes on from MAX(B$1:B4) }
  TRunningBest = record
    { behind the last row that is in it }
    Bottom: Integer;
    Best: Double;
    Count: Int64;
  end;

  TFormulaCalculator = class
  strict private
    FHost: TFormulaHost;
    FCells: TSheetCells;
    FRow: Integer;
    FCol: Integer;
    { the names being worked out: one that leads back to itself has no value }
    FNames: TList<TFormulaTree>;
    FColumns: TObjectDictionary<TPair<TSheetCells, Integer>, TColumnNumbers>;
    { by the cells, the first row and the first and last column }
    FSums: TObjectDictionary<TPair<TSheetCells, TPoint>, TRunningSum>;
    { the largest, and the smallest }
    FBests: array[Boolean] of TDictionary<TPair<TSheetCells, TPoint>, TRunningBest>;
    { by the cells, the first row and the column }
    FIndexes: TObjectDictionary<TPair<TSheetCells, TPoint>, TValueIndex>;
    FIndexSize: Integer;
    FMarkCount: Integer;
    FIsRemembering: Boolean;
    function Work(ANode: TFormulaNode; AByItem: Boolean): TOperand;
    function WorkReference(const AReference: TSheetReference): TOperand;
    function WorkTable(const AReference: TTableReference): TOperand;
    function WorkRange(ANode: TFormulaNode): TOperand;
    function WorkCall(ANode: TFormulaNode; AByItem: Boolean): TOperand;
    function WorkLazy(ANode: TFormulaNode; AByItem: Boolean): TOperand;
    function Apply(AInfo: PSheetFunctionInfo; const AArgs: TArray<TOperand>): TOperand;
    function Binary(const ASign: string; const ALeft, ARight: TSheetValue): TSheetValue;
  public
    constructor Create(AHost: TFormulaHost);
    destructor Destroy; override;
    { of the cell at ARow, ACol; for an array formula AByItem, and the result may be many }
    function Calculate(ATree: TFormulaTree; ACells: TSheetCells; ARow, ACol: Integer; AByItem: Boolean): TOperand;
    { the one value of cells that stand where one is wanted: that in the row or the column of the formula }
    function One(const AOperand: TOperand): TSheetValue;
    { While it remembers, a cell that is ready keeps its value. Each call forgets what there was }
    procedure Remember(AIsOn: Boolean);
    { adds the numbers of a long range, row by row; False when it has to be read cell by cell, and nothing is added }
    function AddRange(const AOperand: TOperand; var ASum: Double; var ACount: Int64): Boolean;
    { the same for the largest number, or the smallest; ACount = 0: there is none yet }
    function BestOfRange(const AOperand: TOperand; AIsSmallest: Boolean; var ABest: Double; var ACount: Int64): Boolean;
    { The rows of a long column that equal AValue, a number or a text: AGroup of AIndex, -1 when there is none. False when each cell
      has to be looked at: the first time, too, for one formula alone is as fast without }
    function FindEqual(const AOperand: TOperand; const AValue: TSheetValue; out AIndex: TValueIndex; out AGroup: Integer): Boolean;
    { the total of a group of AIndex as far as ABottom }
    function TotalOf(AIndex: TValueIndex; AGroup, ABottom: Integer; AIsNumber: Boolean; const ASums: TOperand; out ATotal: TGroupSum): Boolean;
    property Host: TFormulaHost read FHost;
    property Cells: TSheetCells read FCells;
    property Row: Integer read FRow;
    property Col: Integer read FCol;
  end;

{ '' or the error }
function ToNumber(const AValue: TSheetValue; out ANumber: Double): string;
function ToBoolean(const AValue: TSheetValue; out AIsTrue: Boolean): string;
{ numbers, then texts, then booleans; an empty one is as the other's nothing }
function CompareValues(const ALeft, ARight: TSheetValue): Integer;
function CompareNumbers(ALeft, ARight: Double): Integer;
{ The sum as Excel has it. It adds with 64 bits and then rounds to the 53 of a Double, so one sum in some thousands is
  the other neighbour of what lies almost halfway }
function Added(ALeft, ARight: Double): Double; inline;
{ where Added has to look closer: the sum, and what it has lost }
function RoundedTwice(ASum, ALost: Double): Double;
{ the formula is worked out item by item, as Excel does since 2019: SUM(A1:A3*B1:B3) }
function NeedsArray(ATree: TFormulaTree): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Data.Sheet.Formats,
  Data.Sheet.Functions;
{$ENDREGION}

const
  EmptyValue: TSheetValue = (Kind: svEmpty; Number: 0; Text: '');

{ ---- values ---- }

function RoundedTwice(ASum, ALost: Double): Double;
const
  { half a step but for half the last of the 64 bits }
  AlmostHalf: Double = 0.499755859375;
begin
  Result := ASum;
  var Bits := PInt64(@ASum)^;
  var Exponent := (Bits shr 52) and $7FF;
  { halfway goes to the even one }
  if not Odd(Bits) or (Exponent <= 52) or (Exponent = $7FF) then
    Exit;
  Exponent := (Exponent - 52) shl 52;
  var Step := PDouble(@Exponent)^;
  if Abs(ALost) >= Step * AlmostHalf then
    Result := if ALost > 0 then ASum + Step else ASum - Step;
end;

function Added(ALeft, ARight: Double): Double;
const
  LittleMore: Double = 1.001;
begin
  Result := ALeft + ARight;
  var Second: Double := Result - ALeft;
  var Lost: Double := (ALeft - (Result - Second)) + (ARight - Second);
  if Result + Lost * LittleMore <> Result then
    Result := RoundedTwice(Result, Lost);
end;

function ToNumber(const AValue: TSheetValue; out ANumber: Double): string;
begin
  Result := '';
  ANumber := 0;
  case AValue.Kind of
    svNumber, svBoolean:
      ANumber := AValue.Number;
    svError:
      Result := AValue.Text;
    svText:
      if not TryPlainNumber(AValue.Text, ANumber) then
      begin
        var Shown: string;
        var Read := ReadTyped(AValue.Text, Shown);
        if Read.IsNumber then
          ANumber := Read.Number
        else
          Result := ErrorValue;
      end;
  end;
end;

function ToBoolean(const AValue: TSheetValue; out AIsTrue: Boolean): string;
begin
  Result := '';
  AIsTrue := AValue.Number <> 0;
  if AValue.IsError then
    Result := AValue.Text
  else if AValue.Kind = svText then
  begin
    AIsTrue := SameText(AValue.Text, 'TRUE');
    if not AIsTrue and not SameText(AValue.Text, 'FALSE') then
      Result := ErrorValue;
  end;
end;

{ 0.1 + 0.2 is 0.3: fifteen digits count }
function CompareNumbers(ALeft, ARight: Double): Integer;
begin
  var Off := ALeft - ARight;
  if (Off = 0) or (Abs(Off) <= Abs(ALeft) * 5E-16) then
    Result := 0
  else
    Result := if Off < 0 then -1 else 1;
end;

function CompareValues(const ALeft, ARight: TSheetValue): Integer;

  function Rank(AKind: TSheetValueKind): Integer;
  begin
    case AKind of
      svText: Result := 1;
      svBoolean: Result := 2;
      svError: Result := 3;
    else
      Result := 0;
    end;
  end;

begin
  var Left := if ALeft.IsEmpty then ARight.Kind else ALeft.Kind;
  var Right := if ARight.IsEmpty then ALeft.Kind else ARight.Kind;
  if Rank(Left) <> Rank(Right) then
    Exit(Sign(Rank(Left) - Rank(Right)));
  if Rank(Left) in [1, 3] then
    Result := Sign(AnsiCompareText(ALeft.Text, ARight.Text))
  else
    Result := CompareNumbers(ALeft.Number, ARight.Number);
end;

{ ---- operands ---- }

class function TOperand.Missing: TOperand;
begin
  Result := Default(TOperand);
end;

class function TOperand.OfValue(const AValue: TSheetValue): TOperand;
begin
  Result := Default(TOperand);
  Result.Kind := okValue;
  Result.Value := AValue;
end;

class function TOperand.OfError(const ACode: string): TOperand;
begin
  Result := OfValue(TSheetValue.OfError(ACode));
end;

class function TOperand.OfArea(ACells: TSheetCells; const AArea: TSheetArea): TOperand;
begin
  Result := Default(TOperand);
  Result.Kind := okArea;
  Result.Cells := ACells;
  Result.Area := AArea;
end;

class function TOperand.OfArray(ARows, ACols: Integer): TOperand;
begin
  Result := Default(TOperand);
  Result.Kind := okArray;
  Result.ArrayCols := ACols;
  SetLength(Result.Items, ARows * ACols);
end;

function TOperand.RowCount: Integer;
begin
  case Kind of
    okArea: Result := Area.RowCount;
    okArray: Result := if ArrayCols = 0 then 0 else Length(Items) div ArrayCols;
  else
    Result := 1;
  end;
end;

function TOperand.ColCount: Integer;
begin
  case Kind of
    okArea: Result := Area.ColCount;
    okArray: Result := ArrayCols;
  else
    Result := 1;
  end;
end;

function TOperand.FilledRows: Integer;
begin
  Result := RowCount;
  if Kind = okArea then
    Result := EnsureRange(Cells.UsedRows - Area.Top, 0, Result);
end;

function TOperand.FilledCols: Integer;
begin
  Result := ColCount;
  if Kind = okArea then
    Result := EnsureRange(Cells.UsedCols - Area.Left, 0, Result);
end;

function TOperand.At(ARow, ACol: Integer): PSheetValue;
begin
  case Kind of
    okArea:
      if (ARow < Area.RowCount) and (ACol < Area.ColCount) then
        Exit(Cells.ValueAt(Area.Top + ARow, Area.Left + ACol));
    okArray:
      if (ACol < ArrayCols) and (ARow * ArrayCols + ACol < Length(Items)) then
        Exit(@Items[ARow * ArrayCols + ACol]);
    okValue:
      Exit(@Value);
  end;
  Result := @EmptyValue;
end;

function TOperand.IsMany: Boolean;
begin
  Result := (Kind = okArray) or ((Kind = okArea) and not Area.IsCell);
end;

function TFormulaHost.CurrentTime: TDateTime;
begin
  Result := Now;
end;

{ ---- a call ---- }

function TSheetCall.Count: Integer;
begin
  Result := Length(Args);
end;

function TSheetCall.Has(AIndex: Integer): Boolean;
begin
  Result := (AIndex < Length(Args)) and (Args[AIndex].Kind <> okMissing);
end;

procedure TSheetCall.Fail(const ACode: string);
begin
  if Error = '' then
    Error := ACode;
end;

function TSheetCall.Value(AIndex: Integer): TSheetValue;
begin
  if Has(AIndex) then
    Result := Calculator.One(Args[AIndex])
  else
    Result := EmptyValue;
end;

function TSheetCall.Num(AIndex: Integer): Double;
begin
  var Problem := ToNumber(Value(AIndex), Result);
  if Problem <> '' then
    Fail(Problem);
end;

function TSheetCall.Num(AIndex: Integer; AUsual: Double): Double;
begin
  Result := if Has(AIndex) then Num(AIndex) else AUsual;
end;

function TSheetCall.Int(AIndex: Integer): Int64;
begin
  var Number := Num(AIndex);
  if Abs(Number) > 9E15 then
  begin
    Fail(ErrorNumber);
    Exit(0);
  end;
  { 2.9999999999999996 is a 3 that was worked out }
  Result := Trunc(Number + Sign(Number) * Abs(Number) * 4E-16);
end;

function TSheetCall.Int(AIndex: Integer; AUsual: Int64): Int64;
begin
  Result := if Has(AIndex) then Int(AIndex) else AUsual;
end;

function TSheetCall.Str(AIndex: Integer): string;
begin
  var Item := Value(AIndex);
  if Item.IsError then
    Fail(Item.Text);
  Result := Item.AsText;
end;

function TSheetCall.Bool(AIndex: Integer): Boolean;
begin
  var Problem := ToBoolean(Value(AIndex), Result);
  if Problem <> '' then
    Fail(Problem);
end;

function TSheetCall.Bool(AIndex: Integer; AUsual: Boolean): Boolean;
begin
  Result := if Has(AIndex) then Bool(AIndex) else AUsual;
end;

function TSheetCall.Numbers(AFrom, ATo: Integer): TArray<Double>;
begin
  var Found: TArray<Double> := nil;
  var FoundCount := 0;
  for var I := AFrom to (if ATo < 0 then High(Args) else ATo) do
  begin
    var Rows := Args[I].FilledRows;
    var Cols := Args[I].FilledCols;
    var IsDirect := Args[I].Kind = okValue;
    if Args[I].Kind = okMissing then
      Continue;
    if FoundCount + Rows * Cols > Length(Found) then
      SetLength(Found, FoundCount + Rows * Cols);
    for var J := 0 to Rows - 1 do
      for var K := 0 to Cols - 1 do
      begin
        var Item := Args[I].At(J, K);
        if Item^.Kind = svError then
        begin
          Fail(Item^.Text);
          Exit(nil);
        end;
        if Item^.Kind = svNumber then
          Found[FoundCount] := Item^.Number
        else if IsDirect then
          Found[FoundCount] := Num(I)
        else
          Continue;
        Inc(FoundCount);
      end;
  end;
  SetLength(Found, FoundCount);
  Result := Found;
end;

procedure TSheetCall.Give(AValue: Double);
begin
  if IsNan(AValue) or IsInfinite(AValue) then
    Fail(ErrorNumber)
  else
    Output := TOperand.OfValue(TSheetValue.OfNumber(AValue));
end;

procedure TSheetCall.Give(const AValue: string);
begin
  Output := TOperand.OfValue(TSheetValue.OfText(AValue));
end;

procedure TSheetCall.Give(AValue: Boolean);
begin
  Output := TOperand.OfValue(TSheetValue.OfBoolean(AValue));
end;

procedure TSheetCall.Give(const AValue: TSheetValue);
begin
  Output := TOperand.OfValue(AValue);
end;

{ ---- the calculator ---- }

constructor TFormulaCalculator.Create(AHost: TFormulaHost);
begin
  inherited Create;
  FHost := AHost;
  FNames := TList<TFormulaTree>.Create;
  FColumns := TObjectDictionary<TPair<TSheetCells, Integer>, TColumnNumbers>.Create([doOwnsValues]);
  FSums := TObjectDictionary<TPair<TSheetCells, TPoint>, TRunningSum>.Create([doOwnsValues]);
  FIndexes := TObjectDictionary<TPair<TSheetCells, TPoint>, TValueIndex>.Create([doOwnsValues]);
  for var IsSmallest := False to True do
    FBests[IsSmallest] := TDictionary<TPair<TSheetCells, TPoint>, TRunningBest>.Create;
end;

destructor TFormulaCalculator.Destroy;
begin
  FSums.Free;
  FIndexes.Free;
  FBests[False].Free;
  FBests[True].Free;
  FColumns.Free;
  FNames.Free;
  inherited Destroy;
end;

function TColumnNumbers.Reach(ACells: TSheetCells; ACol, ATop, ABottom: Integer): Boolean;

  function Take(ARow: Integer): Boolean;
  begin
    Result := ACells.IsReady(ARow, ACol);
    if not Result then
      Exit;
    var Value := ACells.ValueAt(ARow, ACol);
    Result := Value^.Kind <> svError;
    IsCounted[ARow] := if Value^.Kind = svNumber then 1 else 0;
    Items[ARow] := if Value^.Kind = svNumber then Value^.Number else 0;
  end;

begin
  if Length(Items) < ABottom then
  begin
    SetLength(Items, Max(ABottom, ACells.UsedRows));
    SetLength(IsCounted, Length(Items));
  end;
  if Bottom = Top then
  begin
    Top := ATop;
    Bottom := ATop;
  end;
  while Bottom < ABottom do
  begin
    if not Take(Bottom) then
      Exit(False);
    Inc(Bottom);
  end;
  while Top > ATop do
  begin
    if not Take(Top - 1) then
      Exit(False);
    Dec(Top);
  end;
  Result := True;
end;

{ ---- the rows with a value ---- }

const
  { rows and totals in all indexes, some 100 MB when all values differ }
  MostIndexed = 1000000;
  MostOdd = 50;

{ Of these letters two texts are the same exactly when they are in capitals: ASCII, the syllables of Hangul, and Hanja }
function IsPlainText(const AText: string): Boolean;
begin
  for var Letter in AText do
    if not ((Letter >= ' ') and (Letter <= '~') or (Letter >= #$AC00) and (Letter <= #$D7A3) or
      (Letter >= #$4E00) and (Letter <= #$9FFF)) then
      Exit(False);
  Result := True;
end;

{ a text in small letters is made anew, any other is shared }
function InCapitals(const AText: string): string;
begin
  for var Letter in AText do
    if (Letter >= 'a') and (Letter <= 'z') then
      Exit(UpperCase(AText));
  Result := AText;
end;

function BitsOf(ANumber: Double): Int64;
begin
  Result := if ANumber = 0 then 0 else PInt64(@ANumber)^;
end;

constructor TValueIndex.Create(ACells: TSheetCells; ATop, ACol: Integer);
begin
  inherited Create;
  FCells := ACells;
  FTop := ATop;
  FCol := ACol;
end;

destructor TValueIndex.Destroy;
begin
  FTexts.Free;
  FNumbers.Free;
  FOdd.Free;
  FSums.Free;
  inherited Destroy;
end;

procedure TValueIndex.Take(ARow: Integer; var AGroup: Integer; var ANext: TArray<Integer>);
begin
  if Length(ANext) <= ARow then
    SetLength(ANext, Max(ARow + 1, Min(Length(ANext) * 2 + 256, Max(ARow + 1, FCells.UsedRows - FTop))));
  ANext[ARow] := -1;
  if AGroup < 0 then
  begin
    AGroup := FGroupCount;
    Inc(FGroupCount);
    if FGroupCount > Length(FGroups) then
      SetLength(FGroups, FGroupCount * 2 + 16);
    FGroups[AGroup].First := ARow;
  end
  else
    ANext[FGroups[AGroup].Last] := ARow;
  FGroups[AGroup].Last := ARow;
  Inc(FGroups[AGroup].Count);
end;

function TValueIndex.Reach(ABottom: Integer; var ASize: Integer): Boolean;
begin
  if IsUseless then
    Exit(False);
  if FTexts = nil then
  begin
    FTexts := TDictionary<string, Integer>.Create;
    FNumbers := TDictionary<Int64, Integer>.Create;
    FOdd := TList<string>.Create;
    FSums := TObjectDictionary<TPair<TSheetCells, TPoint>, TGroupSums>.Create([doOwnsValues]);
  end;
  while FBottom < ABottom do
  begin
    if not FCells.IsReady(FTop + FBottom, FCol) then
      Exit(False);
    var Value := FCells.ValueAt(FTop + FBottom, FCol);
    var Group: Integer;
    var Number: Double;
    var HasNumber := Value^.Kind = svNumber;
    if HasNumber then
      Number := Value^.Number;
    if (Value^.Kind = svText) and (Value^.Text <> '') then
    begin
      if IsPlainText(Value^.Text) then
      begin
        var Key := InCapitals(Value^.Text);
        if not FTexts.TryGetValue(Key, Group) then
        begin
          Group := -1;
          Take(FBottom, Group, FNextText);
          FTexts.Add(Key, Group);
        end
        else
          Take(FBottom, Group, FNextText);
      end
      else if FOdd.IndexOf(Value^.Text) < 0 then
        FOdd.Add(Value^.Text);
      HasNumber := TryPlainNumber(Value^.Text, Number);
    end;
    if HasNumber then
    begin
      var Bits := BitsOf(Number);
      if not FNumbers.TryGetValue(Bits, Group) then
      begin
        Group := -1;
        Take(FBottom, Group, FNextNumber);
        FNumbers.Add(Bits, Group);
      end
      else
        Take(FBottom, Group, FNextNumber);
    end;
    Inc(FBottom);
    Inc(ASize);
    if (ASize > MostIndexed) or (FOdd.Count > MostOdd) then
    begin
      IsUseless := True;
      { what it kept is free for others }
      Dec(ASize, FBottom);
      FreeAndNil(FTexts);
      FreeAndNil(FNumbers);
      FreeAndNil(FOdd);
      FreeAndNil(FSums);
      FGroups := nil;
      FNextText := nil;
      FNextNumber := nil;
      Exit(False);
    end;
  end;
  Result := True;
end;

function TValueIndex.Find(const AValue: TSheetValue; out AGroup: Integer): Boolean;
const
  { CompareNumbers lets no more than so many steps of the last bit pass }
  Near = 5;
begin
  AGroup := -1;
  Result := True;
  if AValue.Kind = svText then
  begin
    if (AValue.Text = '') or not IsPlainText(AValue.Text) then
      Exit(False);
    for var Text in FOdd do
      if CompareValues(TSheetValue.OfText(Text), AValue) = 0 then
        Exit(False);
    if not FTexts.TryGetValue(InCapitals(AValue.Text), AGroup) then
      AGroup := -1;
    Exit;
  end;
  var Bits := BitsOf(AValue.Number);
  for var I := -Near to Near do
  begin
    if (Bits = 0) and (I <> 0) then
      Continue;
    var Found: Integer;
    var Other := Bits + I;
    if not FNumbers.TryGetValue(Other, Found) or (CompareNumbers(PDouble(@Other)^, AValue.Number) <> 0) then
      Continue;
    { neighbours that all pass are no one group }
    if AGroup >= 0 then
      Exit(False);
    AGroup := Found;
  end;
end;

function TValueIndex.SizeOf(AGroup: Integer): Integer;
begin
  Result := if AGroup < 0 then 0 else FGroups[AGroup].Count;
end;

function TValueIndex.FirstOf(AGroup: Integer): Integer;
begin
  Result := if AGroup < 0 then -1 else FGroups[AGroup].First;
end;

function TValueIndex.NextOf(ARow: Integer; AIsNumber: Boolean): Integer;
begin
  Result := if AIsNumber then FNextNumber[ARow] else FNextText[ARow];
end;

function TValueIndex.Total(AGroup, ABottom: Integer; AIsNumber: Boolean; const ASums: TOperand; out ATotal: TGroupSum;
  var ASize: Integer): Boolean;
begin
  ATotal := Default(TGroupSum);
  Result := True;
  if AGroup < 0 then
    Exit;
  var Key := TPair<TSheetCells, TPoint>.Create(ASums.Cells, Point(ASums.Area.Left, ASums.Area.Top));
  var Sums: TGroupSums;
  if not FSums.TryGetValue(Key, Sums) then
  begin
    Sums := TGroupSums.Create;
    FSums.Add(Key, Sums);
  end;
  if Length(Sums.Items) <= AGroup then
  begin
    { beyond the limit it still works, but keeps nothing }
    var More := FGroupCount - Length(Sums.Items);
    if ASize + More <= MostIndexed then
    begin
      SetLength(Sums.Items, FGroupCount);
      Inc(ASize, More);
    end;
  end;
  var IsKept := AGroup < Length(Sums.Items);
  if IsKept and (Sums.Items[AGroup].Behind <= ABottom) then
    ATotal := Sums.Items[AGroup]
  else
    IsKept := False;
  var Row := if ATotal.Rows = 0 then FGroups[AGroup].First else NextOf(ATotal.Last, AIsNumber);
  while (Row >= 0) and (Row < ABottom) do
  begin
    if (ASums.Kind = okArea) and (Row < ASums.RowCount) then
    begin
      if not ASums.Cells.IsReady(ASums.Area.Top + Row, ASums.Area.Left) then
        Exit(False);
      var Item := ASums.At(Row, 0);
      if Item^.IsError then
        Exit(False);
      if Item^.IsNumber then
      begin
        ATotal.Sum := Added(ATotal.Sum, Item^.Number);
        Inc(ATotal.Numbers);
      end;
    end;
    Inc(ATotal.Rows);
    ATotal.Last := Row;
    ATotal.Behind := Row + 1;
    Row := NextOf(Row, AIsNumber);
  end;
  if IsKept then
    Sums.Items[AGroup] := ATotal;
end;

procedure TFormulaCalculator.Remember(AIsOn: Boolean);
begin
  FIsRemembering := AIsOn;
  FColumns.Clear;
  FSums.Clear;
  FIndexes.Clear;
  FIndexSize := 0;
  FBests[False].Clear;
  FBests[True].Clear;
  FMarkCount := 0;
end;

function TFormulaCalculator.AddRange(const AOperand: TOperand; var ASum: Double; var ACount: Int64): Boolean;
const
  { shorter ones are as fast cell by cell }
  Least = 32;
  Most = 16;
  RowsOfMark = 128;
  { 16 MB }
  MostMarks = 1000000;
begin
  Result := False;
  if not FIsRemembering or (AOperand.Kind <> okArea) then
    Exit;
  var Rows := AOperand.FilledRows;
  var Cols := AOperand.FilledCols;
  if (Rows < Least) or (Cols < 1) or (Cols > Most) then
    Exit;
  var Top := AOperand.Area.Top;
  var Left := AOperand.Area.Left;
  var Bottom := Top + Rows;
  var Now: TSumMark;
  Now.Sum := ASum;
  Now.Count := 0;
  var Start := Top;
  { only what begins with it: added to something else it comes to something else }
  var IsRunning := (ASum = 0) and (ACount = 0);
  var Known: TRunningSum := nil;
  if IsRunning then
  begin
    var Key := TPair<TSheetCells, TPoint>.Create(AOperand.Cells, Point(Left * SheetColLimit + Left + Cols - 1, Top));
    if not FSums.TryGetValue(Key, Known) then
    begin
      Known := TRunningSum.Create;
      Known.Bottom := Top;
      FSums.Add(Key, Known);
    end;
    if Known.Bottom > Bottom then
    begin
      Known.HasMarks := True;
      var Marks := Min(Known.MarkCount, Rows div RowsOfMark);
      if Marks > 0 then
      begin
        Start := Top + Marks * RowsOfMark;
        Now := Known.Marks[Marks - 1];
      end;
    end
    else if Known.Bottom > Top then
    begin
      Start := Known.Bottom;
      Now := Known.Last;
    end;
  end;

  var Columns: array[0..Most - 1] of TColumnNumbers;
  for var I := 0 to Cols - 1 do
  begin
    var Place := TPair<TSheetCells, Integer>.Create(AOperand.Cells, Left + I);
    if not FColumns.TryGetValue(Place, Columns[I]) then
    begin
      Columns[I] := TColumnNumbers.Create;
      FColumns.Add(Place, Columns[I]);
    end;
    if not Columns[I].Reach(AOperand.Cells, Left + I, Start, Bottom) then
      Exit;
  end;
  while Start < Bottom do
  begin
    var Stop := Bottom;
    if (Known <> nil) and Known.HasMarks then
      Stop := Min(Bottom, Start + RowsOfMark - (Start - Top) mod RowsOfMark);
    if Cols = 1 then
    begin
      var Column := Columns[0];
      for var I := Start to Stop - 1 do
      begin
        Now.Sum := Added(Now.Sum, Column.Items[I]);
        Now.Count := Now.Count + Column.IsCounted[I];
      end;
    end
    else
      for var I := Start to Stop - 1 do
        for var J := 0 to Cols - 1 do
        begin
          Now.Sum := Added(Now.Sum, Columns[J].Items[I]);
          Now.Count := Now.Count + Columns[J].IsCounted[I];
        end;
    Start := Stop;
    if (Known <> nil) and Known.HasMarks and (Stop - Top = (Known.MarkCount + 1) * RowsOfMark) and (FMarkCount < MostMarks) then
    begin
      if Known.MarkCount = Length(Known.Marks) then
        SetLength(Known.Marks, Known.MarkCount * 2 + 8);
      Known.Marks[Known.MarkCount] := Now;
      Inc(Known.MarkCount);
      Inc(FMarkCount);
    end;
  end;
  if (Known <> nil) and (Known.Bottom <= Bottom) then
  begin
    Known.Bottom := Bottom;
    Known.Last := Now;
  end;
  ASum := Now.Sum;
  ACount := ACount + Now.Count;
  Result := True;
end;

function TFormulaCalculator.FindEqual(const AOperand: TOperand; const AValue: TSheetValue; out AIndex: TValueIndex;
  out AGroup: Integer): Boolean;
const
  Least = 32;
  MostIndexes = 10000;
begin
  Result := False;
  AIndex := nil;
  AGroup := -1;
  if not FIsRemembering or (AOperand.Kind <> okArea) or (AOperand.Area.Left <> AOperand.Area.Right) or
    not (AValue.Kind in [svNumber, svText]) or (AOperand.FilledRows < Least) or (AOperand.FilledCols <> 1) then
    Exit;
  var Key := TPair<TSheetCells, TPoint>.Create(AOperand.Cells, Point(AOperand.Area.Left, AOperand.Area.Top));
  if not FIndexes.TryGetValue(Key, AIndex) then
  begin
    { ranges that all begin somewhere else gain nothing }
    if FIndexes.Count < MostIndexes then
      FIndexes.Add(Key, TValueIndex.Create(AOperand.Cells, AOperand.Area.Top, AOperand.Area.Left));
    Exit;
  end;
  Result := AIndex.Reach(AOperand.FilledRows, FIndexSize) and AIndex.Find(AValue, AGroup);
end;

function TFormulaCalculator.TotalOf(AIndex: TValueIndex; AGroup, ABottom: Integer; AIsNumber: Boolean; const ASums: TOperand;
  out ATotal: TGroupSum): Boolean;
begin
  Result := AIndex.Total(AGroup, ABottom, AIsNumber, ASums, ATotal, FIndexSize);
end;

function TFormulaCalculator.BestOfRange(const AOperand: TOperand; AIsSmallest: Boolean; var ABest: Double; var ACount: Int64): Boolean;
const
  Least = 32;
begin
  Result := False;
  if not FIsRemembering or (AOperand.Kind <> okArea) or (AOperand.FilledRows < Least) or (AOperand.FilledCols <> 1) then
    Exit;
  var Top := AOperand.Area.Top;
  var Left := AOperand.Area.Left;
  var Bottom := Top + AOperand.FilledRows;
  var Key := TPair<TSheetCells, TPoint>.Create(AOperand.Cells, Point(Left, Top));
  var Known: TRunningBest;
  var IsKnown := FBests[AIsSmallest].TryGetValue(Key, Known);
  var IsLonger := not IsKnown or (Known.Bottom <= Bottom);
  if not IsKnown or (Known.Bottom > Bottom) then
  begin
    Known := Default(TRunningBest);
    Known.Bottom := Top;
  end;
  var Place := TPair<TSheetCells, Integer>.Create(AOperand.Cells, Left);
  var Column: TColumnNumbers;
  if not FColumns.TryGetValue(Place, Column) then
  begin
    Column := TColumnNumbers.Create;
    FColumns.Add(Place, Column);
  end;
  if not Column.Reach(AOperand.Cells, Left, Known.Bottom, Bottom) then
    Exit;
  for var I := Known.Bottom to Bottom - 1 do
    if Column.IsCounted[I] <> 0 then
    begin
      var Item := Column.Items[I];
      if (Known.Count = 0) or (if AIsSmallest then Item < Known.Best else Item > Known.Best) then
        Known.Best := Item;
      Inc(Known.Count);
    end;
  Known.Bottom := Bottom;
  if IsLonger then
    FBests[AIsSmallest].AddOrSetValue(Key, Known);
  if (Known.Count > 0) and ((ACount = 0) or (if AIsSmallest then Known.Best < ABest else Known.Best > ABest)) then
    ABest := Known.Best;
  ACount := ACount + Known.Count;
  Result := True;
end;

function TFormulaCalculator.Calculate(ATree: TFormulaTree; ACells: TSheetCells; ARow, ACol: Integer; AByItem: Boolean): TOperand;
begin
  FCells := ACells;
  FRow := ARow;
  FCol := ACol;
  FNames.Clear;
  Result := Work(ATree.Root, AByItem);
  if not AByItem or (Result.Kind = okMissing) then
    Result := TOperand.OfValue(One(Result));
end;

function TFormulaCalculator.One(const AOperand: TOperand): TSheetValue;
begin
  case AOperand.Kind of
    okValue:
      Result := AOperand.Value;
    okArray:
      Result := AOperand.At(0, 0)^;
    okArea:
      if AOperand.Area.IsCell then
        Result := AOperand.At(0, 0)^
      else if (AOperand.Area.Left = AOperand.Area.Right) and (FRow >= AOperand.Area.Top) and (FRow <= AOperand.Area.Bottom) then
        Result := AOperand.Cells.ValueAt(FRow, AOperand.Area.Left)^
      else if (AOperand.Area.Top = AOperand.Area.Bottom) and (FCol >= AOperand.Area.Left) and (FCol <= AOperand.Area.Right) then
        Result := AOperand.Cells.ValueAt(AOperand.Area.Top, FCol)^
      else
        Result := TSheetValue.OfError(ErrorValue);
  else
    Result := EmptyValue;
  end;
end;

function TFormulaCalculator.WorkReference(const AReference: TSheetReference): TOperand;
begin
  if AReference.IsLost then
    Exit(TOperand.OfError(ErrorRef));
  var Target := FCells;
  if AReference.SheetName <> '' then
    Target := FHost.FindSheet(AReference.SheetName);
  Result := if Target = nil then TOperand.OfError(ErrorRef) else TOperand.OfArea(Target, AReference.Area);
end;

function TFormulaCalculator.WorkTable(const AReference: TTableReference): TOperand;
begin
  var Target: TSheetCells;
  var Area: TSheetArea;
  var Problem := FHost.FindTable(AReference, FCells, FRow, Target, Area);
  Result := if Problem <> '' then TOperand.OfError(Problem) else TOperand.OfArea(Target, Area);
end;

{ A1:INDEX(A:A,5) }
function TFormulaCalculator.WorkRange(ANode: TFormulaNode): TOperand;
begin
  var Left := Work(ANode.Items[0], False);
  var Right := Work(ANode.Items[1], False);
  if (Left.Kind <> okArea) or (Right.Kind <> okArea) or (Left.Cells <> Right.Cells) then
    Exit(TOperand.OfError(ErrorValue));
  Result := TOperand.OfArea(Left.Cells, TSheetArea.Make(Min(Left.Area.Top, Right.Area.Top), Min(Left.Area.Left, Right.Area.Left),
    Max(Left.Area.Bottom, Right.Area.Bottom), Max(Left.Area.Right, Right.Area.Right)));
end;

function TFormulaCalculator.Binary(const ASign: string; const ALeft, ARight: TSheetValue): TSheetValue;
var
  Left, Right: Double;
begin
  if ALeft.IsError then
    Exit(ALeft);
  if ARight.IsError then
    Exit(ARight);
  case ASign of
    '&': Exit(TSheetValue.OfText(ALeft.AsText + ARight.AsText));
    '=': Exit(TSheetValue.OfBoolean(CompareValues(ALeft, ARight) = 0));
    '<>': Exit(TSheetValue.OfBoolean(CompareValues(ALeft, ARight) <> 0));
    '<': Exit(TSheetValue.OfBoolean(CompareValues(ALeft, ARight) < 0));
    '>': Exit(TSheetValue.OfBoolean(CompareValues(ALeft, ARight) > 0));
    '<=': Exit(TSheetValue.OfBoolean(CompareValues(ALeft, ARight) <= 0));
    '>=': Exit(TSheetValue.OfBoolean(CompareValues(ALeft, ARight) >= 0));
  end;
  var Problem := ToNumber(ALeft, Left);
  if Problem = '' then
    Problem := ToNumber(ARight, Right);
  if Problem <> '' then
    Exit(TSheetValue.OfError(Problem));
  var Number := 0.0;
  case ASign of
    '+', '-':
      begin
        Number := Added(Left, if ASign = '+' then Right else -Right);
        { what is left of 0.3 - 0.1 - 0.2 is nothing }
        if Abs(Number) <= Abs(Left) * 5E-16 then
          Number := 0;
      end;
    '*': Number := Left * Right;
    '/':
      begin
        if Right = 0 then
          Exit(TSheetValue.OfError(ErrorDiv));
        Number := Left / Right;
      end;
    '^':
      begin
        if (Left = 0) and (Right <= 0) then
          Exit(TSheetValue.OfError(if Right = 0 then ErrorNumber else ErrorDiv));
        if (Left < 0) and (Frac(Right) <> 0) then
          Exit(TSheetValue.OfError(ErrorNumber));
        Number := Power(Left, Right);
      end;
  end;
  Result := if IsNan(Number) or IsInfinite(Number) then TSheetValue.OfError(ErrorNumber) else TSheetValue.OfNumber(Number);
end;

{ the size of what is worked out item by item from operands of several sizes }
procedure Widen(const AOperand: TOperand; var ARows, ACols: Integer);
begin
  if AOperand.IsMany then
  begin
    { whole columns end where the sheet does }
    ARows := Max(ARows, if AOperand.RowCount = SheetRowLimit then Max(1, AOperand.FilledRows) else AOperand.RowCount);
    ACols := Max(ACols, if AOperand.ColCount = SheetColLimit then Max(1, AOperand.FilledCols) else AOperand.ColCount);
  end;
end;

{ one row or column goes for all of them }
function Spread(const AOperand: TOperand; ARow, ACol: Integer): TSheetValue;
begin
  var Rows := AOperand.RowCount;
  var Cols := AOperand.ColCount;
  if ((Rows > 1) and (ARow >= Rows)) or ((Cols > 1) and (ACol >= Cols)) then
    Result := TSheetValue.OfError(ErrorMissing)
  else
    Result := AOperand.At(if Rows = 1 then 0 else ARow, if Cols = 1 then 0 else ACol)^;
end;

function TFormulaCalculator.Work(ANode: TFormulaNode; AByItem: Boolean): TOperand;
begin
  case ANode.Kind of
    nkValue:
      Result := TOperand.OfValue(ANode.Value);
    nkReference:
      Result := WorkReference(ANode.Reference);
    nkTable:
      Result := WorkTable(ANode.Table);
    nkArray:
      begin
        Result := TOperand.OfArray(Length(ANode.Items) div ANode.ColCount, ANode.ColCount);
        for var I := 0 to High(ANode.Items) do
          Result.Items[I] := ANode.Items[I].Value;
      end;
    nkName:
      begin
        var Tree := FHost.FindName(ANode.Text, FCells);
        if Tree = nil then
        begin
          var Whole := Default(TTableReference);
          Whole.TableName := ANode.Text;
          Result := WorkTable(Whole);
          if Result.Kind <> okArea then
            Result := TOperand.OfError(ErrorName);
          Exit;
        end;
        if FNames.Contains(Tree) then
          Exit(TOperand.OfError(ErrorName));
        FNames.Add(Tree);
        Result := Work(Tree.Root, AByItem);
        FNames.Delete(FNames.Count - 1);
      end;
    nkCall:
      Result := WorkCall(ANode, AByItem);
    nkNegative, nkPercent, nkBinary:
      begin
        if ANode.Text = ':' then
          Exit(WorkRange(ANode));
        var Left, Right: TOperand;
        Left := Work(ANode.Items[0], AByItem);
        var Sign := ANode.Text;
        case ANode.Kind of
          nkNegative:
            begin
              Right := TOperand.OfValue(TSheetValue.OfNumber(-1));
              Sign := '*';
            end;
          nkPercent:
            begin
              Right := TOperand.OfValue(TSheetValue.OfNumber(100));
              Sign := '/';
            end;
        else
          Right := Work(ANode.Items[1], AByItem);
        end;
        if not AByItem or not (Left.IsMany or Right.IsMany) then
          Exit(TOperand.OfValue(Binary(Sign, One(Left), One(Right))));
        var Rows := 1;
        var Cols := 1;
        Widen(Left, Rows, Cols);
        Widen(Right, Rows, Cols);
        Result := TOperand.OfArray(Rows, Cols);
        for var I := 0 to Rows - 1 do
          for var J := 0 to Cols - 1 do
            Result.Items[I * Cols + J] := Binary(Sign, Spread(Left, I, J), Spread(Right, I, J));
      end;
  else
    Result := TOperand.Missing;
  end;
end;

function KindOf(AInfo: PSheetFunctionInfo; AIndex: Integer): Char;
begin
  Result := AInfo^.Kinds[Min(AIndex + 1, Length(AInfo^.Kinds))];
  if Result = 'c' then
    Result := if Odd(AIndex + 1 - Length(AInfo^.Kinds)) then 'e' else 'r';
end;

function TFormulaCalculator.Apply(AInfo: PSheetFunctionInfo; const AArgs: TArray<TOperand>): TOperand;
begin
  for var I := 0 to High(AArgs) do
    if (KindOf(AInfo, I) = 'v') and (AArgs[I].Kind = okValue) and AArgs[I].Value.IsError then
      Exit(AArgs[I]);
  var Call := Default(TSheetCall);
  Call.Args := AArgs;
  Call.Calculator := Self;
  Call.Mode := AInfo^.Mode;
  try
    AInfo^.Action(Call);
  except
    { too large for a number, and what a function did not think of }
    on Problem: EMathError do
      Call.Error := ErrorNumber;
    on Problem: EConvertError do
      Call.Error := ErrorValue;
  end;
  Result := if Call.Error <> '' then TOperand.OfError(Call.Error) else Call.Output;
end;

function TFormulaCalculator.WorkCall(ANode: TFormulaNode; AByItem: Boolean): TOperand;
begin
  var Info := PSheetFunctionInfo(ANode.Link);
  if Info = nil then
  begin
    Info := FindSheetFunction(ANode.Text);
    ANode.Link := Info;
  end;
  if Info = nil then
    Exit(TOperand.OfError(ErrorName));
  if (Length(ANode.Items) < Info^.MinCount) or (Length(ANode.Items) > Info^.MaxCount) then
    Exit(TOperand.OfError(ErrorValue));
  if Info^.IsLazy then
    Exit(WorkLazy(ANode, AByItem));

  var Args: TArray<TOperand>;
  SetLength(Args, Length(ANode.Items));
  var Rows := 1;
  var Cols := 1;
  var IsLifted := False;
  for var I := 0 to High(Args) do
  begin
    var Kind := KindOf(Info, I);
    Args[I] := Work(ANode.Items[I], AByItem or (Kind = 'a'));
    if (Kind in ['r', 'a']) or (Args[I].Kind = okMissing) then
      Continue;
    if AByItem and Args[I].IsMany then
    begin
      IsLifted := True;
      Widen(Args[I], Rows, Cols);
    end
    else
      Args[I] := TOperand.OfValue(One(Args[I]));
  end;
  if not IsLifted then
    Exit(Apply(Info, Args));

  Result := TOperand.OfArray(Rows, Cols);
  for var I := 0 to Rows - 1 do
    for var J := 0 to Cols - 1 do
    begin
      var Alone := Copy(Args);
      for var K := 0 to High(Args) do
        if (KindOf(Info, K) in ['v', 'e']) and Args[K].IsMany then
          Alone[K] := TOperand.OfValue(Spread(Args[K], I, J));
      Result.Items[I * Cols + J] := One(Apply(Info, Alone));
    end;
end;

function TFormulaCalculator.WorkLazy(ANode: TFormulaNode; AByItem: Boolean): TOperand;

  { an argument left empty is a zero }
  function Branch(AIndex: Integer): TOperand;
  begin
    Result := Work(ANode.Items[AIndex], AByItem);
    if Result.Kind = okMissing then
      Result := TOperand.OfValue(TSheetValue.OfNumber(0));
  end;

begin
  var Name := ANode.Text;
  var Last := High(ANode.Items);
  var First := Work(ANode.Items[0], AByItem);
  if AByItem and First.IsMany and (Name <> 'CHOOSE') and (Name <> 'SWITCH') and (Name <> 'IFS') then
  begin
    { every one of them may be wanted }
    var Others: TArray<TOperand>;
    SetLength(Others, Length(ANode.Items));
    var Rows := 1;
    var Cols := 1;
    Widen(First, Rows, Cols);
    for var I := 1 to Last do
    begin
      Others[I] := Branch(I);
      Widen(Others[I], Rows, Cols);
    end;
    Result := TOperand.OfArray(Rows, Cols);
    for var I := 0 to Rows - 1 do
      for var J := 0 to Cols - 1 do
      begin
        var Item := Spread(First, I, J);
        if Name = 'IF' then
        begin
          var IsTrue: Boolean;
          var Problem := ToBoolean(Item, IsTrue);
          if Problem <> '' then
            Item := TSheetValue.OfError(Problem)
          else if IsTrue then
            Item := Spread(Others[1], I, J)
          else
            Item := if Last >= 2 then Spread(Others[2], I, J) else TSheetValue.OfBoolean(False);
        end
        else if Item.IsError and ((Name = 'IFERROR') or (Item.Text = ErrorMissing)) then
          Item := Spread(Others[1], I, J);
        Result.Items[I * Cols + J] := Item;
      end;
    Exit;
  end;

  var Value := One(First);
  var IsTrue := False;
  case Name of
    'IF':
      begin
        var Problem := ToBoolean(Value, IsTrue);
        if Problem <> '' then
          Result := TOperand.OfError(Problem)
        else if IsTrue then
          Result := Branch(1)
        else
          Result := if Last >= 2 then Branch(2) else TOperand.OfValue(TSheetValue.OfBoolean(False));
      end;
    'IFERROR':
      Result := if Value.IsError then Branch(1) else First;
    'IFNA':
      Result := if Value.IsError and (Value.Text = ErrorMissing) then Branch(1) else First;
    'IFS':
      begin
        var I := 0;
        while I < Last do
        begin
          if I > 0 then
            Value := One(Work(ANode.Items[I], AByItem));
          var Problem := ToBoolean(Value, IsTrue);
          if Problem <> '' then
            Exit(TOperand.OfError(Problem));
          if IsTrue then
            Exit(Branch(I + 1));
          Inc(I, 2);
        end;
        Result := TOperand.OfError(ErrorMissing);
      end;
    'SWITCH':
      begin
        if Value.IsError then
          Exit(TOperand.OfValue(Value));
        var I := 1;
        while I < Last do
        begin
          if CompareValues(Value, One(Work(ANode.Items[I], AByItem))) = 0 then
            Exit(Branch(I + 1));
          Inc(I, 2);
        end;
        Result := if I = Last then Branch(I) else TOperand.OfError(ErrorMissing);
      end;
  else
    { CHOOSE }
    var Number: Double;
    var Problem := ToNumber(Value, Number);
    if Problem = '' then
      if (Number < 1) or (Number >= Last + 1) then
        Problem := ErrorValue;
    Result := if Problem <> '' then TOperand.OfError(Problem) else Branch(Trunc(Number));
  end;
end;

{ ---- by item or not ---- }

function NeedsArray(ATree: TFormulaTree): Boolean;

  { cells or an array where a sign or a function takes one value }
  function IsManyIn(ANode: TFormulaNode): Boolean;
  begin
    Result := ((ANode.Kind = nkReference) and not ANode.Reference.IsLost and not ANode.Reference.Area.IsCell) or
      (ANode.Kind = nkArray) or ((ANode.Kind = nkTable) and not ((tpThisRow in ANode.Table.Parts) and (ANode.Table.First <> '') and
      (ANode.Table.Last = '')));
  end;

  function HasItems(ANode: TFormulaNode): Boolean;
  begin
    Result := False;
    if (ANode.Kind in [nkNegative, nkPercent]) or ((ANode.Kind = nkBinary) and (ANode.Text <> ':')) then
    begin
      for var Item in ANode.Items do
        Result := Result or IsManyIn(Item) or HasItems(Item);
      Exit;
    end;
    if ANode.Kind <> nkCall then
      Exit;
    var Info := FindSheetFunction(ANode.Text);
    if Info = nil then
      Exit;
    for var I := 0 to High(ANode.Items) do
      if Info^.IsLazy or (KindOf(Info, I) in ['v', 'e']) then
        Result := Result or HasItems(ANode.Items[I]) or ((not Info^.IsLazy or (I = 0)) and IsManyIn(ANode.Items[I]));
  end;

begin
  Result := False;
  for var Node in ATree.Nodes do
    if Node.Kind = nkCall then
    begin
      var Info := FindSheetFunction(Node.Text);
      if Info <> nil then
        for var I := 0 to High(Node.Items) do
          if not Info^.IsLazy and (KindOf(Info, I) = 'r') then
            Result := Result or HasItems(Node.Items[I]);
    end;
end;

end.
