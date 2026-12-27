unit StandInOci;

{ An Oracle client that needs no server: the functions of oci.dll that lumioracle.dll calls, put into its table of
  delay-loaded functions, so that no Oracle client is loaded at all. It counts what would be calls to the server, and
  follows what Oracle's documentation (Call Interface Programmer's Guide, "Using SQL Statements in OCI") says of rows
  read ahead: one more row unless told otherwise, the tighter one of the two limits, none when a LONG or LOB column is
  there. What it does not know is how a real client counts the bytes of a row, and what else a real server does.

  The statements it knows, N being a number of rows:
    select rows N        a number and a text        select wide N       rows of 100,000 bytes
    select blob N        a BLOB                     select objects N    a named type, which no text can be made of
    select cursors N     nested cursors             select dividing N   N rows, then a division by zero
    select slow N        the server takes 20 ms for a row
    select stuck N       the server takes 5 seconds for a row
    select endless       rows without an end, 1 ms each
    select count(*) from all_objects       1 for a name in Objects
    select * from "..   the columns in TableColumns and one row, or none "where 1 = 0"
    select rounded N     a number(5,-2)
    select digits        a number(20,2), a number(12,2) and a number without digits
    select dbms_lob.getlength or .substr, and      by the first letters of the rowid: GOOD has 40,000 bytes, HALF gives half
    select "column" (a text when it is "WORDS")    of them only, NONE is null, HUGE has 300 MB, BADR is no rowid for the
                                                   server, others are gone. Byte N, from 0, is N mod 251. DBMS_LOB.SUBSTR
                                                   gives no more than 2,000 bytes in a statement
    select ... all_tab_cols                        101 columns: COL1, COL2..; COL3 and COL50 have a default
    select ... all_cons_columns                    the primary key COL1
    any other select     300 rows of twenty texts   anything else       runs, one row }

interface

/// <summary>Puts the functions into lumioracle.dll. Returns the ones it has none for (they must not be called).</summary>
function InstallStandIn: string;
/// <summary>The calls to the server since the last call of this function.</summary>
function TakeTrips: Integer;

var
  /// <summary>The rows the last call for rows brought, at most, and the largest of all calls.</summary>
  MostRows: Integer;
  /// <summary>The memory limit the last statement had for rows read ahead, in bytes; 0: none.</summary>
  MemoryLimit: Integer;
  { the tables there are, and the columns of each }
  Objects: TArray<string>;
  TableColumns: TArray<string>;
  { the primary key of every table, and the identity columns; none: a server before 12c, without that dictionary }
  KeyColumns, IdentityColumns: TArray<string>;
  { the statements the server got, a line each }
  Statements: string;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.StrUtils,
  System.Classes,
  Winapi.Windows;
{$ENDREGION}

const
  Done = 0;
  NoData = 100;
  Failed = -1;
  { SQLT_* }
  NumberType = 2;
  LongType = 8;
  TextType = 1;
  NamedType = 108;
  BlobType = 113;
  BytesType = 23;
  CursorType = 116;

type
  { asks the program where the next piece of a LONG goes }
  TAskPlace = function(AContext, ADefine: Pointer; AIteration: Cardinal; out ABuffer: Pointer; out ALength: PCardinal; APiece: PByte;
    out AIndicator: PSmallInt; out ACode: PWord): Integer;

  TOciStatement = class
    Text: string;
    IsSelect: Boolean;
    RowCount: Integer;
    RowBytes: Integer;
    RowMilliseconds: Integer;
    FailsAtEnd: Boolean;
    Types: TArray<Integer>;
    { row number, from 0; the next one the program gets, and the next one the server sends }
    Given: Integer;
    Sent: Integer;
    Ahead: Integer;
    Memory: Integer;
    Buffers: TArray<Pointer>;
    Indicators: TArray<PSmallInt>;
    Lengths: TArray<PWord>;
    { a part of a BLOB; -1: null }
    PartSize: Integer;
    PartStart: Integer;
    { of a BLOB read by its locator: how many bytes are given }
    PartGiven: Integer;
    { of the dictionary: what is asked for }
    Names: TArray<string>;
    { the rows of one text it gives }
    Listed: TArray<string>;
    { the names of the columns; none: C1, C2.. }
    ColumnNames: TArray<string>;
    { the answer of a count; -1: no count }
    Counted: Integer;
    Places: TArray<TAskPlace>;
    Contexts: TArray<Pointer>;
    { the error of the statement; 0: none }
    ErrorNumber: Integer;
    function CanReadAhead: Boolean;
  end;

  TOciColumn = class
    Name: string;
    OciType: Integer;
    Precision: SmallInt;
    Scale: ShortInt;
  end;

  TOciLocator = class
    Size: Int64;
    Given: Int64;
  end;

  TOciDefine = class
    Statement: TOciStatement;
    Position: Integer;
  end;

var
  Trips: Integer;
  ErrorText: string;
  ErrorCode: Integer;
  Limit: Integer;
  { a call to the server is under way; a break ends only that }
  Calling: Boolean;
  Broken: Boolean;

function TOciStatement.CanReadAhead: Boolean;
begin
  Result := True;
  for var OciType in Types do
    if OciType in [LongType, BlobType, NamedType, CursorType] then
      Result := False;
end;

function Fail(ACode: Integer; const AText: string): Integer;
begin
  ErrorCode := ACode;
  ErrorText := Format('ORA-%.5d: %s', [ACode, AText]);
  Result := Failed;
end;

{ one call to the server that takes a while: False when it was broken off or took longer than the limit }
function Call(AMilliseconds: Integer; out AAnswer: Integer): Boolean;
begin
  Inc(Trips);
  AAnswer := Done;
  Broken := False;
  Calling := True;
  var Start := GetTickCount64;
  while not Broken and (GetTickCount64 - Start < AMilliseconds) and ((Limit = 0) or (GetTickCount64 - Start < Limit)) do
    Sleep(1);
  Calling := False;
  if Broken then
    AAnswer := Fail(1013, 'user requested cancel of current operation')
  else
  if (Limit > 0) and (AMilliseconds >= Limit) then
    AAnswer := Fail(3156, 'OCI call timed out');
  Result := AAnswer = Done;
end;

function OCIHandleAlloc(AParent: Pointer; out AHandle: Pointer; AType: Cardinal; AExtra: NativeUInt; AMemory: Pointer): Integer;
begin
  AHandle := if AType = 4 then Pointer(TOciStatement.Create) else Pointer(TObject.Create);
  Result := Done;
end;

function OCIHandleFree(AHandle: Pointer; AType: Cardinal): Integer;
begin
  TObject(AHandle).Free;
  Result := Done;
end;

function OCIDescriptorAlloc(AParent: Pointer; out AHandle: Pointer; AType: Cardinal; AExtra: NativeUInt; AMemory: Pointer): Integer;
begin
  AHandle := if AType = 50 then Pointer(TOciLocator.Create) else Pointer(TObject.Create);
  Result := Done;
end;

function OCIEnvNlsCreate(out AHandle: Pointer; AMode: Cardinal; AContext, AAlloc, ARealloc, AFree: Pointer;
  AExtra: NativeUInt; AMemory: Pointer; ACharset, ANationalCharset: Word): Integer;
begin
  AHandle := TObject.Create;
  Result := Done;
end;

function OCIServerVersion(AHandle, AError, ABuffer: Pointer; ASize: Cardinal; AType: Byte): Integer;
const
  Banner: PWideChar = 'Oracle Database 19c Enterprise Edition Release 19.0.0.0.0';
begin
  Move(Banner^, ABuffer^, (StrLen(Banner) + 1) * SizeOf(WideChar));
  Result := Done;
end;

{ connecting, ending a transaction, asking whether it lives }
function Answered: Integer;
begin
  Call(0, Result);
end;

function Accepted: Integer;
begin
  Result := Done;
end;

function OCIAttrSet(AHandle: Pointer; AType: Cardinal; AValue: PInteger; ASize, AAttribute: Cardinal; AError: Pointer): Integer;
begin
  Result := Done;
  if (AType = 4) and (AAttribute = 11) then
    TOciStatement(AHandle).Ahead := AValue^
  else
  if (AType = 4) and (AAttribute = 13) then
    TOciStatement(AHandle).Memory := AValue^
  else
  if (AType = 3) and (AAttribute = 531) then
    Limit := AValue^;
end;

function OCIAttrGet(AHandle: Pointer; AType: Cardinal; AValue: Pointer; ASize: PCardinal; AAttribute: Cardinal; AError: Pointer): Integer;
begin
  Result := Done;
  if AType = 4 then
  begin
    var Statement := TOciStatement(AHandle);
    case AAttribute of
      { rows, columns, statement type, parameters }
      9: PCardinal(AValue)^ := if Statement.IsSelect then 0 else 1;
      18: PCardinal(AValue)^ := Length(Statement.Types);
      24: PWord(AValue)^ := if Statement.IsSelect then 1 else 4;
      190: PCardinal(AValue)^ := 0;
    end;
    Exit;
  end;

  var Column := TOciColumn(AHandle);
  case AAttribute of
    2: PWord(AValue)^ := Column.OciType;
    4:
      begin
        PPointer(AValue)^ := PWideChar(Column.Name);
        ASize^ := Length(Column.Name) * SizeOf(WideChar);
      end;
    5: PSmallInt(AValue)^ := Column.Precision;
    6: PShortInt(AValue)^ := Column.Scale;
  end;
end;

function OCIStmtPrepare(AStatement: TOciStatement; AError: Pointer; AText: PWideChar; ALength, ASyntax, AMode: Cardinal): Integer;
begin
  Result := Done;
  SetString(AStatement.Text, AText, ALength div SizeOf(WideChar));
  var Words := AStatement.Text.Trim.ToLower.Split([' ']);
  AStatement.IsSelect := Words[0] = 'select';
  AStatement.Ahead := 1;
  AStatement.Counted := -1;
  AStatement.RowBytes := 20;
  if not AStatement.IsSelect then
    Exit;

  AStatement.Types := [NumberType, TextType];
  AStatement.RowCount := 300;
  if AStatement.Text.Contains('FROM ALL_OBJECTS') then
  begin
    AStatement.Types := [NumberType];
    AStatement.RowCount := 1;
    AStatement.Counted := 0;
    { HR.PAY: in the schema HR }
    for var Known in Objects do
    begin
      var Point := Known.IndexOf('.');
      if AStatement.Text.Contains('OBJECT_NAME = ''' + Known.Substring(Point + 1) + '''') and
        (if Point < 0 then not AStatement.Text.Contains('OWNER = ')
         else AStatement.Text.Contains('OWNER = ''' + Known.Substring(0, Point) + '''')) then
        AStatement.Counted := 1;
    end;
    Exit;
  end;
  { a name cannot begin with _ and a star stands alone }
  if AStatement.Text.StartsWith('SELECT *, ROWID AS _rowid_') then
    AStatement.ErrorNumber := 911;
  if AStatement.Text.StartsWith('SELECT * FROM "') then
  begin
    AStatement.ColumnNames := TableColumns;
    SetLength(AStatement.Types, Length(TableColumns));
    for var I := 0 to High(TableColumns) do
      AStatement.Types[I] := TextType;
    AStatement.RowCount := if AStatement.Text.Contains('WHERE 1 = 0') then 0 else 1;
    Exit;
  end;
  if AStatement.Text.Contains('FROM ALL_TAB_IDENTITY_COLS') or
    ((KeyColumns <> nil) and AStatement.Text.Contains('FROM ALL_CONSTRAINTS c JOIN ALL_CONS_COLUMNS')) then
  begin
    AStatement.Listed := if AStatement.Text.Contains('IDENTITY') then IdentityColumns else KeyColumns;
    AStatement.Types := [TextType];
    AStatement.RowCount := Length(AStatement.Listed);
    if AStatement.Listed = nil then
      AStatement.ErrorNumber := 942;
    Exit;
  end;
  if AStatement.Text.Contains('FROM ALL_TAB_COLS') or AStatement.Text.Contains('FROM ALL_CONS_COLUMNS') then
  begin
    AStatement.Names := AStatement.Text.Substring(7, AStatement.Text.IndexOf(' FROM ') - 7).Split([', ']);
    SetLength(AStatement.Types, Length(AStatement.Names));
    for var I := 0 to High(AStatement.Names) do
      AStatement.Types[I] := if AStatement.Names[I] = 'c.DATA_DEFAULT' then LongType else TextType;
    AStatement.RowCount := if AStatement.Names[0] = 'cc.COLUMN_NAME' then 1 else if AStatement.Text.Contains('DEFAULT_LENGTH > 0') then 2 else 101;
    Exit;
  end;
  if Words[1].StartsWith('dbms_lob.') or Words[1].StartsWith('"') then
  begin
    var Row := AStatement.Text.Substring(AStatement.Text.LastIndexOf(' = ') + 4, 4);
    var IsSize := Words[1].StartsWith('dbms_lob.getlength');
    var IsWhole := Words[1].StartsWith('"');
    AStatement.Types := [if IsSize then NumberType else if Words[1] = '"words"' then TextType else if IsWhole then BlobType else BytesType];
    AStatement.RowCount := if MatchStr(Row, ['GOOD', 'HALF', 'NONE', 'HUGE']) then 1 else 0;
    AStatement.PartSize := if Row = 'NONE' then -1 else if Row = 'HUGE' then 300 * 1024 * 1024 else 40000;
    AStatement.PartGiven := if Row = 'HALF' then 20000 else AStatement.PartSize;
    if Row = 'BADR' then
      AStatement.ErrorNumber := 1410;
    if not IsSize and not IsWhole and (Row <> 'NONE') then
    begin
      { select dbms_lob.substr("photo", 32767, 1) from }
      var Wanted := Words[2].TrimRight([',']).ToInteger;
      var First := Words[3].TrimRight([')']).ToInteger;
      if (Wanted > 2000) and (AStatement.ErrorNumber = 0) then
        AStatement.ErrorNumber := 6502;
      AStatement.PartStart := First - 1;
      if (Row = 'HALF') and (First > 1) then
        AStatement.RowCount := 0;
      AStatement.PartSize := if Row = 'HUGE' then Wanted else 40000 - First + 1;
      if AStatement.PartSize > Wanted then
        AStatement.PartSize := Wanted;
    end;
    Exit;
  end;
  if Length(Words) = 3 then
    AStatement.RowCount := StrToIntDef(Words[2], 300);
  case Words[1] of
    'rows': ;
    'wide': AStatement.RowBytes := 100000;
    'slow': AStatement.RowMilliseconds := 20;
    'stuck': AStatement.RowMilliseconds := 5000;
    'dividing': AStatement.FailsAtEnd := True;
    'blob': AStatement.Types := [NumberType, BlobType];
    'objects': AStatement.Types := [NumberType, NamedType];
    'cursors': AStatement.Types := [CursorType];
    'rounded': AStatement.Types := [NumberType];
    'digits': AStatement.Types := [NumberType, NumberType, NumberType];
    'endless':
      begin
        AStatement.RowCount := MaxInt;
        AStatement.RowMilliseconds := 1;
      end;
  else
    SetLength(AStatement.Types, 20);
    for var I := 0 to 19 do
      AStatement.Types[I] := TextType;
  end;
end;

function OCIStmtExecute(AService: Pointer; AStatement: TOciStatement; AError: Pointer; ACount, AOffset: Cardinal;
  AIn, AOut: Pointer; AMode: Cardinal): Integer;
begin
  Statements := Statements + AStatement.Text + sLineBreak;
  AStatement.Given := 0;
  AStatement.Sent := 0;
  if AStatement.IsSelect then
  begin
    MostRows := 0;
    MemoryLimit := AStatement.Memory;
  end;
  Call(0, Result);
  if (Result = Done) and (AStatement.ErrorNumber <> 0) then
    Result := Fail(AStatement.ErrorNumber, if AStatement.ErrorNumber = 1410 then 'invalid ROWID' else if AStatement.ErrorNumber = 911 then 'invalid character' else 'PL/SQL: numeric or value error: raw variable length too long');
end;

function OCIParamGet(AStatement: TOciStatement; AType: Cardinal; AError: Pointer; out AColumn: Pointer; APosition: Cardinal): Integer;
begin
  var Column := TOciColumn.Create;
  Column.Name := if AStatement.ColumnNames <> nil then AStatement.ColumnNames[APosition - 1] else 'C' + IntToStr(APosition);
  Column.OciType := AStatement.Types[APosition - 1];
  if AStatement.Text.StartsWith('select rounded') then
  begin
    Column.Precision := 5;
    Column.Scale := -2;
  end;
  if AStatement.Text.StartsWith('select digits') then
  begin
    Column.Precision := if APosition = 1 then 20 else if APosition = 2 then 12 else 0;
    Column.Scale := if APosition = 3 then -127 else 2;
  end;
  AColumn := Column;
  Result := Done;
end;

function OCIDefineByPos(AStatement: TOciStatement; out ADefine: Pointer; AError: Pointer; APosition: Cardinal; ABuffer: Pointer;
  ASize: Integer; AType: Word; AIndicator: PSmallInt; ALength, ACode: Pointer; AMode: Cardinal): Integer;
begin
  ADefine := nil;
  { OCI_DYNAMIC_FETCH }
  if AMode = 2 then
  begin
    var Define := TOciDefine.Create;
    Define.Statement := AStatement;
    Define.Position := APosition - 1;
    ADefine := Define;
  end;
  SetLength(AStatement.Places, Length(AStatement.Types));
  SetLength(AStatement.Contexts, Length(AStatement.Types));
  SetLength(AStatement.Buffers, Length(AStatement.Types));
  SetLength(AStatement.Indicators, Length(AStatement.Types));
  SetLength(AStatement.Lengths, Length(AStatement.Types));
  AStatement.Lengths[APosition - 1] := PWord(ALength);
  AStatement.Buffers[APosition - 1] := ABuffer;
  AStatement.Indicators[APosition - 1] := AIndicator;
  Result := Done;
end;

function OCIDefineDynamic(ADefine: TOciDefine; AError, AContext: Pointer; APlace: TAskPlace): Integer;
begin
  ADefine.Statement.Places[ADefine.Position] := APlace;
  ADefine.Statement.Contexts[ADefine.Position] := AContext;
  ADefine.Free;
  Result := Done;
end;

{ a value of the dictionary; empty: null }
function DictionaryValue(AStatement: TOciStatement; const AName: string): string;
begin
  Result := '';
  var Number := AStatement.Given + 1;
  if AStatement.RowCount = 2 then
    Number := if AStatement.Given = 0 then 3 else 50;
  var HasDefault := (Number = 3) or (Number = 50);
  case AName of
    'c.COLUMN_NAME', 'cc.COLUMN_NAME': Result := 'COL' + IntToStr(Number);
    'c.DATA_TYPE': Result := 'NUMBER';
    'c.NULLABLE': Result := if Number = 1 then 'N' else 'Y';
    'c.DATA_DEFAULT': Result := if HasDefault then IntToStr(Number) + ' ' else '';
    'c.DEFAULT_LENGTH': Result := if HasDefault then '3' else '';
    'c.DEFERRABLE': Result := 'NOT DEFERRABLE';
    'c.VIRTUAL_COLUMN', 'c.IDENTITY_COLUMN': Result := 'NO';
  end;
end;

procedure FillPart(ABuffer: PByte; AStart, ACount: Int64);
begin
  for var I: Int64 := 0 to ACount - 1 do
    ABuffer[I] := Byte((AStart + I) mod 251);
end;

function OCILobGetLength2(AService, AError: Pointer; ALocator: TOciLocator; ALength: PInt64): Integer;
begin
  if Call(0, Result) then
    ALength^ := ALocator.Size;
end;

{ of a BLOB: the amount is in bytes, the offset from 1 }
function OCILobRead2(AService, AError: Pointer; ALocator: TOciLocator; ABytes, AChars: PInt64; AOffset: Int64; ABuffer: PByte;
  ABufferSize: Int64; APiece: Byte; AContext, ACallback: Pointer; ACharset: Word; AForm: Byte): Integer;
begin
  if not Call(0, Result) then
    Exit;
  var Count := ABytes^;
  if Count > ABufferSize then
    Count := ABufferSize;
  if Count > ALocator.Given - AOffset + 1 then
    Count := ALocator.Given - AOffset + 1;
  if Count < 0 then
    Count := 0;
  FillPart(ABuffer, AOffset - 1, Count);
  ABytes^ := Count;
end;

function OCIStmtFetch2(AStatement: TOciStatement; AError: Pointer; ARows: Cardinal; AOrientation: Word; AOffset: Integer;
  AMode: Cardinal): Integer;
begin
  if AStatement.Given = AStatement.Sent then
  begin
    if AStatement.Sent = AStatement.RowCount then
    begin
      Call(0, Result);
      if Result = Done then
        Result := if AStatement.FailsAtEnd then Fail(1476, 'divisor is equal to zero') else NoData;
      Exit;
    end;
    { the row asked for, and those read ahead }
    var Ahead := if AStatement.CanReadAhead then AStatement.Ahead else 0;
    if AStatement.Memory > 0 then
    begin
      var Room := AStatement.Memory div AStatement.RowBytes;
      if (Ahead = 0) or (Room < Ahead) then
        Ahead := Room;
    end;
    if not AStatement.CanReadAhead then
      Ahead := 0;
    var Count := 1 + Ahead;
    if Count > AStatement.RowCount - AStatement.Sent then
      Count := AStatement.RowCount - AStatement.Sent;
    if not Call(Count * AStatement.RowMilliseconds, Result) then
      Exit;
    AStatement.Sent := AStatement.Sent + Count;
    if Count > MostRows then
      MostRows := Count;
  end;

  for var I := 0 to High(AStatement.Types) do
    case AStatement.Types[I] of
      NamedType, CursorType: Exit(Fail(932, 'inconsistent datatypes: expected CHAR got ADT'));
      BlobType:
        begin
          AStatement.Indicators[I]^ := if AStatement.PartSize <= 0 then -1 else 0;
          var Locator := TOciLocator(PPointer(AStatement.Buffers[I])^);
          Locator.Size := AStatement.PartSize;
          Locator.Given := AStatement.PartGiven;
        end;
      LongType:
        begin
          var Place: Pointer;
          var Length: PCardinal;
          var Piece: Byte := 0;
          var Indicator: PSmallInt;
          var Code: PWord;
          AStatement.Places[I](AStatement.Contexts[I], nil, 0, Place, Length, @Piece, Indicator, Code);
          var Value := UnicodeString(DictionaryValue(AStatement, AStatement.Names[I]));
          Indicator^ := if Value = '' then -1 else 0;
          Length^ := Value.Length * SizeOf(WideChar);
          Move(PWideChar(Value)^, Place^, Length^);
        end;
      BytesType:
        begin
          AStatement.Indicators[I]^ := if AStatement.PartSize < 0 then -1 else 0;
          AStatement.Lengths[I]^ := if AStatement.PartSize < 0 then 0 else AStatement.PartSize;
          if AStatement.PartSize > 0 then
            FillPart(AStatement.Buffers[I], AStatement.PartStart, AStatement.PartSize);
        end;
    else
      var Value := UnicodeString(if AStatement.Listed <> nil then AStatement.Listed[AStatement.Given] else if AStatement.Names <> nil then DictionaryValue(AStatement, AStatement.Names[I]) else
        IntToStr(if AStatement.Counted >= 0 then AStatement.Counted else if AStatement.PartSize > 0 then AStatement.PartSize else AStatement.Given + 1));
      Move(PWideChar(Value)^, AStatement.Buffers[I]^, (Length(Value) + 1) * SizeOf(WideChar));
      AStatement.Indicators[I]^ := if (AStatement.PartSize < 0) or (Value = '') then -1 else 0;
    end;
  Inc(AStatement.Given);
  Result := Done;
end;

function OCIErrorGet(AHandle: Pointer; ARecord: Cardinal; AState: Pointer; out ACode: Integer; ABuffer: Pointer; ASize, AType: Cardinal): Integer;
begin
  ACode := ErrorCode;
  Move(PWideChar(ErrorText)^, ABuffer^, (Length(ErrorText) + 1) * SizeOf(WideChar));
  Result := Done;
end;

function OCIBreak(AHandle, AError: Pointer): Integer;
begin
  if Calling then
    Broken := True;
  Result := Done;
end;

function Missing: Integer;
begin
  Result := Fail(3127, 'this function is not in the stand-in');
end;

function TakeTrips: Integer;
begin
  Result := Trips;
  Trips := 0;
end;

function FunctionOf(const AName: string): Pointer;
begin
  Result := nil;
  case AName of
    'OCIHandleAlloc': Result := @OCIHandleAlloc;
    'OCIHandleFree', 'OCIDescriptorFree': Result := @OCIHandleFree;
    'OCIDescriptorAlloc': Result := @OCIDescriptorAlloc;
    'OCIEnvNlsCreate': Result := @OCIEnvNlsCreate;
    'OCIServerVersion': Result := @OCIServerVersion;
    'OCIServerAttach', 'OCISessionBegin', 'OCISessionEnd', 'OCIPing', 'OCITransCommit', 'OCITransRollback':
      Result := @Answered;
    'OCIServerDetach', 'OCIReset', 'OCIBindByPos': Result := @Accepted;
    'OCIAttrSet': Result := @OCIAttrSet;
    'OCIAttrGet': Result := @OCIAttrGet;
    'OCIStmtPrepare': Result := @OCIStmtPrepare;
    'OCIStmtExecute': Result := @OCIStmtExecute;
    'OCIStmtFetch2': Result := @OCIStmtFetch2;
    'OCIParamGet': Result := @OCIParamGet;
    'OCIDefineByPos': Result := @OCIDefineByPos;
    'OCIDefineDynamic': Result := @OCIDefineDynamic;
    'OCILobGetLength2': Result := @OCILobGetLength2;
    'OCILobRead2': Result := @OCILobRead2;
    'OCIErrorGet': Result := @OCIErrorGet;
    'OCIBreak': Result := @OCIBreak;
  end;
end;

type
  { one library in the table of delay-loaded functions; all are offsets from the start of the module }
  PDelayed = ^TDelayed;
  TDelayed = packed record
    Attributes, LibraryName, Module, Addresses, Names, Bound, Unload, Stamp: Cardinal;
  end;

function InstallStandIn: string;
begin
  Result := '';
  var Module := LoadLibrary('lumioracle.dll');
  if Module = 0 then
    Exit('lumioracle.dll is not there');

  var Base: PByte := PByte(Module);
  var Headers := Base + PInteger(Base + $3C)^;
  { data directory 13 of a 64-bit image }
  var Delayed := PDelayed(Base + PCardinal(Headers + 24 + 112 + 13 * 8)^);
  var Names := PNativeUInt(Base + Delayed.Names);
  var Addresses := PPointer(Base + Delayed.Addresses);
  while Names^ <> 0 do
  begin
    { two bytes of a hint, then the name }
    var Name := string(PAnsiChar(Base + Names^ + 2));
    var Address := FunctionOf(Name);
    if Address = nil then
    begin
      Result := Result + ' ' + Name;
      Address := @Missing;
    end;
    var Protection: DWORD;
    VirtualProtect(Addresses, SizeOf(Pointer), PAGE_READWRITE, Protection);
    Addresses^ := Address;
    Inc(Names);
    Inc(Addresses);
  end;
end;

end.
