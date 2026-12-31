/// <summary>
///   Firebird IDatabaseConnection implementation. Wraps TFirebirdDatabase.
/// </summary>
unit Data.Sql.Firebird.Connection;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Provider,
  Data.Sql.QueryResult,
  Data.Sql.Connection.Base,
  Data.Sql.Firebird.Types,
  Data.Sql.Firebird.Link,
  Data.Sql.Firebird.Statement,
  Data.Sql.Firebird.Database;
{$ENDREGION}

type
  /// <summary>Firebird IQueryResult implementation (for simple queries)</summary>
  TFirebirdQueryResult = class(TBaseQueryResult)
  end;

  /// <summary>Firebird IDatabaseConnection implementation.</summary>
  /// <remarks>
  ///   The server runs nothing outside a transaction: without BeginTransaction each statement has its own, which is
  ///   committed when it succeeds. A statement that fails leaves the transaction of the program as it was.
  /// </remarks>
  TFirebirdConnection = class(TBaseConnection, IDatabaseConnection, IDbDetachable, IDbInsertReturning)
  private type
    { which BLOBs a result keeps the bytes of: all, all but the large ones whose row can be found again, all but the large }
    TBlobKeep = (bkAll, bkUnlessFoundAgain, bkBySize);
    { a running statement and where its BLOBs come from }
    TRunning = record
      Statement: TFirebirdStatement;
      Columns: TArray<TResultColumn>;
      Keep: TBlobKeep;
      { the column that holds RDB$DB_KEY; -1 = none }
      KeyColumn: Integer;
      Table: string;
      Sources: TArray<string>;
    end;
  private
    FDatabase: TFirebirdDatabase;
    FOwnsDatabase: Boolean;
    FCursor: TRunning;
    { the transaction of the cursor when it has one of its own }
    FCursorTransaction: UInt32;
    procedure CheckOpen;
    function Prepared(ATransaction: UInt32; const ASQL: string; AFindsRows: Boolean; AKeep: TBlobKeep): TRunning;
    procedure ReadRow(const ARunning: TRunning; AResult: TQueryResult);
    function KeyOf(const ARunning: TRunning): string;
    function ReadPage(AResult: TQueryResult; AMaxRows: Integer): Boolean;
    function PlainText(AStatement: TFirebirdStatement; AColumn: Integer): string;
    { runs a statement in the transaction of the program or in one of its own, and gives it to AUse }
    procedure Run(const ASQL: string; const AParams: TArray<TParamValue>; const AUse: TProc<TFirebirdStatement>);
    function RunAll(const ASQL, ANumbered: string; const AParams: TArray<TParamValue>): TQueryResult;
    function FirstValue(const ASQL: string): string;
    procedure ReadCell(const ATable, AColumn, ARowKey: string; const AUse: TProc<TFirebirdStatement>);
  protected
    { TBaseConnection hooks }
    function DoDatabaseConnected: Boolean; override;
    procedure DoDatabaseExecute(const ASQL: string); override;
    procedure DoDatabaseClose; override;
    procedure DoDatabaseInterrupt; override;
    procedure DoSetCommandTimeout(ATimeoutMs: Integer); override;
    function DoDatabaseBroken: Boolean; override;
    procedure StatementFailed(const ASQL, AMessage: string); override;
    function DoQuery(const ASQL: string): IQueryResult; override;
    function DoQueryInt(const ASQL: string): Int64; override;
    function DoQueryStr(const ASQL: string): string; override;
    function DoQueryResult(const ASQL: string): TQueryResult; overload; override;
    function DoQueryResult(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult; overload; override;
    function DoQueryResultPaged(const ASQL: string; AMaxRows: Integer): TQueryResult; override;
    function PingSQL: string; override;
    function InTransaction: Boolean; override;
  public
    constructor Create(ADatabase: TFirebirdDatabase; AOwnsDatabase: Boolean = False);
    destructor Destroy; override;
    /// <summary>Right before the provider releases the database: closes the cursor and forgets the database.</summary>
    procedure DetachDatabase;
    procedure Commit; override;
    procedure Rollback; override;

    /// <summary>The address of the database, without the password.</summary>
    function GetFilePath: string;
    /// <summary>Reads the next page of the open cursor; an empty successful result when there is none.</summary>
    /// <param name="AMaxRows">Maximum number of rows. 0 or less reads all remaining rows.</param>
    function FetchMore(AMaxRows: Integer): TQueryResult;
    procedure CloseCursor; override;
    /// <summary>Splits SQL into statements and runs them in order, up to the first that fails.</summary>
    function QueryMultiResult(const ASQL: string): TArray<TQueryResult>;
    /// <summary>An empty string: the server sends no messages.</summary>
    function DrainServerMessages: string;
    /// <summary>Reads a piece of a BLOB of the row with the given RDB$DB_KEY.</summary>
    /// <param name="ATable">The name as the dictionary has it: in capitals unless it was made in quotes.</param>
    /// <param name="AOffset">0-based byte offset.</param>
    /// <param name="ASize">Number of bytes; negative: to the end.</param>
    function ReadBlobChunk(const ATable, AColumn, ARowKey: string; AOffset, ASize: Int64): TBytes;
    /// <summary>The length of that BLOB in bytes; -1 when it is NULL.</summary>
    function GetBlobSize(const ATable, AColumn, ARowKey: string): Int64;
    { IDbInsertReturning }
    /// <summary>True: every supported server has INSERT ... RETURNING.</summary>
    function ReturnsInserted: Boolean;

    /// <summary>The database behind it, for what only Firebird has.</summary>
    property Database: TFirebirdDatabase read FDatabase;
  end;

implementation

{$REGION 'uses'}
uses
  Data.DB,
  System.Math,
  System.StrUtils,
  System.Diagnostics,
  System.Lang,
  System.Utils,
  Data.Sql.BlobLazy,
  Data.Sql.Connection.Common;
{$ENDREGION}

const
  KeyLength = 16;

{$REGION 'the database behind'}
constructor TFirebirdConnection.Create(ADatabase: TFirebirdDatabase; AOwnsDatabase: Boolean);
begin
  inherited Create;
  FDatabase := ADatabase;
  FOwnsDatabase := AOwnsDatabase;
end;

destructor TFirebirdConnection.Destroy;
begin
  CloseCursor;
  if FOwnsDatabase then
    FDatabase.Free;
  inherited;
end;

procedure TFirebirdConnection.DetachDatabase;
begin
  CloseCursor;
  if not FOwnsDatabase then
    FDatabase := nil;
end;

function TFirebirdConnection.DoDatabaseConnected: Boolean;
begin
  Result := (FDatabase <> nil) and FDatabase.Connected;
end;

procedure TFirebirdConnection.CheckOpen;
begin
  if not DoDatabaseConnected then
    raise EFirebirdError.Create(0, '', SRes(@SFirebirdNotOpen));
end;

procedure TFirebirdConnection.DoDatabaseExecute(const ASQL: string);
begin
  CheckOpen;
  FDatabase.Execute(ASQL);
end;

procedure TFirebirdConnection.DoDatabaseClose;
begin
  if FDatabase = nil then
    Exit;
  CloseCursor;
  FDatabase.Close;
end;

procedure TFirebirdConnection.DoDatabaseInterrupt;
begin
  if FDatabase <> nil then
    FDatabase.Interrupt;
end;

procedure TFirebirdConnection.DoSetCommandTimeout(ATimeoutMs: Integer);
begin
  if FDatabase <> nil then
    FDatabase.SetCommandTimeout(ATimeoutMs);
end;

function TFirebirdConnection.DoDatabaseBroken: Boolean;
begin
  Result := (FDatabase <> nil) and FDatabase.Broken;
end;

function TFirebirdConnection.GetFilePath: string;
begin
  Result := if FDatabase <> nil then FDatabase.ConnectionURI else '';
end;

function TFirebirdConnection.PingSQL: string;
begin
  Result := 'SELECT 1 FROM RDB$DATABASE';
end;

function TFirebirdConnection.DrainServerMessages: string;
begin
  Result := '';
end;

function TFirebirdConnection.ReturnsInserted: Boolean;
begin
  Result := True;
end;
{$ENDREGION}

{$REGION 'transactions'}
procedure TFirebirdConnection.StatementFailed(const ASQL, AMessage: string);
begin
  inherited;
  { a failed statement is undone alone; the transaction is gone only with the connection }
  if FTxWatched and DoDatabaseBroken then
    FTxLost := True;
end;

procedure TFirebirdConnection.Commit;
begin
  { a cursor does not outlive the transaction it reads in }
  if FCursorTransaction = 0 then
    CloseCursor;
  inherited;
end;

procedure TFirebirdConnection.Rollback;
begin
  if FCursorTransaction = 0 then
    CloseCursor;
  inherited;
end;

function TFirebirdConnection.InTransaction: Boolean;
begin
  Result := (inherited InTransaction) or ((FDatabase <> nil) and (FDatabase.Transaction <> 0));
end;
{$ENDREGION}

{$REGION 'running a statement'}
function TFirebirdConnection.Prepared(ATransaction: UInt32; const ASQL: string; AFindsRows: Boolean; AKeep: TBlobKeep): TRunning;

  function ColumnsOf(AStatement: TFirebirdStatement): TArray<TResultColumn>;
  begin
    SetLength(Result, Length(AStatement.Columns));
    for var I := 0 to High(Result) do
    begin
      Result[I] := FirebirdResultColumn(AStatement.Columns[I], FDatabase.Session.CharBytes);
      if Result[I].Name = '' then
        Result[I].Name := Format('col%d', [I]);
    end;
  end;

begin
  Result := Default(TRunning);
  Result.KeyColumn := -1;
  Result.Keep := AKeep;
  Result.Statement := TFirebirdStatement.Create(FDatabase.Session, ATransaction, ASQL);
  Result.Columns := ColumnsOf(Result.Statement);

  { the key of each row is asked for too when there is a BLOB to read later }
  if not AFindsRows or (FDatabase.Session.SqlDialect = 1) then
    Exit;
  var HasBlob := False;
  for var Column in Result.Statement.Columns do
    HasBlob := HasBlob or ((Column.SqlType = fbBlob) and Column.IsBinary);
  var Table: string;
  if not HasBlob or not IsSingleTableSelect(ASQL, Table) then
    Exit;

  { the reader gives the name as it is written; the dictionary has it in capitals unless it is in quotes }
  var IsQuoted := Pos('"' + Table.Replace('"', '""') + '"', ASQL) > 0;
  var WithKey := InjectColumnAfterSelect(ASQL, 'RDB$DB_KEY', '"' + ROWID_HIDDEN_COL + '"');
  { an asterisk stands alone here: "select *, x" is an error, "select t.*, x" is none }
  var Star := Pos('*', WithKey);
  if (Star > 0) and SameText(Copy(WithKey, 1, Star - 1).Trim, 'select') then
    Insert((if IsQuoted then '"' + Table.Replace('"', '""') + '"' else Table) + '.', WithKey, Star);

  var Second: TFirebirdStatement;
  try
    Second := TFirebirdStatement.Create(FDatabase.Session, ATransaction, WithKey);
  except
    on E: EFirebirdError do
    begin
      { a view without a key, an alias for the table: the bytes are kept instead }
      if FDatabase.Broken or (E.GdsCode = gdsCancelled) then
      begin
        Result.Statement.Free;
        raise;
      end;
      Exit;
    end;
  end;
  Result.Statement.Free;
  Result.Statement := Second;
  Result.Columns := ColumnsOf(Second);
  Result.KeyColumn := High(Result.Columns);
  Result.Table := if IsQuoted then Table else UpperCase(Table);
  Result.Sources := SourceColumns(ASQL, Result.Columns, Result.KeyColumn, ncUpper);
end;

function HexText(const ABytes: TBytes): string;
begin
  Result := '';
  for var Each in ABytes do
    Result := Result + IntToHex(Each, 2);
end;

function TFirebirdConnection.KeyOf(const ARunning: TRunning): string;
begin
  Result := '';
  if (ARunning.KeyColumn >= 0) and not ARunning.Statement.IsNull(ARunning.KeyColumn) then
    Result := HexText(ARunning.Statement.Bytes(ARunning.KeyColumn));
end;

function TFirebirdConnection.PlainText(AStatement: TFirebirdStatement; AColumn: Integer): string;
begin
  var Column := AStatement.Columns[AColumn];
  if AStatement.IsNull(AColumn) then
    Result := NULL_MARKER
  else
  if Column.IsBinary then
    Result := if Column.SqlType = fbBlob then '(BLOB)' else HexText(AStatement.Bytes(AColumn))
  else
  if Column.SqlType = fbBlob then
  begin
    var Bytes := FDatabase.Session.ReadBlob(AStatement.Transaction, AStatement.BlobId(AColumn), 0, -1);
    Result := FDatabase.Session.Decode(PByte(Bytes), Length(Bytes), Column.Charset);
  end
  else
    Result := AStatement.Text(AColumn);
end;

procedure TFirebirdConnection.ReadRow(const ARunning: TRunning; AResult: TQueryResult);
begin
  var Statement := ARunning.Statement;
  var Row: TArray<string> := nil;
  SetLength(Row, Length(ARunning.Columns));
  for var I := 0 to High(Row) do
  begin
    var Column := Statement.Columns[I];
    if I = ARunning.KeyColumn then
      Row[I] := KeyOf(ARunning)
    else
    if Statement.IsNull(I) or not Column.IsBinary then
      Row[I] := PlainText(Statement, I)
    else
    begin
      var Blob := Default(TSqlBlobData);
      Blob.Row := AResult.Rows.Count;
      Blob.Col := I;
      if Column.SqlType <> fbBlob then
      begin
        Blob.Data := Statement.Bytes(I);
        Blob.Size := Length(Blob.Data);
      end
      else
      begin
        if (ARunning.KeyColumn >= 0) and (ARunning.Sources[I] <> '') then
        begin
          Blob.RowKey := KeyOf(ARunning);
          Blob.SourceTable := ARunning.Table;
          Blob.SourceColumn := ARunning.Sources[I];
        end;
        var Id := Statement.BlobId(I);
        { the length costs a question of its own: asked only when the bytes may stay behind }
        var Size: Int64 := -1;
        if ARunning.Keep <> bkAll then
          Size := FDatabase.Session.BlobLength(Statement.Transaction, Id);
        if (Size < 0) or ((ARunning.Keep = bkUnlessFoundAgain) and KeepsBlobBytes(Size, Blob.RowKey)) or
          ((ARunning.Keep = bkBySize) and KeepsBlobBytes(Size)) then
        begin
          Blob.Data := FDatabase.Session.ReadBlob(Statement.Transaction, Id, 0, -1);
          Size := Length(Blob.Data);
        end;
        Blob.Size := Min(Size, Int64(MaxInt));
      end;
      Row[I] := if Blob.Size = 0 then '(BLOB)' else Format('(BLOB %s)', [FormatHumanBytes(Blob.Size)]);
      if Blob.Size > 0 then
        AResult.BlobList.Add(Blob);
    end;
  end;
  AResult.Rows.Add(Row);
end;

{ whether the first word is that of a statement that only reads: it has no count to ask for }
function IsSelectText(const ASQL: string): Boolean;
begin
  var Words := LeadingWords(ASQL, 1);
  Result := (Words = nil) or (Words[0] = 'SELECT');
end;

{ 5.0 aside, UPDATE and DELETE ... RETURNING give one row of NULLs when they found none to change }
function GaveNoRow(AStatement: TFirebirdStatement; const ASQL: string; out AChanges: Int64): Boolean;
begin
  AChanges := AStatement.Affected;
  var Words := LeadingWords(ASQL, 1);
  Result := (AStatement.Columns <> nil) and (AChanges = 0) and (Words <> nil) and
    MatchStr(Words[0], ['INSERT', 'UPDATE', 'DELETE', 'MERGE']);
end;

function TFirebirdConnection.RunAll(const ASQL, ANumbered: string; const AParams: TArray<TParamValue>): TQueryResult;
begin
  CloseCursor;
  Result := TQueryResult.Create;
  var Watch := TStopwatch.StartNew;
  try
    try
      try
        CheckOpen;
        FDatabase.Session.Renew;
        var IsOwn: Boolean;
        var Transaction := FDatabase.Enlist(IsOwn);
        var IsDone := False;
        try
          var Running := Prepared(Transaction, ANumbered, AParams = nil, if AParams = nil then bkUnlessFoundAgain else bkAll);
          try
            Result.Columns := Running.Columns;
            Result.IsSelect := Running.Columns <> nil;
            Running.Statement.Execute(AParams);
            var Changes: Int64 := 0;
            var IsEmpty := (Running.Statement.Kind = fbExecProcedure) and GaveNoRow(Running.Statement, ASQL, Changes);
            if not IsEmpty then
              while Running.Statement.Next do
                ReadRow(Running, Result);
            { of a statement that gives its rows one by one the count is known at the end }
            if (Running.Statement.Kind <> fbExecProcedure) and not IsSelectText(ASQL) then
              Changes := Running.Statement.Affected;
            Result.Changes := Changes;
          finally
            Running.Statement.Free;
          end;
          IsDone := True;
        finally
          if IsOwn then
            FDatabase.Finish(Transaction, IsDone);
        end;
        Result.Success := True;
      except
        on E: EFirebirdError do
        begin
          Result.ErrorMessage := E.Message;
          Result.SqlState := E.SqlState;
        end;
      end;
    except
      Result.Free;
      raise;
    end;
  finally
    { a DDL statement that failed may have done a part }
    if (FDatabase <> nil) and TConnectionCommon.IsDDLStatement(ASQL) then
      FDatabase.InvalidateSchemaCache;
  end;
  Result.ElapsedMs := Watch.Elapsed.TotalMilliseconds;
end;

function TFirebirdConnection.DoQueryResult(const ASQL: string): TQueryResult;
begin
  { these three are no statements for the server's prepare }
  var Words := LeadingWords(ASQL, 2);
  if (Words <> nil) and (((Words[0] = 'BEGIN') and (Length(Words) = 1)) or (Words[0] = 'COMMIT') or IsFullRollback(ASQL)) then
  begin
    CloseCursor;
    Result := TQueryResult.Create;
    try
      DoDatabaseExecute(ASQL);
      Result.Success := True;
    except
      on E: EFirebirdError do
      begin
        Result.ErrorMessage := E.Message;
        Result.SqlState := E.SqlState;
      end;
    end;
    Exit;
  end;
  Result := RunAll(ASQL, ASQL, nil);
end;

function TFirebirdConnection.DoQueryResult(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult;
begin
  if AParams = nil then
    Exit(DoQueryResult(ASQL));
  var Ordered: TArray<TParamValue>;
  var Numbered := TConnectionCommon.ReplaceNamedParams(ASQL, AParams, Ordered);
  Result := RunAll(ASQL, Numbered, Ordered);
end;

procedure TFirebirdConnection.Run(const ASQL: string; const AParams: TArray<TParamValue>; const AUse: TProc<TFirebirdStatement>);
begin
  CheckOpen;
  FDatabase.Session.Renew;
  var IsOwn: Boolean;
  var Transaction := FDatabase.Enlist(IsOwn);
  var IsDone := False;
  try
    var Statement := TFirebirdStatement.Create(FDatabase.Session, Transaction, ASQL);
    try
      Statement.Execute(AParams);
      AUse(Statement);
    finally
      Statement.Free;
    end;
    IsDone := True;
  finally
    if IsOwn then
      FDatabase.Finish(Transaction, IsDone);
  end;
end;

function KindOf(const AVar: TFirebirdVar): TColumnKind;
begin
  Result := case AVar.SqlType of
    fbShort, fbLong, fbInt64, fbInt128: if AVar.Scale < 0 then ckFloat else ckInteger;
    fbFloat, fbDouble, fbDecFloat16, fbDecFloat34: ckFloat;
    fbDate, fbTimestamp, fbTimestampZone, fbTimestampZoneEx: ckDate;
    else if AVar.IsBinary then ckBlob else ckText;
end;

function TFirebirdConnection.DoQuery(const ASQL: string): IQueryResult;
begin
  CloseCursor;
  var Answer := TFirebirdQueryResult.Create;
  Result := Answer;
  var Watch := TStopwatch.StartNew;
  try
    Run(ASQL, nil,
      procedure(AStatement: TFirebirdStatement)
      begin
        var Count := Length(AStatement.Columns);
        Answer.FIsSelect := Count > 0;
        SetLength(Answer.FColumns, Count);
        SetLength(Answer.FColumnKinds, Count);
        for var I := 0 to Count - 1 do
        begin
          Answer.FColumns[I] := AStatement.Columns[I].Name;
          Answer.FColumnKinds[I] := KindOf(AStatement.Columns[I]);
        end;
        while AStatement.Next do
        begin
          var Row: TArray<string> := nil;
          SetLength(Row, Count);
          for var I := 0 to Count - 1 do
            Row[I] := PlainText(AStatement, I);
          Answer.FRows.Add(Row);
        end;
        if not IsSelectText(ASQL) then
          Answer.FChanges := AStatement.Affected;
      end);
    Answer.FSuccess := True;
  except
    on E: EFirebirdError do
    begin
      Answer.FErrorMessage := E.Message;
      Answer.FErrorCode := E.GdsCode;
      Answer.FSqlState := E.SqlState;
    end;
  end;
  if (FDatabase <> nil) and TConnectionCommon.IsDDLStatement(ASQL) then
    FDatabase.InvalidateSchemaCache;
  Answer.FElapsedMs := Watch.Elapsed.TotalMilliseconds;
end;

function TFirebirdConnection.FirstValue(const ASQL: string): string;
begin
  CloseCursor;
  var Value := NULL_MARKER;
  try
    Run(ASQL, nil,
      procedure(AStatement: TFirebirdStatement)
      begin
        if AStatement.Next then
          Value := PlainText(AStatement, 0);
      end);
  except
    on E: EFirebirdError do
      TConnectionCommon.QueryFailed(E.Message, ASQL);
  end;
  Result := if Value = NULL_MARKER then '' else Value;
end;

function TFirebirdConnection.DoQueryInt(const ASQL: string): Int64;
begin
  var Value := FirstValue(ASQL);
  if Value = 'true' then
    Exit(1);
  { a number with decimals loses them, as with the other databases }
  var Point := Pos('.', Value);
  if Point > 0 then
    SetLength(Value, Point - 1);
  Result := StrToInt64Def(Value, 0);
end;

function TFirebirdConnection.DoQueryStr(const ASQL: string): string;
begin
  Result := FirstValue(ASQL);
end;
{$ENDREGION}

{$REGION 'pages'}
function TFirebirdConnection.ReadPage(AResult: TQueryResult; AMaxRows: Integer): Boolean;
begin
  Result := False;
  while FCursor.Statement.Next do
  begin
    ReadRow(FCursor, AResult);
    if (AMaxRows > 0) and (AResult.Rows.Count >= AMaxRows) then
      Exit(True);
  end;
end;

function TFirebirdConnection.DoQueryResultPaged(const ASQL: string; AMaxRows: Integer): TQueryResult;
begin
  CloseCursor;
  Result := TQueryResult.Create;
  var Watch := TStopwatch.StartNew;
  try
    try
      CheckOpen;
      FDatabase.Session.Renew;
      var IsOwn: Boolean;
      var Transaction := FDatabase.Enlist(IsOwn);
      if IsOwn then
        FCursorTransaction := Transaction;
      FCursor := Prepared(Transaction, ASQL, False, bkBySize);
      Result.Columns := FCursor.Columns;
      Result.IsSelect := FCursor.Columns <> nil;
      FCursor.Statement.Execute(nil);
      Result.HasMore := ReadPage(Result, AMaxRows);
      if not IsSelectText(ASQL) then
        Result.Changes := FCursor.Statement.Affected;

      { something else than a query is finished here, with its error if it has one }
      if not Result.HasMore then
      begin
        FreeAndNil(FCursor.Statement);
        FCursorTransaction := 0;
        if IsOwn then
          FDatabase.Finish(Transaction, True);
      end;
      Result.Success := True;
    except
      on E: EFirebirdError do
      begin
        Result.ErrorMessage := E.Message;
        Result.SqlState := E.SqlState;
        Result.HasMore := False;
        var Failed := FCursorTransaction;
        FCursorTransaction := 0;
        CloseCursor;
        if Failed <> 0 then
          FDatabase.Finish(Failed, False);
      end;
    end;
  except
    CloseCursor;
    Result.Free;
    raise;
  end;
  if (FDatabase <> nil) and TConnectionCommon.IsDDLStatement(ASQL) then
    FDatabase.InvalidateSchemaCache;
  Result.ElapsedMs := Watch.Elapsed.TotalMilliseconds;
end;

function TFirebirdConnection.FetchMore(AMaxRows: Integer): TQueryResult;
begin
  Result := TQueryResult.Create;
  if FCursor.Statement = nil then
  begin
    Result.Success := True;
    Exit;
  end;

  var Watch := TStopwatch.StartNew;
  Result.Columns := FCursor.Columns;
  Result.IsSelect := True;
  try
    try
      FDatabase.Session.Renew;
      Result.HasMore := ReadPage(Result, AMaxRows);
      Result.Success := True;
    except
      on E: EFirebirdError do
      begin
        Result.ErrorMessage := E.Message;
        Result.SqlState := E.SqlState;
      end;
    end;
  except
    CloseCursor;
    Result.Free;
    raise;
  end;
  if not Result.HasMore then
    CloseCursor;
  Result.ElapsedMs := Watch.Elapsed.TotalMilliseconds;
end;

procedure TFirebirdConnection.CloseCursor;
begin
  FreeAndNil(FCursor.Statement);
  var Ending := FCursorTransaction;
  FCursorTransaction := 0;
  if (Ending = 0) or (FDatabase = nil) then
    Exit;
  { it may be a statement that changes and gives rows: what it did stays, as without pages }
  try
    FDatabase.Finish(Ending, True);
  except
    on E: EFirebirdError do
      { nothing the caller of the next statement asked about; a broken connection tells it there }
      ODS('[Firebird] CloseCursor: %s', [E.Message]);
  end;
end;

function TFirebirdConnection.QueryMultiResult(const ASQL: string): TArray<TQueryResult>;
begin
  Result := TConnectionCommon.QueryMultiResult(Self, ASQL);
end;
{$ENDREGION}

{$REGION 'a BLOB read later'}
{ only hexadecimal digits pass, so the key can stand in the SQL }
function IsRowKey(const AKey: string): Boolean;
begin
  { a view of several tables has a key of several }
  Result := (AKey <> '') and (Length(AKey) mod KeyLength = 0);
  for var Letter in AKey do
    Result := Result and CharInSet(Letter, ['0'..'9', 'A'..'F']);
end;

procedure TFirebirdConnection.ReadCell(const ATable, AColumn, ARowKey: string; const AUse: TProc<TFirebirdStatement>);
begin
  if not IsRowKey(ARowKey) then
    TConnectionCommon.UnknownRowKey(ARowKey);
  { in the SQL dialect 1 a name has no quotes }
  var Quote := if FDatabase.Session.SqlDialect = 1 then '' else '"';
  var Sql := Format('SELECT %s FROM %s WHERE RDB$DB_KEY = x''%s''', [Quote + AColumn.Replace('"', '""') + Quote,
    Quote + ATable.Replace('"', '""') + Quote, ARowKey]);
  CloseCursor;
  CheckStatement(Sql);
  try
    Run(Sql, nil,
      procedure(AStatement: TFirebirdStatement)
      begin
        if not AStatement.Next then
          raise EDatabaseError.Create(SRes(@SBlobRowGone, [ARowKey]));
        if not AStatement.Columns[0].IsBinary then
          TConnectionCommon.NotBlobColumn(AColumn);
        if not AStatement.IsNull(0) then
          AUse(AStatement);
      end);
  except
    on E: EFirebirdError do
      TConnectionCommon.QueryFailed(E.Message, Sql);
  end;
end;

function TFirebirdConnection.ReadBlobChunk(const ATable, AColumn, ARowKey: string; AOffset, ASize: Int64): TBytes;
begin
  if not DoDatabaseConnected or (ARowKey = '') or (ATable = '') or (AColumn = '') or (AOffset < 0) then
    Exit(nil);

  var Part: TBytes := nil;
  ReadCell(ATable, AColumn, ARowKey,
    procedure(AStatement: TFirebirdStatement)
    begin
      if AStatement.Columns[0].SqlType = fbBlob then
        Part := FDatabase.Session.ReadBlob(AStatement.Transaction, AStatement.BlobId(0), AOffset, ASize)
      else
        Part := Copy(AStatement.Bytes(0), AOffset, if ASize < 0 then MaxInt else ASize);
    end);
  Result := Part;
end;

function TFirebirdConnection.GetBlobSize(const ATable, AColumn, ARowKey: string): Int64;
begin
  if not DoDatabaseConnected or (ARowKey = '') or (ATable = '') or (AColumn = '') then
    Exit(-1);

  var Size: Int64 := -1;
  ReadCell(ATable, AColumn, ARowKey,
    procedure(AStatement: TFirebirdStatement)
    begin
      Size := if AStatement.Columns[0].SqlType = fbBlob then
        FDatabase.Session.BlobLength(AStatement.Transaction, AStatement.BlobId(0)) else Length(AStatement.Bytes(0));
    end);
  Result := Size;
end;
{$ENDREGION}

end.
