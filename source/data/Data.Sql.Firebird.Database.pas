/// <summary>
///   A connection to a Firebird database: opening, transactions, and what its dictionary (the RDB$ tables) says.
/// </summary>
unit Data.Sql.Firebird.Database;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  Data.Sql.Provider,
  Data.Sql.SchemaCache,
  Data.Sql.Firebird.Types,
  Data.Sql.Firebird.Link,
  Data.Sql.Firebird.Statement;
{$ENDREGION}

resourcestring
  SFirebirdNotOpen = 'Firebird 데이터베이스가 열려 있지 않습니다';
  SFirebirdEncryptionDirect = 'encryption=required 는 클라이언트 라이브러리 없이 서버에 직접 연결할 때만 쓸 수 있습니다. Params 에서 client 를 지우고 Server 를 적으세요';
  SFirebirdBadAddress = 'Firebird 주소가 아니거나 데이터베이스 이름이 없습니다: %s';

type
  TFirebirdDatabase = class
  private
    FSession: TFirebirdSession;
    FParams: TFirebirdConnectionParams;
    FCache: TSchemaCache;
    FTransaction: UInt32;
    FTimeoutMs: Integer;
    { Interrupt comes from another thread, while Close may free the session }
    FLock: TObject;
    function NewLink: IFirebirdLink;
    procedure OpenSession(const AURI, APassword: string; ACreate: Boolean; const ACreateDpb: TBytes);
    function GetConnected: Boolean;
    function GetBroken: Boolean;
    function GetConnectionURI: string;
    function LoadColumns(const ATable: string): TArray<TNavColumnDetail>;
    function KeyColumns(const ATable, AKind: string): TArray<string>;
    function ChecksOf(const ATable: string): TArray<string>;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>Connects. The password takes the place of the one in the address when it is not empty.</summary>
    procedure Open(const AURI: string; const APassword: string = '');
    /// <summary>Makes a new database and leaves it open. Its default character set is UTF8.</summary>
    /// <param name="APageSize">4096, 8192 or 16384; 32768 too from 4.0 on.</param>
    /// <exception cref="EFirebirdError">When the file exists already.</exception>
    procedure CreateNew(const AURI: string; const APassword: string = ''; APageSize: Integer = 16384;
      const ACharset: string = 'UTF8');
    procedure Close;
    procedure Interrupt;
    procedure SetCommandTimeout(ATimeoutMs: Integer);

    { the transaction of the program }
    procedure BeginTransaction;
    procedure Commit;
    procedure Rollback;
    /// <summary>The transaction a statement runs in: the program's, or a new one, which the caller has to end.</summary>
    function Enlist(out AIsOwn: Boolean): UInt32;
    /// <summary>Ends a transaction that Enlist began.</summary>
    procedure Finish(ATransaction: UInt32; ACommit: Boolean);

    /// <summary>Runs a statement that gives no rows. BEGIN, COMMIT and ROLLBACK are taken for the transaction of the
    ///   program.</summary>
    procedure Execute(const ASQL: string);
    /// <summary>The rows of a question about the dictionary; every <c>?</c> takes one of the texts. NULL is an empty text.</summary>
    function Ask(const ASQL: string; const AValues: TArray<string> = nil): TArray<TArray<string>>;

    function GetTables: TArray<TNavTableInfo>;
    function GetColumns(const ATable: string): TArray<TNavColumnInfo>;
    function GetIndexes(const ATable: string): TArray<TNavIndexInfo>;
    function GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;
    function GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;
    function GetTableInfo(const ATable: string): TNavTableDetail;
    function GetTableSQL(const ATable: string): string;
    function GetSequences: TArray<TNavSequenceInfo>;
    function GetRoutines(AFunctions: Boolean): TArray<TNavRoutineInfo>;
    procedure InvalidateSchemaCache;

    property Connected: Boolean read GetConnected;
    /// <summary>Whether the connection is gone: nothing but Close is of use.</summary>
    property Broken: Boolean read GetBroken;
    property ConnectionURI: string read GetConnectionURI;
    property Params: TFirebirdConnectionParams read FParams;
    property Session: TFirebirdSession read FSession;
    /// <summary>The program's transaction; 0 when there is none.</summary>
    property Transaction: UInt32 read FTransaction;
  end;

implementation

{$REGION 'uses'}
uses
  System.StrUtils,
  System.Lang,
  Data.Sql.Connection.Base,
  Data.Sql.Connection.Common,
  Data.Sql.DialectVersion,
  Data.Sql.Redact,
  Data.Sql.Firebird.Wire,
  Data.Sql.Firebird.Client;
{$ENDREGION}

{$REGION 'the connection'}
constructor TFirebirdDatabase.Create;
begin
  inherited;
  FLock := TObject.Create;
  FCache := TSchemaCache.Create(skcExact);
end;

destructor TFirebirdDatabase.Destroy;
begin
  Close;
  FCache.Free;
  FLock.Free;
  inherited;
end;

function TFirebirdDatabase.GetConnected: Boolean;
begin
  Result := FSession <> nil;
end;

function TFirebirdDatabase.GetBroken: Boolean;
begin
  Result := (FSession <> nil) and FSession.Broken;
end;

function TFirebirdDatabase.GetConnectionURI: string;
begin
  Result := if FParams.Database = '' then '' else BuildFirebirdURI(FParams);
end;

function TFirebirdDatabase.NewLink: IFirebirdLink;
begin
  if (FParams.Host <> '') and (FParams.ClientLibrary = '') then
    Exit(NewDirectLink(FParams.RequireEncryption));
  { whether the library encrypts is its own matter, and an old one cannot be told to }
  if FParams.RequireEncryption then
    raise EFirebirdError.Create(0, '', SRes(@SFirebirdEncryptionDirect));
  Result := NewClientLink(if SameText(FParams.ClientLibrary, 'library') then '' else FParams.ClientLibrary);
end;

procedure TFirebirdDatabase.OpenSession(const AURI, APassword: string; ACreate: Boolean; const ACreateDpb: TBytes);
begin
  Close;
  if not ParseFirebirdURI(AURI, FParams) then
    raise EFirebirdError.Create(0, '', SRes(@SFirebirdBadAddress, [RedactConnectionString(AURI)]));
  if APassword <> '' then
    FParams.Password := APassword;

  var Opened: TFirebirdSession;
  try
    Opened := TFirebirdSession.Create(NewLink, FParams, ACreate, ACreateDpb);
  except
    on E: EFirebirdError do
    begin
      E.Message := RedactConnectionError(E.Message, AURI, APassword);
      raise;
    end;
  end;
  { not kept longer than it is needed }
  FParams.Password := '';
  if FTimeoutMs > 0 then
    Opened.SetTimeout(FTimeoutMs);

  TMonitor.Enter(FLock);
  try
    FSession := Opened;
  finally
    TMonitor.Exit(FLock);
  end;
end;

procedure TFirebirdDatabase.Open(const AURI, APassword: string);
begin
  OpenSession(AURI, APassword, False, nil);
  TDialectVersionPolicy.NotifyIfBelowMin(TDialects.Firebird, Format('%d.%d', [FSession.Major, FSession.Minor]));
end;

procedure TFirebirdDatabase.CreateNew(const AURI, APassword: string; APageSize: Integer; const ACharset: string);
const
  dpbPageSize = 4;
  dpbDatabaseCharset = 68;
begin
  var Charset := TEncoding.UTF8.GetBytes(ACharset);
  OpenSession(AURI, APassword, True, TBytes.Create(dpbPageSize, 4, Byte(APageSize), Byte(APageSize shr 8),
    Byte(APageSize shr 16), 0, dpbDatabaseCharset, Byte(Length(Charset))) + Charset);
end;

procedure TFirebirdDatabase.Close;
begin
  if FSession = nil then
    Exit;
  if FTransaction <> 0 then
    try
      Rollback;
    except
      { the server rolls back what a closed connection leaves }
    end;
  FTransaction := 0;

  TMonitor.Enter(FLock);
  try
    FreeAndNil(FSession);
  finally
    TMonitor.Exit(FLock);
  end;
  FCache.InvalidateAll;
end;

procedure TFirebirdDatabase.Interrupt;
begin
  TMonitor.Enter(FLock);
  try
    if FSession <> nil then
      FSession.Interrupt;
  finally
    TMonitor.Exit(FLock);
  end;
end;

procedure TFirebirdDatabase.SetCommandTimeout(ATimeoutMs: Integer);
begin
  FTimeoutMs := ATimeoutMs;
  if FSession <> nil then
    FSession.SetTimeout(ATimeoutMs);
end;
{$ENDREGION}

{$REGION 'transactions and statements'}
procedure TFirebirdDatabase.BeginTransaction;
begin
  if FSession = nil then
    raise EFirebirdError.Create(0, '', SRes(@SFirebirdNotOpen));
  if FTransaction = 0 then
  begin
    FSession.Renew;
    var IsOwn: Boolean;
    FTransaction := Enlist(IsOwn);
  end;
end;

procedure TFirebirdDatabase.Commit;
begin
  if FTransaction = 0 then
    Exit;
  { a commit that fails (a deferred check of a trigger) leaves the transaction open: Rollback ends it }
  FSession.EndTransaction(FTransaction, True);
  FTransaction := 0;
end;

procedure TFirebirdDatabase.Rollback;
begin
  if FTransaction = 0 then
    Exit;
  var Ending := FTransaction;
  FTransaction := 0;
  FSession.EndTransaction(Ending, False);
end;

function TFirebirdDatabase.Enlist(out AIsOwn: Boolean): UInt32;
const
  tpbVersion = 3;
  tpbSnapshot = 2;
  tpbWait = 6;
  tpbNoWait = 7;
  tpbWrite = 9;
  tpbReadCommitted = 15;
  tpbRecordVersion = 17;
  tpbLockTimeout = 21;
begin
  if FSession = nil then
    raise EFirebirdError.Create(0, '', SRes(@SFirebirdNotOpen));
  AIsOwn := FTransaction = 0;
  if not AIsOwn then
    Exit(FTransaction);

  var Tpb := TBytes.Create(tpbVersion, tpbWrite);
  Tpb := Tpb + (if FParams.Snapshot then TBytes.Create(tpbSnapshot) else TBytes.Create(tpbReadCommitted, tpbRecordVersion));
  Tpb := Tpb + [if FParams.LockTimeout < 0 then tpbNoWait else tpbWait];
  if FParams.LockTimeout > 0 then
    Tpb := Tpb + [tpbLockTimeout, 4, Byte(FParams.LockTimeout), Byte(FParams.LockTimeout shr 8),
      Byte(FParams.LockTimeout shr 16), Byte(FParams.LockTimeout shr 24)];
  Result := FSession.StartTransaction(Tpb);
end;

procedure TFirebirdDatabase.Finish(ATransaction: UInt32; ACommit: Boolean);
begin
  if FSession = nil then
    Exit;
  if ACommit then
    try
      FSession.EndTransaction(ATransaction, True);
      Exit;
    except
      Finish(ATransaction, False);
      raise;
    end;
  try
    FSession.EndTransaction(ATransaction, False);
  except
    { the error that led here is the one to tell }
  end;
end;

procedure TFirebirdDatabase.Execute(const ASQL: string);
begin
  if FSession = nil then
    raise EFirebirdError.Create(0, '', SRes(@SFirebirdNotOpen));

  var Words := LeadingWords(ASQL, 3);
  if Words <> nil then
  begin
    if (Words[0] = 'BEGIN') and (Length(Words) = 1) then
    begin
      BeginTransaction;
      Exit;
    end;
    if (Words[0] = 'COMMIT') and ((Length(Words) = 1) or (Words[1] = 'WORK') and (Length(Words) = 2)) then
    begin
      Commit;
      Exit;
    end;
    if (Words[0] = 'ROLLBACK') and IsFullRollback(ASQL) then
    begin
      Rollback;
      Exit;
    end;
  end;

  FSession.Renew;
  var IsOwn: Boolean;
  var Running := Enlist(IsOwn);
  try
    try
      var Statement := autofree TFirebirdStatement.Create(FSession, Running, ASQL);
      Statement.Execute(nil);
      { a selectable procedure works as its rows are read }
      while Statement.Next do;
    except
      if IsOwn then
        Finish(Running, False);
      raise;
    end;
    if IsOwn then
      Finish(Running, True);
  finally
    if TConnectionCommon.IsDDLStatement(ASQL) then
      InvalidateSchemaCache;
  end;
end;

function TFirebirdDatabase.Ask(const ASQL: string; const AValues: TArray<string>): TArray<TArray<string>>;
begin
  Result := nil;
  var Values: TArray<TParamValue> := nil;
  for var Each in AValues do
    Values := Values + [TParamValue.FromText('name', Each)];

  if FSession <> nil then
    FSession.Renew;
  var IsOwn: Boolean;
  var Running := Enlist(IsOwn);
  try
    var Rows := autofree TList<TArray<string>>.Create;
    var Statement := autofree TFirebirdStatement.Create(FSession, Running, ASQL);
    Statement.Execute(Values);
    while Statement.Next do
    begin
      var Row: TArray<string> := nil;
      SetLength(Row, Length(Statement.Columns));
      for var I := 0 to High(Row) do
        if Statement.IsNull(I) then
          Row[I] := ''
        else
        if Statement.Columns[I].SqlType = fbBlob then
        begin
          var Bytes := FSession.ReadBlob(Running, Statement.BlobId(I), 0, -1);
          Row[I] := FSession.Decode(PByte(Bytes), Length(Bytes), Statement.Columns[I].Charset);
        end
        else
          { the names of the dictionary are CHAR columns }
          Row[I] := Statement.Text(I).TrimRight;
      Rows.Add(Row);
    end;
    Result := Rows.ToArray;
  finally
    if IsOwn then
      Finish(Running, True);
  end;
end;
{$ENDREGION}

{$REGION 'the dictionary'}
{ a type of RDB$FIELDS in SQL }
function StoredTypeName(AType, ASubType, ALength, ACharacters, APrecision, AScale: Integer): string;
begin
  if (AType in [7, 8, 16, 26, 27]) and ((ASubType in [1, 2]) or (AScale < 0)) then
  begin
    var Digits := if APrecision > 0 then APrecision else case AType of
      7: 4;
      8: 9;
      26: 38;
      else 18;
    Exit(Format('%s(%d,%d)', [if ASubType = 2 then 'DECIMAL' else 'NUMERIC', Digits, -AScale]));
  end;

  case AType of
    7: Result := 'SMALLINT';
    8: Result := 'INTEGER';
    16: Result := 'BIGINT';
    26: Result := 'INT128';
    10: Result := 'FLOAT';
    27: Result := 'DOUBLE PRECISION';
    12: Result := 'DATE';
    13: Result := 'TIME';
    35: Result := 'TIMESTAMP';
    23: Result := 'BOOLEAN';
    24: Result := 'DECFLOAT(16)';
    25: Result := 'DECFLOAT(34)';
    28: Result := 'TIME WITH TIME ZONE';
    29: Result := 'TIMESTAMP WITH TIME ZONE';
    14: Result := Format('CHAR(%d)', [if ACharacters > 0 then ACharacters else ALength]);
    37: Result := Format('VARCHAR(%d)', [if ACharacters > 0 then ACharacters else ALength]);
    40: Result := Format('CSTRING(%d)', [ALength]);
    261: Result := if ASubType = 1 then 'BLOB SUB_TYPE TEXT' else if ASubType = 0 then 'BLOB' else Format('BLOB SUB_TYPE %d', [ASubType]);
  else
    Result := Format('TYPE %d', [AType]);
  end;
end;

{ 'DEFAULT 0' and '= 0' of the stored source: 0 }
function DefaultText(const ASource: string): string;
begin
  Result := ASource.Trim;
  if Result.StartsWith('DEFAULT', True) then
    Result := Copy(Result, 8, MaxInt).Trim
  else
  if Result.StartsWith('=') then
    Result := Copy(Result, 2, MaxInt).Trim;
end;

function TFirebirdDatabase.GetTables: TArray<TNavTableInfo>;
begin
  if FSession = nil then
    Exit(nil);
  Result := FCache.GetOrLoadTables(
    function(var AResult: TArray<TNavTableInfo>): Boolean
    begin
      var Rows := Ask('select rdb$relation_name, case when rdb$view_blr is null then 0 else 1 end from rdb$relations ' +
        'where coalesce(rdb$system_flag, 0) = 0 order by 1');
      SetLength(AResult, Length(Rows));
      for var I := 0 to High(Rows) do
      begin
        AResult[I] := Default(TNavTableInfo);
        AResult[I].Name := Rows[I][0];
        AResult[I].TableType := if Rows[I][1] = '1' then 'view' else 'table';
      end;
      Result := True;
    end);
end;

function TFirebirdDatabase.KeyColumns(const ATable, AKind: string): TArray<string>;
begin
  Result := nil;
  for var Row in Ask('select s.rdb$field_name from rdb$relation_constraints c join rdb$index_segments s ' +
    'on s.rdb$index_name = c.rdb$index_name where c.rdb$relation_name = ? and c.rdb$constraint_type = ? ' +
    'order by s.rdb$field_position', [ATable, AKind]) do
    Result := Result + [Row[0]];
end;

function TFirebirdDatabase.LoadColumns(const ATable: string): TArray<TNavColumnDetail>;
begin
  Result := nil;
  { identity columns came with 3.0 }
  var Identity := if FSession.Major >= 3 then 'f.rdb$identity_type' else 'null';
  var Rows := Ask('select f.rdb$field_name, d.rdb$field_type, d.rdb$field_sub_type, d.rdb$field_length, ' +
    'd.rdb$character_length, d.rdb$field_precision, d.rdb$field_scale, coalesce(f.rdb$null_flag, d.rdb$null_flag, 0), ' +
    'coalesce(f.rdb$default_source, d.rdb$default_source), case when d.rdb$computed_blr is null then 0 else 1 end, ' +
    'c.rdb$collation_name, cast(' + Identity + ' as smallint), d.rdb$dimensions from rdb$relation_fields f ' +
    'join rdb$fields d on d.rdb$field_name = f.rdb$field_source ' +
    'left join rdb$collations c on c.rdb$collation_id = coalesce(f.rdb$collation_id, d.rdb$collation_id) ' +
    'and c.rdb$character_set_id = d.rdb$character_set_id ' +
    'where f.rdb$relation_name = ? order by f.rdb$field_position', [ATable]);
  var Keys := KeyColumns(ATable, 'PRIMARY KEY');

  SetLength(Result, Length(Rows));
  for var I := 0 to High(Rows) do
  begin
    var Row := Rows[I];
    var Column := Default(TNavColumnDetail);
    Column.Cid := I;
    Column.Name := Row[0];
    Column.ColType := StoredTypeName(StrToIntDef(Row[1], 0), StrToIntDef(Row[2], 0), StrToIntDef(Row[3], 0),
      StrToIntDef(Row[4], 0), StrToIntDef(Row[5], 0), StrToIntDef(Row[6], 0));
    if StrToIntDef(Row[12], 0) > 0 then
      Column.ColType := Column.ColType + '[]';
    Column.NotNull := Row[7] = '1';
    Column.DefaultValue := DefaultText(Row[8]);
    { an identity column is told as its default, as with the other databases }
    if Row[11] <> '' then
      Column.DefaultValue := if Row[11] = '0' then 'GENERATED ALWAYS AS IDENTITY' else 'GENERATED BY DEFAULT AS IDENTITY';
    Column.HasDefault := Column.DefaultValue <> '';
    Column.Generated := if Row[9] = '1' then 3 else 0;
    Column.Collation := Row[10];
    Column.PK := IndexStr(Column.Name, Keys) + 1;
    Result[I] := Column;
  end;
end;

function TFirebirdDatabase.GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;
begin
  if FSession = nil then
    Exit(nil);
  Result := FCache.GetOrLoad<TArray<TNavForeignKeyInfo>>(FCache.ForeignKeys, FCache.KeyOf(ATable),
    function(var AResult: TArray<TNavForeignKeyInfo>): Boolean
    begin
      AResult := nil;
      for var Row in Ask('select s.rdb$field_name, k.rdb$relation_name, t.rdb$field_name, r.rdb$update_rule, r.rdb$delete_rule ' +
        'from rdb$relation_constraints c join rdb$ref_constraints r on r.rdb$constraint_name = c.rdb$constraint_name ' +
        'join rdb$relation_constraints k on k.rdb$constraint_name = r.rdb$const_name_uq ' +
        'join rdb$index_segments s on s.rdb$index_name = c.rdb$index_name ' +
        'join rdb$index_segments t on t.rdb$index_name = k.rdb$index_name and t.rdb$field_position = s.rdb$field_position ' +
        'where c.rdb$relation_name = ? and c.rdb$constraint_type = ''FOREIGN KEY'' ' +
        'order by c.rdb$constraint_name, s.rdb$field_position', [ATable]) do
      begin
        var Key := Default(TNavForeignKeyInfo);
        Key.FromColumn := Row[0];
        Key.ToTable := Row[1];
        Key.ToColumn := Row[2];
        { RESTRICT is how the dictionary writes the default }
        Key.OnUpdate := if Row[3] = 'RESTRICT' then 'NO ACTION' else Row[3];
        Key.OnDelete := if Row[4] = 'RESTRICT' then 'NO ACTION' else Row[4];
        AResult := AResult + [Key];
      end;
      Result := True;
    end);
end;

function TFirebirdDatabase.GetColumns(const ATable: string): TArray<TNavColumnInfo>;
begin
  if FSession = nil then
    Exit(nil);
  Result := FCache.GetOrLoad<TArray<TNavColumnInfo>>(FCache.Columns, FCache.KeyOf(ATable),
    function(var AResult: TArray<TNavColumnInfo>): Boolean
    begin
      var Details := LoadColumns(ATable);
      var Keys := GetForeignKeys(ATable);
      SetLength(AResult, Length(Details));
      for var I := 0 to High(Details) do
      begin
        var Column := Default(TNavColumnInfo);
        Column.Name := Details[I].Name;
        Column.ColType := Details[I].ColType;
        Column.NotNull := Details[I].NotNull;
        Column.PK := Details[I].PK;
        Column.DefaultValue := Details[I].DefaultValue;
        Column.HasDefault := Details[I].HasDefault;
        Column.Generated := Details[I].Generated;
        Column.AutoIncrement := Column.DefaultValue.EndsWith('AS IDENTITY');
        for var Key in Keys do
          if Key.FromColumn = Column.Name then
          begin
            Column.FKTable := Key.ToTable;
            Column.FKColumn := Key.ToColumn;
          end;
        AResult[I] := Column;
      end;
      Result := True;
    end);
end;

function TFirebirdDatabase.GetIndexes(const ATable: string): TArray<TNavIndexInfo>;
begin
  if FSession = nil then
    Exit(nil);
  Result := FCache.GetOrLoad<TArray<TNavIndexInfo>>(FCache.Indexes, FCache.KeyOf(ATable),
    function(var AResult: TArray<TNavIndexInfo>): Boolean
    begin
      AResult := nil;
      { an index with a condition came with 5.0 }
      var Condition := if FSession.Major >= 5 then 'or i.rdb$condition_blr is not null ' else '';
      for var Row in Ask('select i.rdb$index_name, s.rdb$field_name, coalesce(i.rdb$unique_flag, 0), ' +
        'case when coalesce(i.rdb$index_inactive, 0) = 1 or i.rdb$expression_blr is not null ' + Condition + 'then 1 else 0 end ' +
        'from rdb$indices i left join rdb$index_segments s on s.rdb$index_name = i.rdb$index_name ' +
        'where i.rdb$relation_name = ? order by i.rdb$index_name, s.rdb$field_position', [ATable]) do
      begin
        if (AResult = nil) or (AResult[High(AResult)].Name <> Row[0]) then
        begin
          var Index := Default(TNavIndexInfo);
          Index.Name := Row[0];
          Index.IsUnique := Row[2] = '1';
          Index.IsPartial := Row[3] = '1';
          AResult := AResult + [Index];
        end;
        if Row[1] <> '' then
          AResult[High(AResult)].Columns := AResult[High(AResult)].Columns + [Row[1]];
      end;
      Result := True;
    end);
end;

function TFirebirdDatabase.GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;
begin
  if FSession = nil then
    Exit(nil);
  Result := FCache.GetOrLoad<TArray<TNavTriggerInfo>>(FCache.Triggers, FCache.KeyOf(ATable),
    function(var AResult: TArray<TNavTriggerInfo>): Boolean
    begin
      AResult := nil;
      for var Row in Ask('select rdb$trigger_name from rdb$triggers where rdb$relation_name = ? ' +
        'and coalesce(rdb$system_flag, 0) = 0 order by rdb$trigger_sequence, 1', [ATable]) do
      begin
        var Trigger: TNavTriggerInfo;
        Trigger.Name := Row[0];
        AResult := AResult + [Trigger];
      end;
      Result := True;
    end);
end;

function TFirebirdDatabase.ChecksOf(const ATable: string): TArray<string>;
begin
  Result := nil;
  { a check is kept as two triggers with the same text }
  for var Row in Ask('select t.rdb$trigger_source from rdb$relation_constraints c ' +
    'join rdb$check_constraints k on k.rdb$constraint_name = c.rdb$constraint_name ' +
    'join rdb$triggers t on t.rdb$trigger_name = k.rdb$trigger_name ' +
    'where c.rdb$relation_name = ? and c.rdb$constraint_type = ''CHECK'' and t.rdb$trigger_type = 1 order by c.rdb$constraint_name',
    [ATable]) do
    Result := Result + [Row[0].Trim];
end;

function TFirebirdDatabase.GetTableInfo(const ATable: string): TNavTableDetail;
begin
  if FSession = nil then
    Exit(Default(TNavTableDetail));
  Result := FCache.GetOrLoad<TNavTableDetail>(FCache.TableInfo, FCache.KeyOf(ATable),
    function(var AResult: TNavTableDetail): Boolean
    begin
      AResult := Default(TNavTableDetail);
      AResult.Name := ATable;
      AResult.Columns := LoadColumns(ATable);
      AResult.TableChecks := ChecksOf(ATable);
      for var I := 0 to High(AResult.Columns) do
      begin
        for var Key in GetForeignKeys(ATable) do
          if Key.FromColumn = AResult.Columns[I].Name then
          begin
            AResult.Columns[I].FKTable := Key.ToTable;
            AResult.Columns[I].FKColumn := Key.ToColumn;
            AResult.Columns[I].FKOnUpdate := Key.OnUpdate;
            AResult.Columns[I].FKOnDelete := Key.OnDelete;
          end;
        for var Index in GetIndexes(ATable) do
          if Index.IsUnique and not Index.IsPartial and (Length(Index.Columns) = 1) and
            (Index.Columns[0] = AResult.Columns[I].Name) then
            AResult.Columns[I].IsUnique := True;
      end;
      Result := True;
    end);
end;

function Quoted(const AName: string): string;
begin
  Result := '"' + AName.Replace('"', '""') + '"';
end;

function QuotedList(const ANames: TArray<string>): string;
begin
  Result := '';
  for var Name in ANames do
    Result := Result + (if Result = '' then '' else ', ') + Quoted(Name);
end;

function TFirebirdDatabase.GetTableSQL(const ATable: string): string;
begin
  if FSession = nil then
    Exit('');
  var View := Ask('select rdb$view_source from rdb$relations where rdb$relation_name = ? and rdb$view_blr is not null', [ATable]);
  var Details := LoadColumns(ATable);
  if View <> nil then
  begin
    var Names: TArray<string> := nil;
    for var Column in Details do
      Names := Names + [Column.Name];
    Exit('CREATE VIEW ' + Quoted(ATable) + ' (' + QuotedList(Names) + ') AS' + sLineBreak + View[0][0].Trim);
  end;

  var Lines: TArray<string> := nil;
  for var Column in Details do
  begin
    var Line := '  ' + Quoted(Column.Name) + ' ';
    if Column.Generated > 0 then
    begin
      var Source := Ask('select d.rdb$computed_source from rdb$relation_fields f join rdb$fields d ' +
        'on d.rdb$field_name = f.rdb$field_source where f.rdb$relation_name = ? and f.rdb$field_name = ?', [ATable, Column.Name]);
      Lines := Lines + [Line + 'COMPUTED BY ' + (if Source <> nil then Source[0][0].Trim else '')];
      Continue;
    end;
    Line := Line + Column.ColType;
    if Column.HasDefault then
      Line := Line + (if Column.DefaultValue.EndsWith('AS IDENTITY') then ' ' else ' DEFAULT ') + Column.DefaultValue;
    if Column.NotNull then
      Line := Line + ' NOT NULL';
    Lines := Lines + [Line];
  end;

  var Keys := KeyColumns(ATable, 'PRIMARY KEY');
  if Keys <> nil then
    Lines := Lines + ['  PRIMARY KEY (' + QuotedList(Keys) + ')'];

  { several unique constraints and foreign keys: one line each }
  for var Each in Ask('select c.rdb$constraint_name, c.rdb$index_name, c.rdb$constraint_type, k.rdb$relation_name, ' +
    'k.rdb$index_name, r.rdb$update_rule, r.rdb$delete_rule from rdb$relation_constraints c ' +
    'left join rdb$ref_constraints r on r.rdb$constraint_name = c.rdb$constraint_name ' +
    'left join rdb$relation_constraints k on k.rdb$constraint_name = r.rdb$const_name_uq ' +
    'where c.rdb$relation_name = ? and c.rdb$constraint_type in (''UNIQUE'', ''FOREIGN KEY'') order by 3 desc, 1', [ATable]) do
  begin
    var Parts: array[0..1] of TArray<string>;
    for var I := 0 to 1 do
    begin
      Parts[I] := nil;
      if (I = 0) or (Each[4] <> '') then
        for var Row in Ask('select rdb$field_name from rdb$index_segments where rdb$index_name = ? order by rdb$field_position',
          [Each[if I = 0 then 1 else 4]]) do
          Parts[I] := Parts[I] + [Row[0]];
    end;
    { the server's own names (INTEG_9) belong to other constraints in another database }
    var Line := (if Each[0].StartsWith('INTEG_') then '  ' else '  CONSTRAINT ' + Quoted(Each[0]) + ' ') + Each[2] + ' (' + QuotedList(Parts[0]) + ')';
    if Each[2] = 'FOREIGN KEY' then
    begin
      Line := Line + ' REFERENCES ' + Quoted(Each[3]) + ' (' + QuotedList(Parts[1]) + ')';
      if not MatchStr(Each[5], ['', 'RESTRICT']) then
        Line := Line + ' ON UPDATE ' + Each[5];
      if not MatchStr(Each[6], ['', 'RESTRICT']) then
        Line := Line + ' ON DELETE ' + Each[6];
    end;
    Lines := Lines + [Line];
  end;
  for var Check in ChecksOf(ATable) do
    Lines := Lines + ['  ' + Check];
  Result := if Lines = nil then '' else 'CREATE TABLE ' + Quoted(ATable) + ' (' + sLineBreak +
    string.Join(',' + sLineBreak, Lines) + sLineBreak + ')';
end;

function TFirebirdDatabase.GetSequences: TArray<TNavSequenceInfo>;
begin
  Result := nil;
  if FSession = nil then
    Exit;
  var Step := if FSession.Major >= 3 then 'coalesce(rdb$generator_increment, 1)' else '1';
  { the generator of an identity column has the system flag 6 }
  for var Row in Ask('select rdb$generator_name, ' + Step + ' from rdb$generators where coalesce(rdb$system_flag, 0) = 0 order by 1') do
  begin
    var Sequence := Default(TNavSequenceInfo);
    Sequence.Name := Row[0];
    Sequence.Increment := StrToInt64Def(Row[1], 1);
    var Current := Ask('select gen_id(' + (if FSession.SqlDialect = 1 then Row[0] else Quoted(Row[0])) + ', 0) from rdb$database');
    if Current <> nil then
      Sequence.CurrentValue := StrToInt64Def(Current[0][0], 0);
    Result := Result + [Sequence];
  end;
end;

function TFirebirdDatabase.GetRoutines(AFunctions: Boolean): TArray<TNavRoutineInfo>;
begin
  Result := nil;
  if FSession = nil then
    Exit;
  var Kind := if AFunctions then 'function' else 'procedure';
  { those in a package are the package's }
  var Free := if FSession.Major >= 3 then ' and rdb$package_name is null' else '';
  for var Row in Ask('select rdb$' + Kind + '_name from rdb$' + Kind + 's where coalesce(rdb$system_flag, 0) = 0' + Free +
    ' order by 1') do
  begin
    var Routine := Default(TNavRoutineInfo);
    Routine.Name := Row[0];
    Routine.RoutineType := UpperCase(Kind);
    Routine.Language := 'PSQL';
    Result := Result + [Routine];
  end;
end;

procedure TFirebirdDatabase.InvalidateSchemaCache;
begin
  FCache.InvalidateAll;
end;
{$ENDREGION}

var
  DatabaseTexts: array[0..2] of TResStringItem;

initialization
  DatabaseTexts[0].Res := @SFirebirdNotOpen; DatabaseTexts[0].Name := 'SFirebirdNotOpen';
  DatabaseTexts[1].Res := @SFirebirdBadAddress; DatabaseTexts[1].Name := 'SFirebirdBadAddress';
  RegisterLangStrings('Data.Sql.Firebird.Database', DatabaseTexts);

finalization
  UnregisterLangStrings(DatabaseTexts);

end.
